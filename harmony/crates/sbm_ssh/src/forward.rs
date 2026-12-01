use once_cell::sync::Lazy;
use std::collections::HashMap;
use std::ffi::c_char;
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio::sync::mpsc;

use crate::sftp::{exec_session, ExecHandle};
use crate::{cstr_to_string, RUNTIME};

const SOCKS5_HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(10);

static LAST_ERR: Lazy<Mutex<String>> = Lazy::new(|| Mutex::new(String::new()));

pub(crate) static REMOTE_BINDINGS: Lazy<Mutex<HashMap<u32, (String, u16)>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));

struct FwdState {
    state: AtomicI32,
    error: Mutex<String>,
}

impl FwdState {
    fn set(&self, v: i32) {
        self.state.store(v, Ordering::SeqCst);
    }

    fn set_error(&self, message: String) {
        *self.error.lock().unwrap() = message;
        self.state.store(3, Ordering::SeqCst);
    }
}

struct FwdEntry {
    st: Arc<FwdState>,
    stop_tx: mpsc::UnboundedSender<()>,
    session_id: i64,
}

static FORWARDS: Lazy<Mutex<HashMap<i64, FwdEntry>>> = Lazy::new(|| Mutex::new(HashMap::new()));
static FWD_NEXT_ID: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));

pub(crate) fn session_closed(session_id: i64) {
    let entries = FORWARDS.lock().unwrap();
    for entry in entries.values() {
        if entry.session_id == session_id {
            let _ = entry.stop_tx.send(());
        }
    }
}

pub(crate) async fn pump(
    channel: russh::Channel<russh::client::Msg>,
    stream: impl AsyncRead + AsyncWrite + Unpin,
) {
    let mut chan = channel.into_stream();
    let mut tcp = stream;
    let _ = tokio::io::copy_bidirectional(&mut chan, &mut tcp).await;
}

pub(crate) async fn bridge_forwarded_tcpip(
    channel: russh::Channel<russh::client::Msg>,
    connected_port: u32,
) {
    let target = REMOTE_BINDINGS
        .lock()
        .unwrap()
        .get(&connected_port)
        .cloned();
    match target {
        Some((host, port)) => {
            let stream = tokio::net::TcpStream::connect((host.as_str(), port)).await;
            match stream {
                Ok(stream) => pump(channel, stream).await,
                Err(_) => {
                    let _ = channel.close().await;
                }
            }
        }
        None => {
            let _ = channel.close().await;
        }
    }
}

async fn run_local(
    handle: ExecHandle,
    local_host: String,
    local_port: u16,
    remote_host: String,
    remote_port: u16,
    st: Arc<FwdState>,
    mut stop_rx: mpsc::UnboundedReceiver<()>,
) {
    let listener = match tokio::net::TcpListener::bind((local_host.as_str(), local_port)).await {
        Ok(listener) => listener,
        Err(e) => {
            st.set_error(format!("listen {local_host}:{local_port} failed: {e}"));
            return;
        }
    };
    st.set(1);
    loop {
        tokio::select! {
            _ = stop_rx.recv() => {
                st.set(2);
                return;
            }
            accepted = listener.accept() => match accepted {
                Ok((stream, _)) => {
                    let handle = handle.clone();
                    let host = remote_host.clone();
                    RUNTIME.spawn(async move {
                        let channel = {
                            let guard = handle.lock().await;
                            guard
                                .channel_open_direct_tcpip(host.as_str(), u32::from(remote_port), "127.0.0.1", 0u32)
                                .await
                        };
                        if let Ok(channel) = channel {
                            pump(channel, stream).await;
                        }
                    });
                }
                Err(_) => {}
            }
        }
    }
}

async fn run_remote(
    handle: ExecHandle,
    remote_host: String,
    remote_port: u16,
    local_host: String,
    local_port: u16,
    st: Arc<FwdState>,
    mut stop_rx: mpsc::UnboundedReceiver<()>,
) {
    let request = async {
        let mut guard = handle.lock().await;
        guard
            .tcpip_forward(remote_host.as_str(), u32::from(remote_port))
            .await
    };
    tokio::pin!(request);
    tokio::select! {
        result = &mut request => match result {
            Ok(_bound_port) => {
                REMOTE_BINDINGS
                    .lock()
                    .unwrap()
                    .insert(u32::from(remote_port), (local_host, local_port));
                st.set(1);
                stop_rx.recv().await;
                let cancel = async {
                    let guard = handle.lock().await;
                    guard
                        .cancel_tcpip_forward(remote_host.as_str(), u32::from(remote_port))
                        .await
                };
                let _ = cancel.await;
                REMOTE_BINDINGS.lock().unwrap().remove(&u32::from(remote_port));
                st.set(2);
            }
            Err(e) => {
                st.set_error(format!(
                    "remote forward refused ({remote_host}:{remote_port}): {e}"
                ));
            }
        },
        _ = stop_rx.recv() => {
            st.set(2);
        }
    }
}

async fn socks5_handshake<S: AsyncRead + AsyncWrite + Unpin>(
    stream: &mut S,
) -> Option<(String, u16)> {
    let mut head = [0u8; 2];
    stream.read_exact(&mut head).await.ok()?;
    if head[0] != 0x05 {
        return None;
    }
    let mut methods = vec![0u8; head[1] as usize];
    stream.read_exact(&mut methods).await.ok()?;
    if !methods.contains(&0x00) {
        return None;
    }
    stream.write_all(&[0x05, 0x00]).await.ok()?;
    let mut req = [0u8; 4];
    stream.read_exact(&mut req).await.ok()?;
    if req[0] != 0x05 {
        return None;
    }
    let reply_fail = [0x05u8, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0];
    let reply_ok = [0x05u8, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0];
    if req[1] != 0x01 {
        let _ = stream.write_all(&reply_fail).await;
        return None;
    }
    let host = match req[3] {
        0x01 => {
            let mut octets = [0u8; 4];
            stream.read_exact(&mut octets).await.ok()?;
            octets
                .iter()
                .map(|b| b.to_string())
                .collect::<Vec<String>>()
                .join(".")
        }
        0x03 => {
            let mut len = [0u8; 1];
            stream.read_exact(&mut len).await.ok()?;
            let mut name = vec![0u8; len[0] as usize];
            stream.read_exact(&mut name).await.ok()?;
            String::from_utf8(name).ok()?
        }
        0x04 => {
            let mut octets = [0u8; 16];
            stream.read_exact(&mut octets).await.ok()?;
            std::net::Ipv6Addr::from(octets).to_string()
        }
        _ => {
            let _ = stream.write_all(&reply_fail).await;
            return None;
        }
    };
    let mut port_bytes = [0u8; 2];
    stream.read_exact(&mut port_bytes).await.ok()?;
    let port = u16::from_be_bytes(port_bytes);
    if port == 0 {
        let _ = stream.write_all(&reply_fail).await;
        return None;
    }
    stream.write_all(&reply_ok).await.ok()?;
    Some((host, port))
}

async fn run_dynamic(
    handle: ExecHandle,
    local_host: String,
    local_port: u16,
    st: Arc<FwdState>,
    mut stop_rx: mpsc::UnboundedReceiver<()>,
) {
    let listener = match tokio::net::TcpListener::bind((local_host.as_str(), local_port)).await {
        Ok(listener) => listener,
        Err(e) => {
            st.set_error(format!("listen {local_host}:{local_port} failed: {e}"));
            return;
        }
    };
    st.set(1);
    loop {
        tokio::select! {
            _ = stop_rx.recv() => {
                st.set(2);
                return;
            }
            accepted = listener.accept() => match accepted {
                Ok((mut stream, _)) => {
                    let handle = handle.clone();
                    RUNTIME.spawn(async move {
                        let target = tokio::time::timeout(
                            SOCKS5_HANDSHAKE_TIMEOUT,
                            socks5_handshake(&mut stream),
                        )
                        .await;
                        let target = match target {
                            Ok(Some(target)) => target,
                            _ => return,
                        };
                        let (host, port) = target;
                        let channel = {
                            let guard = handle.lock().await;
                            guard
                                .channel_open_direct_tcpip(host.as_str(), u32::from(port), "127.0.0.1", 0u32)
                                .await
                        };
                        if let Ok(channel) = channel {
                            pump(channel, stream).await;
                        }
                    });
                }
                Err(_) => {}
            }
        }
    }
}

#[no_mangle]
pub extern "C" fn sbm_fwd_start(
    session_id: i64,
    kind: i32,
    local_host: *const c_char,
    local_port: u16,
    remote_host: *const c_char,
    remote_port: u16,
) -> i64 {
    let mut local_host_s = cstr_to_string(local_host);
    let remote_host_s = cstr_to_string(remote_host);
    if !(0..=2).contains(&kind) {
        *LAST_ERR.lock().unwrap() = "unknown forward kind".to_owned();
        return -1;
    }
    if local_port == 0 {
        *LAST_ERR.lock().unwrap() = "local port is empty".to_owned();
        return -1;
    }
    if kind != 2 && remote_port == 0 {
        *LAST_ERR.lock().unwrap() = "remote port is empty".to_owned();
        return -1;
    }
    if kind == 0 && remote_host_s.is_empty() {
        *LAST_ERR.lock().unwrap() = "remote host is empty".to_owned();
        return -1;
    }
    let handle = match exec_session(session_id) {
        Some(handle) => handle,
        None => {
            *LAST_ERR.lock().unwrap() =
                "SSH session not found; connect to the server first".to_owned();
            return -1;
        }
    };
    if local_host_s.is_empty() {
        local_host_s = "127.0.0.1".to_owned();
    }
    let id = {
        let mut next = FWD_NEXT_ID.lock().unwrap();
        let id = *next;
        *next += 1;
        id
    };
    let (stop_tx, stop_rx) = mpsc::unbounded_channel::<()>();
    let st = Arc::new(FwdState {
        state: AtomicI32::new(0),
        error: Mutex::new(String::new()),
    });
    FORWARDS.lock().unwrap().insert(
        id,
        FwdEntry {
            st: st.clone(),
            stop_tx,
            session_id,
        },
    );
    match kind {
        0 => RUNTIME.spawn(run_local(
            handle,
            local_host_s,
            local_port,
            remote_host_s,
            remote_port,
            st,
            stop_rx,
        )),
        1 => RUNTIME.spawn(run_remote(
            handle,
            remote_host_s,
            remote_port,
            local_host_s,
            local_port,
            st,
            stop_rx,
        )),
        _ => RUNTIME.spawn(run_dynamic(handle, local_host_s, local_port, st, stop_rx)),
    };
    id
}

fn with_state<T>(id: i64, f: impl FnOnce(&FwdState) -> T, missing: T) -> T {
    let map = FORWARDS.lock().unwrap();
    match map.get(&id) {
        Some(entry) => f(&entry.st),
        None => missing,
    }
}

#[no_mangle]
pub extern "C" fn sbm_fwd_state(id: i64) -> i32 {
    with_state(id, |st| st.state.load(Ordering::SeqCst), -1)
}

#[no_mangle]
pub extern "C" fn sbm_fwd_error(id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let msg = with_state(id, |st| st.error.lock().unwrap().clone(), String::new());
    let bytes = msg.as_bytes();
    let n = bytes.len().min(cap - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), buf, n);
        *buf.add(n) = 0;
    }
    n as i32
}

#[no_mangle]
pub extern "C" fn sbm_fwd_stop(id: i64) {
    let map = FORWARDS.lock().unwrap();
    if let Some(entry) = map.get(&id) {
        let _ = entry.stop_tx.send(());
    }
}

#[no_mangle]
pub extern "C" fn sbm_fwd_last_error(buf: *mut u8, cap: usize) -> i32 {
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
