use crate::app::StermAdminApp;
use crate::backend::UiEvent;
use core_ssh::telemetry::HostCounters;
use gpui::Context;
use serde::{Deserialize, Serialize};
use std::collections::VecDeque;

#[derive(Debug, Copy, Clone, Default, Eq, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ConflictStrategy {
    #[default]
    Latest,
    Local,
    Remote,
    Review,
}

#[derive(Clone, Debug)]
pub struct ConflictRow {
    pub id: String,
    pub kind: String,
    pub fields: Vec<String>,
    pub local_time: i64,
    pub remote_time: i64,
    pub local_deleted: bool,
    pub remote_deleted: bool,
    pub keep_local: Option<bool>,
}

pub type ReviewResponse = tokio::sync::mpsc::Sender<std::collections::HashMap<String, bool>>;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct AuditEntry {
    pub time: i64,
    pub destination: String,
    pub host: String,
    pub event: String,
    #[serde(default)]
    pub duration_secs: Option<u64>,
}
#[derive(Default)]
pub struct Health {
    pub sample: Option<HostCounters>,
    pub rates: Option<(f64, f64, f64)>,
    pub cpu: VecDeque<(i64, f64, u32)>,
    pub unavailable: bool,
}

impl Health {
    pub fn record_cpu(&mut self, now: i64, cpu: f64) {
        let minute = now.div_euclid(60);
        self.cpu
            .retain(|(at, _, _)| *at > minute - 1440 && *at <= minute);
        if let Some((at, total, count)) = self.cpu.back_mut()
            && *at == minute
        {
            *total += cpu;
            *count += 1;
        } else {
            self.cpu.push_back((minute, cpu, 1));
        }
    }

    pub fn cpu_chart(&self, now: i64, minutes: i64) -> VecDeque<Option<u64>> {
        let first = now.div_euclid(60) - minutes + 1;
        let mut bars = [(0.0, 0u32); 15];
        for &(at, total, count) in &self.cpu {
            if (first..first + minutes).contains(&at) {
                let bucket = ((at - first) * 15 / minutes) as usize;
                bars[bucket].0 += total;
                bars[bucket].1 += count;
            }
        }
        bars.into_iter()
            .map(|(total, count)| (count > 0).then(|| (total / f64::from(count)).round() as u64))
            .collect()
    }
}

impl StermAdminApp {
    pub fn audit_terminal(&mut self, tab_id: &str, event: &str) {
        if !self.vault_status.unlocked {
            return;
        }
        let Some(tab) = self
            .terminal_tabs
            .iter_mut()
            .find(|t| t.tab_id == tab_id && !t.is_local)
        else {
            return;
        };
        let duration_secs = match event {
            "Connected" => {
                tab.connected_since = Some(std::time::Instant::now());
                None
            }
            "Closed" | "Disconnected" => tab
                .connected_since
                .take()
                .map(|start| start.elapsed().as_secs()),
            _ => None,
        };
        let entry = AuditEntry {
            duration_secs,
            time: chrono::Utc::now().timestamp_millis(),
            destination: format!("{}@{}:{}", tab.username, tab.hostname, tab.port),
            host: tab.label.clone(),
            event: event.into(),
        };
        self.audit.push_front(entry);
        self.audit.truncate(500);
        if let Ok(v) = self.services.vault.lock()
            && let Err(err) = v.set_local_setting("ssh_audit", &self.audit)
        {
            tracing::warn!("Unable to persist SSH audit: {err}");
        }
    }

    pub fn sample_dashboard(&mut self) {
        if self.page != crate::app::AdminPage::Dashboard
            || self.active_workspace_tab_id.is_some()
            || !self.vault_status.unlocked
        {
            return;
        }
        let mut sampled = std::collections::HashSet::new();
        for tab in self
            .terminal_tabs
            .iter()
            .filter(|p| p.connected && !p.is_local)
        {
            let (Some(sid), Some(host)) = (&tab.session_id, &tab.host_id) else {
                continue;
            };
            if !sampled.insert(host) || !self.telemetry_pending.insert(sid.clone()) {
                continue;
            }
            let services = self.services.clone();
            let sid = sid.clone();
            self.services.rt.spawn(async move {
                let reading = services.ssh.host_counters(&sid).await.ok();
                let _ = services.ui_tx.send(UiEvent::HostCounters(sid, reading));
            });
        }
    }

    pub fn refresh_devices(&mut self, revoke: Option<String>, cx: &mut Context<Self>) {
        let Some(session) = self
            .services
            .sync_session
            .lock()
            .ok()
            .and_then(|g| g.clone())
        else {
            return;
        };
        if !self.vault_status.unlocked {
            return;
        }
        self.device_epoch = self.device_epoch.wrapping_add(1);
        let epoch = self.device_epoch;
        let token = session.access_token.clone();
        let services = self.services.clone();
        self.device_message = Some("Contacting sync server…".into());
        let task = self.services.rt.spawn(async move {
            if let Some(id) = revoke {
                services._sync_client.revoke_device(&session, &id).await?;
            }
            services._sync_client.devices(&session).await
        });
        cx.spawn(async move |this, cx| {
            let result = task
                .await
                .map_err(|e| e.to_string())
                .and_then(|r| r.map_err(|e| e.to_string()));
            let _ = this.update(cx, |app, cx| {
                if epoch != app.device_epoch
                    || !app.vault_status.unlocked
                    || !app
                        .services
                        .sync_session
                        .lock()
                        .ok()
                        .is_some_and(|g| g.as_ref().is_some_and(|s| s.access_token == token))
                {
                    return;
                }
                match result {
                    Ok(peers) => {
                        app.peers = peers;
                        app.device_message = None;
                    }
                    Err(e) => {
                        app.peers.clear();
                        app.device_message = Some(format!("Could not load device sessions: {e}"));
                    }
                }
                cx.notify();
            });
        })
        .detach();
        cx.notify();
    }
}
