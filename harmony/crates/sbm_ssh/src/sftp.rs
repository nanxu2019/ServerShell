use once_cell::sync::Lazy;
use russh::ChannelMsg;
use russh_sftp::client::SftpSession;
use std::collections::HashMap;
use std::ffi::c_char;
use std::sync::Arc;
use std::sync::Mutex;
use tokio::io::AsyncWriteExt;
use tokio::sync::Mutex as AsyncMutex;

use crate::{authenticate, cstr_to_string, parse_credential, ClientHandler, RUNTIME};

const MAX_PREVIEW_BYTES: u64 = 512 * 1024;

static RESULT: Lazy<Mutex<Vec<u8>>> = Lazy::new(|| Mutex::new(Vec::new()));
static LAST_ERR: Lazy<Mutex<String>> = Lazy::new(|| Mutex::new(String::new()));

pub(crate) type ExecHandle = Arc<AsyncMutex<russh::client::Handle<ClientHandler>>>;
pub(crate) static EXEC_SESSIONS: Lazy<Mutex<HashMap<i64, ExecHandle>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));
static EXEC_NEXT_ID: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));

pub(crate) fn exec_session(id: i64) -> Option<ExecHandle> {
    EXEC_SESSIONS.lock().unwrap().get(&id).cloned()
}

#[no_mangle]
pub extern "C" fn sbm_ssh_session_open(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
) -> i64 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let run = async {
        let config = crate::client_config();
        let mut handle = russh::client::connect(config, (host_s.as_str(), port), ClientHandler)
            .await
            .map_err(|e| format!("连接失败({host_s}:{port}): {e}"))?;
        authenticate(&mut handle, &user_s, &parse_credential(&pwd_s)).await?;
        Ok::<_, String>(handle)
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(handle)) => {
            let id = {
                let mut next = EXEC_NEXT_ID.lock().unwrap();
                let id = *next;
                *next += 1;
                id
            };
            EXEC_SESSIONS
                .lock()
                .unwrap()
                .insert(id, Arc::new(AsyncMutex::new(handle)));
            id
        }
        Ok(Err(e)) => {
            *LAST_ERR.lock().unwrap() = e;
            -1
        }
        Err(_) => {
            *LAST_ERR.lock().unwrap() = "会话创建内部异常（已拦截）".to_string();
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_session_exec(id: i64, command: *const c_char) -> i32 {
    let cmd_s = cstr_to_string(command);
    let handle = match exec_session(id) {
        Some(h) => h,
        None => return fail("会话不存在或已关闭".to_string()),
    };
    let run = async move {
        let guard = handle.lock().await;
        let mut channel = guard
            .channel_open_session()
            .await
            .map_err(|e| format!("打开通道失败: {e}"))?;
        channel
            .exec(true, cmd_s.as_bytes())
            .await
            .map_err(|e| format!("执行命令失败: {e}"))?;
        let mut out: Vec<u8> = Vec::new();
        loop {
            match channel.wait().await {
                Some(ChannelMsg::Data { data }) => out.extend_from_slice(&data),
                Some(ChannelMsg::Eof) | Some(ChannelMsg::Close) | None => break,
                _ => {}
            }
            if out.len() > 256 * 1024 {
                break;
            }
        }
        Ok::<Vec<u8>, String>(out)
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| RUNTIME.block_on(run)));
    match outcome {
        Ok(Ok(bytes)) => {
            set_result(bytes);
            0
        }
        Ok(Err(e)) => fail(e),
        Err(_) => fail("会话执行内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_session_close(id: i64) {
    crate::forward::session_closed(id);
    EXEC_SESSIONS.lock().unwrap().remove(&id);
}

struct AsyncReq {
    state: std::sync::atomic::AtomicI32,
    value: std::sync::atomic::AtomicI64,
    error: Mutex<String>,
    data: Mutex<Vec<u8>>,
}

static ASYNC_REQS: Lazy<Mutex<HashMap<i64, Arc<AsyncReq>>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));
static ASYNC_NEXT: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));

fn new_req() -> (i64, Arc<AsyncReq>) {
    let id = {
        let mut next = ASYNC_NEXT.lock().unwrap();
        let id = *next;
        *next += 1;
        id
    };
    let req = Arc::new(AsyncReq {
        state: std::sync::atomic::AtomicI32::new(0),
        value: std::sync::atomic::AtomicI64::new(-1),
        error: Mutex::new(String::new()),
        data: Mutex::new(Vec::new()),
    });
    ASYNC_REQS.lock().unwrap().insert(id, req.clone());
    (id, req)
}

#[no_mangle]
pub extern "C" fn sbm_ssh_open_async(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
) -> i64 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let (req_id, req) = new_req();
    RUNTIME.spawn(async move {
        let config = crate::client_config();
        let res = async {
            let mut handle = russh::client::connect(config, (host_s.as_str(), port), ClientHandler)
                .await
                .map_err(|e| format!("连接失败({host_s}:{port}): {e}"))?;
            authenticate(&mut handle, &user_s, &parse_credential(&pwd_s)).await?;
            Ok::<_, String>(handle)
        }
        .await;
        match res {
            Ok(handle) => {
                let sid = {
                    let mut next = EXEC_NEXT_ID.lock().unwrap();
                    let id = *next;
                    *next += 1;
                    id
                };
                EXEC_SESSIONS
                    .lock()
                    .unwrap()
                    .insert(sid, Arc::new(AsyncMutex::new(handle)));
                req.value.store(sid, std::sync::atomic::Ordering::SeqCst);
                req.state.store(1, std::sync::atomic::Ordering::SeqCst);
            }
            Err(e) => {
                *req.error.lock().unwrap() = e;
                req.state.store(-1, std::sync::atomic::Ordering::SeqCst);
            }
        }
    });
    req_id
}

#[no_mangle]
pub extern "C" fn sbm_ssh_async_state(req_id: i64) -> i32 {
    match ASYNC_REQS.lock().unwrap().get(&req_id) {
        Some(r) => r.state.load(std::sync::atomic::Ordering::SeqCst),
        None => -1,
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_async_sid(req_id: i64) -> i64 {
    match ASYNC_REQS.lock().unwrap().get(&req_id) {
        Some(r) => r.value.load(std::sync::atomic::Ordering::SeqCst),
        None => -1,
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_async_error(req_id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let msg = match ASYNC_REQS.lock().unwrap().get(&req_id) {
        Some(r) => r.error.lock().unwrap().clone(),
        None => "请求不存在".to_string(),
    };
    let bytes = msg.as_bytes();
    let n = bytes.len().min(cap - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), buf, n);
        *buf.add(n) = 0;
    }
    n as i32
}

#[no_mangle]
pub extern "C" fn sbm_ssh_exec_async(session_id: i64, command: *const c_char) -> i64 {
    let cmd_s = cstr_to_string(command);
    let (req_id, req) = new_req();
    let handle_opt = EXEC_SESSIONS.lock().unwrap().get(&session_id).cloned();
    let handle = match handle_opt {
        Some(h) => h,
        None => {
            *req.error.lock().unwrap() = "会话不存在".to_string();
            req.state.store(-1, std::sync::atomic::Ordering::SeqCst);
            return req_id;
        }
    };
    RUNTIME.spawn(async move {
        let run = async {
            let guard = handle.lock().await;
            let mut channel = guard
                .channel_open_session()
                .await
                .map_err(|e| format!("打开通道失败: {e}"))?;
            channel
                .exec(true, cmd_s.as_bytes())
                .await
                .map_err(|e| format!("执行命令失败: {e}"))?;
            let mut out: Vec<u8> = Vec::new();
            loop {
                match channel.wait().await {
                    Some(ChannelMsg::Data { data }) => out.extend_from_slice(&data),
                    Some(ChannelMsg::Eof) | Some(ChannelMsg::Close) | None => break,
                    _ => {}
                }
                if out.len() > 256 * 1024 {
                    break;
                }
            }
            Ok::<Vec<u8>, String>(out)
        }
        .await;
        match run {
            Ok(bytes) => {
                *req.data.lock().unwrap() = bytes;
                req.state.store(1, std::sync::atomic::Ordering::SeqCst);
            }
            Err(e) => {
                *req.error.lock().unwrap() = e;
                req.state.store(-1, std::sync::atomic::Ordering::SeqCst);
            }
        }
    });
    req_id
}

#[no_mangle]
pub extern "C" fn sbm_ssh_async_result(req_id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let data = match ASYNC_REQS.lock().unwrap().get(&req_id) {
        Some(r) => r.data.lock().unwrap().clone(),
        None => Vec::new(),
    };
    let n = data.len().min(cap);
    unsafe {
        std::ptr::copy_nonoverlapping(data.as_ptr(), buf, n);
    }
    n as i32
}

fn session_handle(id: i64) -> Option<ExecHandle> {
    EXEC_SESSIONS.lock().unwrap().get(&id).cloned()
}

async fn open_sftp_on(handle: &russh::client::Handle<ClientHandler>) -> Result<SftpSession, String> {
    let channel = handle
        .channel_open_session()
        .await
        .map_err(|e| format!("打开通道失败: {e}"))?;
    channel
        .request_subsystem(true, "sftp")
        .await
        .map_err(|e| format!("请求 SFTP 子系统失败: {e}"))?;
    SftpSession::new(channel.into_stream())
        .await
        .map_err(|e| format!("SFTP 协商失败: {e}"))
}

#[no_mangle]
pub extern "C" fn sbm_sftp_list_s(session_id: i64, path: *const c_char) -> i32 {
    let path_s = cstr_to_string(path);
    let dir = if path_s.is_empty() { ".".to_string() } else { path_s };
    let handle = match session_handle(session_id) {
        Some(h) => h,
        None => return fail("会话不存在或已关闭".to_string()),
    };
    let run = async move {
        let guard = handle.lock().await;
        let sftp = open_sftp_on(&guard).await?;
        let entries = sftp
            .read_dir(dir.as_str())
            .await
            .map_err(|e| format!("列目录失败: {e}"))?;
        let mut json = String::from("[");
        let mut first = true;
        for entry in entries {
            let meta = entry.metadata();
            let mtime = meta.mtime.map(|t: u32| t as u64).unwrap_or(0);
            let mode = meta.permissions.unwrap_or(0);
            if !first {
                json.push(',');
            }
            first = false;
            json.push_str(&format!(
                "{{\"name\":\"{}\",\"dir\":{},\"size\":{},\"mtime\":{},\"mode\":{}}}",
                json_escape(&entry.file_name()),
                meta.is_dir(),
                meta.size.unwrap_or(0),
                mtime,
                mode
            ));
        }
        json.push(']');
        Ok::<String, String>(json)
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(json)) => {
            set_result(json.into_bytes());
            0
        }
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_read_s(session_id: i64, path: *const c_char) -> i32 {
    let path_s = cstr_to_string(path);
    let handle = match session_handle(session_id) {
        Some(h) => h,
        None => return fail("会话不存在或已关闭".to_string()),
    };
    let run = async move {
        let guard = handle.lock().await;
        let sftp = open_sftp_on(&guard).await?;
        let meta = sftp
            .metadata(path_s.as_str())
            .await
            .map_err(|e| format!("读取元数据失败: {e}"))?;
        if let Some(size) = meta.size {
            if size > MAX_PREVIEW_BYTES {
                return Err(format!("文件过大（{} KB），仅支持 512KB 内预览", size / 1024));
            }
        }
        sftp.read(path_s.as_str())
            .await
            .map_err(|e| format!("读取失败: {e}"))
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(bytes)) => {
            set_result(bytes);
            0
        }
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_remove_s(session_id: i64, path: *const c_char, is_dir: i32) -> i32 {
    let path_s = cstr_to_string(path);
    let handle = match session_handle(session_id) {
        Some(h) => h,
        None => return fail("会话不存在或已关闭".to_string()),
    };
    let run = async move {
        let guard = handle.lock().await;
        let sftp = open_sftp_on(&guard).await?;
        if is_dir != 0 {
            sftp.remove_dir(path_s.as_str())
                .await
                .map_err(|e| format!("删除目录失败: {e}"))
        } else {
            sftp.remove_file(path_s.as_str())
                .await
                .map_err(|e| format!("删除失败: {e}"))
        }
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(_)) => 0,
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_mkdir_s(session_id: i64, path: *const c_char) -> i32 {
    let path_s = cstr_to_string(path);
    let handle = match session_handle(session_id) {
        Some(h) => h,
        None => return fail("会话不存在或已关闭".to_string()),
    };
    let run = async move {
        let guard = handle.lock().await;
        let sftp = open_sftp_on(&guard).await?;
        sftp.create_dir(path_s.as_str())
            .await
            .map_err(|e| format!("新建目录失败: {e}"))
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(_)) => 0,
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

fn set_result(bytes: Vec<u8>) {
    *RESULT.lock().unwrap() = bytes;
}

fn fail(msg: String) -> i32 {
    *LAST_ERR.lock().unwrap() = msg;
    -1
}

fn block<F, T>(fut: F) -> Result<T, String>
where
    F: std::future::Future<Output = Result<T, String>>,
{
    RUNTIME.block_on(async {
        match tokio::time::timeout(std::time::Duration::from_secs(15), fut).await {
            Ok(r) => r,
            Err(_) => Err("操作超时（15s）".to_string()),
        }
    })
}

async fn connect_sftp(
    host: &str,
    port: u16,
    user: &str,
    password: &str,
) -> Result<(russh::client::Handle<ClientHandler>, SftpSession), String> {
    let config = crate::client_config();
    let mut handle = russh::client::connect(config, (host, port), ClientHandler)
        .await
        .map_err(|e| format!("连接失败({host}:{port}): {e}"))?;
    authenticate(&mut handle, user, &parse_credential(password)).await?;
    let channel = handle
        .channel_open_session()
        .await
        .map_err(|e| format!("打开通道失败: {e}"))?;
    channel
        .request_subsystem(true, "sftp")
        .await
        .map_err(|e| format!("请求 SFTP 子系统失败: {e}"))?;
    let sftp = SftpSession::new(channel.into_stream())
        .await
        .map_err(|e| format!("SFTP 协商失败: {e}"))?;
    Ok((handle, sftp))
}

fn json_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 4);
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push(' '),
            c => out.push(c),
        }
    }
    out
}

#[no_mangle]
pub extern "C" fn sbm_sftp_list(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    path: *const c_char,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let path_s = cstr_to_string(path);
    let dir = if path_s.is_empty() { ".".to_string() } else { path_s };

    let run = async {
        let (_handle, sftp) = connect_sftp(&host_s, port, &user_s, &pwd_s).await?;
        let entries = sftp
            .read_dir(dir.as_str())
            .await
            .map_err(|e| format!("列目录失败: {e}"))?;
        let mut json = String::from("[");
        let mut first = true;
        for entry in entries {
            let meta = entry.metadata();
            let is_dir = meta.is_dir();
            let size = meta.size.unwrap_or(0);
            let mtime = meta
                .mtime
                .map(|t: u32| t as u64)
                .unwrap_or(0);
            let mode = meta.permissions.unwrap_or(0);
            if !first {
                json.push(',');
            }
            first = false;
            json.push_str(&format!(
                "{{\"name\":\"{}\",\"dir\":{},\"size\":{},\"mtime\":{},\"mode\":{}}}",
                json_escape(&entry.file_name()),
                is_dir,
                size,
                mtime,
                mode
            ));
        }
        json.push(']');
        Ok::<String, String>(json)
    };

    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(json)) => {
            set_result(json.into_bytes());
            0
        }
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_read(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    path: *const c_char,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let path_s = cstr_to_string(path);
    let run = async {
        let (_handle, sftp) = connect_sftp(&host_s, port, &user_s, &pwd_s).await?;
        let meta = sftp
            .metadata(path_s.as_str())
            .await
            .map_err(|e| format!("读取元数据失败: {e}"))?;
        if let Some(size) = meta.size {
            if size > MAX_PREVIEW_BYTES {
                return Err(format!("文件过大（{} KB），仅支持 512KB 内预览", size / 1024));
            }
        }
        let data = sftp
            .read(path_s.as_str())
            .await
            .map_err(|e| format!("读取失败: {e}"))?;
        Ok::<Vec<u8>, String>(data)
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| RUNTIME.block_on(run)));
    match outcome {
        Ok(Ok(bytes)) => {
            set_result(bytes);
            0
        }
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截，未崩溃）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_exec(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    command: *const c_char,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let cmd_s = cstr_to_string(command);
    let run = async {
        let config = crate::client_config();
        let mut handle = russh::client::connect(config, (host_s.as_str(), port), ClientHandler)
            .await
            .map_err(|e| format!("连接失败({host_s}:{port}): {e}"))?;
        authenticate(&mut handle, &user_s, &parse_credential(&pwd_s)).await?;
        let mut channel = handle
            .channel_open_session()
            .await
            .map_err(|e| format!("打开通道失败: {e}"))?;
        channel
            .exec(true, cmd_s.as_bytes())
            .await
            .map_err(|e| format!("执行命令失败: {e}"))?;
        let mut out: Vec<u8> = Vec::new();
        loop {
            match channel.wait().await {
                Some(ChannelMsg::Data { data }) => out.extend_from_slice(&data),
                Some(ChannelMsg::Eof) | Some(ChannelMsg::Close) | None => break,
                Some(ChannelMsg::ExitStatus { .. }) => {}
                _ => {}
            }
            if out.len() > 256 * 1024 {
                break;
            }
        }
        Ok::<Vec<u8>, String>(out)
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| RUNTIME.block_on(run)));
    match outcome {
        Ok(Ok(bytes)) => {
            set_result(bytes);
            0
        }
        Ok(Err(e)) => fail(e),
        Err(_) => fail("命令执行内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_remove(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    path: *const c_char,
    is_dir: i32,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let path_s = cstr_to_string(path);
    let run = async {
        let (_handle, sftp) = connect_sftp(&host_s, port, &user_s, &pwd_s).await?;
        let res = if is_dir != 0 {
            sftp.remove_dir(path_s.as_str()).await
        } else {
            sftp.remove_file(path_s.as_str()).await
        };
        res.map_err(|e| format!("删除失败: {e}"))
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(_)) => 0,
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_mkdir(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    path: *const c_char,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let path_s = cstr_to_string(path);
    let run = async {
        let (_handle, sftp) = connect_sftp(&host_s, port, &user_s, &pwd_s).await?;
        sftp.create_dir(path_s.as_str())
            .await
            .map_err(|e| format!("新建目录失败: {e}"))
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(_)) => 0,
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_write(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    path: *const c_char,
    data: *const u8,
    len: usize,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let path_s = cstr_to_string(path);
    let bytes: Vec<u8> = if data.is_null() || len == 0 {
        Vec::new()
    } else {
        unsafe { std::slice::from_raw_parts(data, len).to_vec() }
    };
    let run = async {
        let (_handle, sftp) = connect_sftp(&host_s, port, &user_s, &pwd_s).await?;
        let mut file = sftp
            .create(path_s.as_str())
            .await
            .map_err(|e| format!("打开写入文件失败: {e}"))?;
        if !bytes.is_empty() {
            file.write_all(&bytes)
                .await
                .map_err(|e| format!("写入失败: {e}"))?;
        }
        file.close()
            .await
            .map_err(|e| format!("关闭文件失败: {e}"))?;
        Ok::<(), String>(())
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(_)) => 0,
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_rename(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    old_path: *const c_char,
    new_path: *const c_char,
) -> i32 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    let old_s = cstr_to_string(old_path);
    let new_s = cstr_to_string(new_path);
    let run = async {
        let (_handle, sftp) = connect_sftp(&host_s, port, &user_s, &pwd_s).await?;
        sftp.rename(old_s.as_str(), new_s.as_str())
            .await
            .map_err(|e| format!("重命名失败: {e}"))
    };
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| block(run)));
    match outcome {
        Ok(Ok(_)) => 0,
        Ok(Err(e)) => fail(e),
        Err(_) => fail("SFTP 内部异常（已拦截）".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn sbm_sftp_result(buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let data = RESULT.lock().unwrap();
    let n = data.len().min(cap);
    unsafe {
        std::ptr::copy_nonoverlapping(data.as_ptr(), buf, n);
    }
    n as i32
}

#[no_mangle]
pub extern "C" fn sbm_sftp_last_error(buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let msg = LAST_ERR.lock().unwrap().clone();
    let bytes = msg.as_bytes();
    let n = bytes.len().min(cap - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), buf, n);
        *buf.add(n) = 0;
    }
    n as i32
}

#[cfg(test)]
mod tests {
    use super::block;

    #[test]
    fn block_builds_timeout_inside_runtime() {
        let result = block(async { Ok::<i32, String>(42) });
        assert_eq!(result, Ok(42));
    }
}
