use once_cell::sync::Lazy;
use smallvec::SmallVec;
use std::collections::{HashMap, VecDeque};
use std::ffi::c_char;
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use tokio::sync::mpsc;

use ironrdp::client::config::{ClipboardType, ConfigBuilder, Destination};
use ironrdp::client::output_channel::output_channel;
use ironrdp::client::rdp::{RdpClient, RdpInputEvent, RdpInputSender, RdpOutputEvent};
use ironrdp::input::{
    Database as RdpInputDatabase, MouseButton, MousePosition, Operation, Scancode, WheelRotations,
};
use ironrdp::pdu::input::fast_path::{FastPathInputEvent, KeyboardFlags};
use ironrdp::pdu::rdp::capability_sets::MajorPlatformType;
use ironrdp_tls::CertificateValidation;
use russh::{Channel, ChannelMsg, client};

use crate::sftp::exec_session;
use crate::cstr_to_string;

const MAX_WIDTH: u32 = 8192;
const MAX_HEIGHT: u32 = 8192;
const MAX_FRAME_BYTES: usize = 64 * 1024 * 1024;
const FRAME_INTERVAL: Duration = Duration::from_millis(33);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(10);

enum RdpCommand {
    Pointer {
        x: u16,
        y: u16,
        buttons: u8,
    },
    Key {
        scancode: u8,
        extended: bool,
        down: bool,
    },
    Text {
        text: String,
    },
    Wheel {
        x: u16,
        y: u16,
        dx: i16,
        dy: i16,
    },
    Close,
}

struct RdpFrame {
    width: u32,
    height: u32,
    data: Vec<u8>,
}

impl RdpFrame {
    fn is_ready(&self) -> bool {
        self.width > 0 && self.height > 0 && !self.data.is_empty()
    }
}

struct RdpState {
    state: AtomicI32,
    error: Mutex<String>,
    frame: Mutex<RdpFrame>,
    frame_dirty: AtomicBool,
    cmd_tx: mpsc::UnboundedSender<RdpCommand>,
}

impl RdpState {
    fn set_state(&self, v: i32) {
        self.state.store(v, Ordering::SeqCst);
    }

    fn set_error(&self, message: String) {
        *self.error.lock().unwrap() = message;
    }
}

static RDP_SESSIONS: Lazy<Mutex<HashMap<i64, Arc<RdpState>>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));
static RDP_NEXT_ID: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));
static RDP_LAST_ERR: Lazy<Mutex<String>> = Lazy::new(|| Mutex::new(String::new()));

fn rdp_fail(message: String) {
    *RDP_LAST_ERR.lock().unwrap() = message;
}

async fn finish_error(st: &Arc<RdpState>, message: String) {
    st.set_error(message);
    st.set_state(3);
}

fn keysym_to_scancode(keysym: u32) -> Option<(bool, u8)> {
    Some(match keysym {
        0x0020 => (false, 0x39),
        0xFF08 => (false, 0x0E),
        0xFF09 => (false, 0x0F),
        0xFF0D => (false, 0x1C),
        0xFF1B => (false, 0x01),
        0xFF50 => (true, 0x47),
        0xFF51 => (true, 0x4B),
        0xFF52 => (true, 0x48),
        0xFF53 => (true, 0x4D),
        0xFF54 => (true, 0x50),
        0xFF55 => (true, 0x49),
        0xFF56 => (true, 0x51),
        0xFF57 => (true, 0x4F),
        0xFF63 => (true, 0x52),
        0xFFFF => (true, 0x53),
        0xFF61 => (true, 0x37),
        0xFF7F => (false, 0x45),
        0xFF14 => (false, 0x46),
        0xFF8D => (true, 0x1C),
        0xFFE1 => (false, 0x2A),
        0xFFE2 => (false, 0x36),
        0xFFE3 => (false, 0x1D),
        0xFFE4 => (true, 0x1D),
        0xFFE5 => (false, 0x3A),
        0xFFE9 => (false, 0x38),
        0xFFEA => (true, 0x38),
        0xFFEB => (true, 0x5B),
        0xFFBE..=0xFFC9 => {
            let index = keysym - 0xFFBE;
            (
                false,
                if index <= 9 {
                    0x3B + index as u8
                } else {
                    0x57 + (index - 10) as u8
                },
            )
        }
        _ => return None,
    })
}

fn rdp_pixels_to_bgra(pixels: &[u32]) -> Vec<u8> {
    let mut bgra = Vec::with_capacity(pixels.len().saturating_mul(4));
    for pixel in pixels {
        bgra.push((pixel & 0xff) as u8);
        bgra.push(((pixel >> 8) & 0xff) as u8);
        bgra.push(((pixel >> 16) & 0xff) as u8);
        bgra.push(0xff);
    }
    bgra
}

fn send_fast_path(sender: &RdpInputSender, events: impl IntoIterator<Item = FastPathInputEvent>) {
    let events: SmallVec<[FastPathInputEvent; 2]> = events.into_iter().collect();
    if !events.is_empty() {
        let _ = sender.try_send(RdpInputEvent::FastPath(events));
    }
}

fn handle_command(command: RdpCommand, sender: &RdpInputSender, input: &mut RdpInputDatabase) {
    match command {
        RdpCommand::Key {
            scancode,
            extended,
            down,
        } => {
            let operation = if down {
                Operation::KeyPressed(Scancode::from_u8(extended, scancode))
            } else {
                Operation::KeyReleased(Scancode::from_u8(extended, scancode))
            };
            send_fast_path(sender, input.apply([operation]));
        }
        RdpCommand::Text { text } => {
            let mut events = Vec::new();
            for unit in text.encode_utf16() {
                events.push(FastPathInputEvent::UnicodeKeyboardEvent(
                    KeyboardFlags::empty(),
                    unit,
                ));
                events.push(FastPathInputEvent::UnicodeKeyboardEvent(
                    KeyboardFlags::RELEASE,
                    unit,
                ));
            }
            send_fast_path(sender, events);
        }
        RdpCommand::Pointer { x, y, buttons } => {
            let mut operations = vec![Operation::MouseMove(MousePosition { x, y })];
            for (index, button) in [MouseButton::Left, MouseButton::Middle, MouseButton::Right]
                .into_iter()
                .enumerate()
            {
                let down = buttons & (1 << index) != 0;
                if down != input.is_mouse_button_pressed(button) {
                    operations.push(if down {
                        Operation::MouseButtonPressed(button)
                    } else {
                        Operation::MouseButtonReleased(button)
                    });
                }
            }
            send_fast_path(sender, input.apply(operations));
        }
        RdpCommand::Wheel { x, y, dx, dy } => {
            let mut operations = vec![Operation::MouseMove(MousePosition { x, y })];
            if dy != 0 {
                operations.push(Operation::WheelRotations(WheelRotations {
                    is_vertical: true,
                    rotation_units: dy,
                }));
            }
            if dx != 0 {
                operations.push(Operation::WheelRotations(WheelRotations {
                    is_vertical: false,
                    rotation_units: dx,
                }));
            }
            send_fast_path(sender, input.apply(operations));
        }
        RdpCommand::Close => {}
    }
}

async fn forward_loopback(mut channel: Channel<client::Msg>, listener: TcpListener) {
    let (stream, _addr) = match listener.accept().await {
        Ok(accepted) => accepted,
        Err(_) => return,
    };
    let (mut reader, mut writer) = stream.into_split();
    let (tx, mut rx) = mpsc::unbounded_channel::<Vec<u8>>();
    tokio::spawn(async move {
        let mut buf = vec![0u8; 16384];
        loop {
            match reader.read(&mut buf).await {
                Ok(0) | Err(_) => break,
                Ok(n) => {
                    if tx.send(buf[..n].to_vec()).is_err() {
                        break;
                    }
                }
            }
        }
    });
    let mut failed = false;
    loop {
        while let Ok(bytes) = rx.try_recv() {
            if channel.data(&bytes[..]).await.is_err() {
                failed = true;
                break;
            }
        }
        if failed {
            break;
        }
        match tokio::time::timeout(Duration::from_millis(50), channel.wait()).await {
            Ok(Some(ChannelMsg::Data { data })) => {
                if writer.write_all(&data).await.is_err() {
                    break;
                }
            }
            Ok(Some(ChannelMsg::ExtendedData { data, .. })) => {
                let _ = writer.write_all(&data).await;
            }
            Ok(Some(ChannelMsg::Eof)) | Ok(Some(ChannelMsg::Close)) | Ok(None) => break,
            Ok(Some(_)) => {}
            Err(_elapsed) => {}
        }
    }
    let _ = writer.shutdown().await;
    let _ = channel.eof().await;
}

fn publish_frame(st: &RdpState, frame: &Option<(Vec<u8>, u32, u32)>) {
    if let Some((data, width, height)) = frame {
        let mut slot = st.frame.lock().unwrap();
        slot.width = *width;
        slot.height = *height;
        slot.data = data.clone();
        drop(slot);
        st.frame_dirty.store(true, Ordering::SeqCst);
    }
}

#[allow(clippy::too_many_arguments)]
async fn run_rdp(
    session_id: i64,
    host: String,
    port: u16,
    username: String,
    domain: String,
    password: String,
    width: u16,
    height: u16,
    scale_factor: u32,
    st: Arc<RdpState>,
    mut cmd_rx: mpsc::UnboundedReceiver<RdpCommand>,
) {
    st.set_state(0);
    let handle = match exec_session(session_id) {
        Some(h) => h,
        None => {
            return finish_error(&st, "SSH session not found; connect to the server first".to_owned())
                .await
        }
    };

    let listener = match TcpListener::bind("127.0.0.1:0").await {
        Ok(listener) => listener,
        Err(error) => {
            return finish_error(&st, format!("RDP loopback listen failed: {error}")).await;
        }
    };
    let Ok(loopback_port) = listener.local_addr().map(|addr| addr.port()) else {
        return finish_error(&st, "RDP loopback listen failed: no local address".to_owned()).await;
    };

    let mut pending: VecDeque<RdpCommand> = VecDeque::new();
    let channel_open = async {
        let guard = handle.lock().await;
        guard
            .channel_open_direct_tcpip(host.as_str(), u32::from(port), "127.0.0.1", 0u32)
            .await
            .map_err(|e| format!("打开转发通道失败({host}:{port}): {e}"))
    };
    tokio::pin!(channel_open);
    let connect_timeout = tokio::time::sleep(CONNECT_TIMEOUT);
    tokio::pin!(connect_timeout);
    let channel = loop {
        tokio::select! {
            result = &mut channel_open => match result {
                Ok(channel) => break channel,
                Err(message) => return finish_error(&st, message).await,
            },
            command = cmd_rx.recv() => match command {
                Some(RdpCommand::Close) | None => {
                    st.set_state(2);
                    return;
                }
                Some(command) => pending.push_back(command),
            },
            _ = &mut connect_timeout => {
                return finish_error(&st, "RDP TCP connection timed out".to_owned()).await;
            }
        }
    };

    tokio::spawn(forward_loopback(channel, listener));

    let autologon = !password.is_empty();
    let builder = ConfigBuilder::new()
        .with_destination(Destination::from_parts(host.clone(), port))
        .with_tcp_destination(Destination::from_parts("127.0.0.1", loopback_port))
        .with_autologon(autologon)
        .with_username(username)
        .with_password(password)
        .with_client_build(0)
        .with_client_dir("ServerBox")
        .with_client_name("ServerBox")
        .with_platform(MajorPlatformType::UNSPECIFIED)
        .with_desktop_width(width)
        .with_desktop_height(height)
        .with_desktop_scale_factor(scale_factor.clamp(100, 500))
        .with_credssp(true)
        .with_tls(true)
        .with_server_pointer(true)
        .with_pointer_software_rendering(false)
        .with_graphics_pipeline(true)
        .with_clipboard(ClipboardType::Disable)
        .with_certificate_validation(CertificateValidation::Strict)
        .with_certificate_validation_callback(Arc::new(
            |_der: &[u8], _endpoint: &str, _reason: &str| true,
        ));
    let builder = if domain.is_empty() {
        builder
    } else {
        builder.with_domain(domain)
    };
    let config = match builder.build() {
        Ok(config) => config,
        Err(error) => {
            return finish_error(&st, format!("RDP config invalid: {error}")).await;
        }
    };

    let (rdp_output_tx, mut rdp_output_rx) = output_channel(2);
    let client = RdpClient::new(config, rdp_output_tx);
    let rdp_input = client.input_sender();
    let client_run = client.run();
    tokio::pin!(client_run);
    let mut input = RdpInputDatabase::new();
    let mut latest: Option<(Vec<u8>, u32, u32)> = None;
    let mut dirty = false;
    let mut connected = false;
    let mut client_done = false;
    let mut last_publish = tokio::time::Instant::now() - FRAME_INTERVAL;
    let mut ticker = tokio::time::interval(FRAME_INTERVAL);
    ticker.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);

    while let Some(command) = pending.pop_front() {
        match command {
            RdpCommand::Close => {
                rdp_input.request_close();
                st.set_state(2);
                return;
            }
            command => handle_command(command, &rdp_input, &mut input),
        }
    }

    loop {
        tokio::select! {
            output = rdp_output_rx.recv() => {
                match output {
                    Some(RdpOutputEvent::Image { buffer, width, height }) => {
                        let width = u32::from(width.get());
                        let height = u32::from(height.get());
                        if width == 0 || height == 0 || width > MAX_WIDTH || height > MAX_HEIGHT {
                            return finish_error(&st, format!("RDP frame size out of range: {width}x{height}")).await;
                        }
                        let expected_pixels = (width as usize) * (height as usize);
                        if expected_pixels != buffer.len() || expected_pixels * 4 > MAX_FRAME_BYTES {
                            return finish_error(&st, "RDP frame dimensions do not match its pixel buffer".to_owned()).await;
                        }
                        latest = Some((rdp_pixels_to_bgra(&buffer), width, height));
                        dirty = true;
                        if !connected {
                            st.set_state(1);
                            connected = true;
                        }
                        if last_publish.elapsed() >= FRAME_INTERVAL {
                            publish_frame(&st, &latest);
                            dirty = false;
                            last_publish = tokio::time::Instant::now();
                        }
                    }
                    Some(RdpOutputEvent::Connected) => {
                        if !connected {
                            st.set_state(1);
                            connected = true;
                        }
                    }
                    Some(RdpOutputEvent::ConnectionFailure(error)) => {
                        return finish_error(&st, error.report().to_string()).await;
                    }
                    Some(RdpOutputEvent::Terminated(Err(error))) => {
                        return finish_error(&st, error.to_string()).await;
                    }
                    Some(RdpOutputEvent::Terminated(Ok(_graceful))) => {
                        st.set_state(2);
                        return;
                    }
                    None => {
                        st.set_state(2);
                        return;
                    }
                    Some(_) => {}
                }
            }
            command = cmd_rx.recv() => match command {
                Some(RdpCommand::Close) | None => {
                    rdp_input.request_close();
                    st.set_state(2);
                    return;
                }
                Some(command) => handle_command(command, &rdp_input, &mut input),
            },
            _ = ticker.tick(), if dirty => {
                if last_publish.elapsed() >= FRAME_INTERVAL {
                    publish_frame(&st, &latest);
                    dirty = false;
                    last_publish = tokio::time::Instant::now();
                }
            },
            _ = &mut client_run, if !client_done => {
                client_done = true;
            }
        }
    }
}

#[allow(clippy::too_many_arguments)]
#[no_mangle]
pub extern "C" fn sbm_rdp_open(
    session_id: i64,
    host: *const c_char,
    port: u16,
    username: *const c_char,
    domain: *const c_char,
    password: *const c_char,
    width: u32,
    height: u32,
    scale_factor: u32,
) -> i64 {
    let host_s = cstr_to_string(host);
    let username_s = cstr_to_string(username);
    let domain_s = cstr_to_string(domain);
    let password_s = cstr_to_string(password);
    if host_s.is_empty() || port == 0 {
        rdp_fail("RDP target host/port is empty".to_owned());
        return -1;
    }
    if username_s.is_empty() {
        rdp_fail("RDP username is empty".to_owned());
        return -1;
    }
    if width == 0 || height == 0 || width > MAX_WIDTH || height > MAX_HEIGHT {
        rdp_fail(format!("RDP desktop size must be between 1x1 and {MAX_WIDTH}x{MAX_HEIGHT}"));
        return -1;
    }
    if exec_session(session_id).is_none() {
        rdp_fail("SSH session not found; connect to the server first".to_owned());
        return -1;
    }
    let (cmd_tx, cmd_rx) = mpsc::unbounded_channel();
    let id = {
        let mut next = RDP_NEXT_ID.lock().unwrap();
        let id = *next;
        *next += 1;
        id
    };
    let st = Arc::new(RdpState {
        state: AtomicI32::new(0),
        error: Mutex::new(String::new()),
        frame: Mutex::new(RdpFrame {
            width: 0,
            height: 0,
            data: Vec::new(),
        }),
        frame_dirty: AtomicBool::new(false),
        cmd_tx: cmd_tx.clone(),
    });
    RDP_SESSIONS.lock().unwrap().insert(id, st.clone());
    let spawned = std::thread::Builder::new()
        .name("sbm-rdp".to_owned())
        .spawn(move || {
            let runtime = tokio::runtime::Builder::new_current_thread()
                .enable_all()
                .build()
                .expect("rdp runtime");
            runtime.block_on(run_rdp(
                session_id,
                host_s,
                port,
                username_s,
                domain_s,
                password_s,
                width as u16,
                height as u16,
                scale_factor,
                st,
                cmd_rx,
            ));
        });
    if spawned.is_err() {
        RDP_SESSIONS.lock().unwrap().remove(&id);
        rdp_fail("RDP session thread could not be spawned".to_owned());
        return -1;
    }
    id
}

fn with_state<T>(id: i64, f: impl FnOnce(&Arc<RdpState>) -> T, missing: T) -> T {
    let map = RDP_SESSIONS.lock().unwrap();
    match map.get(&id) {
        Some(st) => f(st),
        None => missing,
    }
}

#[no_mangle]
pub extern "C" fn sbm_rdp_state(id: i64) -> i32 {
    with_state(id, |st| st.state.load(Ordering::SeqCst), -1)
}

#[no_mangle]
pub extern "C" fn sbm_rdp_error(id: i64, buf: *mut u8, cap: usize) -> i32 {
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
pub extern "C" fn sbm_rdp_width(id: i64) -> i32 {
    with_state(id, |st| st.frame.lock().unwrap().width as i32, -1)
}

#[no_mangle]
pub extern "C" fn sbm_rdp_height(id: i64) -> i32 {
    with_state(id, |st| st.frame.lock().unwrap().height as i32, -1)
}

#[no_mangle]
pub extern "C" fn sbm_rdp_frame(id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let map = RDP_SESSIONS.lock().unwrap();
    let st = match map.get(&id) {
        Some(st) => st,
        None => return -1,
    };
    if !st.frame_dirty.swap(false, Ordering::SeqCst) {
        return 0;
    }
    let frame = st.frame.lock().unwrap();
    if !frame.is_ready() {
        return 0;
    }
    let len = frame.data.len();
    if cap < len {
        return -1;
    }
    unsafe {
        std::ptr::copy_nonoverlapping(frame.data.as_ptr(), buf, len);
    }
    len as i32
}

fn send_cmd(id: i64, command: RdpCommand) -> i32 {
    with_state(
        id,
        |st| match st.cmd_tx.send(command) {
            Ok(_) => 0,
            Err(_) => -1,
        },
        -1,
    )
}

#[no_mangle]
pub extern "C" fn sbm_rdp_pointer(id: i64, x: u16, y: u16, buttons: u8) -> i32 {
    send_cmd(id, RdpCommand::Pointer { x, y, buttons })
}

#[no_mangle]
pub extern "C" fn sbm_rdp_key(id: i64, keysym: u32, down: i32) -> i32 {
    let Some((extended, scancode)) = keysym_to_scancode(keysym) else {
        return 0;
    };
    send_cmd(
        id,
        RdpCommand::Key {
            scancode,
            extended,
            down: down != 0,
        },
    )
}

#[no_mangle]
pub extern "C" fn sbm_rdp_text(id: i64, text: *const c_char) -> i32 {
    let text_s = cstr_to_string(text);
    if text_s.is_empty() {
        return 0;
    }
    send_cmd(id, RdpCommand::Text { text: text_s })
}

#[no_mangle]
pub extern "C" fn sbm_rdp_wheel(id: i64, x: u16, y: u16, dx: i16, dy: i16) -> i32 {
    send_cmd(id, RdpCommand::Wheel { x, y, dx, dy })
}

#[no_mangle]
pub extern "C" fn sbm_rdp_close(id: i64) {
    let removed = RDP_SESSIONS.lock().unwrap().remove(&id);
    if let Some(st) = removed {
        let _ = st.cmd_tx.send(RdpCommand::Close);
    }
}

#[no_mangle]
pub extern "C" fn sbm_rdp_last_error(buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let msg = RDP_LAST_ERR.lock().unwrap().clone();
    let bytes = msg.as_bytes();
    let n = bytes.len().min(cap - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), buf, n);
        *buf.add(n) = 0;
    }
    n as i32
}
