//! Shared helpers: cancellation token, init hook, shell quoting.

use flutter_rust_bridge::frb;
use std::sync::{Mutex, MutexGuard, PoisonError};

use tokio::sync::watch;

/// Runs once when the Rust library loads: installs the default panic and logging hooks.
#[frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// Cooperative cancellation for long operations (transfers, SFTP streams).
#[frb(opaque)]
#[derive(Clone)]
pub struct CancelToken {
    tx: std::sync::Arc<watch::Sender<bool>>,
}

impl CancelToken {
    /// Creates a token that is not cancelled.
    #[frb(sync)]
    pub fn new() -> CancelToken {
        let (tx, _rx) = watch::channel(false);
        CancelToken { tx: std::sync::Arc::new(tx) }
    }

    /// Requests cancellation; idempotent, wakes every waiter.
    #[frb(sync)]
    pub fn cancel(&self) {
        self.tx.send_replace(true);
    }

    /// True once [`cancel`](Self::cancel) was called.
    #[frb(sync)]
    pub fn is_cancelled(&self) -> bool {
        *self.tx.borrow()
    }

    /// Resolves when cancelled (never resolves otherwise).
    #[frb(ignore)]
    pub async fn cancelled(&self) {
        let mut rx = self.tx.subscribe();
        loop {
            if *rx.borrow() {
                return;
            }
            if rx.changed().await.is_err() {
                std::future::pending::<()>().await;
            }
        }
    }
}

/// POSIX single-quote escaping.
#[frb(ignore)]
pub fn shell_quote(s: &str) -> String {
    format!("'{}'", s.replace('\'', "'\\''"))
}

pub(crate) fn rand_bytes(n: usize) -> Vec<u8> {
    use rand::RngExt;
    let mut v = vec![0u8; n];
    rand::rng().fill(&mut v[..]);
    v
}

pub(crate) fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

pub(crate) fn unhex(s: &str) -> Option<Vec<u8>> {
    if !s.len().is_multiple_of(2) {
        return None;
    }
    (0..s.len()).step_by(2).map(|i| u8::from_str_radix(&s[i..i + 2], 16).ok()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn quote() {
        assert_eq!(shell_quote("a b"), "'a b'");
        assert_eq!(shell_quote("it's"), "'it'\\''s'");
    }
    #[test]
    fn hexrt() {
        assert_eq!(unhex(&hex(&[1, 2, 255])).unwrap(), vec![1, 2, 255]);
    }
}

/// Locks `m`, recovering the data if another thread panicked while holding
/// it: every guarded value here stays valid on its own, so a poisoned lock
/// must not take the whole connection down.
#[frb(ignore)]
pub(crate) fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}
