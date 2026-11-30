//! SSH key generation, import and export (ssh-key crate through russh).

use russh::keys::{decode_secret_key, HashAlg, PrivateKey};
use ssh_key::{
    private::{KeypairData, RsaKeypair},
    Algorithm, LineEnding,
};

use super::error::{TxError, TxResult};
use flutter_rust_bridge::frb;

/// Key algorithms the app can generate.
pub enum KeyKind {
    Ed25519,
    Rsa4096,
}

/// A key pair in OpenSSH text form with its fingerprint.
pub struct KeyPairInfo {
    /// Unencrypted OpenSSH private key (or encrypted when a passphrase was
    /// given to [`generate_key`]).
    pub private_openssh: String,
    /// One line, authorized_keys format (`ssh-ed25519 AAAA... comment`).
    pub public_openssh: String,
    /// `SHA256:<base64>`.
    pub fingerprint: String,
    /// `ssh-ed25519`, `ssh-rsa`, ...
    pub key_type: String,
    pub comment: String,
    /// True when `private_openssh` is passphrase-protected.
    pub encrypted: bool,
}

fn info_from(key: &PrivateKey, private_text: String) -> TxResult<KeyPairInfo> {
    let public = key.public_key();
    Ok(KeyPairInfo {
        private_openssh: private_text,
        public_openssh: public.to_openssh()?,
        fingerprint: public.fingerprint(HashAlg::Sha256).to_string(),
        key_type: public.algorithm().to_string(),
        comment: key.comment().to_string(),
        encrypted: key.is_encrypted(),
    })
}

/// Generates a key pair. RSA-4096 takes a few seconds, so it runs on a
/// blocking thread.
pub async fn generate_key(kind: KeyKind, comment: String, passphrase: Option<String>) -> TxResult<KeyPairInfo> {
    tokio::task::spawn_blocking(move || generate_key_sync(kind, &comment, passphrase.as_deref()))
        .await
        .map_err(|e| TxError::Key(e.to_string()))?
}

/// Generates a key pair; the private half is encrypted when `passphrase` is set.
#[frb(ignore)]
pub fn generate_key_sync(kind: KeyKind, comment: &str, passphrase: Option<&str>) -> TxResult<KeyPairInfo> {
    let mut key = match kind {
        KeyKind::Ed25519 => PrivateKey::random(&mut rand::rng(), Algorithm::Ed25519)?,
        KeyKind::Rsa4096 => {
            let kp = RsaKeypair::random(&mut rand::rng(), 4096)?;
            PrivateKey::new(KeypairData::from(kp), comment)?
        }
    };
    key.set_comment(comment);
    let out = match passphrase.filter(|p| !p.is_empty()) {
        Some(p) => key.encrypt(&mut rand::rng(), p)?,
        None => key,
    };
    let text = out.to_openssh(LineEnding::LF)?.to_string();
    info_from(&out, text)
}

fn looks_encrypted(text: &str) -> bool {
    if text.contains("ENCRYPTED") {
        return true;
    }
    PrivateKey::from_openssh(text).map(|k| k.is_encrypted()).unwrap_or(false)
}

/// Decodes any supported private key text (OpenSSH, PKCS#1/8 PEM, PuTTY),
/// honouring the passphrase.
#[frb(ignore)]
pub fn decode_key(text: &str, passphrase: Option<&str>) -> TxResult<PrivateKey> {
    let pass = passphrase.filter(|p| !p.is_empty());
    match decode_secret_key(text, pass) {
        Ok(k) => Ok(k),
        Err(e) => {
            let encrypted = matches!(e, russh::keys::Error::KeyIsEncrypted) || looks_encrypted(text);
            match (encrypted, pass) {
                (true, None) => Err(TxError::PassphraseRequired),
                (true, Some(_)) => Err(TxError::WrongPassphrase),
                (false, _) => Err(TxError::Key(e.to_string())),
            }
        }
    }
}

/// Imports a key. The result holds the *decrypted* key re-encoded as OpenSSH
/// (the app vault encrypts it at rest). Errors: `PassphraseRequired`,
/// `WrongPassphrase`, `Key`.
pub fn import_key(data: String, passphrase: Option<String>) -> TxResult<KeyPairInfo> {
    let key = decode_key(&data, passphrase.as_deref())?;
    let text = key.to_openssh(LineEnding::LF)?.to_string();
    info_from(&key, text)
}

/// Public key line (authorized_keys format) and SHA256 fingerprint of a
/// private key, without keeping anything.
pub fn public_key_of(private_key: String, passphrase: Option<String>) -> TxResult<KeyPairInfo> {
    import_key(private_key, passphrase)
}

/// SHA256 fingerprint of a public key line (authorized_keys / known_hosts
/// style `type base64 [comment]`).
pub fn fingerprint_of_public(public_openssh: String) -> TxResult<String> {
    let k = ssh_key::PublicKey::from_openssh(public_openssh.trim())?;
    Ok(k.fingerprint(HashAlg::Sha256).to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ed25519_roundtrip_and_encrypted_import() {
        let k = generate_key_sync(KeyKind::Ed25519, "me@box", None).unwrap();
        assert!(k.public_openssh.starts_with("ssh-ed25519 "));
        assert!(k.fingerprint.starts_with("SHA256:"));
        assert!(!k.encrypted);
        let imp = import_key(k.private_openssh.clone(), None).unwrap();
        assert_eq!(imp.fingerprint, k.fingerprint);

        let enc = generate_key_sync(KeyKind::Ed25519, "enc", Some("hunter2")).unwrap();
        assert!(enc.encrypted);
        assert!(matches!(import_key(enc.private_openssh.clone(), None), Err(TxError::PassphraseRequired)));
        assert!(matches!(import_key(enc.private_openssh.clone(), Some("nope".into())), Err(TxError::WrongPassphrase)));
        let ok = import_key(enc.private_openssh, Some("hunter2".into())).unwrap();
        assert!(!ok.encrypted);
        assert_eq!(ok.fingerprint, enc.fingerprint);
        assert_eq!(fingerprint_of_public(ok.public_openssh).unwrap(), ok.fingerprint);
    }

    #[test]
    fn garbage_is_key_error() {
        assert!(matches!(import_key("not a key".into(), None), Err(TxError::Key(_))));
    }
}
