use std::sync::Arc;

use crate::{
    error::MobileResult,
    frb_generated::StreamSink,
    mobile_verifier::{FrbEventSink, MobileEventSink},
    runtime::MobileRuntime,
    types::{PortForwardKindDto, SshSessionEventDto, TunnelStatsDto},
};

/// Challenges for transports opened without a terminal, including SFTP and tunnels.
pub fn subscribe_connection_events(event_sink: StreamSink<SshSessionEventDto>) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    *rt.connection_events.lock().unwrap() = Some(Arc::new(FrbEventSink(event_sink)));
    Ok(())
}

/// Connects an interactive SSH PTY session (including ProxyJump hops) and streams raw output bytes,
/// connection stages, host-key TOFU/MITM challenges, and 2FA prompts over `event_sink`.
pub fn connect_host(
    host_id: String,
    cols: u32,
    rows: u32,
    override_password: Option<String>,
    event_sink: StreamSink<SshSessionEventDto>,
) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let sink: Arc<dyn MobileEventSink<SshSessionEventDto>> = Arc::new(FrbEventSink(event_sink));
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt.spawn(async move {
        let _ = rt_task
            .connect_terminal_session(&host_id, cols, rows, override_password, sink)
            .await;
    });
    Ok(())
}

pub async fn send_terminal_input(session_id: String, bytes: Vec<u8>) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let ssh = Arc::clone(&rt.ssh);
    rt.tokio_rt
        .spawn(async move { ssh.write_input(&session_id, bytes).await })
        .await
        .map_err(|e| crate::error::MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

pub async fn resize_terminal(session_id: String, cols: u32, rows: u32) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let ssh = Arc::clone(&rt.ssh);
    rt.tokio_rt
        .spawn(async move { ssh.resize(&session_id, cols, rows).await })
        .await
        .map_err(|e| crate::error::MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

/// Closes the interactive shell channel while preserving any SFTP or tunnel sharing the transport.
pub async fn disconnect_session(session_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move { rt_task.disconnect_terminal(&session_id).await })
        .await
        .map_err(|e| crate::error::MobileErrorDto::internal(e.to_string()))?
}

pub fn is_session_alive(session_id: String) -> MobileResult<bool> {
    let rt = MobileRuntime::global()?;
    Ok(rt.ssh.is_session_alive(&session_id))
}

pub async fn probe_host_latency(
    hostname: String,
    port: u16,
    timeout_ms: u64,
) -> MobileResult<Option<u64>> {
    let rt = MobileRuntime::global()?;
    let rtt = rt
        .tokio_rt
        .spawn(async move {
            core_ssh::manager::SshSessionManager::probe_tcp_latency(&hostname, port, timeout_ms)
                .await
        })
        .await
        .map_err(|e| crate::error::MobileErrorDto::internal(e.to_string()))?;
    Ok(rtt)
}

pub fn resolve_host_key(challenge_id: String, accept: bool) -> MobileResult<bool> {
    let rt = MobileRuntime::global()?;
    Ok(rt.resolve_host_key(&challenge_id, accept))
}

pub fn resolve_kbi(challenge_id: String, answers: Option<Vec<String>>) -> MobileResult<bool> {
    let rt = MobileRuntime::global()?;
    Ok(rt.resolve_kbi(&challenge_id, answers))
}

pub async fn start_tunnel(
    host_id: String,
    kind: PortForwardKindDto,
    bind_address: String,
    bind_port: u16,
    target_host: Option<String>,
    target_port: Option<u16>,
) -> MobileResult<TunnelStatsDto> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move {
            rt_task
                .start_port_tunnel(
                    &host_id,
                    kind,
                    bind_address,
                    bind_port,
                    target_host,
                    target_port,
                )
                .await
        })
        .await
        .map_err(|e| crate::error::MobileErrorDto::internal(e.to_string()))?
}

pub async fn stop_tunnel(tunnel_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move { rt_task.stop_port_tunnel(&tunnel_id).await })
        .await
        .map_err(|e| crate::error::MobileErrorDto::internal(e.to_string()))?
}

pub fn list_tunnels() -> MobileResult<Vec<TunnelStatsDto>> {
    let rt = MobileRuntime::global()?;
    Ok(rt.list_port_tunnels())
}
