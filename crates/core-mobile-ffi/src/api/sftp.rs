use std::path::PathBuf;
use std::sync::Arc;

use crate::{
    error::{MobileErrorDto, MobileResult},
    frb_generated::StreamSink,
    mobile_verifier::{FrbEventSink, MobileEventSink},
    runtime::MobileRuntime,
    types::{
        DirectoryListingDto, SftpHandleDto, TransferDirectionDto, TransferProgressDto,
        TransferStatusDto,
    },
};

pub async fn open_sftp_for_host(host_id: String) -> MobileResult<SftpHandleDto> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move { rt_task.open_sftp_for_host(&host_id).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

pub async fn open_sftp_for_session(session_id: String) -> MobileResult<SftpHandleDto> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move { rt_task.open_sftp_on_session(&session_id).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

pub async fn close_sftp(sftp_id: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let rt_task = Arc::clone(&rt);
    rt.tokio_rt
        .spawn(async move { rt_task.close_sftp_handle(&sftp_id).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))?
}

pub async fn list_remote_dir(sftp_id: String, path: String) -> MobileResult<DirectoryListingDto> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    let (resolved_path, entries) = rt
        .tokio_rt
        .spawn(async move { sftp.list_remote_dir(&session_id, &path).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(DirectoryListingDto {
        resolved_path,
        entries: entries.into_iter().map(Into::into).collect(),
    })
}

pub async fn list_local_dir(path: String) -> MobileResult<DirectoryListingDto> {
    let rt = MobileRuntime::global()?;
    let sftp = Arc::clone(&rt.sftp);
    let (resolved_path, entries) = rt
        .tokio_rt
        .spawn(async move { sftp.list_local_dir_from_root(&path).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(DirectoryListingDto {
        resolved_path,
        entries: entries.into_iter().map(Into::into).collect(),
    })
}

pub fn download_file(
    sftp_id: String,
    remote_path: String,
    local_path: String,
    progress_sink: StreamSink<TransferProgressDto>,
) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let sink: Arc<dyn MobileEventSink<TransferProgressDto>> = Arc::new(FrbEventSink(progress_sink));
    let sink_err = Arc::clone(&sink);
    let rt_task = Arc::clone(&rt);

    rt.tokio_rt.spawn(async move {
        let file_name = remote_path.rsplit('/').next().unwrap_or("file").to_string();
        if let Err(err) = rt_task
            .download_sftp_file(&sftp_id, &remote_path, &PathBuf::from(&local_path), sink)
            .await
        {
            let _ = sink_err.emit(TransferProgressDto {
                transfer_id: String::new(),
                direction: TransferDirectionDto::Download,
                file_name,
                local_path,
                remote_path,
                bytes_transferred: 0,
                total_bytes: 0,
                status: if err.kind == crate::error::MobileErrorKind::SftpCancelled {
                    TransferStatusDto::Cancelled
                } else {
                    TransferStatusDto::Failed
                },
                error: Some(err.message),
            });
        }
    });
    Ok(())
}

pub fn upload_file(
    sftp_id: String,
    local_path: String,
    remote_path: String,
    progress_sink: StreamSink<TransferProgressDto>,
) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let sink: Arc<dyn MobileEventSink<TransferProgressDto>> = Arc::new(FrbEventSink(progress_sink));
    let sink_err = Arc::clone(&sink);
    let rt_task = Arc::clone(&rt);

    rt.tokio_rt.spawn(async move {
        let local_buf = PathBuf::from(&local_path);
        let file_name = local_buf
            .file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .to_string();
        if let Err(err) = rt_task
            .upload_sftp_file(&sftp_id, &local_buf, &remote_path, sink)
            .await
        {
            let _ = sink_err.emit(TransferProgressDto {
                transfer_id: String::new(),
                direction: TransferDirectionDto::Upload,
                file_name,
                local_path,
                remote_path,
                bytes_transferred: 0,
                total_bytes: 0,
                status: if err.kind == crate::error::MobileErrorKind::SftpCancelled {
                    TransferStatusDto::Cancelled
                } else {
                    TransferStatusDto::Failed
                },
                error: Some(err.message),
            });
        }
    });
    Ok(())
}

pub fn cancel_transfer(transfer_id: String) -> MobileResult<bool> {
    let rt = MobileRuntime::global()?;
    Ok(rt.sftp.cancel_transfer(&transfer_id))
}

pub async fn read_remote_text(sftp_id: String, remote_path: String) -> MobileResult<String> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    let content = rt
        .tokio_rt
        .spawn(async move { sftp.read_remote_text(&session_id, &remote_path).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(content)
}

pub async fn write_remote_text(
    sftp_id: String,
    remote_path: String,
    content: String,
) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    rt.tokio_rt
        .spawn(async move {
            sftp.write_remote_text(&session_id, &remote_path, &content)
                .await
        })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

pub async fn mkdir(sftp_id: String, remote_path: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    rt.tokio_rt
        .spawn(async move { sftp.remote_mkdir(&session_id, &remote_path).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

pub async fn rename(sftp_id: String, old_path: String, new_path: String) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    rt.tokio_rt
        .spawn(async move { sftp.remote_rename(&session_id, &old_path, &new_path).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

pub async fn delete_entry(sftp_id: String, remote_path: String, is_dir: bool) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    rt.tokio_rt
        .spawn(async move { sftp.remote_delete(&session_id, &remote_path, is_dir).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}

pub async fn chmod(sftp_id: String, remote_path: String, mode: u32) -> MobileResult<()> {
    let rt = MobileRuntime::global()?;
    let session_id = rt.sftp_session_id(&sftp_id)?;
    let sftp = Arc::clone(&rt.sftp);
    rt.tokio_rt
        .spawn(async move { sftp.remote_chmod(&session_id, &remote_path, mode).await })
        .await
        .map_err(|e| MobileErrorDto::internal(e.to_string()))??;
    Ok(())
}
