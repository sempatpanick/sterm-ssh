use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use core_ssh::{
    ConnectionEndpoint,
    manager::HostKeyVerifier,
    types::{HostKeyChallenge, KeyboardInteractiveChallenge},
};
use core_vault::{models::KnownHostRecord, store::VaultStore};
use dashmap::DashMap;
use tokio::sync::oneshot;

use crate::types::SshSessionEventDto;

/// Abstracts event delivery so production uses FRB `StreamSink` and Rust tests use `mpsc` channels.
pub trait MobileEventSink<T>: Send + Sync {
    fn emit(&self, event: T) -> bool;
}

impl<T: Send + 'static> MobileEventSink<T> for tokio::sync::mpsc::UnboundedSender<T> {
    fn emit(&self, event: T) -> bool {
        self.send(event).is_ok()
    }
}

pub(crate) struct FrbEventSink<T>(pub(crate) crate::frb_generated::StreamSink<T>);

impl MobileEventSink<SshSessionEventDto> for FrbEventSink<SshSessionEventDto> {
    fn emit(&self, event: SshSessionEventDto) -> bool {
        self.0.add(event).is_ok()
    }
}

impl MobileEventSink<crate::types::TransferProgressDto>
    for FrbEventSink<crate::types::TransferProgressDto>
{
    fn emit(&self, event: crate::types::TransferProgressDto) -> bool {
        self.0.add(event).is_ok()
    }
}

/// Bridges `core-ssh` host-key and keyboard-interactive challenges onto an async FIFO stream.
pub struct MobileHostKeyVerifier {
    pub vault: Arc<Mutex<VaultStore>>,
    pub pending_host_keys: Arc<DashMap<String, oneshot::Sender<bool>>>,
    pub pending_kbi: Arc<DashMap<String, oneshot::Sender<Option<Vec<String>>>>>,
    pub sink: Option<Arc<dyn MobileEventSink<SshSessionEventDto>>>,
}

#[async_trait]
impl HostKeyVerifier for MobileHostKeyVerifier {
    fn connection_stage_at(&self, endpoint: ConnectionEndpoint, stage: &'static str) {
        if let Some(sink) = &self.sink {
            let _ = sink.emit(SshSessionEventDto::StageChanged {
                endpoint: endpoint.to_string(),
                stage: stage.to_string(),
            });
        }
    }

    async fn lookup_known_host(&self, hostname: &str, port: u16) -> Option<String> {
        let guard = self.vault.lock().ok()?;
        guard
            .find_known_host(hostname, port)
            .ok()
            .flatten()
            .map(|k| k.fingerprint_sha256)
    }

    async fn prompt_user(&self, challenge: HostKeyChallenge) -> bool {
        let Some(sink) = &self.sink else {
            return false;
        };
        let cid = challenge.challenge_id.clone();
        let (tx, rx) = oneshot::channel();
        {
            let Ok(vault) = self.vault.lock() else {
                return false;
            };
            if !vault.status().is_ok_and(|status| status.unlocked) {
                return false;
            }
            self.pending_host_keys.insert(cid.clone(), tx);
            if !sink.emit(SshSessionEventDto::HostKeyPrompt {
                challenge: challenge.into(),
            }) {
                self.pending_host_keys.remove(&cid);
                return false;
            }
        }
        rx.await.unwrap_or(false)
    }

    async fn save_known_host(&self, challenge: HostKeyChallenge) {
        if let Ok(vault) = self.vault.lock() {
            let existing_id = vault
                .find_known_host(&challenge.hostname, challenge.port)
                .ok()
                .flatten()
                .map(|k| k.id)
                .unwrap_or_default();

            let _ = vault.upsert_known_host(KnownHostRecord {
                id: existing_id,
                hostname: challenge.hostname,
                port: challenge.port,
                key_algorithm: challenge.algorithm,
                fingerprint_sha256: challenge.fingerprint_sha256,
                public_key_b64: challenge.public_key_b64,
                trusted_at: chrono::Utc::now().timestamp_millis(),
            });
        }
    }

    async fn prompt_keyboard_interactive(
        &self,
        challenge: KeyboardInteractiveChallenge,
    ) -> Option<Vec<String>> {
        let sink = self.sink.as_ref()?;
        let cid = challenge.challenge_id.clone();
        let (tx, rx) = oneshot::channel();
        {
            let vault = self.vault.lock().ok()?;
            if !vault.status().is_ok_and(|status| status.unlocked) {
                return None;
            }
            self.pending_kbi.insert(cid.clone(), tx);
            if !sink.emit(SshSessionEventDto::KbiPrompt {
                challenge: challenge.into(),
            }) {
                self.pending_kbi.remove(&cid);
                return None;
            }
        }
        rx.await.ok().flatten()
    }
}
