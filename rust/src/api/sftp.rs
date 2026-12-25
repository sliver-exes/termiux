//! SFTP (russh-sftp) over an SSH session.

use std::{
    collections::HashSet,
    sync::Arc,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

use flutter_rust_bridge::frb;
use russh_sftp::{
    client::SftpSession,
    protocol::{FileAttributes, OpenFlags},
};
use tokio::{
    io::{AsyncReadExt, AsyncSeekExt, AsyncWriteExt},
    sync::{mpsc, Mutex},
    task::JoinSet,
};

use super::common::{hex, rand_bytes, CancelToken};
use super::error::{TxError, TxResult};
use super::ssh::SshSession;
use crate::frb_generated::StreamSink;

const CHUNK: usize = 128 * 1024;
/// Symlinks resolved at the same time while listing a directory.
const LINK_PARALLEL: usize = 8;
const S_IFMT: u32 = 0o170000;
const S_IFDIR: u32 = 0o040000;
const S_IFLNK: u32 = 0o120000;
/// File removals in flight at once during a recursive delete.
const DELETE_PARALLEL: usize = 8;
/// Chunks the reader task may read ahead of the consumer.
const READ_CREDIT: usize = 8;

/// One directory entry as the UI shows it.
pub struct SftpEntryInfo {
    pub name: String,
    pub is_dir: bool,
    pub is_symlink: bool,
    pub size: u64,
    /// Unix seconds.
    pub modified_secs: Option<i64>,
    /// Unix mode bits including the file type.
    pub permissions: Option<u32>,
    pub uid: Option<u32>,
    pub gid: Option<u32>,
    /// Link target when [is_symlink].
    pub symlink_target: Option<String>,
}

/// Progress of one file transfer, reported while it runs.
pub struct TransferProgress {
    pub transferred: u64,
    /// 0 when unknown.
    pub total: u64,
    pub done: bool,
}

/// An open SFTP subsystem on one SSH session.
#[frb(opaque)]
pub struct SftpHandle {
    s: Arc<SftpSession>,
    /// Directories already swept for stale part files.
    swept: Arc<std::sync::Mutex<HashSet<String>>>,
}

/// Pull-based read stream: the consumer asks for each chunk.
#[frb(opaque)]
pub struct SftpReader {
    rx: Mutex<mpsc::Receiver<TxResult<Vec<u8>>>>,
    cancel: CancelToken,
}

/// Open handle for streaming writes.
#[frb(opaque)]
pub struct SftpWriter {
    f: Mutex<russh_sftp::client::fs::File>,
    written: Mutex<u64>,
}

/// Opens the SFTP subsystem on `session`.
pub async fn sftp_open(session: &SshSession) -> TxResult<SftpHandle> {
    let ch = session.open_session_channel().await?;
    ch.request_subsystem(true, "sftp").await?;
    let s = SftpSession::new(ch.into_stream()).await?;
    let h = SftpHandle { s: Arc::new(s), swept: Arc::default() };
    // Best effort, off the open path: clear stale part files in the start directory.
    let (s, swept) = (h.s.clone(), h.swept.clone());
    tokio::spawn(async move {
        if let Ok(home) = s.canonicalize(".").await {
            sweep_stale_parts(&s, &swept, &lossy(home)).await;
        }
    });
    Ok(h)
}

/// Runs one I/O future, giving up as soon as `cancel` fires, so a stalled
/// link cannot hold up the Cancel button until the request timeout.
async fn or_cancel<T, E: Into<TxError>>(
    cancel: &CancelToken,
    fut: impl std::future::Future<Output = Result<T, E>>,
) -> TxResult<T> {
    tokio::select! {
        r = fut => r.map_err(Into::into),
        _ = cancel.cancelled() => Err(TxError::Cancelled),
    }
}

fn is_dir_mode(mode: Option<u32>) -> bool {
    mode.is_some_and(|m| m & S_IFMT == S_IFDIR)
}

/// Waits for one finished removal and returns its error, if any.
async fn reap(running: &mut JoinSet<TxResult<()>>) -> TxResult<()> {
    match running.join_next().await {
        Some(r) => r.map_err(|e| TxError::Sftp(e.to_string()))?,
        None => Ok(()),
    }
}

fn lossy(s: impl AsRef<[u8]>) -> String {
    String::from_utf8_lossy(s.as_ref()).to_string()
}

fn entry(
    name: String,
    a: &russh_sftp::protocol::FileAttributes,
    lstat_mode: Option<u32>,
    target: Option<String>,
) -> SftpEntryInfo {
    let mode = a.permissions;
    let l_is_link = lstat_mode.map(|m| m & S_IFMT == S_IFLNK).unwrap_or(false);
    SftpEntryInfo {
        name,
        is_dir: mode.map(|m| m & S_IFMT == S_IFDIR).unwrap_or(false),
        is_symlink: l_is_link,
        size: a.size.unwrap_or(0),
        modified_secs: a.mtime.map(|t| t as i64),
        permissions: mode,
        uid: a.uid,
        gid: a.gid,
        symlink_target: target,
    }
}

impl SftpHandle {
    /// Closes the SFTP channel; later calls fail.
    pub async fn close(&self) {
        let _ = self.s.close().await;
    }

    /// Resolves `path` to an absolute path on the server.
    pub async fn canonicalize(&self, path: String) -> TxResult<String> {
        Ok(lossy(self.s.canonicalize(path).await?))
    }

    /// Lists a directory with stat info. Symlinks are resolved (a link to a
    /// directory reports `is_dir` and `is_symlink`).
    pub async fn list(&self, path: String) -> TxResult<Vec<SftpEntryInfo>> {
        let rd = self.s.read_dir(path.clone()).await?;
        let mut out = Vec::new();
        let mut links = Vec::new();
        for e in rd {
            let name = lossy(e.file_name());
            if name == "." || name == ".." {
                continue;
            }
            let lmeta = e.metadata();
            let lmode = lmeta.permissions;
            if lmode.map(|m| m & S_IFMT == S_IFLNK).unwrap_or(false) {
                links.push((name, lmeta));
            } else {
                out.push(entry(name, &lmeta, lmode, None));
            }
        }
        let mut pending = links.into_iter();
        let mut running = JoinSet::new();
        loop {
            while running.len() < LINK_PARALLEL {
                let Some((name, lmeta)) = pending.next() else { break };
                let s = self.s.clone();
                let full = join(&path, &name);
                running.spawn(async move {
                    let target = s.read_link(full.clone()).await.ok().map(lossy);
                    let resolved = s.metadata(full).await.ok();
                    let lmode = lmeta.permissions;
                    entry(name, resolved.as_ref().unwrap_or(&lmeta), lmode, target)
                });
            }
            match running.join_next().await {
                Some(done) => out.push(done.map_err(|e| TxError::Sftp(e.to_string()))?),
                None => break,
            }
        }
        out.sort_by_cached_key(|e| (!e.is_dir, e.name.to_lowercase(), e.name.clone()));
        Ok(out)
    }

    /// Reads the attributes of `path`, following symlinks.
    pub async fn stat(&self, path: String) -> TxResult<SftpEntryInfo> {
        let name = path.rsplit('/').find(|s| !s.is_empty()).unwrap_or("/").to_string();
        let l = self.s.symlink_metadata(path.clone()).await?;
        if l.permissions.map(|m| m & S_IFMT == S_IFLNK).unwrap_or(false) {
            let target = self.s.read_link(path.clone()).await.ok().map(lossy);
            let r = self.s.metadata(path).await.ok();
            return Ok(entry(name, r.as_ref().unwrap_or(&l), l.permissions, target));
        }
        Ok(entry(name, &l, l.permissions, None))
    }

    /// True when `path` exists.
    pub async fn exists(&self, path: String) -> TxResult<bool> {
        Ok(self.s.try_exists(path).await?)
    }

    /// Creates the directory `path`.
    pub async fn mkdir(&self, path: String) -> TxResult<()> {
        Ok(self.s.create_dir(path).await?)
    }

    /// Renames or moves `from` to `to`.
    pub async fn rename(&self, from: String, to: String) -> TxResult<()> {
        Ok(self.s.rename(from, to).await?)
    }

    /// Deletes the file `path`.
    pub async fn remove_file(&self, path: String) -> TxResult<()> {
        Ok(self.s.remove_file(path).await?)
    }

    /// Deletes the empty directory `path`.
    pub async fn remove_dir(&self, path: String) -> TxResult<()> {
        Ok(self.s.remove_dir(path).await?)
    }

    /// Deletes a file, a symlink or a directory tree. Symlinks are removed,
    /// never followed. Entry types come from the directory listing (no lstat
    /// per entry), and up to [DELETE_PARALLEL] file removals run at once;
    /// directories go last, deepest first.
    pub async fn delete_recursive(&self, path: String) -> TxResult<()> {
        let root = self.s.symlink_metadata(path.clone()).await?;
        if !is_dir_mode(root.permissions) {
            return Ok(self.s.remove_file(path).await?);
        }
        // A child is always discovered after its parent, so the reverse of
        // this list removes children before parents.
        let mut dirs = vec![path.clone()];
        let mut stack = vec![path];
        let mut running: JoinSet<TxResult<()>> = JoinSet::new();
        while let Some(dir) = stack.pop() {
            for e in self.s.read_dir(dir.clone()).await? {
                let name = lossy(e.file_name());
                if name == "." || name == ".." {
                    continue;
                }
                let full = join(&dir, &name);
                let mode = match e.metadata().permissions {
                    Some(m) => Some(m),
                    // The server sent no mode in the listing: ask for this one.
                    None => self.s.symlink_metadata(full.clone()).await?.permissions,
                };
                if is_dir_mode(mode) {
                    dirs.push(full.clone());
                    stack.push(full);
                    continue;
                }
                while running.len() >= DELETE_PARALLEL {
                    reap(&mut running).await?;
                }
                let s = self.s.clone();
                running.spawn(async move { Ok(s.remove_file(full).await?) });
            }
        }
        while !running.is_empty() {
            reap(&mut running).await?;
        }
        for d in dirs.into_iter().rev() {
            self.s.remove_dir(d).await?;
        }
        Ok(())
    }

    /// chmod: [mode] is the permission bits, for example 0o755.
    pub async fn chmod(&self, path: String, mode: u32) -> TxResult<()> {
        let mut a = russh_sftp::protocol::FileAttributes::empty();
        a.permissions = Some(mode & 0o7777);
        Ok(self.s.set_metadata(path, a).await?)
    }

    /// Creates a symlink at [link_path] pointing to [target].
    pub async fn symlink(&self, target: String, link_path: String) -> TxResult<()> {
        // OpenSSH's sftp-server reads the first field as the link content
        // (target), the opposite of the draft spec, so pass target first.
        Ok(self.s.symlink(target, link_path).await?)
    }

    /// Returns the target of the symlink `path`.
    pub async fn read_link(&self, path: String) -> TxResult<String> {
        Ok(lossy(self.s.read_link(path).await?))
    }

    /// Small text file (UTF-8, lossy). Refuses files above [max_bytes].
    pub async fn read_text(&self, path: String, max_bytes: u64) -> TxResult<String> {
        let size = self.s.metadata(path.clone()).await?.size.unwrap_or(0);
        if size > max_bytes {
            return Err(TxError::Sftp(format!("file is {size} bytes, limit {max_bytes}")));
        }
        Ok(lossy(self.s.read(path).await?))
    }

    /// Replaces the file `path` with UTF-8 `text`. The text goes to a part
    /// file that is renamed over `path`, so a dropped link never leaves the
    /// original empty or half written.
    pub async fn write_text(&self, path: String, text: String) -> TxResult<()> {
        let part = part_path(&path);
        let r: TxResult<()> = async {
            let mut f = self
                .s
                .open_with_flags_and_attributes(
                    part.clone(),
                    OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE,
                    private_attrs(),
                )
                .await?;
            f.write_all(text.as_bytes()).await?;
            f.flush().await?;
            f.shutdown().await?;
            self.commit_part(&part, &path).await
        }
        .await;
        if r.is_err() {
            let _ = self.s.remove_file(part).await;
        }
        r
    }

    /// Opens `path` for pulling chunks from byte [offset]. A task reads at
    /// most [READ_CREDIT] chunks ahead of [SftpReader::next_chunk], so a slow
    /// consumer never makes the whole file pile up in memory. [cancel] stops
    /// the task, even while a read is stuck on the network.
    pub async fn open_reader(&self, path: String, offset: u64, cancel: CancelToken) -> TxResult<SftpReader> {
        let mut f = or_cancel(&cancel, self.s.open(path)).await?;
        if offset > 0 {
            or_cancel(&cancel, f.seek(std::io::SeekFrom::Start(offset))).await?;
        }
        let (tx, rx) = mpsc::channel::<TxResult<Vec<u8>>>(READ_CREDIT);
        let c = cancel.clone();
        tokio::spawn(async move {
            let mut buf = vec![0u8; CHUNK];
            loop {
                let n = match or_cancel(&c, f.read(&mut buf)).await {
                    Ok(0) => return, // dropping tx is the end-of-file signal
                    Ok(n) => n,
                    Err(e) => {
                        tokio::select! { _ = tx.send(Err(e)) => {}, _ = c.cancelled() => {} }
                        return;
                    }
                };
                let chunk = buf[..n].to_vec();
                tokio::select! {
                    r = tx.send(Ok(chunk)) => if r.is_err() { return },
                    _ = c.cancelled() => return,
                }
            }
        });
        Ok(SftpReader { rx: Mutex::new(rx), cancel })
    }

    /// Streams `path` from `offset` to `on_chunk`; the callback returns false to stop.
    #[frb(ignore)]
    pub async fn read_cb(
        &self,
        path: &str,
        offset: u64,
        cancel: &CancelToken,
        on_chunk: impl Fn(Vec<u8>) -> bool,
    ) -> TxResult<()> {
        let mut f = or_cancel(cancel, self.s.open(path.to_string())).await?;
        if offset > 0 {
            or_cancel(cancel, f.seek(std::io::SeekFrom::Start(offset))).await?;
        }
        let mut buf = vec![0u8; CHUNK];
        loop {
            let n = or_cancel(cancel, f.read(&mut buf)).await?;
            if n == 0 || !on_chunk(buf[..n].to_vec()) {
                break;
            }
        }
        Ok(())
    }

    /// Opens (create or truncate) a file for streaming writes.
    pub async fn open_writer(&self, path: String) -> TxResult<SftpWriter> {
        let f = self.s.open_with_flags(path, OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE).await?;
        Ok(SftpWriter { f: Mutex::new(f), written: Mutex::new(0) })
    }

    /// Downloads to a local file. The bytes go to `<local_path>.termiux-part`,
    /// which replaces `local_path` once complete. Progress is pushed to
    /// [sink]; [cancel] or any failure removes only the part file and returns
    /// the error (`Cancelled` for a cancel), so a file already at `local_path`
    /// is never deleted.
    pub async fn download(
        &self,
        remote_path: String,
        local_path: String,
        sink: StreamSink<TransferProgress>,
        cancel: CancelToken,
    ) -> TxResult<()> {
        self.download_cb(&remote_path, &local_path, &cancel, |p| {
            let _ = sink.add(p);
        })
        .await
    }

    #[frb(ignore)]
    pub async fn download_cb(
        &self,
        remote_path: &str,
        local_path: &str,
        cancel: &CancelToken,
        on_progress: impl Fn(TransferProgress),
    ) -> TxResult<()> {
        let total = self.s.metadata(remote_path.to_string()).await?.size.unwrap_or(0);
        let part = format!("{local_path}{PART_SUFFIX}");
        let res = self.download_part(remote_path, &part, total, cancel, &on_progress).await;
        let done = match res {
            Ok(d) => d,
            Err(e) => {
                // Only our own part file goes; a file already at the target stays.
                let _ = tokio::fs::remove_file(&part).await;
                return Err(e);
            }
        };
        if let Err(e) = tokio::fs::rename(&part, local_path).await {
            let _ = tokio::fs::remove_file(&part).await;
            return Err(e.into());
        }
        on_progress(TransferProgress { transferred: done, total, done: true });
        Ok(())
    }

    /// Copies `remote_path` into the local `part` file; returns bytes written.
    async fn download_part(
        &self,
        remote_path: &str,
        part: &str,
        total: u64,
        cancel: &CancelToken,
        on_progress: &impl Fn(TransferProgress),
    ) -> TxResult<u64> {
        let mut src = or_cancel(cancel, self.s.open(remote_path.to_string())).await?;
        let mut dst = tokio::fs::File::create(part).await?;
        let mut buf = vec![0u8; CHUNK];
        let mut done = 0u64;
        let mut last = Instant::now();
        loop {
            let n = or_cancel(cancel, src.read(&mut buf)).await?;
            if n == 0 {
                break;
            }
            or_cancel(cancel, dst.write_all(&buf[..n])).await?;
            done += n as u64;
            if last.elapsed() >= Duration::from_millis(100) {
                on_progress(TransferProgress { transferred: done, total, done: false });
                last = Instant::now();
            }
        }
        dst.flush().await?;
        if total > 0 && done < total {
            return Err(TxError::Sftp(format!("short read: got {done} of {total} bytes")));
        }
        Ok(done)
    }

    /// Uploads a local file. The bytes go to `<remote_path>.termiux-part`,
    /// which replaces `remote_path` once complete; [cancel] or a failure
    /// removes only the part file, so an existing file is never left half
    /// written. The caller decides beforehand whether replacing is wanted.
    pub async fn upload(
        &self,
        local_path: String,
        remote_path: String,
        sink: StreamSink<TransferProgress>,
        cancel: CancelToken,
    ) -> TxResult<()> {
        self.upload_cb(&local_path, &remote_path, &cancel, |p| {
            let _ = sink.add(p);
        })
        .await
    }

    #[frb(ignore)]
    pub async fn upload_cb(
        &self,
        local_path: &str,
        remote_path: &str,
        cancel: &CancelToken,
        on_progress: impl Fn(TransferProgress),
    ) -> TxResult<()> {
        self.sweep_dir_once(remote_path).await;
        let part = part_path(remote_path);
        let sent = self.upload_part(local_path, &part, cancel, &on_progress).await;
        let (done, total) = match sent {
            Ok(v) => v,
            Err(e) => {
                let _ = self.s.remove_file(part).await;
                return Err(e);
            }
        };
        if let Err(e) = self.commit_part(&part, remote_path).await {
            let _ = self.s.remove_file(part).await;
            return Err(e);
        }
        on_progress(TransferProgress { transferred: done, total, done: true });
        Ok(())
    }

    /// Copies `local_path` into `part`; returns (bytes sent, total).
    async fn upload_part(
        &self,
        local_path: &str,
        part: &str,
        cancel: &CancelToken,
        on_progress: &impl Fn(TransferProgress),
    ) -> TxResult<(u64, u64)> {
        let mut src = tokio::fs::File::open(local_path).await?;
        let total = src.metadata().await?.len();
        let mut dst = self
            .s
            .open_with_flags_and_attributes(
                part.to_string(),
                OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE,
                private_attrs(),
            )
            .await?;
        let mut buf = vec![0u8; CHUNK];
        let mut done = 0u64;
        let mut last = Instant::now();
        loop {
            let n = or_cancel(cancel, src.read(&mut buf)).await?;
            if n == 0 {
                break;
            }
            or_cancel(cancel, dst.write_all(&buf[..n])).await?;
            done += n as u64;
            if last.elapsed() >= Duration::from_millis(100) {
                on_progress(TransferProgress { transferred: done, total, done: false });
                last = Instant::now();
            }
        }
        dst.flush().await?;
        dst.shutdown().await?;
        Ok((done, total))
    }

    /// Finishes a part file: gives it the permission bits of the file it is
    /// about to replace (the part file itself is created 0600, so a private
    /// upload is never world-readable while it runs), then moves it over
    /// `target`. Owner and group cannot be set by an unprivileged user.
    async fn commit_part(&self, part: &str, target: &str) -> TxResult<()> {
        if let Some(mode) = self.s.metadata(target.to_string()).await.ok().and_then(|m| m.permissions) {
            let mut a = FileAttributes::empty();
            a.permissions = Some(mode & 0o7777);
            // Best effort: a server that refuses setstat should not fail the upload.
            let _ = self.s.set_metadata(part.to_string(), a).await;
        }
        self.replace_with(part, target).await
    }

    /// Sweeps stale part files in the directory of `path`, once per handle.
    async fn sweep_dir_once(&self, path: &str) {
        let dir = match path.rfind('/') {
            Some(0) => "/".to_string(),
            Some(i) => path[..i].to_string(),
            None => ".".to_string(),
        };
        sweep_stale_parts(&self.s, &self.swept, &dir).await;
    }

    /// Moves `from` over `to`. posix-rename replaces atomically; without it
    /// the old file is removed first, since plain SFTP rename refuses to
    /// overwrite.
    async fn replace_with(&self, from: &str, to: &str) -> TxResult<()> {
        if self.s.posix_rename(from.to_string(), to.to_string()).await? {
            return Ok(());
        }
        if self.s.try_exists(to.to_string()).await? {
            self.s.remove_file(to.to_string()).await?;
        }
        Ok(self.s.rename(from.to_string(), to.to_string()).await?)
    }
}

impl SftpReader {
    /// Next chunk, or `None` at end of file.
    pub async fn next_chunk(&self) -> TxResult<Option<Vec<u8>>> {
        match self.rx.lock().await.recv().await {
            Some(Ok(b)) => Ok(Some(b)),
            Some(Err(e)) => Err(e),
            None if self.cancel.is_cancelled() => Err(TxError::Cancelled),
            None => Ok(None),
        }
    }
}

impl SftpWriter {
    /// Appends [data]; returns total bytes written so far.
    pub async fn write(&self, data: Vec<u8>) -> TxResult<u64> {
        self.f.lock().await.write_all(&data).await?;
        let mut w = self.written.lock().await;
        *w += data.len() as u64;
        Ok(*w)
    }

    /// Flushes and closes the remote file.
    pub async fn finish(&self) -> TxResult<()> {
        let mut f = self.f.lock().await;
        f.flush().await?;
        f.shutdown().await?;
        Ok(())
    }
}

const PART_SUFFIX: &str = ".termiux-part";
/// Part files older than this are leftovers of a dropped transfer.
const STALE_PART_SECS: u64 = 24 * 3600;

/// `<path>.termiux-part-<rand6>`: unique, so two uploads of one target never
/// share a part file.
fn part_path(remote_path: &str) -> String {
    format!("{remote_path}{PART_SUFFIX}-{}", hex(&rand_bytes(3)))
}

/// True for a file name made by [part_path]: `<name>.termiux-part-` plus six hex digits.
fn is_part_name(name: &str) -> bool {
    let Some((_, tail)) = name.rsplit_once(&format!("{PART_SUFFIX}-")[..]) else { return false };
    tail.len() == 6 && tail.bytes().all(|b| b.is_ascii_hexdigit())
}

fn private_attrs() -> FileAttributes {
    let mut a = FileAttributes::empty();
    a.permissions = Some(0o600);
    a
}

/// Best-effort delete of our own part files older than 24 h in `dir`. Runs
/// once per directory per handle; every error is ignored.
async fn sweep_stale_parts(s: &SftpSession, swept: &std::sync::Mutex<HashSet<String>>, dir: &str) {
    if !swept.lock().map(|mut g| g.insert(dir.to_string())).unwrap_or(false) {
        return;
    }
    let Ok(rd) = s.read_dir(dir.to_string()).await else { return };
    let now = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
    for e in rd {
        let name = lossy(e.file_name());
        let old = e.metadata().mtime.is_some_and(|t| now.saturating_sub(t as u64) > STALE_PART_SECS);
        if old && is_part_name(&name) {
            let _ = s.remove_file(join(dir, &name)).await;
        }
    }
}

fn join(dir: &str, name: &str) -> String {
    if dir.ends_with('/') {
        format!("{dir}{name}")
    } else {
        format!("{dir}/{name}")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn part_file_sits_next_to_the_target() {
        let p = part_path("/srv/a.txt");
        assert!(p.starts_with("/srv/a.txt.termiux-part-"), "{p}");
        assert!(is_part_name(p.rsplit('/').next().unwrap()));
    }

    #[test]
    fn part_names_are_unique() {
        assert_ne!(part_path("/a"), part_path("/a"));
    }

    #[test]
    fn only_our_part_names_match() {
        assert!(is_part_name("a.txt.termiux-part-0a1B2c"));
        assert!(!is_part_name("a.txt.termiux-part"));
        assert!(!is_part_name("a.txt.termiux-part-xyz123"));
        assert!(!is_part_name("a.txt.termiux-part-0a1b2c3"));
        assert!(!is_part_name("a.txt"));
    }

    #[test]
    fn join_handles_the_root() {
        assert_eq!(join("/", "a"), "/a");
        assert_eq!(join("/srv", "a"), "/srv/a");
    }
}
