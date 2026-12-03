use std::path::Path;

use flutter_rust_bridge::frb;

use crate::{
    error::MobileResult,
    runtime::MobileRuntime,
    types::{ActiveKeepAliveCountsDto, VaultStatusDto},
};

#[frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// Initializes the shared Rust mobile runtime, SQLite encrypted vault handle, SFTP sandbox root,
/// and sync client device label. Idempotent across Flutter hot-restarts.
pub fn init_mobile_core(
    app_data_dir: String,
    local_sftp_root: String,
    device_label: String,
) -> MobileResult<VaultStatusDto> {
    let rt = MobileRuntime::init_global(
        Path::new(&app_data_dir),
        Path::new(&local_sftp_root),
        &device_label,
    )?;
    let vault = rt
        .vault
        .lock()
        .map_err(|_| crate::error::MobileErrorDto::internal("Vault mutex poisoned"))?;
    Ok(vault.status()?.into())
}

/// Returns live counts of active terminal shells, SFTP handles, and port-forwarding tunnels
/// so Android Foreground Service starts and stops accurately.
pub fn active_keepalive_counts() -> MobileResult<ActiveKeepAliveCountsDto> {
    let rt = MobileRuntime::global()?;
    Ok(rt.active_counts())
}
