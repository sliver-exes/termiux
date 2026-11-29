//! Server-to-server transfer: the data flows source host -> destination host
//! directly, never through the phone. The app only drives the source over an
//! SSH exec channel and watches rsync/scp progress.

use flutter_rust_bridge::frb;

use super::common::{shell_quote, CancelToken};
use super::error::{TxError, TxResult};
use super::keys::{generate_key_sync, KeyKind};
use super::ssh::SshSession;
use crate::frb_generated::StreamSink;

pub enum DestAuth {
    /// The destination connection used a key: an ephemeral restricted key is
    /// installed in its authorized_keys for the duration of the transfer.
    Key,
    /// Password only: the source ssh asks through an SSH_ASKPASS script that
    /// reads a mode 600 temp file.
    Password(String),
}

pub struct DestSpec {
    /// Address as the SOURCE host reaches it.
    pub host: String,
    pub port: u16,
    pub username: String,
    pub auth: DestAuth,
    /// Host key we already trust for the destination, `ssh-ed25519 AAAA...`.
    pub host_key_openssh: String,
}

pub struct TransferRequest {
    pub source_path: String,
    pub dest: DestSpec,
    pub dest_path: String,
    /// Use scp even when rsync exists.
    pub prefer_scp: bool,
}

pub enum TransferEvent {
    Started { tool: String },
    Progress { bytes: u64, percent: u32, rate: String, eta: String },
    Log { line: String },
    Finished { exit_code: i32, cleanup_ok: bool },
}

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
    dest_session: Option<SshSession>,
    request: TransferRequest,
    sink: StreamSink<TransferEvent>,
    cancel: CancelToken,
) -> TxResult<TransferSummary> {
    transfer_core(source, dest_session.as_ref(), &request, &cancel, &|e| {
        let _ = sink.add(e);
    })
    .await
}

fn safe_token(s: &str, what: &str) -> TxResult<()> {
    let ok = !s.is_empty()
        && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_' | ':' | '[' | ']' | '%' | '@'));
    if ok { Ok(()) } else { Err(TxError::Transfer(format!("unsafe {what}: {s:?}"))) }
}

/// `1,234,567  45%   10.00MB/s    0:00:12 (xfr#1, to-chk=0/3)` -> parts.
#[frb(ignore)]
pub fn parse_rsync_progress(line: &str) -> Option<(u64, u32, String, String)> {
    let t: Vec<&str> = line.split_whitespace().collect();
    if t.len() < 4 {
        return None;
    }
    let bytes_tok = t[0];
    if !bytes_tok.chars().all(|c| c.is_ascii_digit() || c == ',' || c == '.') || !bytes_tok.chars().any(|c| c.is_ascii_digit()) {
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
    format!("-o UserKnownHostsFile={tmp}/kh -o GlobalKnownHostsFile=/dev/null -o StrictHostKeyChecking=yes -o ConnectTimeout=15")
}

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
    let tool = if has("rsync") && !req.prefer_scp {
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
        .exec("umask 077; d=$(mktemp -d \"${TMPDIR:-/tmp}/termiux-XXXXXXXX\") && chmod 700 \"$d\" && printf '%s' \"$d\"".into(), None, 15)
        .await?;
    let tmp = String::from_utf8_lossy(&r.stdout).trim().to_string();
    if r.exit_code != Some(0) || !tmp.contains("/termiux-") || tmp.chars().any(|c| c.is_whitespace() || c == '\'' || c == '"') {
        return Err(TxError::Transfer(format!("could not create a temp dir on the source ({tmp:?})")));
    }

    let marker = format!("termiux-temp-{}", uuid::Uuid::new_v4());
    let mut key_installed = false;

    let outcome = run_transfer(source, dest_session, req, cancel, emit, tool, &tmp, &marker, &mut key_installed, has("setsid")).await;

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
    let khost = if d.port == 22 { d.host.clone() } else { format!("[{}]:{}", d.host, d.port) };
    let kh_line = format!("{} {}\n", khost, d.host_key_openssh.trim());
    put_file(source, &format!("{tmp}/kh"), kh_line.as_bytes(), false).await?;

    let mut env = String::new();
    let ssh_opts;
    match &d.auth {
        DestAuth::Key => {
            let sess = dest_session.expect("checked");
            let k = generate_key_sync(KeyKind::Ed25519, &marker, None)?;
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
            put_file(source, &format!("{tmp}/askpass.sh"), format!("#!/bin/sh\ncat {tmp}/pw\n").as_bytes(), true).await?;
            env = format!("export SSH_ASKPASS={tmp}/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=\"${{DISPLAY:-:0}}\"\n");
            ssh_opts = format!(
                "-o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 {}",
                ssh_common_opts(tmp)
            );
        }
    }

    let hostpart = if d.host.contains(':') && !d.host.starts_with('[') { format!("[{}]", d.host) } else { d.host.clone() };
    let remote = shell_quote(&format!("{}@{}:{}", d.username, hostpart, req.dest_path));
    let src = shell_quote(&req.source_path);
    let cmd = if tool == "rsync" {
        format!("rsync -a -s --no-inc-recursive --info=progress2 -e \"ssh {ssh_opts} -p {}\" {src} {remote}", d.port)
    } else {
        // scp -O is not forced: modern scp speaks SFTP and needs no remote quoting.
        format!("scp -r -p {ssh_opts} -P {} {src} {remote}", d.port)
    };
    let script = format!(
        "#!/bin/sh\nTMP={tmp}\necho $$ > \"$TMP/pid\"\ntrap 'rm -rf \"$TMP\"' EXIT\ntrap 'exit 143' HUP INT TERM\n{env}{cmd}\nexit $?\n"
    );
    put_file(source, &format!("{tmp}/run.sh"), script.as_bytes(), true).await?;

    emit(TransferEvent::Started { tool: tool.to_string() });
    let launcher = if has_setsid { format!("( setsid sh {tmp}/run.sh ) </dev/null") } else { format!("( sh {tmp}/run.sh ) </dev/null") };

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
    let rm = format!(
        "case {t} in */termiux-*) rm -rf {t};; esac; [ ! -e {t} ] && echo GONE",
        t = shell_quote(tmp)
    );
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
}
