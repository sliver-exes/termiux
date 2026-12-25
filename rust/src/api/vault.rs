//! Vault crypto, sealed format v2.
//!
//! * KDF: Argon2id (v1.3), stored parameters m (KiB), t, p and a random salt.
//!   Defaults m=65536 (64 MiB), t=3, p=1, output 32 bytes.
//! * Seal: XChaCha20-Poly1305, random 24-byte nonce, AAD = caller bytes
//!   (`"<record id>|<record type>"`, see [`vault_aad`]).
//! * Sealed bytes: `0x02 | nonce(24) | ciphertext | tag(16)`.
//! * Key check blob: the seal of the constant `termiux-vault-check` with AAD
//!   `termiux-keycheck`, stored in the header, so a wrong passphrase is
//!   detected before any record is touched.

use argon2::{Algorithm, Argon2, Params, Version};
use chacha20poly1305::{
    aead::{Aead, KeyInit, Payload},
    XChaCha20Poly1305, XNonce,
};
use flutter_rust_bridge::frb;
use serde::{Deserialize, Serialize};

use super::common::{hex, rand_bytes, unhex};
use super::error::{TxError, TxResult};

/// Format byte of sealed data (XChaCha20-Poly1305).
pub const SEAL_VERSION: u8 = 2;
const NONCE_LEN: usize = 24;
const TAG_LEN: usize = 16;
const CHECK_PLAIN: &[u8] = b"termiux-vault-check";
const CHECK_AAD: &[u8] = b"termiux-keycheck";

/// Argon2id cost parameters and salt.
#[derive(Clone, Debug)]
pub struct KdfParams {
    pub m_kib: u32,
    pub t: u32,
    pub p: u32,
    pub salt: Vec<u8>,
}

#[derive(Serialize, Deserialize)]
struct HeaderJson {
    v: u8,
    kdf: String,
    m: u32,
    t: u32,
    p: u32,
    salt: String,
    check: String,
}

/// A new vault: its header and derived key.
pub struct VaultCreated {
    /// JSON header to store next to the vault (no secrets in it).
    pub header_json: String,
    /// 32-byte key, keep in memory only.
    pub key: Vec<u8>,
}

/// Default Argon2id parameters with a fresh salt.
#[frb(sync)]
pub fn vault_default_params() -> KdfParams {
    KdfParams { m_kib: 64 * 1024, t: 3, p: 1, salt: rand_bytes(16) }
}

/// Largest request [`random_bytes`] accepts (the app asks for at most 32).
const MAX_RANDOM_BYTES: u32 = 4096;

/// `len` random bytes from the OS generator. Async, so FRB runs it on its
/// worker pool; `len` is capped at 4096.
pub fn random_bytes(len: u32) -> TxResult<Vec<u8>> {
    if len > MAX_RANDOM_BYTES {
        return Err(TxError::Vault(format!("Cannot draw {len} random bytes at once")));
    }
    Ok(rand_bytes(len as usize))
}

/// AAD for a record: UTF-8 `"<id>|<type>"` (the format the sync engine uses).
#[frb(sync)]
pub fn vault_aad(record_id: String, record_type: String) -> Vec<u8> {
    format!("{record_id}|{record_type}").into_bytes()
}

fn derive(passphrase: &str, p: &KdfParams) -> TxResult<Vec<u8>> {
    let params = Params::new(p.m_kib, p.t, p.p, Some(32)).map_err(|e| TxError::Vault(e.to_string()))?;
    let a = Argon2::new(Algorithm::Argon2id, Version::V0x13, params);
    let mut out = vec![0u8; 32];
    a.hash_password_into(passphrase.as_bytes(), &p.salt, &mut out).map_err(|e| TxError::Vault(e.to_string()))?;
    Ok(out)
}

/// Argon2id key derivation (slow: runs on a blocking thread).
pub async fn vault_derive_key(passphrase: String, params: KdfParams) -> TxResult<Vec<u8>> {
    tokio::task::spawn_blocking(move || derive(&passphrase, &params))
        .await
        .map_err(|e| TxError::Vault(e.to_string()))?
}

fn cipher(key: &[u8]) -> TxResult<XChaCha20Poly1305> {
    XChaCha20Poly1305::new_from_slice(key).map_err(|_| TxError::Vault("key must be 32 bytes".into()))
}

/// Encrypts `plain`; output is `version | nonce | ciphertext | tag`. Async, so
/// FRB runs it on its worker pool instead of the UI isolate.
pub fn vault_seal(key: Vec<u8>, plain: Vec<u8>, aad: Vec<u8>) -> TxResult<Vec<u8>> {
    let c = cipher(&key)?;
    let nonce = rand_bytes(NONCE_LEN);
    let n = XNonce::try_from(nonce.as_slice()).map_err(|_| TxError::Vault("bad nonce".into()))?;
    let ct = c.encrypt(&n, Payload { msg: &plain, aad: &aad }).map_err(|_| TxError::Vault("seal failed".into()))?;
    let mut out = Vec::with_capacity(1 + NONCE_LEN + ct.len());
    out.push(SEAL_VERSION);
    out.extend_from_slice(&nonce);
    out.extend_from_slice(&ct);
    Ok(out)
}

/// Decrypts data from [`vault_seal`]; fails on a wrong key, AAD or tampering.
/// Async, like [`vault_seal`].
pub fn vault_open(key: Vec<u8>, sealed: Vec<u8>, aad: Vec<u8>) -> TxResult<Vec<u8>> {
    if sealed.len() < 1 + NONCE_LEN + TAG_LEN {
        return Err(TxError::Vault("Sealed data is too short".into()));
    }
    if sealed[0] != SEAL_VERSION {
        return Err(TxError::Vault(format!("Unsupported sealed format {}", sealed[0])));
    }
    let c = cipher(&key)?;
    let n = XNonce::try_from(&sealed[1..1 + NONCE_LEN]).map_err(|_| TxError::Vault("bad nonce".into()))?;
    c.decrypt(&n, Payload { msg: &sealed[1 + NONCE_LEN..], aad: &aad })
        .map_err(|_| TxError::Vault("Wrong key or corrupted data".into()))
}

/// True when `sealed` has the current format byte and a plausible length.
#[frb(sync)]
pub fn vault_is_v2(sealed: Vec<u8>) -> bool {
    sealed.first() == Some(&SEAL_VERSION) && sealed.len() >= 1 + NONCE_LEN + TAG_LEN
}

/// Makes a small blob that proves a key is the right one without revealing it.
#[frb(sync)]
pub fn vault_make_key_check(key: Vec<u8>) -> TxResult<Vec<u8>> {
    vault_seal(key, CHECK_PLAIN.to_vec(), CHECK_AAD.to_vec())
}

/// Checks `key` against a blob from [`vault_make_key_check`].
#[frb(sync)]
pub fn vault_verify_key(key: Vec<u8>, check: Vec<u8>) -> bool {
    matches!(vault_open(key, check, CHECK_AAD.to_vec()), Ok(p) if p == CHECK_PLAIN)
}

/// Creates a new vault header (fresh salt, default cost) and its key.
pub async fn vault_create(passphrase: String, params: Option<KdfParams>) -> TxResult<VaultCreated> {
    let params = params.unwrap_or_else(vault_default_params);
    let key = vault_derive_key(passphrase, params.clone()).await?;
    let check = vault_make_key_check(key.clone())?;
    let h = HeaderJson {
        v: SEAL_VERSION,
        kdf: "argon2id".into(),
        m: params.m_kib,
        t: params.t,
        p: params.p,
        salt: hex(&params.salt),
        check: hex(&check),
    };
    Ok(VaultCreated { header_json: serde_json::to_string(&h).map_err(|e| TxError::Vault(e.to_string()))?, key })
}

/// Derives the key for [header_json] and checks it. `Err(Vault("wrong passphrase"))`
/// when the key check fails.
pub async fn vault_unlock(passphrase: String, header_json: String) -> TxResult<Vec<u8>> {
    let h: HeaderJson = serde_json::from_str(&header_json).map_err(|e| TxError::Vault(format!("bad header: {e}")))?;
    if h.v != SEAL_VERSION || h.kdf != "argon2id" {
        return Err(TxError::Vault("unsupported vault header".into()));
    }
    let salt = unhex(&h.salt).ok_or_else(|| TxError::Vault("bad salt".into()))?;
    let check = unhex(&h.check).ok_or_else(|| TxError::Vault("bad key check".into()))?;
    let key = vault_derive_key(passphrase, KdfParams { m_kib: h.m, t: h.t, p: h.p, salt }).await?;
    if !vault_verify_key(key.clone(), check) {
        return Err(TxError::Vault("wrong passphrase".into()));
    }
    Ok(key)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fast() -> KdfParams {
        KdfParams { m_kib: 64, t: 1, p: 1, salt: vec![7; 16] }
    }

    #[test]
    fn random_bytes_is_capped() {
        assert_eq!(random_bytes(32).unwrap().len(), 32);
        assert!(random_bytes(MAX_RANDOM_BYTES).is_ok());
        assert!(random_bytes(MAX_RANDOM_BYTES + 1).is_err());
        assert!(random_bytes(u32::MAX).is_err());
    }

    #[test]
    fn seal_open_aad() {
        let key = rand_bytes(32);
        let aad = vault_aad("id-1".into(), "host".into());
        let s = vault_seal(key.clone(), b"hello".to_vec(), aad.clone()).unwrap();
        assert_eq!(s[0], 2);
        assert_eq!(vault_open(key.clone(), s.clone(), aad.clone()).unwrap(), b"hello");
        // other record id or type must fail
        assert!(vault_open(key.clone(), s.clone(), vault_aad("id-2".into(), "host".into())).is_err());
        assert!(vault_open(key.clone(), s.clone(), vault_aad("id-1".into(), "group".into())).is_err());
        // wrong key
        assert!(vault_open(rand_bytes(32), s.clone(), aad.clone()).is_err());
        // tamper
        let mut t = s.clone();
        let n = t.len();
        t[n - 1] ^= 1;
        assert!(vault_open(key, t, aad).is_err());
    }

    #[test]
    fn nonces_differ() {
        let key = rand_bytes(32);
        let a = vault_seal(key.clone(), b"x".to_vec(), vec![]).unwrap();
        let b = vault_seal(key, b"x".to_vec(), vec![]).unwrap();
        assert_ne!(a, b);
    }

    #[tokio::test]
    async fn create_unlock_wrong_passphrase() {
        let c = vault_create("correct horse".into(), Some(fast())).await.unwrap();
        let k = vault_unlock("correct horse".into(), c.header_json.clone()).await.unwrap();
        assert_eq!(k, c.key);
        let bad = vault_unlock("wrong".into(), c.header_json).await;
        assert!(matches!(bad, Err(TxError::Vault(m)) if m.contains("wrong passphrase")));
    }

    #[test]
    fn default_params() {
        let p = vault_default_params();
        assert_eq!((p.m_kib, p.t, p.p, p.salt.len()), (65536, 3, 1, 16));
    }
}
