use flutter_rust_bridge::frb;

/// Typed error for every Rust core call. Dart maps these to its exceptions.
#[derive(Debug, thiserror::Error)]
pub enum TxError {
    #[error("Authentication failed")]
    AuthFailed,
    #[error("Host key rejected for {host}:{port}")]
    HostKeyRejected { host: String, port: u16, key_type: String, fingerprint: String },
    #[error("Connection failed: {0}")]
    Connect(String),
    #[error("SSH error: {0}")]
    Ssh(String),
    #[error("SFTP error: {0}")]
    Sftp(String),
    #[error("I/O error: {0}")]
    Io(String),
    #[error("Key error: {0}")]
    Key(String),
    #[error("A passphrase is required")]
    PassphraseRequired,
    #[error("Wrong passphrase")]
    WrongPassphrase,
    #[error("Vault error: {0}")]
    Vault(String),
    #[error("Cancelled")]
    Cancelled,
    #[error("Destination {host}:{port} is not reachable from the source host")]
    DestUnreachable { host: String, port: u16 },
    #[error("Missing tool on the source host: {0}")]
    MissingTool(String),
    #[error("Transfer failed: {0}")]
    Transfer(String),
}

impl From<russh::Error> for TxError {
    fn from(e: russh::Error) -> Self {
        TxError::Ssh(e.to_string())
    }
}
impl From<std::io::Error> for TxError {
    fn from(e: std::io::Error) -> Self {
        TxError::Io(e.to_string())
    }
}
impl From<russh_sftp::client::error::Error> for TxError {
    fn from(e: russh_sftp::client::error::Error) -> Self {
        TxError::Sftp(e.to_string())
    }
}
impl From<russh::keys::ssh_key::Error> for TxError {
    fn from(e: russh::keys::ssh_key::Error) -> Self {
        TxError::Key(e.to_string())
    }
}

/// Result alias used by every fallible core call.
#[frb(ignore)]
pub type TxResult<T> = Result<T, TxError>;
