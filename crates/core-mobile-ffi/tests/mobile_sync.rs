use std::sync::{Arc, Mutex};

use core_mobile_ffi::{
    api::{app, sync, vault},
    error::MobileErrorKind,
    runtime::MobileRuntime,
};
use core_sync::client::SyncClient;
use core_vault::store::VaultStore;
use sterm_sync_server::{AppState, build_router, db::SyncDb};

#[tokio::test]
async fn mobile_and_desktop_sync_through_the_relay_and_preserve_the_bound_vault() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().to_str().unwrap().to_owned();
    app::init_mobile_core(path.clone(), path, "Mobile test".into()).unwrap();
    *MobileRuntime::global().unwrap().vault.lock().unwrap() = VaultStore::open_in_memory().unwrap();
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}", listener.local_addr().unwrap());
    let router = build_router(AppState {
        db: Arc::new(Mutex::new(SyncDb::open_in_memory().unwrap())),
        jwt_secret: uuid::Uuid::new_v4().to_string(),
        salt_pepper: uuid::Uuid::new_v4().to_string(),
    });
    let server = tokio::spawn(async move { axum::serve(listener, router).await.unwrap() });
    let password = uuid::Uuid::new_v4().to_string();
    let email = "mobile@example.test".to_string();
    vault::initialize_vault(password.clone(), false)
        .await
        .unwrap();
    let item = vault::record_snippet_usage("pwd".into(), None).unwrap();
    let wrong_password = sync::sync_register(url.clone(), email.clone(), "mistyped".into(), false)
        .await
        .unwrap_err();
    assert!(matches!(
        wrong_password.kind,
        MobileErrorKind::InvalidMasterPassword
    ));
    let registration = sync::sync_register(url.clone(), email.clone(), password.clone(), false)
        .await
        .unwrap();
    assert!(registration.status.signed_in);
    assert_eq!(sync::sync_now().await.unwrap().pushed, 1);

    let client = SyncClient::new().with_device_label("Desktop test");
    let mut desktop = VaultStore::open_in_memory().unwrap();
    let session = client
        .login(&url, &email, &password, &mut desktop, false)
        .await
        .unwrap();
    client.sync_now(&session, &desktop).await.unwrap();
    let mut command = desktop.list_commands().unwrap().pop().unwrap();
    assert_eq!(command.id, item.id);
    assert_eq!(command.command, "pwd");
    command.id = String::new();
    command.command = "uptime".into();
    desktop.upsert_command(command).unwrap();
    client.sync_now(&session, &desktop).await.unwrap();
    sync::sync_now().await.unwrap();
    assert!(
        vault::list_snapshot()
            .unwrap()
            .commands
            .iter()
            .any(|c| c.command == "uptime")
    );
    let peer = sync::sync_list_peers()
        .await
        .unwrap()
        .into_iter()
        .find(|p| !p.current)
        .unwrap();
    sync::sync_revoke_peer(peer.id).await.unwrap();
    assert!(client.get_profile(&session).await.is_err());

    sync::sync_logout().unwrap();
    let other = "other@example.test";
    let mut other_vault = VaultStore::open_in_memory().unwrap();
    other_vault.initialize_vault(&password, false).unwrap();
    client
        .register(&url, other, &password, &other_vault)
        .await
        .unwrap();
    assert!(
        sync::sync_login(url.clone(), other.into(), password.clone(), false)
            .await
            .is_err()
    );
    assert_eq!(vault::list_snapshot().unwrap().commands.len(), 2);
    assert!(!sync::sync_status().unwrap().signed_in);
    sync::sync_login(url.clone(), email.clone(), password.clone(), false)
        .await
        .unwrap();
    assert_eq!(sync::sync_profile().await.unwrap().email, email);
    let replacement = uuid::Uuid::new_v4().to_string();
    vault::change_master_password(password.clone(), replacement.clone(), false)
        .await
        .unwrap();
    let mut fresh = VaultStore::open_in_memory().unwrap();
    assert!(
        client
            .login(&url, &email, &password, &mut fresh, false)
            .await
            .is_err()
    );
    let rotated = client
        .login(&url, &email, &replacement, &mut fresh, false)
        .await
        .unwrap();
    client.sync_now(&rotated, &fresh).await.unwrap();
    assert_eq!(fresh.list_commands().unwrap().len(), 2);
    let saved_session = sync::sync_export_session_json().unwrap().unwrap();
    sync::sync_logout().unwrap();
    sync::sync_restore_session(saved_session).unwrap();
    sync::sync_delete_account(replacement).await.unwrap();
    assert_eq!(vault::list_snapshot().unwrap().commands.len(), 2);
    assert!(!sync::sync_status().unwrap().signed_in);
    assert!(sync::sync_restore_session(registration.session_json).is_err());
    assert!(!sync::sync_status().unwrap().signed_in);
    server.abort();
}
