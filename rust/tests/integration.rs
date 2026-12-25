//! Integration tests against two real sshd containers (see docker/run.sh).
//! Skipped (pass trivially) when TX_A_PORT is not set.

#![allow(clippy::unwrap_used, clippy::expect_used)]

use std::{
    sync::{Arc, Mutex},
    time::Duration,
};

use rust_lib_termiux::api::{
    common::CancelToken,
    error::TxError,
    keys::{generate_key_sync, import_key, KeyKind},
    sftp::sftp_open,
    ssh::*,
    transfer::*,
};

fn env(k: &str) -> Option<String> {
    std::env::var(k).ok()
}

macro_rules! need_env {
    () => {
        if env("TX_A_PORT").is_none() {
            eprintln!("TX_A_PORT not set, skipping");
            return;
        }
    };
}

fn ep(port: &str) -> SshEndpoint {
    SshEndpoint { host: "127.0.0.1".into(), port: port.parse().unwrap(), keepalive_secs: 30, timeout_secs: 20 }
}

fn pw_auth(pass_var: &str) -> SshAuth {
    SshAuth { username: env("TX_USER").unwrap(), password: env(pass_var), private_key_pem: None, passphrase: None }
}

fn key_auth(path_var: &str, pass: Option<String>) -> SshAuth {
    SshAuth {
        username: env("TX_USER").unwrap(),
        password: None,
        private_key_pem: Some(std::fs::read_to_string(env(path_var).unwrap()).unwrap()),
        passphrase: pass,
    }
}

fn no_kbd() -> KbdHandler {
    Arc::new(|_, _, _| Box::pin(async { None }))
}

fn accept_all() -> Verifier {
    Arc::new(|_| Box::pin(async { true }))
}

async fn conn_a_pw() -> SshSession {
    ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), pw_auth("TX_PASS_A"), vec![], accept_all(), no_kbd())
        .await
        .unwrap()
}
async fn conn_a_key() -> SshSession {
    ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), key_auth("TX_KEY", None), vec![], accept_all(), no_kbd())
        .await
        .unwrap()
}
async fn conn_b_key() -> SshSession {
    ssh_connect_core(ep(&env("TX_B_PORT").unwrap()), key_auth("TX_KEY", None), vec![], accept_all(), no_kbd())
        .await
        .unwrap()
}
async fn conn_b_pw() -> SshSession {
    ssh_connect_core(ep(&env("TX_B_PORT").unwrap()), pw_auth("TX_PASS_B"), vec![], accept_all(), no_kbd())
        .await
        .unwrap()
}

async fn sh(s: &SshSession, cmd: &str) -> String {
    let r = s.exec(cmd.into(), None, 60).await.unwrap();
    String::from_utf8_lossy(&r.stdout).to_string()
}

#[tokio::test(flavor = "multi_thread")]
async fn password_auth_and_failure() {
    need_env!();
    let s = conn_a_pw().await;
    assert_eq!(sh(&s, "whoami").await.trim(), "tx");
    let mut bad = pw_auth("TX_PASS_A");
    bad.password = Some("nope".into());
    let r = ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), bad, vec![], accept_all(), no_kbd()).await;
    assert!(matches!(r, Err(TxError::AuthFailed)), "got {:?}", r.err());
}

#[tokio::test(flavor = "multi_thread")]
async fn key_auth_plain_and_encrypted_import() {
    need_env!();
    let s = conn_a_key().await;
    assert_eq!(sh(&s, "echo key-ok").await.trim(), "key-ok");

    // Encrypted key: needs the passphrase.
    let pem = std::fs::read_to_string(env("TX_KEY_ENC").unwrap()).unwrap();
    assert!(matches!(import_key(pem.clone(), None), Err(TxError::PassphraseRequired)));
    assert!(matches!(import_key(pem.clone(), Some("wrong".into())), Err(TxError::WrongPassphrase)));
    let imported = import_key(pem.clone(), Some(env("TX_KEY_PASS").unwrap())).unwrap();
    assert!(imported.public_openssh.starts_with("ssh-ed25519 "));
    // Connect with the encrypted key + passphrase.
    let a = key_auth("TX_KEY_ENC", Some(env("TX_KEY_PASS").unwrap()));
    let s2 = ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), a, vec![], accept_all(), no_kbd()).await.unwrap();
    assert_eq!(sh(&s2, "echo enc-ok").await.trim(), "enc-ok");
    // Connect with the wrong passphrase -> typed error before any network auth.
    let a = key_auth("TX_KEY_ENC", Some("wrong".into()));
    let r = ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), a, vec![], accept_all(), no_kbd()).await;
    assert!(matches!(r, Err(TxError::WrongPassphrase)));
    // A freshly generated key is not authorized.
    let k = generate_key_sync(KeyKind::Ed25519, "fresh", None).unwrap();
    let a =
        SshAuth { username: "tx".into(), password: None, private_key_pem: Some(k.private_openssh), passphrase: None };
    let r = ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), a, vec![], accept_all(), no_kbd()).await;
    assert!(matches!(r, Err(TxError::AuthFailed)));
}

#[tokio::test(flavor = "multi_thread")]
async fn tofu_and_mismatch_callbacks() {
    need_env!();
    let seen: Arc<Mutex<Vec<HostKeyInfo>>> = Arc::new(Mutex::new(vec![]));
    let s2 = seen.clone();
    let v: Verifier = Arc::new(move |i| {
        s2.lock().unwrap().push(i);
        Box::pin(async { true })
    });
    let s = ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), pw_auth("TX_PASS_A"), vec![], v, no_kbd()).await.unwrap();
    let info = seen.lock().unwrap()[0].clone();
    assert_eq!(info.key_type, "ssh-ed25519");
    assert_eq!(info.fingerprint, env("TX_A_FP").unwrap(), "SHA256 fingerprint must match ssh-keygen");
    assert_eq!(info.public_key_openssh, env("TX_A_HOSTKEY").unwrap());
    assert_eq!(s.host_key().unwrap().fingerprint, info.fingerprint);

    // TOFU decision table.
    assert!(matches!(evaluate_known_host(None, info.fingerprint.clone()), HostTrust::Unknown));
    assert!(matches!(evaluate_known_host(Some(info.fingerprint.clone()), info.fingerprint.clone()), HostTrust::Match));
    assert!(matches!(evaluate_known_host(Some("SHA256:other".into()), info.fingerprint.clone()), HostTrust::Mismatch));

    // The two servers have different keys: a "known" fingerprint of A presented by B is a mismatch.
    let seen_b: Arc<Mutex<Vec<HostKeyInfo>>> = Arc::new(Mutex::new(vec![]));
    let sb = seen_b.clone();
    let vb: Verifier = Arc::new(move |i| {
        sb.lock().unwrap().push(i);
        Box::pin(async { true })
    });
    let _b =
        ssh_connect_core(ep(&env("TX_B_PORT").unwrap()), pw_auth("TX_PASS_B"), vec![], vb, no_kbd()).await.unwrap();
    let fp_b = seen_b.lock().unwrap()[0].fingerprint.clone();
    assert!(matches!(evaluate_known_host(Some(info.fingerprint.clone()), fp_b), HostTrust::Mismatch));

    // Rejecting the key aborts with a typed error carrying the fingerprint.
    let rej: Verifier = Arc::new(|_| Box::pin(async { false }));
    let r = ssh_connect_core(ep(&env("TX_A_PORT").unwrap()), pw_auth("TX_PASS_A"), vec![], rej, no_kbd()).await;
    match r {
        Err(TxError::HostKeyRejected { fingerprint, .. }) => assert_eq!(fingerprint, info.fingerprint),
        other => panic!("expected HostKeyRejected, got {:?}", other.err()),
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn pty_echo_resize_and_os_detect() {
    need_env!();
    let s = conn_a_pw().await;
    let buf: Arc<Mutex<Vec<u8>>> = Arc::new(Mutex::new(vec![]));
    let b2 = buf.clone();
    let sh_h = s
        .open_shell_cb(80, 24, move |d| {
            b2.lock().unwrap().extend_from_slice(&d);
            true
        })
        .await
        .unwrap();
    let wait_for = |needle: &'static str| {
        let buf = buf.clone();
        async move {
            for _ in 0..100 {
                if String::from_utf8_lossy(&buf.lock().unwrap()).contains(needle) {
                    return true;
                }
                tokio::time::sleep(Duration::from_millis(100)).await;
            }
            false
        }
    };
    sh_h.write(b"echo hello-$((6*7))\n".to_vec());
    assert!(wait_for("hello-42").await, "no echo; got {:?}", String::from_utf8_lossy(&buf.lock().unwrap()));
    sh_h.resize(120, 40);
    tokio::time::sleep(Duration::from_millis(300)).await;
    sh_h.write(b"stty size\n".to_vec());
    assert!(wait_for("40 120").await, "resize not applied");
    sh_h.write(b"echo $TERM\n".to_vec());
    assert!(wait_for("xterm-256color").await);
    sh_h.close();

    let os = s.detect_os().await.unwrap();
    assert_eq!(os.os_id, "debian");
    assert!(os.pretty_name.contains("Debian"));
    assert!(!os.arch.is_empty());

    let r = s.exec("echo out; echo err 1>&2; exit 3".into(), None, 10).await.unwrap();
    assert_eq!(String::from_utf8_lossy(&r.stdout).trim(), "out");
    assert_eq!(String::from_utf8_lossy(&r.stderr).trim(), "err");
    assert_eq!(r.exit_code, Some(3));
    let r = s.exec("cat".into(), Some(b"piped".to_vec()), 10).await.unwrap();
    assert_eq!(String::from_utf8_lossy(&r.stdout), "piped");
}

#[tokio::test(flavor = "multi_thread")]
async fn sftp_round_trip() {
    need_env!();
    let s = conn_a_key().await;
    let f = sftp_open(&s).await.unwrap();
    let dir = "/home/tx/sftp-test";
    let _ = f.delete_recursive(dir.into()).await;
    f.mkdir(dir.into()).await.unwrap();

    let tmp = std::env::temp_dir().join(format!("txit-{}", std::process::id()));
    std::fs::create_dir_all(&tmp).unwrap();
    let local = tmp.join("up.bin");
    let data: Vec<u8> = (0..3_000_000u32).map(|i| (i.wrapping_mul(2654435761) >> 24) as u8).collect();
    std::fs::write(&local, &data).unwrap();

    let progress = Arc::new(Mutex::new(Vec::new()));
    let p2 = progress.clone();
    f.upload_cb(local.to_str().unwrap(), &format!("{dir}/up.bin"), &CancelToken::new(), move |p| {
        p2.lock().unwrap().push((p.transferred, p.total, p.done))
    })
    .await
    .unwrap();
    let last = *progress.lock().unwrap().last().unwrap();
    assert_eq!(last, (3_000_000, 3_000_000, true));

    let st = f.stat(format!("{dir}/up.bin")).await.unwrap();
    assert_eq!((st.size, st.is_dir), (3_000_000, false));

    let down = tmp.join("down.bin");
    f.download_cb(&format!("{dir}/up.bin"), down.to_str().unwrap(), &CancelToken::new(), |_| {}).await.unwrap();
    assert_eq!(std::fs::read(&down).unwrap(), data);

    // ranged read
    let got = Arc::new(Mutex::new(Vec::new()));
    let g2 = got.clone();
    f.read_cb(&format!("{dir}/up.bin"), 2_999_990, &CancelToken::new(), move |c| {
        g2.lock().unwrap().extend_from_slice(&c);
        true
    })
    .await
    .unwrap();
    assert_eq!(*got.lock().unwrap(), data[2_999_990..].to_vec());

    // text, mkdir, rename, chmod, symlink, list
    f.write_text(format!("{dir}/note.txt"), "héllo\n".into()).await.unwrap();
    assert_eq!(f.read_text(format!("{dir}/note.txt"), 1024).await.unwrap(), "héllo\n");
    f.mkdir(format!("{dir}/sub")).await.unwrap();
    f.rename(format!("{dir}/note.txt"), format!("{dir}/sub/renamed.txt")).await.unwrap();
    f.chmod(format!("{dir}/sub/renamed.txt"), 0o600).await.unwrap();
    f.symlink("sub".into(), format!("{dir}/link-to-sub")).await.unwrap();
    let list = f.list(dir.into()).await.unwrap();
    let names: Vec<_> = list.iter().map(|e| e.name.as_str()).collect();
    assert!(names.contains(&"up.bin") && names.contains(&"sub") && names.contains(&"link-to-sub"), "{names:?}");
    let link = list.iter().find(|e| e.name == "link-to-sub").unwrap();
    assert!(link.is_symlink && link.is_dir);
    assert_eq!(link.symlink_target.as_deref(), Some("sub"));
    let ren = f.stat(format!("{dir}/sub/renamed.txt")).await.unwrap();
    assert_eq!(ren.permissions.unwrap() & 0o777, 0o600);
    assert!(list[0].is_dir, "directories sort first");

    // streaming writer
    let w = f.open_writer(format!("{dir}/w.bin")).await.unwrap();
    w.write(vec![1; 100]).await.unwrap();
    assert_eq!(w.write(vec![2; 50]).await.unwrap(), 150);
    w.finish().await.unwrap();
    assert_eq!(f.stat(format!("{dir}/w.bin")).await.unwrap().size, 150);

    // cancel an upload: partial remote file is removed
    let c = CancelToken::new();
    c.cancel();
    let r = f.upload_cb(local.to_str().unwrap(), &format!("{dir}/cancelled.bin"), &c, |_| {}).await;
    assert!(matches!(r, Err(TxError::Cancelled)), "{:?}", r.err());
    assert!(!f.exists(format!("{dir}/cancelled.bin")).await.unwrap());

    // recursive delete (link is removed, not followed)
    f.delete_recursive(dir.into()).await.unwrap();
    assert!(!f.exists(dir.into()).await.unwrap());
    std::fs::remove_dir_all(&tmp).ok();
}

#[tokio::test(flavor = "multi_thread")]
async fn forwards_local_remote_dynamic() {
    need_env!();
    let s = conn_a_pw().await;

    // Local: 127.0.0.1:<free> -> sshd banner on A
    let fl = s.forward_local("127.0.0.1".into(), 0, "127.0.0.1".into(), 22).await.unwrap();
    let mut c = tokio::net::TcpStream::connect(("127.0.0.1", fl.port() as u16)).await.unwrap();
    let mut b = [0u8; 4];
    tokio::io::AsyncReadExt::read_exact(&mut c, &mut b).await.unwrap();
    assert_eq!(&b, b"SSH-");
    fl.stop().await;

    // Dynamic: SOCKS5 CONNECT to 127.0.0.1:22 (as seen from A)
    let fd = s.forward_dynamic("127.0.0.1".into(), 0).await.unwrap();
    let mut c = tokio::net::TcpStream::connect(("127.0.0.1", fd.port() as u16)).await.unwrap();
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    c.write_all(&[5, 1, 0]).await.unwrap();
    let mut r2 = [0u8; 2];
    c.read_exact(&mut r2).await.unwrap();
    assert_eq!(r2, [5, 0]);
    c.write_all(&[5, 1, 0, 1, 127, 0, 0, 1, 0, 22]).await.unwrap();
    let mut rep = [0u8; 10];
    c.read_exact(&mut rep).await.unwrap();
    assert_eq!(rep[1], 0, "socks reply");
    let mut b = [0u8; 4];
    c.read_exact(&mut b).await.unwrap();
    assert_eq!(&b, b"SSH-");
    fd.stop().await;

    // Remote: A listens, connections come back to a local echo server.
    let echo = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let eport = echo.local_addr().unwrap().port();
    tokio::spawn(async move {
        loop {
            let Ok((mut sck, _)) = echo.accept().await else { break };
            tokio::spawn(async move {
                let mut buf = [0u8; 64];
                if let Ok(n) = sck.read(&mut buf).await {
                    let _ = sck.write_all(&buf[..n]).await;
                }
            });
        }
    });
    let fr = s.forward_remote("127.0.0.1".into(), 0, "127.0.0.1".into(), eport as u32).await.unwrap();
    let out = sh(&s, &format!("exec 3<>/dev/tcp/127.0.0.1/{}; echo ping-remote >&3; head -1 <&3", fr.port())).await;
    assert_eq!(out.trim(), "ping-remote");
    fr.stop().await;
}

#[tokio::test(flavor = "multi_thread")]
async fn jump_host() {
    need_env!();
    let hops = vec![SshHop { endpoint: ep(&env("TX_A_PORT").unwrap()), auth: key_auth("TX_KEY", None) }];
    // B as seen from A on the docker network.
    let target = SshEndpoint { host: "tx-b".into(), port: 22, keepalive_secs: 0, timeout_secs: 20 };
    let seen: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(vec![]));
    let s2 = seen.clone();
    let v: Verifier = Arc::new(move |i| {
        s2.lock().unwrap().push(format!("{}:{}", i.host, i.port));
        Box::pin(async { true })
    });
    let s = ssh_connect_core(target, key_auth("TX_KEY", None), hops, v, no_kbd()).await.unwrap();
    assert_eq!(sh(&s, "hostname").await.trim(), "tx-b");
    assert_eq!(
        *seen.lock().unwrap(),
        vec!["127.0.0.1:".to_string() + &env("TX_A_PORT").unwrap(), "tx-b:22".to_string()]
    );
}

async fn prepare_source(a: &SshSession, mb: u32) {
    sh(a, &format!("rm -rf ~/s2s-src; mkdir -p ~/s2s-src/dir && head -c {}M /dev/urandom > ~/s2s-src/dir/big.bin && echo hi > ~/s2s-src/hello.txt", mb)).await;
}

async fn assert_cleaned(a: &SshSession, b: &SshSession) {
    assert_eq!(sh(a, "ls -d /tmp/termiux-* 2>/dev/null | wc -l").await.trim(), "0", "temp dir left on source");
    assert_eq!(sh(b, "grep -c termiux-temp ~/.ssh/authorized_keys").await.trim(), "0", "marker left on destination");
}

async fn run_s2s(
    a: &SshSession,
    b_session: Option<SshSession>,
    auth: DestAuth,
    dest_path: &str,
    prefer_scp: bool,
) -> (TxResult2, Vec<String>) {
    let events: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(vec![]));
    let e2 = events.clone();
    let req = TransferRequest {
        source_path: "/home/tx/s2s-src/".into(),
        dest: DestSpec {
            host: "tx-b".into(),
            port: 22,
            username: "tx".into(),
            auth,
            host_key_openssh: env("TX_B_HOSTKEY").unwrap(),
        },
        dest_path: dest_path.into(),
        prefer_scp,
    };
    let r = transfer_core(a, b_session.as_ref(), &req, &CancelToken::new(), &move |e| {
        e2.lock().unwrap().push(match e {
            TransferEvent::Started { tool } => format!("started:{tool}"),
            TransferEvent::Progress { percent, .. } => format!("progress:{percent}"),
            TransferEvent::Log { line } => format!("log:{line}"),
            TransferEvent::Finished { exit_code, cleanup_ok } => format!("finished:{exit_code}:{cleanup_ok}"),
        });
    })
    .await;
    let ev = events.lock().unwrap().clone();
    (r, ev)
}
type TxResult2 = Result<TransferSummary, TxError>;

#[tokio::test(flavor = "multi_thread")]
async fn s2s_rsync_key_mode() {
    need_env!();
    let (a, b) = (conn_a_key().await, conn_b_key().await);
    prepare_source(&a, 20).await;
    sh(&b, "rm -rf ~/s2s-dst").await;
    let (r, ev) = run_s2s(&a, Some(b.clone()), DestAuth::Key, "/home/tx/s2s-dst/", false).await;
    let sum = r.unwrap_or_else(|e| panic!("transfer failed: {e}; events {ev:?}"));
    assert_eq!((sum.tool.as_str(), sum.exit_code, sum.cleanup_ok), ("rsync", 0, true), "{ev:?}");
    assert!(ev.iter().any(|e| e.starts_with("progress:")), "no progress events: {ev:?}");
    let src_sum = sh(&a, "cd ~/s2s-src && find . -type f | sort | xargs sha256sum | sha256sum").await;
    let dst_sum = sh(&b, "cd ~/s2s-dst && find . -type f | sort | xargs sha256sum | sha256sum").await;
    assert_eq!(src_sum, dst_sum);
    assert_cleaned(&a, &b).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn s2s_rsync_password_mode() {
    need_env!();
    let (a, b) = (conn_a_key().await, conn_b_pw().await);
    prepare_source(&a, 5).await;
    sh(&b, "rm -rf ~/s2s-dst-pw").await;
    let (r, ev) = run_s2s(&a, None, DestAuth::Password(env("TX_PASS_B").unwrap()), "/home/tx/s2s-dst-pw/", false).await;
    let sum = r.unwrap_or_else(|e| panic!("transfer failed: {e}; events {ev:?}"));
    assert!(sum.cleanup_ok && sum.exit_code == 0, "{ev:?}");
    assert_eq!(sh(&b, "cat ~/s2s-dst-pw/hello.txt").await.trim(), "hi");
    assert_cleaned(&a, &b).await;
    // wrong password: typed transfer error, still cleaned up
    let (r, _) = run_s2s(&a, None, DestAuth::Password("wrong".into()), "/home/tx/s2s-dst-pw2/", false).await;
    assert!(matches!(r, Err(TxError::Transfer(_))));
    assert_cleaned(&a, &b).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn s2s_scp_fallback_and_unreachable_and_cancel() {
    need_env!();
    let (a, b) = (conn_a_key().await, conn_b_key().await);
    prepare_source(&a, 2).await;
    sh(&b, "rm -rf ~/s2s-scp").await;
    let (r, ev) = run_s2s(&a, Some(b.clone()), DestAuth::Key, "/home/tx/s2s-scp", true).await;
    let sum = r.unwrap_or_else(|e| panic!("scp failed: {e}; {ev:?}"));
    assert_eq!(sum.tool, "scp");
    assert!(sum.cleanup_ok);
    assert_eq!(sh(&b, "cat ~/s2s-scp/hello.txt").await.trim(), "hi");
    assert_cleaned(&a, &b).await;

    // Unreachable destination: typed error, nothing created.
    let req = TransferRequest {
        source_path: "/home/tx/s2s-src/".into(),
        dest: DestSpec {
            host: "tx-b".into(),
            port: 2,
            username: "tx".into(),
            auth: DestAuth::Key,
            host_key_openssh: env("TX_B_HOSTKEY").unwrap(),
        },
        dest_path: "/tmp/x".into(),
        prefer_scp: false,
    };
    let r = transfer_core(&a, Some(&b), &req, &CancelToken::new(), &|_| {}).await;
    assert!(matches!(r, Err(TxError::DestUnreachable { port: 2, .. })), "{:?}", r.err());
    assert_cleaned(&a, &b).await;

    // Cancel mid-transfer (large file), everything is cleaned.
    prepare_source(&a, 1500).await;
    let cancel = CancelToken::new();
    let c2 = cancel.clone();
    tokio::spawn(async move {
        tokio::time::sleep(Duration::from_millis(1500)).await;
        c2.cancel();
    });
    let req = TransferRequest {
        source_path: "/home/tx/s2s-src/".into(),
        dest: DestSpec {
            host: "tx-b".into(),
            port: 22,
            username: "tx".into(),
            auth: DestAuth::Key,
            host_key_openssh: env("TX_B_HOSTKEY").unwrap(),
        },
        dest_path: "/home/tx/s2s-cancel/".into(),
        prefer_scp: false,
    };
    let r = transfer_core(&a, Some(&b), &req, &cancel, &|_| {}).await;
    assert!(matches!(r, Err(TxError::Cancelled)), "{:?}", r.err());
    tokio::time::sleep(Duration::from_millis(500)).await;
    assert_cleaned(&a, &b).await;
    assert_eq!(sh(&a, "pgrep -c rsync || true").await.trim(), "0", "rsync still running on source");
    sh(&a, "rm -rf ~/s2s-src").await;
}
