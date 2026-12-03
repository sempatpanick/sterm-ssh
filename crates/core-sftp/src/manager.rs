use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::UNIX_EPOCH;

use core_ssh::manager::SshSessionManager;
use core_ssh::types::SshPeer;
use dashmap::{DashMap, DashSet};
use russh_sftp::client::error::Error as SftpProtocolError;
use russh_sftp::client::SftpSession;
use russh_sftp::protocol::{FileAttributes, OpenFlags, StatusCode};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio_util::sync::CancellationToken;
use uuid::Uuid;

use crate::types::{FileEntry, TransferDirection, TransferProgress, TransferStatus};
use crate::{SftpError, SftpResult};

const CHUNK_SIZE: usize = 64 * 1024;
const MAX_INLINE_EDIT_BYTES: u64 = 5 * 1024 * 1024; // 5 MiB

pub struct SftpManager {
    sessions: DashMap<String, (Arc<SftpSession>, SshPeer)>,
    transfers: DashMap<String, CancellationToken>,
    file_destinations: DashSet<FileDestination>,
    local_root: PathBuf,
}

#[derive(Clone, PartialEq, Eq, Hash)]
enum FileDestination {
    Local(PathBuf),
    Remote(SshPeer, String),
}

struct FileTransferGuard<'a> {
    manager: &'a SftpManager,
    transfer_id: String,
    destination: FileDestination,
}

impl Drop for FileTransferGuard<'_> {
    fn drop(&mut self) {
        self.manager.transfers.remove(&self.transfer_id);
        self.manager.file_destinations.remove(&self.destination);
    }
}

impl Default for SftpManager {
    fn default() -> Self {
        Self::new()
    }
}

impl SftpManager {
    pub fn new() -> Self {
        Self::with_local_root(default_desktop_root())
    }

    pub fn with_local_root(local_root: impl Into<PathBuf>) -> Self {
        Self {
            sessions: DashMap::new(),
            transfers: DashMap::new(),
            file_destinations: DashSet::new(),
            local_root: local_root.into(),
        }
    }

    pub fn local_root(&self) -> &Path {
        &self.local_root
    }

    pub fn local_root_dir(&self) -> String {
        self.local_root.to_string_lossy().to_string()
    }

    pub async fn attach_to_ssh(
        &self,
        ssh: &SshSessionManager,
        session_id: &str,
    ) -> SftpResult<String> {
        if let Some(existing) = self.sessions.get(session_id) {
            let sftp = Arc::clone(&existing.0);
            drop(existing);
            let cwd = sftp
                .canonicalize(".")
                .await
                .unwrap_or_else(|_| "/".to_string());
            return Ok(cwd);
        }

        let peer = ssh
            .session_peer(session_id)
            .ok_or_else(|| SftpError::SessionNotFound(session_id.to_string()))?;
        let stream = ssh.open_sftp_stream(session_id).await?;
        let sftp = SftpSession::new(stream)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;
        let cwd = sftp
            .canonicalize(".")
            .await
            .unwrap_or_else(|_| "/".to_string());

        self.sessions
            .insert(session_id.to_string(), (Arc::new(sftp), peer));
        Ok(cwd)
    }

    fn get_session(&self, session_id: &str) -> SftpResult<Arc<SftpSession>> {
        self.sessions
            .get(session_id)
            .map(|r| Arc::clone(&r.0))
            .ok_or_else(|| SftpError::SessionNotFound(session_id.to_string()))
    }

    pub async fn close(&self, session_id: &str) {
        if let Some((_, (sftp, _))) = self.sessions.remove(session_id) {
            let _ = sftp.close().await;
        }
    }

    pub fn default_local_dir() -> String {
        default_desktop_root().to_string_lossy().to_string()
    }

    pub async fn list_local_dir_from_root(
        &self,
        path: &str,
    ) -> SftpResult<(String, Vec<FileEntry>)> {
        let dir_path = normalize_local_dir_path_with_root(path, &self.local_root);
        list_local_dir_at(dir_path).await
    }

    pub async fn list_local_dir(path: &str) -> SftpResult<(String, Vec<FileEntry>)> {
        let root = default_desktop_root();
        let dir_path = normalize_local_dir_path_with_root(path, &root);
        list_local_dir_at(dir_path).await
    }

    pub async fn list_remote_dir(
        &self,
        session_id: &str,
        path: &str,
    ) -> SftpResult<(String, Vec<FileEntry>)> {
        let sftp = self.get_session(session_id)?;
        let trimmed = strip_surrounding_quotes(path.trim());
        let target = if trimmed.is_empty() || trimmed == "~" {
            ".".to_string()
        } else if let Some(rest) = trimmed.strip_prefix("~/") {
            let home = sftp
                .canonicalize(".")
                .await
                .map_err(|e| SftpError::Protocol(e.to_string()))?;
            let rest = rest.trim_start_matches('/');
            if rest.is_empty() {
                home
            } else if home == "/" {
                format!("/{rest}")
            } else {
                format!("{}/{rest}", home.trim_end_matches('/'))
            }
        } else {
            trimmed.to_string()
        };

        let resolved = sftp
            .canonicalize(&target)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;

        let read_dir = sftp
            .read_dir(&resolved)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;

        let mut entries = Vec::new();
        for item in read_dir {
            let name = item.file_name();
            if name == "." || name == ".." {
                continue;
            }
            let meta = item.metadata();
            let full_path = if resolved == "/" {
                format!("/{name}")
            } else {
                format!("{}/{name}", resolved.trim_end_matches('/'))
            };
            entries.push(FileEntry {
                name,
                path: full_path,
                is_dir: meta.is_dir(),
                is_symlink: meta.is_symlink(),
                size: meta.size.unwrap_or(0),
                modified_at: meta.mtime.map(|m| m as u64),
                permissions: meta.permissions.map(|p| p & 0o7777),
            });
        }

        entries.sort_by(|a, b| {
            b.is_dir
                .cmp(&a.is_dir)
                .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
        });

        Ok((resolved, entries))
    }

    pub async fn remote_exists(&self, session_id: &str, remote_path: &str) -> SftpResult<bool> {
        let sftp = self.get_session(session_id)?;
        Ok(sftp.try_exists(remote_path).await.unwrap_or(false))
    }

    /// Recursively uploads a local directory tree to `remote_dir`, streaming each file
    /// with live progress notifications and returning the total uploaded file count.
    pub async fn upload_dir_recursive<F>(
        &self,
        session_id: &str,
        local_dir: &Path,
        remote_dir: &str,
        mut on_progress: F,
    ) -> SftpResult<usize>
    where
        F: FnMut(TransferProgress) + Send + 'static,
    {
        let mut queue = vec![(local_dir.to_path_buf(), remote_dir.to_string())];
        let mut uploaded_files = 0usize;

        while let Some((cur_local, cur_remote)) = queue.pop() {
            // Best-effort mkdir (ignore if directory already exists)
            let _ = self.remote_mkdir(session_id, &cur_remote).await;

            let mut rd = tokio::fs::read_dir(&cur_local).await?;
            while let Some(ent) = rd.next_entry().await? {
                let name = ent.file_name().to_string_lossy().to_string();
                let child_local = ent.path();
                let child_remote = if cur_remote == "/" {
                    format!("/{name}")
                } else {
                    format!("{}/{name}", cur_remote.trim_end_matches('/'))
                };
                let meta = match ent.metadata().await {
                    Ok(m) => m,
                    Err(_) => continue,
                };
                if meta.is_dir() {
                    queue.push((child_local, child_remote));
                } else if meta.is_file() {
                    self.upload_file(session_id, &child_local, &child_remote, &mut on_progress)
                        .await?;
                    uploaded_files += 1;
                }
            }
        }
        Ok(uploaded_files)
    }

    /// Recursively downloads a remote directory tree to `local_dir`, streaming each file
    /// with live progress notifications and returning the total downloaded file count.
    pub async fn download_dir_recursive<F>(
        &self,
        session_id: &str,
        remote_dir: &str,
        local_dir: &Path,
        mut on_progress: F,
    ) -> SftpResult<usize>
    where
        F: FnMut(TransferProgress) + Send + 'static,
    {
        let mut queue = vec![(remote_dir.to_string(), local_dir.to_path_buf())];
        let mut downloaded_files = 0usize;

        while let Some((cur_remote, cur_local)) = queue.pop() {
            tokio::fs::create_dir_all(&cur_local).await?;
            let (_, entries) = self.list_remote_dir(session_id, &cur_remote).await?;
            for entry in entries {
                if entry.is_symlink {
                    continue;
                }
                let child_local = cur_local.join(&entry.name);
                if entry.is_dir {
                    queue.push((entry.path, child_local));
                } else {
                    self.download_file(session_id, &entry.path, &child_local, &mut on_progress)
                        .await?;
                    downloaded_files += 1;
                }
            }
        }
        Ok(downloaded_files)
    }

    pub async fn remote_mkdir(&self, session_id: &str, remote_path: &str) -> SftpResult<()> {
        let sftp = self.get_session(session_id)?;
        sftp.create_dir(remote_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))
    }

    pub async fn remote_rename(
        &self,
        session_id: &str,
        old_path: &str,
        new_path: &str,
    ) -> SftpResult<()> {
        let sftp = self.get_session(session_id)?;
        sftp.rename(old_path, new_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))
    }

    pub async fn remote_delete(
        &self,
        session_id: &str,
        remote_path: &str,
        is_dir: bool,
    ) -> SftpResult<()> {
        let sftp = self.get_session(session_id)?;
        if is_dir {
            sftp.remove_dir(remote_path)
                .await
                .map_err(|e| SftpError::Protocol(e.to_string()))
        } else {
            sftp.remove_file(remote_path)
                .await
                .map_err(|e| SftpError::Protocol(e.to_string()))
        }
    }

    pub async fn remote_chmod(
        &self,
        session_id: &str,
        remote_path: &str,
        mode: u32,
    ) -> SftpResult<()> {
        let sftp = self.get_session(session_id)?;
        let attrs = FileAttributes {
            permissions: Some(mode & 0o7777),
            ..Default::default()
        };
        sftp.set_metadata(remote_path, attrs)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))
    }

    pub async fn read_remote_text(
        &self,
        session_id: &str,
        remote_path: &str,
    ) -> SftpResult<String> {
        let sftp = self.get_session(session_id)?;
        let meta = sftp
            .metadata(remote_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;
        let size = meta.size.unwrap_or(0);
        if size > MAX_INLINE_EDIT_BYTES {
            return Err(SftpError::FileTooLarge {
                size,
                max: MAX_INLINE_EDIT_BYTES,
            });
        }
        let file = sftp
            .open(remote_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;
        let mut bytes = Vec::new();
        file.take(MAX_INLINE_EDIT_BYTES + 1)
            .read_to_end(&mut bytes)
            .await?;
        if bytes.len() as u64 > MAX_INLINE_EDIT_BYTES {
            return Err(SftpError::FileTooLarge {
                size: bytes.len() as u64,
                max: MAX_INLINE_EDIT_BYTES,
            });
        }
        String::from_utf8(bytes)
            .map_err(|_| SftpError::Protocol("This file is not valid UTF-8 text.".into()))
    }

    pub async fn write_remote_text(
        &self,
        session_id: &str,
        remote_path: &str,
        content: &str,
    ) -> SftpResult<()> {
        let sftp = self.get_session(session_id)?;
        let mut remote_file = sftp
            .open_with_flags(
                remote_path,
                OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE,
            )
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;
        remote_file.write_all(content.as_bytes()).await?;
        remote_file.flush().await?;
        Ok(())
    }

    pub fn cancel_transfer(&self, transfer_id: &str) -> bool {
        if let Some(tok) = self.transfers.get(transfer_id) {
            tok.cancel();
            true
        } else {
            false
        }
    }

    pub async fn upload_file<F>(
        &self,
        session_id: &str,
        local_path: &Path,
        remote_path: &str,
        on_progress: F,
    ) -> SftpResult<String>
    where
        F: FnMut(TransferProgress),
    {
        let name = local_path.file_name().unwrap_or_default().to_string_lossy();
        self.transfer_file(
            session_id,
            local_path,
            new_file_transfer(TransferDirection::Upload, &name, local_path, remote_path),
            false,
            on_progress,
        )
        .await
    }

    pub async fn download_file<F>(
        &self,
        session_id: &str,
        remote_path: &str,
        local_path: &Path,
        on_progress: F,
    ) -> SftpResult<String>
    where
        F: FnMut(TransferProgress),
    {
        let name = remote_path.rsplit('/').next().unwrap_or("file");
        self.transfer_file(
            session_id,
            local_path,
            new_file_transfer(TransferDirection::Download, name, local_path, remote_path),
            false,
            on_progress,
        )
        .await
    }

    /// Retries a file on its original SSH peer and paths, keeping its transfer ID.
    pub async fn retry_file<F>(
        &self,
        session_id: &str,
        transfer: TransferProgress,
        on_progress: F,
    ) -> SftpResult<String>
    where
        F: FnMut(TransferProgress),
    {
        if !matches!(transfer.status, TransferStatus::Failed) || transfer.retry_peer.is_none() {
            return Err(SftpError::Protocol(
                "This file transfer cannot be retried.".into(),
            ));
        }
        let local_path = PathBuf::from(&transfer.local_path);
        self.transfer_file(session_id, &local_path, transfer, true, on_progress)
            .await
    }

    async fn transfer_file(
        &self,
        session_id: &str,
        local_path: &Path,
        mut progress: TransferProgress,
        resume: bool,
        mut on_progress: impl FnMut(TransferProgress),
    ) -> SftpResult<String> {
        let (sftp, peer) = self
            .sessions
            .get(session_id)
            .map(|entry| entry.value().clone())
            .ok_or_else(|| SftpError::SessionNotFound(session_id.to_string()))?;
        if resume && progress.retry_peer.as_ref() != Some(&peer) {
            return Err(SftpError::Protocol(
                "Reconnect to the original SSH server and account to retry this transfer.".into(),
            ));
        }
        let remote_path = progress.remote_path.clone();
        let destination = match progress.direction {
            TransferDirection::Upload => FileDestination::Remote(peer.clone(), remote_path.clone()),
            TransferDirection::Download => FileDestination::Local(local_path.to_path_buf()),
        };
        if !self.file_destinations.insert(destination.clone()) {
            return Err(SftpError::Protocol(
                "A file transfer is already writing to this destination.".into(),
            ));
        }
        let transfer_id = progress.transfer_id.clone();
        let token = CancellationToken::new();
        self.transfers.insert(transfer_id.clone(), token.clone());
        let registration = FileTransferGuard {
            manager: self,
            transfer_id: transfer_id.clone(),
            destination,
        };

        progress.retry_peer = Some(peer);
        progress.status = TransferStatus::Running;
        progress.error = None;
        on_progress(progress.clone());

        let result = match progress.direction {
            TransferDirection::Upload => {
                upload_file_data(
                    &sftp,
                    local_path,
                    &remote_path,
                    resume,
                    &token,
                    &mut progress,
                    &mut on_progress,
                )
                .await
            }
            TransferDirection::Download => {
                download_file_data(
                    &sftp,
                    &remote_path,
                    local_path,
                    resume,
                    &token,
                    &mut progress,
                    &mut on_progress,
                )
                .await
            }
        };
        progress.status = match &result {
            Ok(()) => TransferStatus::Completed,
            Err(SftpError::Cancelled) => TransferStatus::Cancelled,
            Err(error) => {
                progress.error = Some(error.to_string());
                TransferStatus::Failed
            }
        };
        drop(registration);
        on_progress(progress);
        result.map(|()| transfer_id)
    }

    /// Streams a file directly from one remote SFTP host (`src_session_id`) to another
    /// (`dst_session_id`) in 64 KiB memory chunks without touching local disk.
    pub async fn transfer_remote_to_remote<F>(
        &self,
        src_session_id: &str,
        src_path: &str,
        dst_session_id: &str,
        dst_path: &str,
        mut on_progress: F,
    ) -> SftpResult<String>
    where
        F: FnMut(TransferProgress),
    {
        let src_sftp = self.get_session(src_session_id)?;
        let dst_sftp = self.get_session(dst_session_id)?;
        let transfer_id = Uuid::now_v7().to_string();
        let token = CancellationToken::new();
        self.transfers.insert(transfer_id.clone(), token.clone());

        let meta = src_sftp
            .metadata(src_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;
        let total_bytes = meta.size.unwrap_or(0);
        let file_name = src_path.rsplit('/').next().unwrap_or("file").to_string();

        let mut src_file = src_sftp
            .open(src_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;
        let mut dst_file = dst_sftp
            .create(dst_path)
            .await
            .map_err(|e| SftpError::Protocol(e.to_string()))?;

        let mut buf = vec![0u8; CHUNK_SIZE];
        let mut transferred = 0u64;

        let res: SftpResult<()> = async {
            loop {
                if token.is_cancelled() {
                    return Err(SftpError::Cancelled);
                }
                let n = src_file.read(&mut buf).await?;
                if n == 0 {
                    break;
                }
                dst_file.write_all(&buf[..n]).await?;
                transferred += n as u64;
                on_progress(TransferProgress {
                    transfer_id: transfer_id.clone(),
                    direction: TransferDirection::Upload,
                    file_name: file_name.clone(),
                    local_path: src_path.to_string(),
                    remote_path: dst_path.to_string(),
                    bytes_transferred: transferred,
                    total_bytes,
                    status: TransferStatus::Running,
                    error: None,
                    retry_peer: None,
                });
            }
            dst_file.flush().await?;
            Ok(())
        }
        .await;

        self.transfers.remove(&transfer_id);

        match res {
            Ok(()) => {
                on_progress(TransferProgress {
                    transfer_id: transfer_id.clone(),
                    direction: TransferDirection::Upload,
                    file_name,
                    local_path: src_path.to_string(),
                    remote_path: dst_path.to_string(),
                    bytes_transferred: transferred,
                    total_bytes,
                    status: TransferStatus::Completed,
                    error: None,
                    retry_peer: None,
                });
                Ok(transfer_id)
            }
            Err(SftpError::Cancelled) => {
                on_progress(TransferProgress {
                    transfer_id: transfer_id.clone(),
                    direction: TransferDirection::Upload,
                    file_name,
                    local_path: src_path.to_string(),
                    remote_path: dst_path.to_string(),
                    bytes_transferred: transferred,
                    total_bytes,
                    status: TransferStatus::Cancelled,
                    error: None,
                    retry_peer: None,
                });
                Err(SftpError::Cancelled)
            }
            Err(e) => {
                on_progress(TransferProgress {
                    transfer_id: transfer_id.clone(),
                    direction: TransferDirection::Upload,
                    file_name,
                    local_path: src_path.to_string(),
                    remote_path: dst_path.to_string(),
                    bytes_transferred: transferred,
                    total_bytes,
                    status: TransferStatus::Failed,
                    error: Some(e.to_string()),
                    retry_peer: None,
                });
                Err(e)
            }
        }
    }

    /// Recursively transfers a directory tree directly from one remote SFTP host to another.
    pub async fn transfer_remote_dir_to_remote<F>(
        &self,
        src_session_id: &str,
        src_dir: &str,
        dst_session_id: &str,
        dst_dir: &str,
        mut on_progress: F,
    ) -> SftpResult<usize>
    where
        F: FnMut(TransferProgress),
    {
        let mut queue = vec![(src_dir.to_string(), dst_dir.to_string())];
        let mut count = 0usize;
        while let Some((cur_src, cur_dst)) = queue.pop() {
            let _ = self.remote_mkdir(dst_session_id, &cur_dst).await;
            let (_, entries) = self.list_remote_dir(src_session_id, &cur_src).await?;
            for ent in entries {
                if ent.is_symlink {
                    continue;
                }
                let child_dst = if cur_dst == "/" {
                    format!("/{}", ent.name)
                } else {
                    format!("{}/{}", cur_dst.trim_end_matches('/'), ent.name)
                };
                if ent.is_dir {
                    queue.push((ent.path, child_dst));
                } else {
                    self.transfer_remote_to_remote(
                        src_session_id,
                        &ent.path,
                        dst_session_id,
                        &child_dst,
                        &mut on_progress,
                    )
                    .await?;
                    count += 1;
                }
            }
        }
        Ok(count)
    }
}

fn strip_surrounding_quotes(s: &str) -> &str {
    if s.len() >= 2
        && ((s.starts_with('"') && s.ends_with('"')) || (s.starts_with('\'') && s.ends_with('\'')))
    {
        &s[1..s.len() - 1]
    } else {
        s
    }
}

fn new_file_transfer(
    direction: TransferDirection,
    file_name: &str,
    local_path: &Path,
    remote_path: &str,
) -> TransferProgress {
    TransferProgress {
        transfer_id: Uuid::now_v7().to_string(),
        direction,
        file_name: file_name.to_owned(),
        local_path: local_path.to_string_lossy().into_owned(),
        remote_path: remote_path.to_owned(),
        bytes_transferred: 0,
        total_bytes: 0,
        status: TransferStatus::Running,
        error: None,
        retry_peer: None,
    }
}

async fn upload_file_data(
    sftp: &SftpSession,
    local_path: &Path,
    remote_path: &str,
    resume: bool,
    token: &CancellationToken,
    progress: &mut TransferProgress,
    on_progress: &mut impl FnMut(TransferProgress),
) -> SftpResult<()> {
    let mut source = tokio::fs::File::open(local_path).await?;
    let total = source.metadata().await?.len();
    let flags = if resume {
        match sftp.symlink_metadata(remote_path).await {
            Ok(attrs) if attrs.is_symlink() => return Err(partial_file_changed()),
            Ok(_) => OpenFlags::READ | OpenFlags::WRITE,
            Err(SftpProtocolError::Status(status))
                if status.status_code == StatusCode::NoSuchFile =>
            {
                OpenFlags::CREATE | OpenFlags::EXCLUDE | OpenFlags::WRITE
            }
            Err(error) => return Err(SftpError::Protocol(error.to_string())),
        }
    } else {
        OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE
    };
    let mut destination = sftp
        .open_with_flags(remote_path, flags)
        .await
        .map_err(|error| SftpError::Protocol(error.to_string()))?;
    let offset = if resume && flags.contains(OpenFlags::READ) {
        destination
            .metadata()
            .await
            .map_err(|error| SftpError::Protocol(error.to_string()))?
            .size
            .ok_or_else(partial_file_changed)?
    } else {
        0
    };
    if offset > total {
        return Err(partial_file_changed());
    }
    verify_partial_file(&mut source, &mut destination, offset, token).await?;
    progress.total_bytes = total;
    copy_file_data(
        &mut source,
        &mut destination,
        offset,
        token,
        progress,
        on_progress,
    )
    .await?;
    destination.close().await?;
    if progress.bytes_transferred != total {
        return Err(partial_file_changed());
    }
    Ok(())
}

async fn download_file_data(
    sftp: &SftpSession,
    remote_path: &str,
    local_path: &Path,
    resume: bool,
    token: &CancellationToken,
    progress: &mut TransferProgress,
    on_progress: &mut impl FnMut(TransferProgress),
) -> SftpResult<()> {
    if let Some(parent) = local_path.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    let mut source = sftp
        .open(remote_path)
        .await
        .map_err(|error| SftpError::Protocol(error.to_string()))?;
    let total = source
        .metadata()
        .await
        .map_err(|error| SftpError::Protocol(error.to_string()))?
        .size;
    let mut destination = if resume {
        let mut options = tokio::fs::OpenOptions::new();
        options.read(true).write(true);
        match tokio::fs::symlink_metadata(local_path).await {
            Ok(attrs) if !attrs.is_file() => return Err(partial_file_changed()),
            Ok(_) => {}
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
                options.create_new(true);
            }
            Err(error) => return Err(error.into()),
        }
        options.open(local_path).await?
    } else {
        tokio::fs::File::create(local_path).await?
    };
    let offset = if resume {
        destination.metadata().await?.len()
    } else {
        0
    };
    if total.is_some_and(|size| offset > size) {
        return Err(partial_file_changed());
    }
    verify_partial_file(&mut source, &mut destination, offset, token).await?;
    progress.total_bytes = total.unwrap_or_default();
    let result = copy_file_data(
        &mut source,
        &mut destination,
        offset,
        token,
        progress,
        on_progress,
    )
    .await;
    drop(destination);
    if !resume && matches!(result, Err(SftpError::Cancelled)) {
        let _ = tokio::fs::remove_file(local_path).await;
    }
    result?;
    if total.is_some_and(|size| size != progress.bytes_transferred) {
        return Err(partial_file_changed());
    }
    Ok(())
}

fn partial_file_changed() -> SftpError {
    SftpError::Protocol("The destination is not an intact prefix of the source. Start a new transfer to replace it.".into())
}

/// Check the actual on-disk prefix before writing any new bytes, and leave both handles at its end.
async fn verify_partial_file(
    source: &mut (impl AsyncRead + Unpin),
    destination: &mut (impl AsyncRead + Unpin),
    mut remaining: u64,
    token: &CancellationToken,
) -> SftpResult<()> {
    if remaining == 0 {
        return Ok(());
    }
    let mut original = vec![0; CHUNK_SIZE];
    let mut partial = vec![0; CHUNK_SIZE];
    while remaining > 0 {
        if token.is_cancelled() {
            return Err(SftpError::Cancelled);
        }
        let chunk = remaining.min(CHUNK_SIZE as u64) as usize;
        tokio::try_join!(
            source.read_exact(&mut original[..chunk]),
            destination.read_exact(&mut partial[..chunk])
        )?;
        if original[..chunk] != partial[..chunk] {
            return Err(partial_file_changed());
        }
        remaining -= chunk as u64;
    }
    Ok(())
}

async fn copy_file_data(
    source: &mut (impl AsyncRead + Unpin),
    destination: &mut (impl AsyncWrite + Unpin),
    offset: u64,
    token: &CancellationToken,
    progress: &mut TransferProgress,
    on_progress: &mut impl FnMut(TransferProgress),
) -> SftpResult<()> {
    progress.bytes_transferred = offset;
    on_progress(progress.clone());
    let mut buffer = vec![0; CHUNK_SIZE];
    loop {
        if token.is_cancelled() {
            return Err(SftpError::Cancelled);
        }
        let count = source.read(&mut buffer).await?;
        if count == 0 {
            break;
        }
        destination.write_all(&buffer[..count]).await?;
        progress.bytes_transferred += count as u64;
        on_progress(progress.clone());
    }
    destination.flush().await?;
    Ok(())
}

#[cfg(test)]
#[path = "resume_tests.rs"]
mod resume_tests;

fn default_desktop_root() -> PathBuf {
    dirs::home_dir().unwrap_or_else(|| PathBuf::from("."))
}

async fn list_local_dir_at(dir_path: PathBuf) -> SftpResult<(String, Vec<FileEntry>)> {
    let canonical = tokio::fs::canonicalize(&dir_path).await.unwrap_or(dir_path);
    let mut rd = tokio::fs::read_dir(&canonical).await?;
    let mut entries = Vec::new();

    while let Some(ent) = rd.next_entry().await? {
        let meta = match ent.metadata().await {
            Ok(m) => m,
            Err(_) => continue,
        };
        let ft = ent.file_type().await.ok();
        let modified_at = meta
            .modified()
            .ok()
            .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
            .map(|d| d.as_secs());

        #[cfg(unix)]
        let permissions = {
            use std::os::unix::fs::PermissionsExt;
            Some(meta.permissions().mode() & 0o7777)
        };
        #[cfg(not(unix))]
        let permissions = None;

        entries.push(FileEntry {
            name: ent.file_name().to_string_lossy().to_string(),
            path: ent.path().to_string_lossy().to_string(),
            is_dir: meta.is_dir(),
            is_symlink: ft.map(|f| f.is_symlink()).unwrap_or(false),
            size: meta.len(),
            modified_at,
            permissions,
        });
    }

    entries.sort_by(|a, b| {
        b.is_dir
            .cmp(&a.is_dir)
            .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
    });

    // Strip Windows verbatim prefix `\\?\` for clean display.
    let display_path = canonical
        .to_string_lossy()
        .strip_prefix(r"\\?\")
        .map(|s| s.to_string())
        .unwrap_or_else(|| canonical.to_string_lossy().to_string());

    Ok((display_path, entries))
}

fn normalize_local_dir_path_with_root(path: &str, local_root: &Path) -> PathBuf {
    let trimmed = strip_surrounding_quotes(path.trim()).trim();
    if trimmed.is_empty() || trimmed == "~" {
        return local_root.to_path_buf();
    }
    if let Some(rest) = trimmed
        .strip_prefix("~/")
        .or_else(|| trimmed.strip_prefix("~\\"))
    {
        let rest = rest.trim_start_matches(['/', '\\']);
        return if rest.is_empty() {
            local_root.to_path_buf()
        } else {
            local_root.join(rest)
        };
    }
    // Windows bare drive shorthand like "C:" -> "C:\\".
    let bytes = trimmed.as_bytes();
    if bytes.len() == 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':' {
        return PathBuf::from(format!("{trimmed}\\"));
    }
    PathBuf::from(trimmed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_local_quotes_tilde_and_drive() {
        assert_eq!(strip_surrounding_quotes(r#""C:\Users\me""#), r"C:\Users\me");
        assert_eq!(strip_surrounding_quotes("'/var/log'"), "/var/log");
        assert_eq!(strip_surrounding_quotes("/var/log"), "/var/log");

        let root = PathBuf::from("/data/user/0/app.sterm.ssh/files");
        assert_eq!(normalize_local_dir_path_with_root("", &root), root);
        assert_eq!(normalize_local_dir_path_with_root("  ~  ", &root), root);
        assert_eq!(
            normalize_local_dir_path_with_root("~/Documents", &root),
            root.join("Documents")
        );
        assert_eq!(
            normalize_local_dir_path_with_root(r"~\Downloads", &root),
            root.join("Downloads")
        );
        assert_eq!(
            normalize_local_dir_path_with_root("C:", &root),
            PathBuf::from(r"C:\")
        );
        assert_eq!(
            normalize_local_dir_path_with_root(r#" "C:\Temp" "#, &root),
            PathBuf::from(r"C:\Temp")
        );
    }
}
