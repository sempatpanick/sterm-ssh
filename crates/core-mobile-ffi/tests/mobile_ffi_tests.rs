#[path = "support/sftp_fixture.rs"]
mod sftp_fixture;

use std::borrow::Cow;
use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::Arc;
use std::time::Duration;

use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use core_crypto::kdf::SecretKey;
use core_mobile_ffi::{
    mobile_verifier::MobileEventSink,
    runtime::{MobileRuntime, build_validated_credential_record},
    types::{
        CommandSnippetDto, CredentialInputDto, CredentialKindDto, GroupDefaultsDto, GroupDto,
        HostAuthModeDto, HostDto, PortForwardDto, PortForwardKindDto, SshSessionEventDto,
    },
};
use core_vault::{
    backup::{export_encrypted_backup, import_encrypted_backup},
    models::HostRecord,
};
use russh::{
    Channel, ChannelId,
    keys::{
        Algorithm, PrivateKey,
        ssh_key::rand_core::{Infallible, TryCryptoRng, TryRng},
    },
    server::{self, Auth, ChannelOpenHandle, Msg, Response, Server as _, Session},
};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use tokio::sync::mpsc;
use uuid::Uuid;

struct TestRng;

#[tokio::test]
async fn connection_configuration_errors_reach_the_event_stream() {
    let rt = MobileRuntime::new_for_tests(std::env::temp_dir(), "test").unwrap();
    let (tx, mut rx) = mpsc::unbounded_channel();
    let sink: Arc<dyn MobileEventSink<SshSessionEventDto>> = Arc::new(tx);
    assert!(
        rt.connect_terminal_session("missing-host", 80, 24, None, sink)
            .await
            .is_err()
    );
    assert!(
        matches!(rx.recv().await, Some(SshSessionEventDto::Failed { stage, .. }) if stage == "Connection configuration")
    );
    assert_eq!(rt.active_counts().active_terminals, 0);
    tokio::task::spawn_blocking(move || drop(rt)).await.unwrap();
}

impl TryRng for TestRng {
    type Error = Infallible;

    fn try_next_u32(&mut self) -> Result<u32, Self::Error> {
        let mut buf = [0u8; 4];
        rand::Rng::fill_bytes(&mut rand::rng(), &mut buf);
        Ok(u32::from_le_bytes(buf))
    }

    fn try_next_u64(&mut self) -> Result<u64, Self::Error> {
        let mut buf = [0u8; 8];
        rand::Rng::fill_bytes(&mut rand::rng(), &mut buf);
        Ok(u64::from_le_bytes(buf))
    }

    fn try_fill_bytes(&mut self, dst: &mut [u8]) -> Result<(), Self::Error> {
        rand::Rng::fill_bytes(&mut rand::rng(), dst);
        Ok(())
    }
}

impl TryCryptoRng for TestRng {}

#[derive(Clone)]
struct MockSshServer {
    expected_kbi: String,
    echo_backend_port: u16,
}

impl server::Server for MockSshServer {
    type Handler = MockSshHandler;

    fn new_client(&mut self, _peer_addr: Option<SocketAddr>) -> Self::Handler {
        MockSshHandler {
            expected_kbi: self.expected_kbi.clone(),
            echo_backend_port: self.echo_backend_port,
            shell_channel: None,
            channels: HashMap::new(),
        }
    }
}

struct MockSshHandler {
    expected_kbi: String,
    echo_backend_port: u16,
    shell_channel: Option<ChannelId>,
    channels: HashMap<ChannelId, Channel<Msg>>,
}

impl server::Handler for MockSshHandler {
    type Error = russh::Error;

    async fn auth_keyboard_interactive(
        &mut self,
        user: &str,
        _submethods: &str,
        response: Option<Response<'_>>,
    ) -> Result<Auth, Self::Error> {
        if user != "mobile" {
            return Ok(Auth::reject());
        }
        match response {
            None => Ok(Auth::Partial {
                name: Cow::Borrowed("2FA Gate"),
                instructions: Cow::Borrowed("Enter TOTP token"),
                prompts: Cow::Owned(vec![(Cow::Borrowed("TOTP code: "), false)]),
            }),
            Some(mut r) => {
                let Some(raw) = r.next() else {
                    return Ok(Auth::reject());
                };
                if String::from_utf8_lossy(&raw) == self.expected_kbi {
                    Ok(Auth::Accept)
                } else {
                    Ok(Auth::reject())
                }
            }
        }
    }

    async fn channel_open_session(
        &mut self,
        channel: Channel<Msg>,
        reply: ChannelOpenHandle,
        _session: &mut Session,
    ) -> Result<(), Self::Error> {
        self.channels.insert(channel.id(), channel);
        let _ = reply.accept().await;
        Ok(())
    }

    async fn subsystem_request(
        &mut self,
        channel_id: ChannelId,
        name: &str,
        session: &mut Session,
    ) -> Result<(), Self::Error> {
        if name == "sftp" {
            let channel = self.channels.remove(&channel_id).unwrap();
            session.channel_success(channel_id)?;
            tokio::spawn(async move {
                russh_sftp::server::run(
                    channel.into_stream(),
                    sftp_fixture::MemoryFiles::default(),
                )
                .await;
            });
        } else {
            session.channel_failure(channel_id)?;
        }
        Ok(())
    }

    async fn pty_request(
        &mut self,
        channel: ChannelId,
        _term: &str,
        _col_width: u32,
        _row_height: u32,
        _pix_width: u32,
        _pix_height: u32,
        _modes: &[(russh::Pty, u32)],
        session: &mut Session,
    ) -> Result<(), Self::Error> {
        session.channel_success(channel)?;
        Ok(())
    }

    async fn shell_request(
        &mut self,
        channel: ChannelId,
        session: &mut Session,
    ) -> Result<(), Self::Error> {
        self.shell_channel = Some(channel);
        session.channel_success(channel)?;
        let _ = session.data(channel, b"WELCOME_MOBILE\r\n".to_vec());
        Ok(())
    }

    async fn data(
        &mut self,
        channel: ChannelId,
        data: &[u8],
        session: &mut Session,
    ) -> Result<(), Self::Error> {
        if self.shell_channel == Some(channel) {
            let mut echoed = b"ECHO:".to_vec();
            echoed.extend_from_slice(data);
            let _ = session.data(channel, echoed);
        }
        Ok(())
    }

    async fn channel_open_direct_tcpip(
        &mut self,
        channel: Channel<Msg>,
        _host_to_connect: &str,
        port_to_connect: u32,
        _originator_address: &str,
        _originator_port: u32,
        reply: ChannelOpenHandle,
        _session: &mut Session,
    ) -> Result<(), Self::Error> {
        if port_to_connect != self.echo_backend_port as u32 {
            let _ = reply
                .reject(russh::ChannelOpenFailure::AdministrativelyProhibited)
                .await;
            return Ok(());
        }
        let _ = reply.accept().await;
        let target_port = self.echo_backend_port;
        tokio::spawn(async move {
            if let Ok(mut backend) =
                tokio::net::TcpStream::connect(("127.0.0.1", target_port)).await
            {
                let mut ssh_stream = channel.into_stream();
                let _ = tokio::io::copy_bidirectional(&mut ssh_stream, &mut backend).await;
            }
        });
        Ok(())
    }

    async fn channel_open_forwarded_tcpip(
        &mut self,
        _channel: Channel<Msg>,
        _host_to_connect: &str,
        _port_to_connect: u32,
        _originator_address: &str,
        _originator_port: u32,
        reply: ChannelOpenHandle,
        _session: &mut Session,
    ) -> Result<(), Self::Error> {
        let _ = reply
            .reject(russh::ChannelOpenFailure::AdministrativelyProhibited)
            .await;
        Ok(())
    }
}

#[test]
fn lossless_vault_crud_biometric_key_and_backup_round_trip() {
    let sftp_root = std::env::temp_dir().join(format!("sterm-mffi-{}", Uuid::new_v4()));
    let rt = MobileRuntime::new_for_tests(sftp_root.clone(), "Pixel 9 (android)").unwrap();
    let master_pw = Uuid::new_v4().to_string();

    let exported_b64 = {
        let mut vault = rt.vault.lock().unwrap();
        let status = vault.initialize_vault(&master_pw, false).unwrap();
        assert!(status.initialized && status.unlocked);
        let vk = vault.export_unlocked_vault_key().expect("vault key");
        B64.encode(vk.as_bytes())
    };

    // Lock and unlock strictly via the exported biometric vault key without Argon2.
    {
        let mut vault = rt.vault.lock().unwrap();
        vault.lock();
        assert!(!vault.is_unlocked());
        let raw = B64.decode(&exported_b64).unwrap();
        let status = vault
            .unlock_with_vault_key(SecretKey::from_slice(&raw).unwrap())
            .unwrap();
        assert!(status.unlocked);
    }

    // Verify lossless desktop fields across GroupDto, CredentialInputDto, HostDto, CommandSnippetDto, PortForwardDto.
    let group_dto = GroupDto {
        id: String::new(),
        name: "Production US-East".into(),
        parent_id: None,
        color: Some("#ef4444".into()),
        default_username: Some("ubuntu".into()),
        default_credential_id: None,
        defaults: GroupDefaultsDto {
            jump_host_id: None,
            proxy_url: Some("socks5://127.0.0.1:1080".into()),
            terminal_theme: Some("obsidian".into()),
            keepalive_secs: Some(45),
            log_highlights: vec!["ERROR".into(), "FATAL".into()],
        },
        updated_at: 0,
    };

    let saved_group: GroupDto = {
        let vault = rt.vault.lock().unwrap();
        vault.upsert_group(group_dto.into()).unwrap().into()
    };
    assert_eq!(
        saved_group.defaults.terminal_theme.as_deref(),
        Some("obsidian")
    );

    let keypair = core_crypto::ssh_keygen::generate_ed25519_keypair("mobile@sterm", None).unwrap();
    let saved_cred = {
        let vault = rt.vault.lock().unwrap();
        let rec = build_validated_credential_record(
            &vault,
            CredentialInputDto {
                id: String::new(),
                label: "Mobile Ed25519".into(),
                kind: CredentialKindDto::PrivateKey,
                username: Some("ubuntu".into()),
                password: None,
                private_key_pem: Some(keypair.private_key_openssh.clone()),
                passphrase: None,
                certificate_openssh: None,
            },
        )
        .unwrap();
        vault.upsert_credential(rec).unwrap()
    };
    assert_eq!(
        saved_cred.fingerprint_sha256.as_deref(),
        Some(keypair.fingerprint_sha256.as_str())
    );

    let host_dto = HostDto {
        id: String::new(),
        label: "prod-k8s-01".into(),
        hostname: "10.240.0.12".into(),
        port: 2222,
        username: "ubuntu".into(),
        group_id: Some(saved_group.id.clone()),
        tags: vec!["prod".into(), "k8s".into()],
        credential_id: Some(saved_cred.id.clone()),
        jump_host_id: None,
        terminal_theme: Some("obsidian".into()),
        keepalive_secs: 30,
        inherit_keepalive: true,
        log_highlights: vec!["WARN".into()],
        startup_command: Some("tmux attach || tmux new".into()),
        notes: Some("Primary control plane node".into()),
        auth_mode: HostAuthModeDto::Credential,
        forward_agent: false,
        proxy_url: Some("http://proxy.internal:3128".into()),
        favorite: true,
        last_connected_at: Some(1_700_000_000_000),
        updated_at: 0,
    };

    let saved_host: HostDto = {
        let vault = rt.vault.lock().unwrap();
        let rec: HostRecord = host_dto.clone().into();
        vault.upsert_host(rec).unwrap().into()
    };
    assert_eq!(saved_host.tags, vec!["prod", "k8s"]);
    assert_eq!(
        saved_host.startup_command.as_deref(),
        Some("tmux attach || tmux new")
    );
    assert_eq!(
        saved_host.notes.as_deref(),
        Some("Primary control plane node")
    );
    assert!(saved_host.inherit_keepalive);
    assert!(saved_host.favorite);

    let saved_snippet: CommandSnippetDto = {
        let vault = rt.vault.lock().unwrap();
        vault
            .upsert_command(
                CommandSnippetDto {
                    id: String::new(),
                    group: Some("k8s".into()),
                    command: "kubectl get pods -A".into(),
                    label: Some("List all pods".into()),
                    host_id: Some(saved_host.id.clone()),
                    pinned: true,
                    use_count: 3,
                    last_used_at: 100,
                    updated_at: 0,
                }
                .into(),
            )
            .unwrap()
            .into()
    };
    assert!(saved_snippet.pinned);
    assert_eq!(saved_snippet.group.as_deref(), Some("k8s"));

    let saved_pf: PortForwardDto = {
        let vault = rt.vault.lock().unwrap();
        vault
            .upsert_port_forward(
                PortForwardDto {
                    id: String::new(),
                    label: "Postgres local".into(),
                    host_id: saved_host.id.clone(),
                    kind: PortForwardKindDto::Local,
                    bind_address: "127.0.0.1".into(),
                    bind_port: 15432,
                    target_host: Some("127.0.0.1".into()),
                    target_port: Some(5432),
                    auto_start: true,
                    updated_at: 0,
                }
                .into(),
            )
            .unwrap()
            .into()
    };
    assert!(saved_pf.auto_start);

    // Backup export + import into clean vault preserves all entities.
    let backup_path = sftp_root.join("test-backup.sterm-vault");
    let archive_pw = Uuid::new_v4().to_string();
    {
        let vault = rt.vault.lock().unwrap();
        export_encrypted_backup(&vault, &archive_pw, &backup_path).unwrap();
    }

    let rt2 = MobileRuntime::new_for_tests(sftp_root.join("dst"), "iPhone 16 Pro (ios)").unwrap();
    {
        let mut v2 = rt2.vault.lock().unwrap();
        v2.initialize_vault(&Uuid::new_v4().to_string(), false)
            .unwrap();
        let report = import_encrypted_backup(&v2, &archive_pw, &backup_path).unwrap();
        assert_eq!(report.hosts, 1);
        assert_eq!(report.groups, 1);
        assert_eq!(report.credentials, 1);
        assert_eq!(report.port_forwards, 1);
    }

    let _ = std::fs::remove_dir_all(&sftp_root);
}

#[tokio::test]
async fn live_ssh_challenges_streaming_and_transport_ref_counting() {
    // Spin up a tiny TCP echo service to verify `-L` tunnel survival after terminal disconnect.
    let echo_listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let echo_port = echo_listener.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((mut sock, _)) = echo_listener.accept().await {
            tokio::spawn(async move {
                let mut buf = [0u8; 64];
                if let Ok(n) = sock.read(&mut buf).await
                    && n > 0
                {
                    let _ = sock.write_all(&buf[..n]).await;
                }
            });
        }
    });

    // Spin up an embedded SSH server with KBI 2FA + direct-tcpip forwarding.
    let server_key = PrivateKey::random(&mut TestRng, Algorithm::Ed25519).unwrap();
    let mut ssh_cfg = server::Config {
        inactivity_timeout: Some(Duration::from_secs(30)),
        auth_rejection_time: Duration::from_millis(10),
        auth_rejection_time_initial: Some(Duration::from_millis(10)),
        ..Default::default()
    };
    ssh_cfg.keys.push(server_key);
    let ssh_cfg = Arc::new(ssh_cfg);

    let ssh_listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let ssh_port = ssh_listener.local_addr().unwrap().port();
    let totp_code = "482910".to_string();
    let mut srv = MockSshServer {
        expected_kbi: totp_code.clone(),
        echo_backend_port: echo_port,
    };
    tokio::spawn(async move {
        let _ = srv.run_on_socket(ssh_cfg, &ssh_listener).await;
    });

    let sftp_root = std::env::temp_dir().join(format!("sterm-live-{}", Uuid::new_v4()));
    let rt = MobileRuntime::new_for_tests(sftp_root.clone(), "Pixel 9 (android)").unwrap();
    let host_id = {
        let mut vault = rt.vault.lock().unwrap();
        vault
            .initialize_vault(&Uuid::new_v4().to_string(), false)
            .unwrap();
        let saved = vault
            .upsert_host(
                HostDto {
                    id: String::new(),
                    label: "local-test-sshd".into(),
                    hostname: "127.0.0.1".into(),
                    port: ssh_port,
                    username: "mobile".into(),
                    group_id: None,
                    tags: vec!["dev".into()],
                    credential_id: None,
                    jump_host_id: None,
                    terminal_theme: None,
                    keepalive_secs: 15,
                    inherit_keepalive: false,
                    log_highlights: vec![],
                    startup_command: None,
                    notes: None,
                    auth_mode: HostAuthModeDto::KeyboardInteractive,
                    forward_agent: false,
                    proxy_url: None,
                    favorite: false,
                    last_connected_at: None,
                    updated_at: 0,
                }
                .into(),
            )
            .unwrap();
        saved.id
    };

    let (ev_tx, mut ev_rx) = mpsc::unbounded_channel::<SshSessionEventDto>();
    let sink: Arc<dyn MobileEventSink<SshSessionEventDto>> = Arc::new(ev_tx);

    *rt.connection_events.lock().unwrap() = Some(Arc::clone(&sink));

    // Spawn responder simulating Flutter's FIFO ChallengeQueueController answering TOFU + 2FA.
    let rt_responder = Arc::clone(&rt);
    let totp_responder = totp_code.clone();
    let (out_tx, mut out_rx) = mpsc::unbounded_channel::<Vec<u8>>();
    tokio::spawn(async move {
        while let Some(ev) = ev_rx.recv().await {
            match ev {
                SshSessionEventDto::HostKeyPrompt { challenge } => {
                    assert!(challenge.expected_fingerprint.is_none());
                    assert!(rt_responder.resolve_host_key(&challenge.challenge_id, true));
                }
                SshSessionEventDto::KbiPrompt { challenge } => {
                    assert_eq!(challenge.prompts.len(), 1);
                    assert!(
                        rt_responder.resolve_kbi(
                            &challenge.challenge_id,
                            Some(vec![totp_responder.clone()])
                        )
                    );
                }
                SshSessionEventDto::Output { data } => {
                    let _ = out_tx.send(data);
                }
                _ => {}
            }
        }
    });

    let session_id = rt
        .connect_terminal_session(&host_id, 80, 24, None, sink)
        .await
        .expect("terminal session connected");

    // Verify welcome banner + interactive PTY input echo.
    let banner = tokio::time::timeout(Duration::from_secs(3), out_rx.recv())
        .await
        .unwrap()
        .unwrap();
    assert!(String::from_utf8_lossy(&banner).contains("WELCOME_MOBILE"));

    rt.ssh
        .write_input(&session_id, b"uname -a\n".to_vec())
        .await
        .unwrap();
    let echoed = tokio::time::timeout(Duration::from_secs(3), out_rx.recv())
        .await
        .unwrap()
        .unwrap();
    assert!(String::from_utf8_lossy(&echoed).contains("ECHO:uname -a"));

    // Attach a `-L` tunnel sharing the exact same SSH transport (`ensure_transport_for_host`).
    let tunnel = rt
        .start_port_tunnel(
            &host_id,
            PortForwardKindDto::Local,
            "127.0.0.1".into(),
            0,
            Some("127.0.0.1".into()),
            Some(echo_port),
        )
        .await
        .expect("start shared local tunnel");
    assert_eq!(tunnel.session_id, session_id);
    assert_eq!(rt.active_counts().active_terminals, 1);
    assert_eq!(rt.active_counts().active_tunnels, 1);

    let sftp = rt.open_sftp_on_session(&session_id).await.unwrap();
    let upload = sftp_root.join("source.txt");
    let payload = "mobile transfer UTF-8: caf?\n".repeat(10000);
    std::fs::write(&upload, &payload).unwrap();
    let (progress_tx, _progress_rx) = mpsc::unbounded_channel();
    rt.upload_sftp_file(&sftp.sftp_id, &upload, "/source.txt", Arc::new(progress_tx))
        .await
        .unwrap();
    let download = sftp_root.join("download.txt");
    let (progress_tx, _progress_rx) = mpsc::unbounded_channel();
    rt.download_sftp_file(
        &sftp.sftp_id,
        "/source.txt",
        &download,
        Arc::new(progress_tx),
    )
    .await
    .unwrap();
    assert_eq!(std::fs::read_to_string(download).unwrap(), payload);
    let (_, files) = rt.sftp.list_remote_dir(&session_id, "/").await.unwrap();
    assert_eq!(files.len(), 1);
    let manager = Arc::clone(&rt.sftp);
    let cancelled = rt
        .sftp
        .upload_file(&session_id, &upload, "/cancelled.txt", move |progress| {
            manager.cancel_transfer(&progress.transfer_id);
        })
        .await;
    assert!(cancelled.is_err());

    // Guardrail #4: Closing the terminal tab MUST NOT terminate the shared SSH transport while tunnel is active!
    rt.disconnect_terminal(&session_id).await.unwrap();
    assert_eq!(rt.active_counts().active_terminals, 0);
    assert_eq!(rt.active_counts().active_tunnels, 1);
    assert!(rt.ssh.is_session_alive(&session_id));

    // Verify traffic still flows over the `-L` tunnel after terminal disconnect!
    let mut tun_client = tokio::net::TcpStream::connect(("127.0.0.1", tunnel.bind_port))
        .await
        .unwrap();
    tun_client.write_all(b"ping-over-shared-ssh").await.unwrap();
    let mut reply = [0u8; 20];
    tun_client.read_exact(&mut reply).await.unwrap();
    assert_eq!(&reply, b"ping-over-shared-ssh");
    drop(tun_client);

    assert_eq!(rt.active_counts().active_sftp, 1);
    assert_eq!(
        rt.sftp
            .read_remote_text(&session_id, "/source.txt")
            .await
            .unwrap(),
        payload
    );
    rt.close_sftp_handle(&sftp.sftp_id).await.unwrap();
    assert!(rt.ssh.is_session_alive(&session_id));

    // Stopping the last tunnel drops transport ref-count to 0 and closes the SSH session.
    rt.stop_port_tunnel(&tunnel.tunnel_id).await.unwrap();
    assert_eq!(rt.active_counts().active_tunnels, 0);
    assert!(!rt.ssh.is_session_alive(&session_id));

    // A fresh SFTP transport must prompt through the global stream, without a terminal.
    {
        let vault = rt.vault.lock().unwrap();
        for key in vault.list_known_hosts().unwrap() {
            vault.soft_delete_item(&key.id).unwrap();
        }
    }
    let standalone = tokio::time::timeout(Duration::from_secs(5), rt.open_sftp_for_host(&host_id))
        .await
        .unwrap()
        .unwrap();
    assert_eq!(rt.active_counts().active_terminals, 0);
    assert_eq!(rt.active_counts().active_sftp, 1);
    rt.close_sftp_handle(&standalone.sftp_id).await.unwrap();
    assert!(!rt.ssh.is_session_alive(&standalone.session_id));

    let _ = std::fs::remove_dir_all(&sftp_root);
}
