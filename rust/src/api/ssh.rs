//! SSH client (russh): connect, auth, shell, exec, forwards, jump hosts.

use std::{
    collections::HashMap,
    future::Future,
    pin::Pin,
    sync::{
        atomic::{AtomicUsize, Ordering},
        Arc, Mutex as StdMutex,
    },
    time::{Duration, Instant},
};

use flutter_rust_bridge::{frb, DartFnFuture};
use russh::{
    client::{self, Handle, KeyboardInteractiveAuthResponse, Msg},
    keys::{HashAlg, PrivateKeyWithHashAlg, PublicKey},
    Channel, ChannelMsg,
};
use tokio::{
    io::{AsyncReadExt, AsyncWriteExt},
    net::{TcpListener, TcpStream},
    sync::{mpsc, watch, Mutex},
};

use super::common::{lock, CancelToken};
use super::error::{TxError, TxResult};
use super::keys::decode_key;
use super::os_detect::{parse_os_probe, OsInfo, OS_PROBE, OS_PROBE_WINDOWS};
use crate::frb_generated::StreamSink;

/// A server host key as presented during the handshake.
#[derive(Clone, Debug)]
pub struct HostKeyInfo {
    pub host: String,
    pub port: u16,
    /// `ssh-ed25519`, `ssh-rsa`, ...
    pub key_type: String,
    /// `SHA256:<base64>`.
    pub fingerprint: String,
    /// `ssh-ed25519 AAAA...` (no comment), for known_hosts files.
    pub public_key_openssh: String,
}

/// Where to connect and how long to wait.
#[derive(Clone)]
pub struct SshEndpoint {
    pub host: String,
    pub port: u16,
    /// 0 disables keep-alive.
    pub keepalive_secs: u32,
    pub timeout_secs: u32,
}

/// Credentials: a password, a private key, or both to try in turn.
#[derive(Clone)]
pub struct SshAuth {
    pub username: String,
    pub password: Option<String>,
    pub private_key_pem: Option<String>,
    pub passphrase: Option<String>,
}

/// One jump host hop; hops are connected in order, each through the previous.
#[derive(Clone)]
pub struct SshHop {
    pub endpoint: SshEndpoint,
    pub auth: SshAuth,
}

/// Output and exit status of a remote command.
pub struct ExecResult {
    pub stdout: Vec<u8>,
    pub stderr: Vec<u8>,
    pub exit_code: Option<u32>,
}

/// Decision helper for TOFU / known hosts (the persistent list lives in Dart).
pub enum HostTrust {
    /// Never seen: ask the user (TOFU).
    Unknown,
    Match,
    /// A different key than the stored fingerprint: warn loudly.
    Mismatch,
}

/// NOTE: unused by the app. Host-key trust is decided in Dart
/// (`TofuHostKeyVerifier`), which also treats a different key type for a known
/// host as a mismatch. Kept only because it is part of the generated FRB API
/// and used by the integration tests; do not rely on it for security decisions.
#[frb(sync)]
pub fn evaluate_known_host(known_fingerprint: Option<String>, presented_fingerprint: String) -> HostTrust {
    match known_fingerprint {
        None => HostTrust::Unknown,
        Some(k) if k == presented_fingerprint => HostTrust::Match,
        Some(_) => HostTrust::Mismatch,
    }
}

/// One question of a keyboard-interactive round.
#[derive(Clone, Debug)]
pub struct KbdPrompt {
    pub text: String,
    /// True when the answer may be shown while typing.
    pub echo: bool,
}

/// Asks the user one keyboard-interactive round (name, instructions, prompts);
/// `None` means the user cancelled.
#[frb(ignore)]
pub type KbdHandler = Arc<
    dyn Fn(String, String, Vec<KbdPrompt>) -> Pin<Box<dyn Future<Output = Option<Vec<String>>> + Send>> + Send + Sync,
>;

/// How one keyboard-interactive round is answered.
#[frb(ignore)]
#[derive(Debug, PartialEq, Eq)]
pub enum KbdPlan {
    /// No prompts: reply with an empty response, no UI.
    Empty,
    /// The stored password answers the single password prompt.
    Auto(Vec<String>),
    /// The server asked for the password again after the stored one was sent:
    /// it is wrong, so fail auth (Dart then asks for a new password).
    WrongPassword,
    /// Show the round to the user.
    Ask,
}

/// Pure decision for one round. The stored password is only used when the round
/// has exactly one non-echo prompt that mentions "password"; a repeat of that
/// prompt (`allow_auto` cleared) means the stored password was wrong.
#[frb(ignore)]
pub fn plan_kbd_round(password: Option<&str>, prompts: &[KbdPrompt], allow_auto: bool) -> KbdPlan {
    if prompts.is_empty() {
        return KbdPlan::Empty;
    }
    if let (Some(pw), [p]) = (password, prompts) {
        if !p.echo && p.text.to_ascii_lowercase().contains("password") {
            return if allow_auto { KbdPlan::Auto(vec![pw.to_string()]) } else { KbdPlan::WrongPassword };
        }
    }
    KbdPlan::Ask
}

/// Asks the user (through Dart) whether to trust a host key.
#[frb(ignore)]
pub type Verifier = Arc<dyn Fn(HostKeyInfo) -> Pin<Box<dyn Future<Output = bool> + Send>> + Send + Sync>;

#[frb(ignore)]
#[derive(Default)]
struct HkState {
    seen: StdMutex<Option<HostKeyInfo>>,
    rejected: StdMutex<Option<HostKeyInfo>>,
}

/// Longest a single host-key or keyboard-interactive prompt may stay open.
#[frb(ignore)]
const PROMPT_CAP: Duration = Duration::from_secs(300);

/// Counts the prompts (host key, keyboard-interactive) waiting on the user.
#[frb(ignore)]
struct PromptGuard(Arc<AtomicUsize>);

impl PromptGuard {
    fn new(count: &Arc<AtomicUsize>) -> Self {
        count.fetch_add(1, Ordering::SeqCst);
        PromptGuard(count.clone())
    }
}

impl Drop for PromptGuard {
    fn drop(&mut self) {
        self.0.fetch_sub(1, Ordering::SeqCst);
    }
}

/// Runs `fut` with a time limit that does not run while a prompt is open.
/// `None` means the limit was used up, or a prompt stayed open longer than `cap`.
#[frb(ignore)]
async fn timeout_unless_prompting<F: Future>(
    limit: Duration,
    cap: Duration,
    prompting: &AtomicUsize,
    fut: F,
) -> Option<F::Output> {
    const TICK: Duration = Duration::from_millis(100);
    tokio::pin!(fut);
    let (mut busy, mut waiting) = (Duration::ZERO, Duration::ZERO);
    let mut last = Instant::now();
    loop {
        tokio::select! {
            out = &mut fut => return Some(out),
            _ = tokio::time::sleep(TICK) => {
                let now = Instant::now();
                let dt = now - last;
                last = now;
                if prompting.load(Ordering::SeqCst) > 0 {
                    waiting += dt;
                } else {
                    busy += dt;
                }
                if busy >= limit || waiting >= cap {
                    return None;
                }
            }
        }
    }
}

type ForwardMap = Arc<StdMutex<HashMap<u32, (String, u16)>>>;

#[frb(ignore)]
struct Client {
    host: String,
    port: u16,
    verifier: Verifier,
    hk: Arc<HkState>,
    /// Fingerprint the user accepted on this connection, so a rekey is not asked again.
    accepted: Option<String>,
    forwards: ForwardMap,
    closed: Arc<watch::Sender<bool>>,
}

impl client::Handler for Client {
    type Error = russh::Error;

    async fn check_server_key(&mut self, key: &russh::keys::PublicKeyOrCertificate) -> Result<bool, Self::Error> {
        let pk: PublicKey = match key {
            russh::keys::PublicKeyOrCertificate::PublicKey { key, .. } => key.clone(),
            russh::keys::PublicKeyOrCertificate::Certificate(c) => PublicKey::from(c.public_key().clone()),
        };
        let info = HostKeyInfo {
            host: self.host.clone(),
            port: self.port,
            key_type: pk.algorithm().to_string(),
            fingerprint: pk.fingerprint(HashAlg::Sha256).to_string(),
            public_key_openssh: {
                let mut k = pk.clone();
                k.set_comment("");
                k.to_openssh().unwrap_or_default()
            },
        };
        // A rekey presents the key again on the same connection: the user already trusted
        // this exact fingerprint, so do not prompt or touch the recorded state a second time.
        if self.accepted.as_deref() == Some(info.fingerprint.as_str()) {
            return Ok(true);
        }
        *lock(&self.hk.seen) = Some(info.clone());
        let ok = (self.verifier)(info.clone()).await;
        if ok {
            self.accepted = Some(info.fingerprint);
        } else {
            *lock(&self.hk.rejected) = Some(info);
        }
        Ok(ok)
    }

    async fn server_channel_open_forwarded_tcpip(
        &mut self,
        channel: Channel<Msg>,
        _connected_address: &str,
        connected_port: u32,
        _originator_address: &str,
        _originator_port: u32,
        reply: client::ChannelOpenHandle,
        _session: &mut client::Session,
    ) -> Result<(), Self::Error> {
        let dest = lock(&self.forwards).get(&connected_port).cloned();
        match dest {
            Some((h, p)) => {
                reply.accept().await;
                tokio::spawn(async move {
                    if let Ok(mut tcp) = TcpStream::connect((h.as_str(), p)).await {
                        let mut ch = channel.into_stream();
                        let _ = tokio::io::copy_bidirectional(&mut tcp, &mut ch).await;
                    }
                });
            }
            None => reply.reject(russh::ChannelOpenFailure::AdministrativelyProhibited).await,
        }
        Ok(())
    }

    async fn disconnected(&mut self, reason: client::DisconnectReason<Self::Error>) -> Result<(), Self::Error> {
        let _ = self.closed.send(true);
        match reason {
            client::DisconnectReason::ReceivedDisconnect(_) => Ok(()),
            client::DisconnectReason::Error(e) => Err(e),
        }
    }
}

#[frb(ignore)]
struct Inner {
    handle: Mutex<Handle<Client>>,
    host_key: Option<HostKeyInfo>,
    forwards: ForwardMap,
    closed: Arc<watch::Sender<bool>>,
    /// Keeps jump host sessions alive as long as this one lives.
    _parents: Vec<SshSession>,
}

/// An authenticated SSH connection.
#[frb(opaque)]
#[derive(Clone)]
pub struct SshSession {
    inner: Arc<Inner>,
}

async fn connect_one(
    ep: &SshEndpoint,
    auth: &SshAuth,
    verifier: Verifier,
    kbd: KbdHandler,
    parent: Option<SshSession>,
    parents: Vec<SshSession>,
) -> TxResult<SshSession> {
    let prompting = Arc::new(AtomicUsize::new(0));
    let verifier: Verifier = {
        let (inner, count) = (verifier, prompting.clone());
        Arc::new(move |info: HostKeyInfo| -> Pin<Box<dyn Future<Output = bool> + Send>> {
            let guard = PromptGuard::new(&count);
            let fut = inner(info);
            Box::pin(async move {
                let _guard = guard;
                fut.await
            })
        })
    };
    let kbd: KbdHandler = {
        let (inner, count) = (kbd, prompting.clone());
        Arc::new(
            move |name: String,
                  instructions: String,
                  prompts: Vec<KbdPrompt>|
                  -> Pin<Box<dyn Future<Output = Option<Vec<String>>> + Send>> {
                let guard = PromptGuard::new(&count);
                let fut = inner(name, instructions, prompts);
                Box::pin(async move {
                    let _guard = guard;
                    fut.await
                })
            },
        )
    };
    // `client::Config` is non-exhaustive in russh 0.67, so start from the default and set fields.
    let mut cfg = client::Config::default();
    cfg.keepalive_interval = (ep.keepalive_secs > 0).then(|| Duration::from_secs(ep.keepalive_secs as u64));
    cfg.keepalive_max = 3;
    cfg.inactivity_timeout = None;
    let cfg = Arc::new(cfg);
    let hk = Arc::new(HkState::default());
    let forwards: ForwardMap = Arc::new(StdMutex::new(HashMap::new()));
    let (ctx, _crx) = watch::channel(false);
    let closed = Arc::new(ctx);
    let handler = Client {
        host: ep.host.clone(),
        port: ep.port,
        verifier,
        hk: hk.clone(),
        accepted: None,
        forwards: forwards.clone(),
        closed: closed.clone(),
    };
    let limit = Duration::from_secs(ep.timeout_secs.max(1) as u64);
    let fut = async {
        match &parent {
            None => client::connect(cfg, (ep.host.as_str(), ep.port), handler).await,
            Some(p) => {
                let ch = p
                    .inner
                    .handle
                    .lock()
                    .await
                    .channel_open_direct_tcpip(ep.host.clone(), ep.port as u32, "127.0.0.1", 0)
                    .await?;
                client::connect_stream(cfg, ch.into_stream(), handler).await
            }
        }
    };
    let res = timeout_unless_prompting(limit, PROMPT_CAP, &prompting, fut)
        .await
        .ok_or_else(|| TxError::Connect(format!("timed out connecting to {}:{}", ep.host, ep.port)))?;
    let mut handle = match res {
        Ok(h) => h,
        Err(e) => {
            if let Some(i) = lock(&hk.rejected).clone() {
                return Err(TxError::HostKeyRejected {
                    host: i.host,
                    port: i.port,
                    key_type: i.key_type,
                    fingerprint: i.fingerprint,
                });
            }
            return Err(TxError::Connect(e.to_string()));
        }
    };
    timeout_unless_prompting(limit, PROMPT_CAP, &prompting, authenticate(&mut handle, auth, &kbd))
        .await
        .ok_or_else(|| TxError::Connect("authentication timed out".into()))??;
    let host_key = lock(&hk.seen).clone();
    Ok(SshSession {
        inner: Arc::new(Inner { handle: Mutex::new(handle), host_key, forwards, closed, _parents: parents }),
    })
}

async fn authenticate(handle: &mut Handle<Client>, a: &SshAuth, kbd: &KbdHandler) -> TxResult<()> {
    if let Some(pem) = a.private_key_pem.as_deref().filter(|s| !s.trim().is_empty()) {
        let key = decode_key(pem, a.passphrase.as_deref())?;
        let hash = handle.best_supported_rsa_hash().await?.flatten();
        let r =
            handle.authenticate_publickey(a.username.clone(), PrivateKeyWithHashAlg::new(Arc::new(key), hash)).await?;
        if r.success() {
            return Ok(());
        }
    }
    if let Some(pw) = a.password.as_deref() {
        if handle.authenticate_password(a.username.clone(), pw.to_string()).await?.success() {
            return Ok(());
        }
    }
    // Keyboard-interactive: each round goes to the UI, except zero-prompt rounds
    // and one plain password prompt (answered once with the stored password).
    let mut resp = handle.authenticate_keyboard_interactive_start(a.username.clone(), None::<String>).await?;
    let mut allow_auto = true;
    for _ in 0..8 {
        match resp {
            KeyboardInteractiveAuthResponse::Success => return Ok(()),
            KeyboardInteractiveAuthResponse::Failure { .. } => break,
            KeyboardInteractiveAuthResponse::InfoRequest { name, instructions, prompts } => {
                let prompts: Vec<KbdPrompt> =
                    prompts.into_iter().map(|p| KbdPrompt { text: p.prompt, echo: p.echo }).collect();
                let answers = match plan_kbd_round(a.password.as_deref(), &prompts, allow_auto) {
                    KbdPlan::Empty => Vec::new(),
                    KbdPlan::Auto(v) => {
                        allow_auto = false;
                        v
                    }
                    KbdPlan::WrongPassword => return Err(TxError::AuthFailed),
                    KbdPlan::Ask => match kbd(name, instructions, prompts).await {
                        Some(v) => v,
                        None => return Err(TxError::Ssh("Keyboard-interactive authentication cancelled".into())),
                    },
                };
                resp = handle.authenticate_keyboard_interactive_respond(answers).await?;
            }
        }
    }
    Err(TxError::AuthFailed)
}

/// Connects (through the jump hosts, in order), verifies the host key of every
/// hop through [verify_host_key] and authenticates.
pub async fn ssh_connect(
    endpoint: SshEndpoint,
    auth: SshAuth,
    jumps: Vec<SshHop>,
    verify_host_key: impl Fn(HostKeyInfo) -> DartFnFuture<bool> + Send + Sync + 'static,
    keyboard_interactive: impl Fn(String, String, Vec<KbdPrompt>) -> DartFnFuture<Option<Vec<String>>>
        + Send
        + Sync
        + 'static,
) -> TxResult<SshSession> {
    let v: Verifier = Arc::new(verify_host_key);
    let k: KbdHandler = Arc::new(keyboard_interactive);
    ssh_connect_core(endpoint, auth, jumps, v, k).await
}

/// Connects and authenticates, with `timeout_secs` applied to each phase.
#[frb(ignore)]
pub async fn ssh_connect_core(
    endpoint: SshEndpoint,
    auth: SshAuth,
    jumps: Vec<SshHop>,
    verifier: Verifier,
    kbd: KbdHandler,
) -> TxResult<SshSession> {
    let mut chain: Vec<SshSession> = Vec::new();
    for hop in &jumps {
        let parent = chain.last().cloned();
        let s = connect_one(&hop.endpoint, &hop.auth, verifier.clone(), kbd.clone(), parent, chain.clone()).await?;
        chain.push(s);
    }
    let parent = chain.last().cloned();
    connect_one(&endpoint, &auth, verifier, kbd, parent, chain).await
}

/// An interactive shell channel with a pty.
pub struct ShellHandle {
    tx: mpsc::UnboundedSender<ShellCmd>,
    /// Exit status reported by the remote shell; `EXIT_NONE` until one arrives.
    exit: std::sync::Arc<std::sync::atomic::AtomicI64>,
    out_rx: Mutex<Option<mpsc::UnboundedReceiver<Vec<u8>>>>,
}

#[frb(ignore)]
const EXIT_NONE: i64 = -1;

#[frb(ignore)]
enum ShellCmd {
    Write(Vec<u8>),
    Resize(u32, u32),
    Close,
}

impl ShellHandle {
    /// Output stream of the shell (stdout and stderr merged). Call once; it
    /// ends when the shell ends.
    pub async fn output(&self, sink: StreamSink<Vec<u8>>) {
        let rx = self.out_rx.lock().await.take();
        if let Some(mut rx) = rx {
            while let Some(b) = rx.recv().await {
                if sink.add(b).is_err() {
                    break;
                }
            }
        }
    }

    /// Sends keyboard input to the shell.
    #[frb(sync)]
    pub fn write(&self, data: Vec<u8>) {
        let _ = self.tx.send(ShellCmd::Write(data));
    }
    /// Tells the remote pty its new size.
    #[frb(sync)]
    pub fn resize(&self, cols: u32, rows: u32) {
        let _ = self.tx.send(ShellCmd::Resize(cols, rows));
    }
    /// Ends the shell channel.
    #[frb(sync)]
    pub fn close(&self) {
        let _ = self.tx.send(ShellCmd::Close);
    }

    /// Exit status the remote shell reported (a signal counts as 255), or
    /// None when the stream ended without one (connection dropped). Valid
    /// once the output stream has ended.
    #[frb(sync)]
    pub fn exit_status(&self) -> Option<u32> {
        let v = self.exit.load(std::sync::atomic::Ordering::SeqCst);
        if v == EXIT_NONE {
            None
        } else {
            Some(v as u32)
        }
    }
}

/// Handle of a running port forward.
#[frb(opaque)]
pub struct ForwardHandle {
    bound_port: u32,
    abort: Option<tokio::task::AbortHandle>,
    remote: Option<(SshSession, String, u32)>,
}

impl ForwardHandle {
    /// Port actually bound (local port for local/dynamic, server port for remote).
    #[frb(sync)]
    pub fn port(&self) -> u32 {
        self.bound_port
    }
    /// Stops the forward and releases its remote port.
    pub async fn stop(&self) {
        if let Some(a) = &self.abort {
            a.abort();
        }
        if let Some((s, addr, port)) = &self.remote {
            lock(&s.inner.forwards).remove(port);
            let _ = s.inner.handle.lock().await.cancel_tcpip_forward(addr.clone(), *port).await;
        }
    }
}

impl SshSession {
    /// The host key seen at connect time.
    #[frb(sync)]
    pub fn host_key(&self) -> Option<HostKeyInfo> {
        self.inner.host_key.clone()
    }

    /// True once the connection was closed or dropped.
    #[frb(sync)]
    pub fn is_closed(&self) -> bool {
        *self.inner.closed.borrow()
    }

    /// Completes when the connection ended.
    pub async fn wait_closed(&self) {
        let mut rx = self.inner.closed.subscribe();
        loop {
            if *rx.borrow() || self.inner.handle.lock().await.is_closed() {
                return;
            }
            let _ = tokio::time::timeout(Duration::from_secs(2), rx.changed()).await;
        }
    }

    /// Disconnects and stops every forward.
    pub async fn close(&self) {
        let _ = self.inner.handle.lock().await.disconnect(russh::Disconnect::ByApplication, "bye", "en").await;
        let _ = self.inner.closed.send(true);
    }

    /// Opens a plain session channel.
    #[frb(ignore)]
    pub async fn open_session_channel(&self) -> TxResult<Channel<Msg>> {
        Ok(self.inner.handle.lock().await.channel_open_session().await?)
    }

    /// Opens a direct-tcpip channel to `host:port` through the server.
    #[frb(ignore)]
    pub async fn open_direct(&self, host: &str, port: u32) -> TxResult<Channel<Msg>> {
        Ok(self.inner.handle.lock().await.channel_open_direct_tcpip(host.to_string(), port, "127.0.0.1", 0).await?)
    }

    /// Runs [command], returns captured output. [stdin] is sent, then EOF.
    pub async fn exec(&self, command: String, stdin: Option<Vec<u8>>, timeout_secs: u32) -> TxResult<ExecResult> {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let mut cb = |is_err: bool, d: &[u8]| {
            if is_err {
                err.extend_from_slice(d)
            } else {
                out.extend_from_slice(d)
            }
        };
        // The token lets a timeout close the remote channel; dropping the
        // future alone would leave the command running on the server.
        let token = CancelToken::new();
        let run = self.exec_stream(&command, stdin.as_deref(), Some(&token), &mut cb);
        let code = if timeout_secs == 0 {
            run.await?
        } else {
            tokio::pin!(run);
            tokio::select! {
                r = &mut run => r?,
                _ = tokio::time::sleep(Duration::from_secs(timeout_secs as u64)) => {
                    token.cancel();
                    // Bounded: cancel is only observed once the exec loop runs,
                    // so a stalled open/send must not hang the timeout path.
                    let _ = tokio::time::timeout(Duration::from_secs(5), run).await;
                    return Err(TxError::Ssh(format!("command timed out after {timeout_secs}s")));
                }
            }
        };
        Ok(ExecResult { stdout: out, stderr: err, exit_code: code })
    }

    /// Streaming exec: [on_data] gets (is_stderr, bytes). Returns the exit code.
    #[frb(ignore)]
    pub async fn exec_stream(
        &self,
        command: &str,
        stdin: Option<&[u8]>,
        cancel: Option<&CancelToken>,
        on_data: &mut (dyn FnMut(bool, &[u8]) + Send),
    ) -> TxResult<Option<u32>> {
        let mut ch = self.open_session_channel().await?;
        ch.exec(true, command.as_bytes().to_vec()).await?;
        if let Some(i) = stdin {
            ch.data(i).await?;
        }
        if stdin.is_some() {
            ch.eof().await?;
        }
        let mut code = None;
        loop {
            let msg = match cancel {
                Some(c) => tokio::select! {
                    m = ch.wait() => m,
                    _ = c.cancelled() => {
                        let _ = ch.close().await;
                        return Err(TxError::Cancelled);
                    }
                },
                None => ch.wait().await,
            };
            match msg {
                Some(ChannelMsg::Data { data }) => on_data(false, &data[..]),
                Some(ChannelMsg::ExtendedData { data, .. }) => on_data(true, &data[..]),
                Some(ChannelMsg::ExitStatus { exit_status }) => code = Some(exit_status),
                Some(_) => {}
                None => break,
            }
        }
        Ok(code)
    }

    /// Opens an interactive shell with an xterm-256color pty. Read its bytes
    /// with `ShellHandle.output`.
    pub async fn open_shell(&self, cols: u32, rows: u32) -> TxResult<ShellHandle> {
        let (otx, orx) = mpsc::unbounded_channel::<Vec<u8>>();
        let h = self.open_shell_cb(cols, rows, move |b| otx.send(b).is_ok()).await?;
        *h.out_rx.lock().await = Some(orx);
        Ok(h)
    }

    /// Starts a shell; `on_output` receives its output chunks.
    #[frb(ignore)]
    pub async fn open_shell_cb<F>(&self, cols: u32, rows: u32, on_output: F) -> TxResult<ShellHandle>
    where
        F: Fn(Vec<u8>) -> bool + Send + 'static,
    {
        let mut ch = self.open_session_channel().await?;
        ch.request_pty(true, "xterm-256color", cols, rows, 0, 0, &[]).await?;
        ch.request_shell(true).await?;
        let (tx, mut rx) = mpsc::unbounded_channel::<ShellCmd>();
        let exit = std::sync::Arc::new(std::sync::atomic::AtomicI64::new(EXIT_NONE));
        let exit_task = exit.clone();
        tokio::spawn(async move {
            loop {
                tokio::select! {
                    m = ch.wait() => match m {
                        Some(ChannelMsg::Data { data }) | Some(ChannelMsg::ExtendedData { data, .. }) => {
                            if !on_output(data[..].to_vec()) { break; }
                        }
                        Some(ChannelMsg::ExitStatus { exit_status }) => {
                            exit_task.store(exit_status as i64, std::sync::atomic::Ordering::SeqCst);
                        }
                        Some(ChannelMsg::ExitSignal { .. }) => {
                            exit_task.store(255, std::sync::atomic::Ordering::SeqCst);
                        }
                        Some(ChannelMsg::Eof) | Some(ChannelMsg::Close) | None => break,
                        Some(_) => {}
                    },
                    c = rx.recv() => match c {
                        Some(ShellCmd::Write(d)) => { if ch.data(&d[..]).await.is_err() { break; } }
                        Some(ShellCmd::Resize(c, r)) => { let _ = ch.window_change(c, r, 0, 0).await; }
                        Some(ShellCmd::Close) | None => break,
                    }
                }
            }
            let _ = ch.close().await;
        });
        Ok(ShellHandle { tx, exit, out_rx: Mutex::new(None) })
    }

    /// Detects the remote OS with one exec probe (falls back to `cmd /c ver`).
    pub async fn detect_os(&self) -> TxResult<OsInfo> {
        let r = self.exec(OS_PROBE.to_string(), None, 15).await?;
        let text = String::from_utf8_lossy(&r.stdout).to_string();
        if text.trim().is_empty() {
            let w = self.exec(OS_PROBE_WINDOWS.to_string(), None, 15).await?;
            let wt = String::from_utf8_lossy(&w.stdout).to_string();
            if wt.contains("Windows") {
                return Ok(parse_os_probe(&wt));
            }
        }
        Ok(parse_os_probe(&text))
    }

    /// Local forward (`ssh -L`): listens on [bind_host]:[bind_port] (0 = any
    /// free port) and tunnels to [dest_host]:[dest_port] through the server.
    pub async fn forward_local(
        &self,
        bind_host: String,
        bind_port: u32,
        dest_host: String,
        dest_port: u32,
    ) -> TxResult<ForwardHandle> {
        let l = TcpListener::bind((bind_host.as_str(), bind_port as u16)).await?;
        let port = l.local_addr()?.port() as u32;
        let s = self.clone();
        let t = tokio::spawn(async move {
            let mut set = tokio::task::JoinSet::new();
            loop {
                let Ok((mut tcp, peer)) = l.accept().await else { break };
                let s = s.clone();
                let (dh, dp) = (dest_host.clone(), dest_port);
                set.spawn(async move {
                    if let Ok(ch) = s.open_direct(&dh, dp).await {
                        let _ = peer;
                        let mut st = ch.into_stream();
                        let _ = tokio::io::copy_bidirectional(&mut tcp, &mut st).await;
                    }
                });
            }
        });
        Ok(ForwardHandle { bound_port: port, abort: Some(t.abort_handle()), remote: None })
    }

    /// Remote forward (`ssh -R`): the server listens on [remote_bind]:[remote_port]
    /// and connections are proxied to [local_host]:[local_port] on this device.
    pub async fn forward_remote(
        &self,
        remote_bind: String,
        remote_port: u32,
        local_host: String,
        local_port: u32,
    ) -> TxResult<ForwardHandle> {
        let port = self.inner.handle.lock().await.tcpip_forward(remote_bind.clone(), remote_port).await?;
        let port = if port == 0 { remote_port } else { port };
        lock(&self.inner.forwards).insert(port, (local_host, local_port as u16));
        Ok(ForwardHandle { bound_port: port, abort: None, remote: Some((self.clone(), remote_bind, port)) })
    }

    /// Dynamic forward (`ssh -D`): a SOCKS5 (CONNECT, no auth) proxy.
    pub async fn forward_dynamic(&self, bind_host: String, bind_port: u32) -> TxResult<ForwardHandle> {
        let l = TcpListener::bind((bind_host.as_str(), bind_port as u16)).await?;
        let port = l.local_addr()?.port() as u32;
        let s = self.clone();
        let t = tokio::spawn(async move {
            let mut set = tokio::task::JoinSet::new();
            loop {
                let Ok((tcp, _)) = l.accept().await else { break };
                let s = s.clone();
                set.spawn(async move {
                    let _ = socks5(tcp, s).await;
                });
            }
        });
        Ok(ForwardHandle { bound_port: port, abort: Some(t.abort_handle()), remote: None })
    }
}

async fn socks5(mut s: TcpStream, session: SshSession) -> std::io::Result<()> {
    use std::io::{Error, ErrorKind};
    let mut h = [0u8; 2];
    s.read_exact(&mut h).await?;
    if h[0] != 5 {
        return Err(Error::new(ErrorKind::InvalidData, "not socks5"));
    }
    let mut methods = vec![0u8; h[1] as usize];
    s.read_exact(&mut methods).await?;
    s.write_all(&[5, 0]).await?;
    let mut r = [0u8; 4];
    s.read_exact(&mut r).await?;
    if r[1] != 1 {
        s.write_all(&[5, 7, 0, 1, 0, 0, 0, 0, 0, 0]).await?;
        return Err(Error::new(ErrorKind::Unsupported, "only CONNECT"));
    }
    let host = match r[3] {
        1 => {
            let mut a = [0u8; 4];
            s.read_exact(&mut a).await?;
            std::net::Ipv4Addr::from(a).to_string()
        }
        3 => {
            let mut l = [0u8; 1];
            s.read_exact(&mut l).await?;
            let mut n = vec![0u8; l[0] as usize];
            s.read_exact(&mut n).await?;
            String::from_utf8_lossy(&n).to_string()
        }
        4 => {
            let mut a = [0u8; 16];
            s.read_exact(&mut a).await?;
            std::net::Ipv6Addr::from(a).to_string()
        }
        _ => {
            s.write_all(&[5, 8, 0, 1, 0, 0, 0, 0, 0, 0]).await?;
            return Err(Error::new(ErrorKind::InvalidData, "bad atyp"));
        }
    };
    let mut p = [0u8; 2];
    s.read_exact(&mut p).await?;
    let port = u16::from_be_bytes(p) as u32;
    match session.open_direct(&host, port).await {
        Ok(ch) => {
            s.write_all(&[5, 0, 0, 1, 0, 0, 0, 0, 0, 0]).await?;
            let mut st = ch.into_stream();
            let _ = tokio::io::copy_bidirectional(&mut s, &mut st).await;
            Ok(())
        }
        Err(_) => {
            s.write_all(&[5, 5, 0, 1, 0, 0, 0, 0, 0, 0]).await?;
            Err(Error::new(ErrorKind::ConnectionRefused, "open failed"))
        }
    }
}

#[cfg(test)]
mod timeout_tests {
    use super::*;

    const CAP: Duration = Duration::from_secs(60);

    #[tokio::test]
    async fn expires_without_prompt() {
        let count = AtomicUsize::new(0);
        let slow = tokio::time::sleep(Duration::from_secs(5));
        assert!(timeout_unless_prompting(Duration::from_millis(300), CAP, &count, slow).await.is_none());
    }

    #[tokio::test]
    async fn prompt_time_is_not_counted() {
        let count = Arc::new(AtomicUsize::new(0));
        let guard = PromptGuard::new(&count);
        tokio::spawn(async move {
            tokio::time::sleep(Duration::from_millis(700)).await;
            drop(guard);
        });
        let slow = tokio::time::sleep(Duration::from_millis(800));
        assert!(timeout_unless_prompting(Duration::from_millis(300), CAP, &count, slow).await.is_some());
    }

    #[tokio::test]
    async fn open_prompt_is_capped() {
        let count = Arc::new(AtomicUsize::new(0));
        let _guard = PromptGuard::new(&count);
        let never = std::future::pending::<()>();
        let r = timeout_unless_prompting(Duration::from_millis(300), Duration::from_millis(400), &count, never).await;
        assert!(r.is_none());
    }
}

#[cfg(test)]
mod kbd_tests {
    use super::*;

    fn p(text: &str, echo: bool) -> KbdPrompt {
        KbdPrompt { text: text.into(), echo }
    }

    #[test]
    fn zero_prompts_is_empty() {
        assert_eq!(plan_kbd_round(Some("pw"), &[], true), KbdPlan::Empty);
        assert_eq!(plan_kbd_round(None, &[], true), KbdPlan::Empty);
    }

    #[test]
    fn single_password_prompt_is_auto_answered_once() {
        let r = [p("Password: ", false)];
        assert_eq!(plan_kbd_round(Some("pw"), &r, true), KbdPlan::Auto(vec!["pw".into()]));
        assert_eq!(plan_kbd_round(Some("pw"), &[p("user's PASSWORD:", false)], true), KbdPlan::Auto(vec!["pw".into()]));
        assert_eq!(plan_kbd_round(Some("pw"), &r, false), KbdPlan::WrongPassword);
        assert_eq!(plan_kbd_round(None, &r, true), KbdPlan::Ask);
    }

    #[test]
    fn other_prompts_never_get_the_password() {
        assert_eq!(plan_kbd_round(Some("pw"), &[p("Verification code: ", false)], true), KbdPlan::Ask);
        assert_eq!(plan_kbd_round(Some("pw"), &[p("Password: ", true)], true), KbdPlan::Ask);
        assert_eq!(plan_kbd_round(Some("pw"), &[p("Password: ", false), p("OTP: ", false)], true), KbdPlan::Ask);
    }
}

#[cfg(test)]
mod host_key_tests {
    use super::*;
    use russh::{client::Handler, keys::PublicKeyOrCertificate};
    use std::sync::atomic::{AtomicUsize, Ordering};

    const KEY_A: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHj7FACaVWLiiZDsC0CF52pRlc4GbZe4bg+/+PSBh925";
    const KEY_B: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICbAmVg+TghfCbCfyvGMCDmwGsrOPmMrvjZWA88mDQPu";

    fn presented(openssh: &str) -> PublicKeyOrCertificate {
        PublicKeyOrCertificate::PublicKey { key: PublicKey::from_openssh(openssh).unwrap(), hash_alg: None }
    }

    fn client(prompts: Arc<AtomicUsize>, answer: bool) -> Client {
        let verifier: Verifier = Arc::new(move |_| {
            prompts.fetch_add(1, Ordering::SeqCst);
            Box::pin(async move { answer })
        });
        let (tx, _rx) = watch::channel(false);
        Client {
            host: "h".into(),
            port: 22,
            verifier,
            hk: Arc::new(HkState::default()),
            accepted: None,
            forwards: Arc::new(StdMutex::new(HashMap::new())),
            closed: Arc::new(tx),
        }
    }

    #[tokio::test]
    async fn rekey_with_the_same_key_does_not_prompt_again() {
        let prompts = Arc::new(AtomicUsize::new(0));
        let mut c = client(prompts.clone(), true);
        assert!(c.check_server_key(&presented(KEY_A)).await.unwrap());
        assert!(c.check_server_key(&presented(KEY_A)).await.unwrap());
        assert_eq!(prompts.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn a_different_key_on_rekey_is_asked_about() {
        let prompts = Arc::new(AtomicUsize::new(0));
        let mut c = client(prompts.clone(), true);
        assert!(c.check_server_key(&presented(KEY_A)).await.unwrap());
        assert!(c.check_server_key(&presented(KEY_B)).await.unwrap());
        assert_eq!(prompts.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn a_rejected_key_is_asked_again_and_recorded() {
        let prompts = Arc::new(AtomicUsize::new(0));
        let mut c = client(prompts.clone(), false);
        assert!(!c.check_server_key(&presented(KEY_A)).await.unwrap());
        assert!(!c.check_server_key(&presented(KEY_A)).await.unwrap());
        assert_eq!(prompts.load(Ordering::SeqCst), 2);
        assert!(lock(&c.hk.rejected).is_some());
    }
}
