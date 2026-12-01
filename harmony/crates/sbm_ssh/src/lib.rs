use once_cell::sync::Lazy;
use russh::client::{self, Handle};
use russh::{ChannelMsg, Disconnect};
use std::collections::HashMap;
use std::ffi::{c_char, CStr, CString};
use std::future::Future;
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::{Arc, Mutex};
use tokio::sync::mpsc;

struct Session {
    state: Arc<AtomicI32>,
    last_error: Arc<Mutex<String>>,
    buffer: Arc<Mutex<Vec<u8>>>,
    write_tx: mpsc::UnboundedSender<Vec<u8>>,
    resize_tx: mpsc::UnboundedSender<(u32, u32)>,
    close_tx: mpsc::UnboundedSender<()>,
}

mod forward;
mod rdp;
mod sftp;
mod vnc;

pub(crate) static RUNTIME: Lazy<tokio::runtime::Runtime> = Lazy::new(|| {
    tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .worker_threads(2)
        .build()
        .expect("tokio runtime")
});

static SESSIONS: Lazy<Mutex<HashMap<i64, Session>>> = Lazy::new(|| Mutex::new(HashMap::new()));
static NEXT_ID: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));

pub(crate) struct ClientHandler;

impl client::Handler for ClientHandler {
    type Error = russh::Error;

    async fn check_server_key(
        &mut self,
        _server_public_key: &russh::keys::PublicKey,
    ) -> Result<bool, Self::Error> {
        Ok(true)
    }

    fn server_channel_open_forwarded_tcpip(
        &mut self,
        channel: russh::Channel<russh::client::Msg>,
        _connected_address: &str,
        connected_port: u32,
        _originator_address: &str,
        _originator_port: u32,
        _session: &mut client::Session,
    ) -> impl Future<Output = Result<(), Self::Error>> + Send {
        RUNTIME.spawn(forward::bridge_forwarded_tcpip(channel, connected_port));
        async { Ok(()) }
    }
}

fn set_state(state: &Arc<AtomicI32>, v: i32) {
    state.store(v, Ordering::SeqCst);
}

pub(crate) fn client_config() -> Arc<client::Config> {
    let mut config = client::Config::default();
    config.keepalive_interval = Some(std::time::Duration::from_secs(30));
    config.keepalive_max = 3;
    Arc::new(config)
}

pub(crate) enum AuthMethod {
    Password(String),
    Key { pem: String, passphrase: String },
}

pub(crate) fn parse_credential(raw: &str) -> AuthMethod {
    if let Some(rest) = raw.strip_prefix("@SBMKEY@") {
        let (pem, pass) = match rest.split_once("@SBMPASS@") {
            Some((p, s)) => (p, s),
            None => (rest, ""),
        };
        return AuthMethod::Key {
            pem: pem.trim().to_string(),
            passphrase: pass.to_string(),
        };
    }
    AuthMethod::Password(raw.to_string())
}

pub(crate) async fn authenticate(
    handle: &mut Handle<ClientHandler>,
    user: &str,
    method: &AuthMethod,
) -> Result<(), String> {
    match method {
        AuthMethod::Password(pwd) => match handle.authenticate_password(user, pwd.as_str()).await {
            Ok(client::AuthResult::Success) => Ok(()),
            Ok(_) => Err("认证失败：用户名或密码错误".to_string()),
            Err(e) => Err(format!("认证异常: {e}")),
        },
        AuthMethod::Key { pem, passphrase } => {
            if pem.is_empty() {
                return Err("私钥内容为空".to_string());
            }
            let key = russh::keys::decode_secret_key(
                pem.as_str(),
                if passphrase.is_empty() {
                    None
                } else {
                    Some(passphrase.as_str())
                },
            )
            .map_err(|e| format!("私钥解析失败（格式或口令错误）: {e}"))?;
            let key = russh::keys::PrivateKeyWithHashAlg::new(
                Arc::new(key),
                Some(russh::keys::HashAlg::Sha256),
            );
            match handle.authenticate_publickey(user, key).await {
                Ok(client::AuthResult::Success) => Ok(()),
                Ok(_) => Err("认证失败：公钥未被服务器接受".to_string()),
                Err(e) => Err(format!("认证异常: {e}")),
            }
        }
    }
}

pub(crate) fn cstr_to_string(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(ptr) }.to_string_lossy().into_owned()
}

async fn run_session(
    host: String,
    port: u16,
    user: String,
    password: String,
    cols: u32,
    rows: u32,
    state: Arc<AtomicI32>,
    last_error: Arc<Mutex<String>>,
    buffer: Arc<Mutex<Vec<u8>>>,
    mut write_rx: mpsc::UnboundedReceiver<Vec<u8>>,
    mut resize_rx: mpsc::UnboundedReceiver<(u32, u32)>,
    mut close_rx: mpsc::UnboundedReceiver<()>,
) {
    set_state(&state, 1);
    let config = client_config();
    let connect = client::connect(config, (host.as_str(), port), ClientHandler).await;
    let mut handle: Handle<ClientHandler> = match connect {
        Ok(h) => h,
        Err(e) => {
            *last_error.lock().unwrap() = format!("TCP/handshake 失败: {e}");
            set_state(&state, 6);
            return;
        }
    };
    set_state(&state, 2);

    set_state(&state, 3);
    let method = parse_credential(&password);
    if let Err(msg) = authenticate(&mut handle, &user, &method).await {
        *last_error.lock().unwrap() = msg;
        set_state(&state, 6);
        return;
    }

    let mut channel = match handle.channel_open_session().await {
        Ok(c) => c,
        Err(e) => {
            *last_error.lock().unwrap() = format!("打开会话通道失败: {e}");
            set_state(&state, 6);
            return;
        }
    };
    let empty_modes: &[(russh::Pty, u32)] = &[];
    if let Err(e) = channel
        .request_pty(true, "xterm-256color", cols, rows, 0, 0, empty_modes)
        .await
    {
        *last_error.lock().unwrap() = format!("申请 PTY 失败: {e}");
        set_state(&state, 6);
        return;
    }
    if let Err(e) = channel.request_shell(true).await {
        *last_error.lock().unwrap() = format!("申请 Shell 失败: {e}");
        set_state(&state, 6);
        return;
    }
    set_state(&state, 4);

    let mut running = true;
    while running {
        let mut write_failed = false;
        while let Ok(bytes) = write_rx.try_recv() {
            if let Err(e) = channel.data(&bytes[..]).await {
                *last_error.lock().unwrap() = format!("写入失败: {e}");
                set_state(&state, 6);
                write_failed = true;
                break;
            }
        }
        if write_failed {
            break;
        }
        while let Ok((c, r)) = resize_rx.try_recv() {
            let _ = channel.window_change(c, r, 0, 0).await;
        }
        if close_rx.try_recv().is_ok() {
            let _ = handle.disconnect(Disconnect::ByApplication, "", "en").await;
            set_state(&state, 5);
            break;
        }

        match tokio::time::timeout(std::time::Duration::from_millis(50), channel.wait()).await {
            Ok(Some(ChannelMsg::Data { data })) => {
                let mut buf = buffer.lock().unwrap();
                buf.extend_from_slice(&data);
                if buf.len() > 4 * 1024 * 1024 {
                    let drop_len = buf.len() - 4 * 1024 * 1024;
                    buf.drain(0..drop_len);
                }
            }
            Ok(Some(ChannelMsg::ExtendedData { data, .. })) => {
                let mut buf = buffer.lock().unwrap();
                buf.extend_from_slice(&data);
            }
            Ok(Some(ChannelMsg::ExitStatus { .. })) | Ok(Some(ChannelMsg::Eof))
            | Ok(Some(ChannelMsg::Close)) => {
                set_state(&state, 5);
                running = false;
            }
            Ok(None) => {
                set_state(&state, 5);
                running = false;
            }
            Ok(Some(_)) => {}
            Err(_elapsed) => {
            }
        }
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_connect(
    host: *const c_char,
    port: u16,
    user: *const c_char,
    password: *const c_char,
    cols: u32,
    rows: u32,
) -> i64 {
    let host_s = cstr_to_string(host);
    let user_s = cstr_to_string(user);
    let pwd_s = cstr_to_string(password);
    if host_s.is_empty() || user_s.is_empty() || port == 0 {
        return -1;
    }
    let id = {
        let mut next = NEXT_ID.lock().unwrap();
        let id = *next;
        *next += 1;
        id
    };
    let state = Arc::new(AtomicI32::new(0));
    let last_error = Arc::new(Mutex::new(String::new()));
    let buffer = Arc::new(Mutex::new(Vec::new()));
    let (write_tx, write_rx) = mpsc::unbounded_channel();
    let (resize_tx, resize_rx) = mpsc::unbounded_channel();
    let (close_tx, close_rx) = mpsc::unbounded_channel();

    SESSIONS.lock().unwrap().insert(
        id,
        Session {
            state: state.clone(),
            last_error: last_error.clone(),
            buffer: buffer.clone(),
            write_tx,
            resize_tx,
            close_tx,
        },
    );

    RUNTIME.spawn(run_session(
        host_s,
        port,
        user_s,
        pwd_s,
        cols.max(20),
        rows.max(5),
        state,
        last_error,
        buffer,
        write_rx,
        resize_rx,
        close_rx,
    ));
    id
}

#[no_mangle]
pub extern "C" fn sbm_ssh_write(id: i64, data: *const u8, len: usize) -> i32 {
    if data.is_null() || len == 0 {
        return -1;
    }
    let bytes = unsafe { std::slice::from_raw_parts(data, len) }.to_vec();
    let map = SESSIONS.lock().unwrap();
    match map.get(&id) {
        Some(s) => match s.write_tx.send(bytes) {
            Ok(_) => 0,
            Err(_) => -1,
        },
        None => -1,
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_read(id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let map = SESSIONS.lock().unwrap();
    if let Some(s) = map.get(&id) {
        let mut queue = s.buffer.lock().unwrap();
        let n = queue.len().min(cap);
        if n > 0 {
            unsafe {
                std::ptr::copy_nonoverlapping(queue.as_ptr(), buf, n);
            }
            queue.drain(0..n);
        }
        return n as i32;
    }
    0
}

#[no_mangle]
pub extern "C" fn sbm_ssh_resize(id: i64, cols: u32, rows: u32) -> i32 {
    let map = SESSIONS.lock().unwrap();
    match map.get(&id) {
        Some(s) => match s.resize_tx.send((cols.max(20), rows.max(5))) {
            Ok(_) => 0,
            Err(_) => -1,
        },
        None => -1,
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_state(id: i64) -> i32 {
    let map = SESSIONS.lock().unwrap();
    match map.get(&id) {
        Some(s) => s.state.load(Ordering::SeqCst),
        None => 6,
    }
}

#[no_mangle]
pub extern "C" fn sbm_ssh_last_error(id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let map = SESSIONS.lock().unwrap();
    let msg = match map.get(&id) {
        Some(s) => s.last_error.lock().unwrap().clone(),
        None => "会话不存在".to_string(),
    };
    let cmsg = CString::new(msg).unwrap_or_default();
    let bytes = cmsg.to_bytes();
    let n = bytes.len().min(cap - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), buf, n);
        *buf.add(n) = 0;
    }
    n as i32
}

#[no_mangle]
pub extern "C" fn sbm_ssh_close(id: i64) {
    let mut map = SESSIONS.lock().unwrap();
    if let Some(s) = map.remove(&id) {
        let _ = s.close_tx.send(());
        set_state(&s.state, 5);
    }
}
