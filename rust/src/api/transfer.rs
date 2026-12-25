//! Server-to-server transfer: the data flows source host -> destination host
//! directly, never through the phone. The app only drives the source over an
//! SSH exec channel and watches rsync/scp progress.

use crate::frb_generated::RustAutoOpaque;
use flutter_rust_bridge::frb;

use super::common::{shell_quote, CancelToken};
use super::error::{TxError, TxResult};
use super::keys::{generate_key_sync, KeyKind};
use super::ssh::SshSession;
use crate::frb_generated::StreamSink;

/// How the source host authenticates to the destination.
pub enum DestAuth {
    /// The destination connection used a key: an ephemeral restricted key is
    /// installed in its authorized_keys for the duration of the transfer.
    Key,
    /// Password only: the source ssh asks through an SSH_ASKPASS script that
    /// reads a mode 600 temp file.
    Password(String),
}

/// The destination host of a server-to-server transfer.
pub struct DestSpec {
    /// Address as the SOURCE host reaches it.
    pub host: String,
    pub port: u16,
    pub username: String,
    pub auth: DestAuth,
    /// Host key we already trust for the destination, `ssh-ed25519 AAAA...`.
    pub host_key_openssh: String,
}

/// A transfer run from the source host to a destination host.
pub struct TransferRequest {
    pub source_path: String,
    pub dest: DestSpec,
    pub dest_path: String,
    /// Use scp even when rsync exists.
    pub prefer_scp: bool,
}

/// Progress events of a running transfer.
pub enum TransferEvent {
    Started { tool: String },
    Progress { bytes: u64, percent: u32, rate: String, eta: String },
    Log { line: String },
    Finished { exit_code: i32, cleanup_ok: bool },
}

/// Outcome of a finished transfer.
pub struct TransferSummary {
    pub tool: String,
    pub exit_code: i32,
    /// True when the temp dir is gone from the source and the
    /// authorized_keys marker is gone from the destination.
    pub cleanup_ok: bool,
}

/// Runs the transfer. [dest_session] (an SSH connection to the destination,
/// already open in the app) is required for [DestAuth::Key].
pub async fn transfer_server_to_server(
    source: &SshSession,
    dest_session: Option<RustAutoOpaque<SshSession>>,
    request: TransferRequest,
    sink: StreamSink<TransferEvent>,
    cancel: CancelToken,
) -> TxResult<TransferSummary> {
    let dest_session = shared(dest_session).await;
    transfer_core(source, dest_session.as_ref(), &request, &cancel, &|e| {
        let _ = sink.add(e);
    })
    .await
}

/// The destination session stays owned by the app (Dart still holds it), so it
/// is taken as a shared handle and cloned (cheap, it is an Arc inside). A plain
/// `Option<SshSession>` argument would move it out and panic while Dart holds it.
async fn shared(d: Option<RustAutoOpaque<SshSession>>) -> Option<SshSession> {
    match d {
        Some(x) => Some(x.read().await.clone()),
        None => None,
    }
}

fn safe_token(s: &str, what: &str) -> TxResult<()> {
    let ok = !s.is_empty()
        && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_' | ':' | '[' | ']' | '%' | '@'));
    if ok {
        Ok(())
    } else {
        Err(TxError::Transfer(format!("unsafe {what}: {s:?}")))
    }
}

/// `1,234,567  45%   10.00MB/s    0:00:12 (xfr#1, to-chk=0/3)` -> parts.
#[frb(ignore)]
pub fn parse_rsync_progress(line: &str) -> Option<(u64, u32, String, String)> {
    let t: Vec<&str> = line.split_whitespace().collect();
    if t.len() < 4 {
        return None;
    }
    let bytes_tok = t[0];
    if !bytes_tok.chars().all(|c| c.is_ascii_digit() || c == ',' || c == '.')
        || !bytes_tok.chars().any(|c| c.is_ascii_digit())
    {
        return None;
    }
    let pct = t[1].strip_suffix('%')?.parse::<u32>().ok()?;
    if !t[2].contains("/s") {
        return None;
    }
    let bytes: u64 = bytes_tok.replace([',', '.'], "").parse().ok()?;
    Some((bytes, pct, t[2].to_string(), t[3].to_string()))
}

fn ssh_common_opts(tmp: &str) -> String {
    format!("-o UserKnownHostsFile={tmp}/kh -o GlobalKnownHostsFile=/dev/null -o StrictHostKeyChecking=yes -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=6")
}

/// Checks the source host (tools, reachability of the destination) and makes
/// the mode 700 temp dir. Returns (tool, has_setsid, tmp).
async fn preflight(
    source: &SshSession,
    dest_session: Option<&SshSession>,
    d: &DestSpec,
    prefer_scp: bool,
) -> TxResult<(&'static str, bool, String)> {
    // 1. tools on the source
    let tools = source
        .exec(
            "for t in rsync scp ssh setsid bash timeout; do command -v $t >/dev/null 2>&1 && echo $t; done".into(),
            None,
            15,
        )
        .await?;
    let have: Vec<String> = String::from_utf8_lossy(&tools.stdout).lines().map(|s| s.trim().to_string()).collect();
    let has = |t: &str| have.iter().any(|x| x == t);
    if !has("ssh") {
        return Err(TxError::MissingTool("ssh".into()));
    }
    let tool = if has("rsync") && !prefer_scp {
        "rsync"
    } else if has("scp") {
        "scp"
    } else {
        return Err(TxError::MissingTool("rsync or scp".into()));
    };
    if matches!(d.auth, DestAuth::Password(_)) && !has("setsid") {
        return Err(TxError::MissingTool("setsid".into()));
    }
    if matches!(d.auth, DestAuth::Key) && dest_session.is_none() {
        return Err(TxError::Transfer("key mode needs a connection to the destination".into()));
    }

    // 2. reachability from the source
    if !has("bash") || !has("timeout") {
        return Err(TxError::MissingTool("bash and timeout".into()));
    }
    let probe = format!("timeout 5 bash -c {}", shell_quote(&format!("</dev/tcp/{}/{}", d.host, d.port)));
    let r = source.exec(probe, None, 20).await?;
    if r.exit_code != Some(0) {
        return Err(TxError::DestUnreachable { host: d.host.clone(), port: d.port });
    }

    // 3. temp dir on the source (mode 700)
    let r = source
        .exec(
            "umask 077; d=$(mktemp -d \"${TMPDIR:-/tmp}/termiux-XXXXXXXX\") && chmod 700 \"$d\" && printf '%s' \"$d\""
                .into(),
            None,
            15,
        )
        .await?;
    let tmp = String::from_utf8_lossy(&r.stdout).trim().to_string();
    if r.exit_code != Some(0)
        || !tmp.contains("/termiux-")
        || tmp.chars().any(|c| c.is_whitespace() || c == '\'' || c == '"')
    {
        return Err(TxError::Transfer(format!("could not create a temp dir on the source ({tmp:?})")));
    }
    Ok((tool, has("setsid"), tmp))
}

/// Runs the transfer on the source host with rsync or scp.
#[frb(ignore)]
pub async fn transfer_core(
    source: &SshSession,
    dest_session: Option<&SshSession>,
    req: &TransferRequest,
    cancel: &CancelToken,
    emit: &(dyn Fn(TransferEvent) + Sync),
) -> TxResult<TransferSummary> {
    let d = &req.dest;
    safe_token(&d.host, "destination host")?;
    safe_token(&d.username, "destination user")?;
    if d.host_key_openssh.trim().is_empty() {
        return Err(TxError::Transfer("destination host key is not known".into()));
    }

    let (tool, has_setsid, tmp) = preflight(source, dest_session, d, req.prefer_scp).await?;

    let marker = format!("termiux-temp-{}", uuid::Uuid::new_v4());
    let mut key_installed = false;

    let outcome =
        run_transfer(source, dest_session, req, cancel, emit, tool, &tmp, &marker, &mut key_installed, has_setsid)
            .await;

    // Cleanup, always.
    let cleanup_ok = cleanup(source, dest_session, &tmp, &marker, key_installed).await;
    match outcome {
        Ok(code) => {
            emit(TransferEvent::Finished { exit_code: code, cleanup_ok });
            Ok(TransferSummary { tool: tool.to_string(), exit_code: code, cleanup_ok })
        }
        Err(e) => {
            emit(TransferEvent::Finished { exit_code: -1, cleanup_ok });
            Err(e)
        }
    }
}

/// Writes the known_hosts file and the credentials (ephemeral key installed on
/// the destination, or an askpass script) into [tmp] on the source. Returns the
/// shell `env` prelude and the ssh options.
async fn setup_auth(
    source: &SshSession,
    dest_session: Option<&SshSession>,
    d: &DestSpec,
    tmp: &str,
    marker: &str,
    key_installed: &mut bool,
) -> TxResult<(String, String)> {
    let khost = if d.port == 22 { d.host.clone() } else { format!("[{}]:{}", d.host, d.port) };
    let kh_line = format!("{} {}\n", khost, d.host_key_openssh.trim());
    put_file(source, &format!("{tmp}/kh"), kh_line.as_bytes(), false).await?;

    let mut env = String::new();
    let ssh_opts;
    match &d.auth {
        DestAuth::Key => {
            let sess = dest_session.ok_or_else(|| TxError::Transfer("key auth needs a destination session".into()))?;
            let k = generate_key_sync(KeyKind::Ed25519, marker, None)?;
            let pubkey = k.public_openssh.split_whitespace().take(2).collect::<Vec<_>>().join(" ");
            let line = format!("restrict {pubkey} {marker}");
            let cmd = format!(
                "umask 077; mkdir -p ~/.ssh; touch ~/.ssh/authorized_keys; chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys; \
                 f=~/.ssh/authorized_keys; if [ -s \"$f\" ] && [ -n \"$(tail -c1 \"$f\")\" ]; then echo >> \"$f\"; fi; \
                 printf '%s\\n' {} >> \"$f\"",
                shell_quote(&line)
            );
            *key_installed = true;
            let r = sess.exec(cmd, None, 20).await?;
            if r.exit_code != Some(0) {
                return Err(TxError::Transfer("could not add the temporary key on the destination".into()));
            }
            put_file(source, &format!("{tmp}/id"), k.private_openssh.as_bytes(), false).await?;
            ssh_opts = format!("-i {tmp}/id -o IdentitiesOnly=yes -o BatchMode=yes {}", ssh_common_opts(tmp));
        }
        DestAuth::Password(pw) => {
            put_file(source, &format!("{tmp}/pw"), pw.as_bytes(), false).await?;
            put_file(source, &format!("{tmp}/askpass.sh"), format!("#!/bin/sh\ncat {tmp}/pw\n").as_bytes(), true)
                .await?;
            env =
                format!("export SSH_ASKPASS={tmp}/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=\"${{DISPLAY:-:0}}\"\n");
            ssh_opts = format!(
                "-o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 {}",
                ssh_common_opts(tmp)
            );
        }
    }

    Ok((env, ssh_opts))
}

#[allow(clippy::too_many_arguments)]
async fn run_transfer(
    source: &SshSession,
    dest_session: Option<&SshSession>,
    req: &TransferRequest,
    cancel: &CancelToken,
    emit: &(dyn Fn(TransferEvent) + Sync),
    tool: &str,
    tmp: &str,
    marker: &str,
    key_installed: &mut bool,
    has_setsid: bool,
) -> TxResult<i32> {
    let d = &req.dest;
    let (env, ssh_opts) = setup_auth(source, dest_session, d, tmp, marker, key_installed).await?;

    let hostpart =
        if d.host.contains(':') && !d.host.starts_with('[') { format!("[{}]", d.host) } else { d.host.clone() };
    let remote = shell_quote(&format!("{}@{}:{}", d.username, hostpart, req.dest_path));
    let src = shell_quote(&req.source_path);
    let cmd = if tool == "rsync" {
        format!("rsync -a -s --no-inc-recursive --info=progress2 -e \"ssh {ssh_opts} -p {}\" -- {src} {remote}", d.port)
    } else {
        // scp -O is not forced: modern scp speaks SFTP and needs no remote quoting.
        format!("scp -r -p {ssh_opts} -P {} -- {src} {remote}", d.port)
    };
    let script = format!(
        "#!/bin/sh\nTMP={tmp}\necho $$ > \"$TMP/pid\"\ntrap 'rm -rf \"$TMP\"' EXIT\ntrap 'exit 143' HUP INT TERM\n{env}{cmd}\nexit $?\n"
    );
    put_file(source, &format!("{tmp}/run.sh"), script.as_bytes(), true).await?;

    emit(TransferEvent::Started { tool: tool.to_string() });
    let launcher = if has_setsid {
        format!("( setsid sh {tmp}/run.sh ) </dev/null")
    } else {
        format!("( sh {tmp}/run.sh ) </dev/null")
    };

    let mut buf: Vec<u8> = Vec::new();
    let mut tail: Vec<String> = Vec::new();
    let handle_line = |l: &str, tail: &mut Vec<String>| {
        let l = l.trim();
        if l.is_empty() {
            return;
        }
        if let Some((bytes, percent, rate, eta)) = parse_rsync_progress(l) {
            emit(TransferEvent::Progress { bytes, percent, rate, eta });
        } else {
            tail.push(l.to_string());
            if tail.len() > 8 {
                tail.remove(0);
            }
            emit(TransferEvent::Log { line: l.to_string() });
        }
    };
    let res = source
        .exec_stream(&launcher, None, Some(cancel), &mut |_err, data| {
            buf.extend_from_slice(data);
            while let Some(i) = buf.iter().position(|b| *b == b'\r' || *b == b'\n') {
                let line: Vec<u8> = buf.drain(..=i).collect();
                handle_line(&String::from_utf8_lossy(&line), &mut tail);
            }
        })
        .await;
    match res {
        Err(TxError::Cancelled) => {
            let k = format!(
                "p=$(cat {tmp}/pid 2>/dev/null); [ -n \"$p\" ] && {{ kill -TERM -- -$p 2>/dev/null || kill -TERM $p 2>/dev/null; }}; true"
            );
            let _ = source.exec(k, None, 10).await;
            Err(TxError::Cancelled)
        }
        Err(e) => Err(e),
        Ok(code) => {
            let code = code.unwrap_or(255) as i32;
            if code != 0 {
                Err(TxError::Transfer(format!("{tool} exited with {code}: {}", tail.join(" | "))))
            } else {
                Ok(code)
            }
        }
    }
}

async fn put_file(s: &SshSession, path: &str, data: &[u8], exec: bool) -> TxResult<()> {
    let chmod = if exec { "700" } else { "600" };
    let r = s
        .exec(format!("umask 077; cat > {p} && chmod {chmod} {p}", p = shell_quote(path)), Some(data.to_vec()), 20)
        .await?;
    if r.exit_code != Some(0) {
        return Err(TxError::Transfer(format!("could not write {path} on the source")));
    }
    Ok(())
}

async fn cleanup(source: &SshSession, dest: Option<&SshSession>, tmp: &str, marker: &str, key_installed: bool) -> bool {
    let mut ok = true;
    if key_installed {
        ok &= match dest {
            Some(d) => remove_marker(d, marker).await,
            None => false,
        };
    }
    let rm = format!("case {t} in */termiux-*) rm -rf {t};; esac; [ ! -e {t} ] && echo GONE", t = shell_quote(tmp));
    ok &= match source.exec(rm, None, 20).await {
        Ok(r) => String::from_utf8_lossy(&r.stdout).contains("GONE"),
        Err(_) => false,
    };
    ok
}

async fn remove_marker(d: &SshSession, marker: &str) -> bool {
    let cmd = format!(
        "f=~/.ssh/authorized_keys; [ -f \"$f\" ] || {{ echo 0; exit 0; }}; t=$(mktemp) || exit 1; \
         grep -vF {m} \"$f\" > \"$t\"; rc=$?; if [ $rc -le 1 ]; then cat \"$t\" > \"$f\"; fi; rm -f \"$t\"; \
         grep -cF {m} \"$f\"",
        m = shell_quote(marker)
    );
    match d.exec(cmd, None, 20).await {
        Ok(r) => String::from_utf8_lossy(&r.stdout).trim() == "0",
        Err(_) => false,
    }
}

// ---------------------------------------------------------------------------
// Detached transfers: rsync/scp runs on the source host under `setsid nohup`,
// logging to a file in its temp dir. The app only polls that log, so the
// transfer survives the app closing, the phone sleeping or a disconnect.
// ---------------------------------------------------------------------------

/// A transfer that keeps running on the server after the app closes.
pub struct DetachedRequest {
    /// Files and folders on the source host. Folders are copied whole.
    pub source_paths: Vec<String>,
    pub dest: DestSpec,
    /// Folder on the destination the items are copied into.
    pub dest_path: String,
    pub prefer_scp: bool,
}

/// Handle the app persists to re-attach after a restart.
pub struct DetachedTransfer {
    pub tool: String,
    /// Temp dir on the source host holding `log`, `pid` and `status`.
    pub tmp: String,
    /// Marker of the ephemeral key line on the destination (key mode).
    pub marker: String,
    pub pid: i64,
}

/// Lifecycle of a detached transfer.
pub enum DetachedState {
    Running,
    /// The script ended; `exit_code` 0 is success, 143 is cancelled.
    Finished,
    /// The process is gone without a status file (killed, host rebooted).
    Died,
    /// The temp dir no longer exists.
    Gone,
}

/// One poll of a detached transfer.
pub struct DetachedPoll {
    pub state: DetachedState,
    pub exit_code: i32,
    /// The script removed the destination key and its secrets.
    pub cleanup_ok: bool,
    pub bytes: u64,
    pub percent: u32,
    pub rate: String,
    pub eta: String,
    /// Last log lines that are not progress (errors).
    pub tail: String,
}

fn valid_tmp(tmp: &str) -> TxResult<()> {
    if tmp.contains("/termiux-")
        && !tmp.chars().any(|c| c.is_whitespace() || c == '\'' || c == '"' || c == '$' || c == '`' || c == '\\')
        && !tmp.contains("..")
    {
        Ok(())
    } else {
        Err(TxError::Transfer(format!("bad transfer dir {tmp:?}")))
    }
}

/// The remote shell snippet that removes the marker line from authorized_keys.
fn marker_removal_cmd(marker: &str) -> String {
    let m = shell_quote(marker);
    format!(
        "f=~/.ssh/authorized_keys; [ -f \"$f\" ] || exit 0; t=$(mktemp) || exit 1; grep -vF {m} \"$f\" > \"$t\"; rc=$?; \
         if [ $rc -le 1 ]; then cat \"$t\" > \"$f\"; fi; rm -f \"$t\"; ! grep -qF {m} \"$f\""
    )
}

/// Builds the detached run.sh. [rsync_or_scp] is the full transfer command.
fn detached_script(
    tmp: &str,
    env: &str,
    cmd: &str,
    ssh_opts: &str,
    d: &DestSpec,
    key_mode: bool,
    marker: &str,
) -> String {
    let hostpart =
        if d.host.contains(':') && !d.host.starts_with('[') { format!("[{}]", d.host) } else { d.host.clone() };
    let key_cleanup = if key_mode {
        format!(
            "  ssh {ssh_opts} -p {port} {user}@{host} {rm} </dev/null >/dev/null 2>&1 || ok=0\n",
            port = d.port,
            user = d.username,
            host = hostpart,
            rm = shell_quote(&marker_removal_cmd(marker)),
        )
    } else {
        String::new()
    };
    format!(
        "#!/bin/sh\n\
TMP={tmp}\n\
echo $$ > \"$TMP/pid\"\n\
fin() {{\n\
  rc=$1; ok=1; trap '' HUP INT TERM\n\
{key_cleanup}  rm -f \"$TMP/id\" \"$TMP/pw\" \"$TMP/askpass.sh\" \"$TMP/kh\" \"$TMP/run.sh\"\n\
  echo \"$rc $ok\" > \"$TMP/status.new\" && mv \"$TMP/status.new\" \"$TMP/status\"\n\
  (setsid sh -c 'sleep 604800; rm -rf \"$1\"' x \"$TMP\" </dev/null >/dev/null 2>&1 &) 2>/dev/null\n\
}}\n\
trap 'fin 143; exit 143' HUP INT TERM\n\
{env}{cmd} > \"$TMP/log\" 2>&1 < /dev/null\n\
rc=$?\n\
fin $rc\n\
exit $rc\n"
    )
}

/// Starts the transfer detached on the source and returns once it runs.
pub async fn transfer_start_detached(
    source: &SshSession,
    dest_session: Option<RustAutoOpaque<SshSession>>,
    request: DetachedRequest,
) -> TxResult<DetachedTransfer> {
    let dest_session = shared(dest_session).await;
    let d = &request.dest;
    safe_token(&d.host, "destination host")?;
    safe_token(&d.username, "destination user")?;
    if d.host_key_openssh.trim().is_empty() {
        return Err(TxError::Transfer("destination host key is not known".into()));
    }
    if request.source_paths.is_empty() {
        return Err(TxError::Transfer("nothing to transfer".into()));
    }
    let (tool, has_setsid, tmp) = preflight(source, dest_session.as_ref(), d, request.prefer_scp).await?;
    let marker = format!("termiux-temp-{}", uuid::Uuid::new_v4());
    let mut key_installed = false;
    let started = start_detached_inner(
        source,
        dest_session.as_ref(),
        &request,
        tool,
        &tmp,
        &marker,
        &mut key_installed,
        has_setsid,
    )
    .await;
    match started {
        Ok(pid) => Ok(DetachedTransfer { tool: tool.to_string(), tmp, marker, pid }),
        Err(e) => {
            let _ = cleanup(source, dest_session.as_ref(), &tmp, &marker, key_installed).await;
            Err(e)
        }
    }
}

#[allow(clippy::too_many_arguments)]
async fn start_detached_inner(
    source: &SshSession,
    dest_session: Option<&SshSession>,
    req: &DetachedRequest,
    tool: &str,
    tmp: &str,
    marker: &str,
    key_installed: &mut bool,
    has_setsid: bool,
) -> TxResult<i64> {
    let d = &req.dest;
    let (env, ssh_opts) = setup_auth(source, dest_session, d, tmp, marker, key_installed).await?;
    let hostpart =
        if d.host.contains(':') && !d.host.starts_with('[') { format!("[{}]", d.host) } else { d.host.clone() };
    let dest_dir = if req.dest_path.ends_with('/') { req.dest_path.clone() } else { format!("{}/", req.dest_path) };
    let remote = shell_quote(&format!("{}@{}:{}", d.username, hostpart, dest_dir));
    let srcs: Vec<String> = req.source_paths.iter().map(|p| shell_quote(p.trim_end_matches('/'))).collect();
    let srcs = srcs.join(" ");
    let cmd = if tool == "rsync" {
        format!(
            "rsync -a -s --partial --no-inc-recursive --info=progress2 -e \"ssh {ssh_opts} -p {}\" -- {srcs} {remote}",
            d.port
        )
    } else {
        format!("scp -r -p {ssh_opts} -P {} -- {srcs} {remote}", d.port)
    };
    let script = detached_script(tmp, &env, &cmd, &ssh_opts, d, matches!(d.auth, DestAuth::Key), marker);
    put_file(source, &format!("{tmp}/run.sh"), script.as_bytes(), true).await?;
    let setsid = if has_setsid { "setsid " } else { "" };
    let launch = format!(
        "cd {t} && ( {setsid}nohup sh {t}/run.sh </dev/null >/dev/null 2>&1 & ); i=0; while [ ! -s {t}/pid ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done; cat {t}/pid",
        t = shell_quote(tmp)
    );
    let r = source.exec(launch, None, 20).await?;
    let pid: i64 = String::from_utf8_lossy(&r.stdout)
        .trim()
        .parse()
        .map_err(|_| TxError::Transfer("the transfer did not start on the source".into()))?;
    Ok(pid)
}

/// Last progress line (`\r` separated) in the log tail, plus error lines.
#[frb(ignore)]
pub fn parse_log_tail(log: &str) -> (Option<(u64, u32, String, String)>, String) {
    let mut last = None;
    let mut other: Vec<String> = Vec::new();
    for seg in log.split(['\r', '\n']) {
        let l = seg.trim();
        if l.is_empty() {
            continue;
        }
        if let Some(p) = parse_rsync_progress(l) {
            last = Some(p);
        } else if !l.starts_with("sending incremental") && !l.starts_with("building file list") {
            other.push(l.to_string());
            if other.len() > 6 {
                other.remove(0);
            }
        }
    }
    (last, other.join("\n"))
}

/// Parses the output of the poll script into a [`DetachedPoll`].
#[frb(ignore)]
pub fn parse_poll_output(out: &str) -> DetachedPoll {
    let mut poll = DetachedPoll {
        state: DetachedState::Gone,
        exit_code: 0,
        cleanup_ok: false,
        bytes: 0,
        percent: 0,
        rate: String::new(),
        eta: String::new(),
        tail: String::new(),
    };
    let (head, log) = out.split_once("\nLOG\n").unwrap_or((out, ""));
    let head = head.trim();
    if let Some(rest) = head.strip_prefix("STATUS ") {
        let mut it = rest.split_whitespace();
        poll.state = DetachedState::Finished;
        poll.exit_code = it.next().and_then(|x| x.parse().ok()).unwrap_or(-1);
        poll.cleanup_ok = it.next() == Some("1");
    } else if head == "RUNNING" {
        poll.state = DetachedState::Running;
    } else if head == "DIED" {
        poll.state = DetachedState::Died;
    }
    let (prog, tail) = parse_log_tail(log);
    if let Some((b, pc, r, e)) = prog {
        poll.bytes = b;
        poll.percent = pc;
        poll.rate = r;
        poll.eta = e;
    }
    poll.tail = tail;
    poll
}

/// Reads the state and log tail of a detached transfer.
pub async fn transfer_poll_detached(source: &SshSession, tmp: String) -> TxResult<DetachedPoll> {
    valid_tmp(&tmp)?;
    let t = shell_quote(&tmp);
    let cmd = format!(
        "t={t}; [ -d \"$t\" ] || {{ echo GONE; exit 0; }}; p=$(cat \"$t/pid\" 2>/dev/null); \
         if [ -f \"$t/status\" ]; then echo \"STATUS $(cat \"$t/status\")\"; \
         elif [ -n \"$p\" ] && kill -0 \"$p\" 2>/dev/null; then echo RUNNING; else echo DIED; fi; \
         echo LOG; tail -c 4096 \"$t/log\" 2>/dev/null"
    );
    let r = source.exec(cmd, None, 20).await?;
    Ok(parse_poll_output(&String::from_utf8_lossy(&r.stdout)))
}

/// Kills exactly the PID of this transfer (its whole process group); the
/// script's own trap then removes the destination key and the secrets.
pub async fn transfer_cancel_detached(source: &SshSession, tmp: String, pid: i64) -> TxResult<()> {
    valid_tmp(&tmp)?;
    let t = shell_quote(&tmp);
    // Only kill when the pid file still names this pid, so a recycled PID is safe.
    let cmd = format!(
        "[ \"$(cat {t}/pid 2>/dev/null)\" = \"{pid}\" ] && {{ kill -TERM -- -{pid} 2>/dev/null || kill -TERM {pid} 2>/dev/null; }}; true"
    );
    source.exec(cmd, None, 10).await?;
    Ok(())
}

/// Final cleanup once the app has seen the end: removes the temp dir and, when
/// [dest_session] is given, any leftover marker line on the destination (used
/// when the script died before its own cleanup). True when both are gone.
pub async fn transfer_finalize_detached(
    source: &SshSession,
    dest_session: Option<RustAutoOpaque<SshSession>>,
    tmp: String,
    marker: String,
) -> TxResult<bool> {
    let dest_session = shared(dest_session).await;
    valid_tmp(&tmp)?;
    Ok(cleanup(source, dest_session.as_ref(), &tmp, &marker, dest_session.is_some()).await)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn progress_lines() {
        let p = parse_rsync_progress("      1,234,567  45%   10.00MB/s    0:00:12 (xfr#1, to-chk=0/3)").unwrap();
        assert_eq!(p, (1234567, 45, "10.00MB/s".to_string(), "0:00:12".to_string()));
        assert!(parse_rsync_progress("sending incremental file list").is_none());
        assert!(parse_rsync_progress("file.txt").is_none());
        let p = parse_rsync_progress("    32,768 100%    2.34MB/s    0:00:00 (xfr#1, to-chk=0/1)").unwrap();
        assert_eq!((p.0, p.1), (32768, 100));
    }

    #[test]
    fn unsafe_tokens_rejected() {
        assert!(safe_token("host.example", "h").is_ok());
        assert!(safe_token("10.0.0.1", "h").is_ok());
        assert!(safe_token("a;rm -rf /", "h").is_err());
        assert!(safe_token("", "h").is_err());
    }

    #[test]
    fn poll_output_parsing() {
        let p = parse_poll_output(
            "RUNNING\nLOG\n  1,000  10%  1.00MB/s  0:01:00 (xfr#1, to-chk=1/2)\r  2,000  20%  2.00MB/s  0:00:30\n",
        );
        assert!(matches!(p.state, DetachedState::Running));
        assert_eq!((p.bytes, p.percent, p.rate.as_str()), (2000, 20, "2.00MB/s"));
        let p = parse_poll_output("STATUS 0 1\nLOG\n");
        assert!(matches!(p.state, DetachedState::Finished));
        assert!(p.cleanup_ok && p.exit_code == 0);
        let p = parse_poll_output("STATUS 23 0\nLOG\nrsync: failed\n");
        assert_eq!((p.exit_code, p.cleanup_ok, p.tail.as_str()), (23, false, "rsync: failed"));
        assert!(matches!(parse_poll_output("GONE\n").state, DetachedState::Gone));
        assert!(matches!(parse_poll_output("DIED\nLOG\n").state, DetachedState::Died));
    }

    #[test]
    fn detached_script_cleans_up_itself() {
        let d = DestSpec {
            host: "10.0.0.2".into(),
            port: 22,
            username: "u".into(),
            auth: DestAuth::Key,
            host_key_openssh: "ssh-ed25519 AAAA".into(),
        };
        let s = detached_script(
            "/tmp/termiux-abc",
            "",
            "rsync -a x y",
            "-i /tmp/termiux-abc/id",
            &d,
            true,
            "termiux-temp-1",
        );
        assert!(s.contains("authorized_keys") && s.contains("termiux-temp-1"));
        assert!(s.contains("rm -f \"$TMP/id\""));
        assert!(s.contains("echo \"$rc $ok\""));
        assert!(s.contains("trap 'fin 143; exit 143' HUP INT TERM"));
        let s = detached_script("/tmp/termiux-abc", "", "scp a b", "", &d, false, "m");
        assert!(!s.contains("authorized_keys"));
    }

    #[test]
    fn tmp_validation() {
        assert!(valid_tmp("/tmp/termiux-abc123").is_ok());
        assert!(valid_tmp("/tmp/x; rm -rf /").is_err());
        assert!(valid_tmp("/etc").is_err());
        assert!(valid_tmp("/tmp/termiux-../..").is_err());
    }
}

#[cfg(test)]
mod shared_tests {
    use super::*;

    #[test]
    fn no_destination_session_stays_none() {
        let rt = tokio::runtime::Builder::new_current_thread().build().unwrap();
        assert!(rt.block_on(shared(None)).is_none());
    }
}
