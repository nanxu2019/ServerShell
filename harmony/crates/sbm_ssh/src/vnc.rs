use once_cell::sync::Lazy;
use std::collections::{HashMap, VecDeque};
use std::ffi::c_char;
use std::io::Cursor;
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::sync::mpsc;
use vnc::{
    ClientKeyEvent, ClientMouseEvent, PixelFormat, Rect, VncConnector, VncEncoding, VncEvent,
    X11Event,
};

use crate::sftp::exec_session;
use crate::{cstr_to_string, RUNTIME};

const MAX_WIDTH: u32 = 8192;
const MAX_HEIGHT: u32 = 8192;
const MAX_FRAME_BYTES: usize = 64 * 1024 * 1024;
const FRAME_INTERVAL: Duration = Duration::from_millis(33);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(10);
const HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(15);
const BRIDGE_BUFFER: usize = 1 << 20;

const VNC_SECURITY_UNIMPLEMENTED: &str =
    "Security type apart from Vnc Auth has not been implemented";

enum VncCommand {
    Pointer { x: u16, y: u16, buttons: u8 },
    Key { keycode: u32, down: bool },
    Text { text: String },
    Wheel { x: u16, y: u16, dx: i16, dy: i16 },
    Refresh,
    Close,
}

#[derive(Default)]
struct Framebuffer {
    width: u32,
    height: u32,
    data: Vec<u8>,
}

impl Framebuffer {
    fn is_ready(&self) -> bool {
        self.width > 0 && self.height > 0 && !self.data.is_empty()
    }

    fn resize(&mut self, width: u32, height: u32) -> Result<(), String> {
        if width == 0 || height == 0 || width > MAX_WIDTH || height > MAX_HEIGHT {
            return Err(format!("invalid resolution: {width}x{height}"));
        }
        let len = (width as usize)
            .checked_mul(height as usize)
            .and_then(|pixels| pixels.checked_mul(4))
            .ok_or_else(|| "framebuffer size overflows memory limits".to_owned())?;
        if len > MAX_FRAME_BYTES {
            return Err("framebuffer exceeds size limit".to_owned());
        }
        self.width = width;
        self.height = height;
        self.data.clear();
        self.data.resize(len, 0);
        Ok(())
    }

    fn ensure_rect(&self, rect: Rect) -> Result<(), String> {
        if !self.is_ready() {
            return Err("framebuffer size is not initialized".to_owned());
        }
        let right = u32::from(rect.x).saturating_add(u32::from(rect.width));
        let bottom = u32::from(rect.y).saturating_add(u32::from(rect.height));
        if rect.width == 0 || rect.height == 0 || right > self.width || bottom > self.height {
            return Err("rectangle is outside the framebuffer".to_owned());
        }
        Ok(())
    }

    fn draw_bgra(&mut self, rect: Rect, pixels: &[u8]) -> Result<(), String> {
        self.ensure_rect(rect)?;
        let row_len = usize::from(rect.width).checked_mul(4).ok_or("row too wide")?;
        let expected = row_len
            .checked_mul(usize::from(rect.height))
            .ok_or("rectangle too large")?;
        if pixels.len() != expected {
            return Err(format!(
                "invalid raw rectangle length: expected {expected}, got {}",
                pixels.len()
            ));
        }
        for row in 0..usize::from(rect.height) {
            let source = row * row_len;
            let destination = ((usize::from(rect.y) + row) * self.width as usize
                + usize::from(rect.x))
                * 4;
            self.data[destination..destination + row_len]
                .copy_from_slice(&pixels[source..source + row_len]);
            for alpha in (destination + 3..destination + row_len).step_by(4) {
                self.data[alpha] = 0xff;
            }
        }
        Ok(())
    }

    fn copy_rect(&mut self, destination: Rect, source: Rect) -> Result<(), String> {
        self.ensure_rect(destination)?;
        self.ensure_rect(source)?;
        if destination.width != source.width || destination.height != source.height {
            return Err("CopyRect source and destination sizes differ".to_owned());
        }
        let row_len = usize::from(source.width) * 4;
        let mut copied = vec![0u8; row_len * usize::from(source.height)];
        for row in 0..usize::from(source.height) {
            let start = ((usize::from(source.y) + row) * self.width as usize
                + usize::from(source.x))
                * 4;
            copied[row * row_len..(row + 1) * row_len]
                .copy_from_slice(&self.data[start..start + row_len]);
        }
        for row in 0..usize::from(destination.height) {
            let start = ((usize::from(destination.y) + row) * self.width as usize
                + usize::from(destination.x))
                * 4;
            self.data[start..start + row_len]
                .copy_from_slice(&copied[row * row_len..(row + 1) * row_len]);
        }
        Ok(())
    }

    fn draw_jpeg(&mut self, rect: Rect, encoded: &[u8]) -> Result<(), String> {
        self.ensure_rect(rect)?;
        let mut decoder = jpeg_decoder::Decoder::new(Cursor::new(encoded));
        let decoded = decoder
            .decode()
            .map_err(|error| format!("Tight JPEG decode failed: {error}"))?;
        let info = decoder.info().ok_or("Tight JPEG has no image metadata")?;
        if u32::from(info.width) != u32::from(rect.width)
            || u32::from(info.height) != u32::from(rect.height)
        {
            return Err("Tight JPEG dimensions do not match its rectangle".to_owned());
        }
        let mut bgra =
            Vec::with_capacity(usize::from(rect.width) * usize::from(rect.height) * 4);
        match info.pixel_format {
            jpeg_decoder::PixelFormat::RGB24 => {
                for pixel in decoded.as_chunks::<3>().0 {
                    bgra.extend_from_slice(&[pixel[2], pixel[1], pixel[0], 0xff]);
                }
            }
            jpeg_decoder::PixelFormat::L8 => {
                for value in decoded {
                    bgra.extend_from_slice(&[value, value, value, 0xff]);
                }
            }
            jpeg_decoder::PixelFormat::CMYK32 => {
                for pixel in decoded.as_chunks::<4>().0 {
                    let convert = |component: u8, black: u8| {
                        255u16
                            .saturating_sub(u16::from(component).saturating_add(u16::from(black)).min(255))
                            as u8
                    };
                    bgra.extend_from_slice(&[
                        convert(pixel[2], pixel[3]),
                        convert(pixel[1], pixel[3]),
                        convert(pixel[0], pixel[3]),
                        0xff,
                    ]);
                }
            }
            _ => return Err("unsupported Tight JPEG pixel format".to_owned()),
        }
        self.draw_bgra(rect, &bgra)
    }
}

struct VncState {
    state: AtomicI32,
    error: Mutex<String>,
    frame: Mutex<Framebuffer>,
    frame_dirty: AtomicBool,
    cmd_tx: mpsc::UnboundedSender<VncCommand>,
}

impl VncState {
    fn set_state(&self, v: i32) {
        self.state.store(v, Ordering::SeqCst);
    }

    fn set_error(&self, message: String) {
        *self.error.lock().unwrap() = message;
    }
}

static VNC_SESSIONS: Lazy<Mutex<HashMap<i64, Arc<VncState>>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));
static VNC_NEXT_ID: Lazy<Mutex<i64>> = Lazy::new(|| Mutex::new(1));
static VNC_LAST_ERR: Lazy<Mutex<String>> = Lazy::new(|| Mutex::new(String::new()));

fn vnc_fail(message: String) {
    *VNC_LAST_ERR.lock().unwrap() = message;
}

fn vnc_auth_password(password: &str) -> String {
    let end = password
        .char_indices()
        .map(|(i, c)| i + c.len_utf8())
        .take_while(|&end| end <= 8)
        .last()
        .unwrap_or(0);
    password[..end].to_owned()
}

async fn send_wheel(client: &vnc::VncClient, x: u16, y: u16, dx: i16, dy: i16) {
    async fn pulse(client: &vnc::VncClient, x: u16, y: u16, button: u8, count: u16) {
        for _ in 0..count.min(32) {
            let _ = client
                .input(X11Event::PointerEvent(ClientMouseEvent {
                    position_x: x,
                    position_y: y,
                    bottons: button,
                }))
                .await;
            let _ = client
                .input(X11Event::PointerEvent(ClientMouseEvent {
                    position_x: x,
                    position_y: y,
                    bottons: 0,
                }))
                .await;
        }
    }
    if dy != 0 {
        pulse(client, x, y, if dy > 0 { 8 } else { 16 }, dy.unsigned_abs()).await;
    }
    if dx != 0 {
        pulse(client, x, y, if dx > 0 { 32 } else { 64 }, dx.unsigned_abs()).await;
    }
}

async fn handle_command(command: VncCommand, client: &vnc::VncClient) {
    let input = match command {
        VncCommand::Key { keycode, down } => Some(X11Event::KeyEvent(ClientKeyEvent {
            keycode,
            down,
        })),
        VncCommand::Text { text } => {
            for character in text.chars() {
                let keycode = character as u32;
                let _ = client
                    .input(X11Event::KeyEvent(ClientKeyEvent {
                        keycode,
                        down: true,
                    }))
                    .await;
                let _ = client
                    .input(X11Event::KeyEvent(ClientKeyEvent {
                        keycode,
                        down: false,
                    }))
                    .await;
            }
            None
        }
        VncCommand::Pointer { x, y, buttons } => Some(X11Event::PointerEvent(
            ClientMouseEvent {
                position_x: x,
                position_y: y,
                bottons: buttons,
            },
        )),
        VncCommand::Wheel { x, y, dx, dy } => {
            send_wheel(client, x, y, dx, dy).await;
            None
        }
        VncCommand::Refresh => {
            let _ = client.input(X11Event::FullRefresh).await;
            None
        }
        VncCommand::Close => None,
    };
    if let Some(input) = input {
        let _ = client.input(input).await;
    }
}

async fn finish_error(st: &Arc<VncState>, message: String) {
    st.set_error(message);
    st.set_state(3);
}

async fn run_vnc(
    session_id: i64,
    host: String,
    port: u16,
    password: String,
    shared: bool,
    st: Arc<VncState>,
    mut cmd_rx: mpsc::UnboundedReceiver<VncCommand>,
) {
    st.set_state(0);
    let handle = match exec_session(session_id) {
        Some(h) => h,
        None => return finish_error(&st, "SSH 会话不存在或已关闭".to_owned()).await,
    };
    let mut pending: VecDeque<VncCommand> = VecDeque::new();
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
    let mut channel = loop {
        tokio::select! {
            result = &mut channel_open => match result {
                Ok(channel) => break channel,
                Err(message) => return finish_error(&st, message).await,
            },
            command = cmd_rx.recv() => match command {
                Some(VncCommand::Close) | None => {
                    st.set_state(2);
                    return;
                }
                Some(command) => pending.push_back(command),
            },
            _ = &mut connect_timeout => {
                return finish_error(&st, "VNC TCP connection timed out".to_owned()).await;
            }
        }
    };

    let (client_side, server_side) = tokio::io::duplex(BRIDGE_BUFFER);
    let (server_read, mut server_write) = tokio::io::split(server_side);
    let (write_tx, mut write_rx) = mpsc::unbounded_channel::<Vec<u8>>();
    RUNTIME.spawn(async move {
        let mut server_read = server_read;
        let mut buf = vec![0u8; 16384];
        loop {
            match server_read.read(&mut buf).await {
                Ok(0) | Err(_) => break,
                Ok(n) => {
                    if write_tx.send(buf[..n].to_vec()).is_err() {
                        break;
                    }
                }
            }
        }
    });
    RUNTIME.spawn(async move {
        let mut failed = false;
        loop {
            while let Ok(bytes) = write_rx.try_recv() {
                if channel.data(&bytes[..]).await.is_err() {
                    failed = true;
                    break;
                }
            }
            if failed {
                break;
            }
            match tokio::time::timeout(Duration::from_millis(50), channel.wait()).await {
                Ok(Some(russh::ChannelMsg::Data { data })) => {
                    if server_write.write_all(&data).await.is_err() {
                        break;
                    }
                }
                Ok(Some(russh::ChannelMsg::ExtendedData { data, .. })) => {
                    let _ = server_write.write_all(&data).await;
                }
                Ok(Some(russh::ChannelMsg::Eof))
                | Ok(Some(russh::ChannelMsg::Close))
                | Ok(None) => break,
                Ok(Some(_)) => {}
                Err(_elapsed) => {}
            }
        }
        let _ = server_write.shutdown().await;
    });

    let password = vnc_auth_password(&password);
    let handshake = async {
        let connector = VncConnector::new(client_side)
            .set_auth_method(async move { Ok(password) })
            .add_encoding(VncEncoding::Tight)
            .add_encoding(VncEncoding::Zrle)
            .add_encoding(VncEncoding::CopyRect)
            .add_encoding(VncEncoding::Raw)
            .add_encoding(VncEncoding::CursorPseudo)
            .add_encoding(VncEncoding::DesktopSizePseudo)
            .allow_shared(shared)
            .set_pixel_format(PixelFormat::bgra())
            .build()
            .map_err(|e| format!("VNC 连接器构建失败: {e}"))?;
        let started = connector
            .try_start()
            .await
            .map_err(|e| vnc_handshake_error(&e))?;
        let client = started
            .finish()
            .map_err(|e| format!("VNC 会话初始化失败: {e}"))?;
        Ok::<vnc::VncClient, String>(client)
    };
    tokio::pin!(handshake);
    let handshake_timeout = tokio::time::sleep(HANDSHAKE_TIMEOUT);
    tokio::pin!(handshake_timeout);
    let client = loop {
        tokio::select! {
            result = &mut handshake => match result {
                Ok(client) => break client,
                Err(message) => return finish_error(&st, message).await,
            },
            _ = &mut handshake_timeout => {
                return finish_error(&st, "VNC handshake timed out".to_owned()).await;
            }
            command = cmd_rx.recv() => match command {
                Some(VncCommand::Close) | None => {
                    st.set_state(2);
                    return;
                }
                Some(command) => pending.push_back(command),
            },
        }
    };
    st.set_state(1);

    while let Some(command) = pending.pop_front() {
        match command {
            VncCommand::Close => {
                let _ = client.close().await;
                st.set_state(2);
                return;
            }
            command => handle_command(command, &client).await,
        }
    }

    let mut fb = Framebuffer::default();
    let mut dirty = false;
    let mut last_publish = tokio::time::Instant::now() - FRAME_INTERVAL;
    let mut ticker = tokio::time::interval(Duration::from_millis(5));
    ticker.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
    loop {
        loop {
            match cmd_rx.try_recv() {
                Ok(VncCommand::Close) => {
                    let _ = client.close().await;
                    st.set_state(2);
                    return;
                }
                Ok(command) => handle_command(command, &client).await,
                Err(mpsc::error::TryRecvError::Disconnected) => {
                    let _ = client.close().await;
                    st.set_state(2);
                    return;
                }
                Err(mpsc::error::TryRecvError::Empty) => break,
            }
        }
        loop {
            match client.poll_event().await {
                Ok(Some(event)) => {
                    let changed = apply_event(event, &mut fb);
                    match changed {
                        Ok(true) => dirty = true,
                        Ok(false) => {}
                        Err(message) => st.set_error(message),
                    }
                }
                Ok(None) => break,
                Err(error) => {
                    return finish_error(&st, vnc_runtime_error(&error)).await;
                }
            }
        }
        if dirty && last_publish.elapsed() >= FRAME_INTERVAL {
            let mut frame = st.frame.lock().unwrap();
            if frame.width == fb.width && frame.height == fb.height {
                frame.data.copy_from_slice(&fb.data);
                drop(frame);
            } else {
                *frame = Framebuffer {
                    width: fb.width,
                    height: fb.height,
                    data: fb.data.clone(),
                };
                drop(frame);
            }
            st.frame_dirty.store(true, Ordering::SeqCst);
            dirty = false;
            last_publish = tokio::time::Instant::now();
        }
        let _ = client.input(X11Event::Refresh).await;
        ticker.tick().await;
    }
}

fn apply_event(event: VncEvent, fb: &mut Framebuffer) -> Result<bool, String> {
    match event {
        VncEvent::SetResolution(screen) => {
            let width = u32::from(screen.width);
            let height = u32::from(screen.height);
            fb.resize(width, height)?;
            Ok(true)
        }
        VncEvent::RawImage(rect, data) => {
            fb.draw_bgra(rect, &data)?;
            Ok(true)
        }
        VncEvent::Copy(destination, source) => {
            fb.copy_rect(destination, source)?;
            Ok(true)
        }
        VncEvent::JpegImage(rect, data) => {
            fb.draw_jpeg(rect, &data)?;
            Ok(true)
        }
        VncEvent::Error(message) => Err(message),
        VncEvent::Bell | VncEvent::SetPixelFormat(_) | VncEvent::SetCursor(_, _)
        | VncEvent::Text(_) => Ok(false),
        _ => Ok(false),
    }
}

fn vnc_handshake_error(error: &vnc::VncError) -> String {
    match error {
        vnc::VncError::WrongPassword => "VNC password wrong".to_owned(),
        vnc::VncError::NoPassword => "VNC password required but none configured".to_owned(),
        vnc::VncError::General(message) if message == VNC_SECURITY_UNIMPLEMENTED => {
            "VNC security type unsupported (VeNCrypt/RA2/TLS)".to_owned()
        }
        other => format!("VNC handshake failed: {other}"),
    }
}

fn vnc_runtime_error(error: &vnc::VncError) -> String {
    match error {
        vnc::VncError::General(message) if message == VNC_SECURITY_UNIMPLEMENTED => {
            "VNC security type unsupported (VeNCrypt/RA2/TLS)".to_owned()
        }
        other => format!("VNC session error: {other}"),
    }
}

#[no_mangle]
pub extern "C" fn sbm_vnc_open(
    session_id: i64,
    host: *const c_char,
    port: u16,
    password: *const c_char,
    shared: i32,
) -> i64 {
    let host_s = cstr_to_string(host);
    let password_s = cstr_to_string(password);
    if host_s.is_empty() || port == 0 {
        vnc_fail("VNC target host/port is empty".to_owned());
        return -1;
    }
    if exec_session(session_id).is_none() {
        vnc_fail("SSH session not found; connect to the server first".to_owned());
        return -1;
    }
    let (cmd_tx, cmd_rx) = mpsc::unbounded_channel();
    let id = {
        let mut next = VNC_NEXT_ID.lock().unwrap();
        let id = *next;
        *next += 1;
        id
    };
    let st = Arc::new(VncState {
        state: AtomicI32::new(0),
        error: Mutex::new(String::new()),
        frame: Mutex::new(Framebuffer::default()),
        frame_dirty: AtomicBool::new(false),
        cmd_tx: cmd_tx.clone(),
    });
    VNC_SESSIONS.lock().unwrap().insert(id, st.clone());
    RUNTIME.spawn(run_vnc(
        session_id,
        host_s,
        port,
        password_s,
        shared != 0,
        st,
        cmd_rx,
    ));
    id
}

fn with_state<T>(id: i64, f: impl FnOnce(&Arc<VncState>) -> T, missing: T) -> T {
    let map = VNC_SESSIONS.lock().unwrap();
    match map.get(&id) {
        Some(st) => f(st),
        None => missing,
    }
}

#[no_mangle]
pub extern "C" fn sbm_vnc_state(id: i64) -> i32 {
    with_state(id, |st| st.state.load(Ordering::SeqCst), -1)
}

#[no_mangle]
pub extern "C" fn sbm_vnc_error(id: i64, buf: *mut u8, cap: usize) -> i32 {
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
pub extern "C" fn sbm_vnc_width(id: i64) -> i32 {
    with_state(
        id,
        |st| st.frame.lock().unwrap().width as i32,
        -1,
    )
}

#[no_mangle]
pub extern "C" fn sbm_vnc_height(id: i64) -> i32 {
    with_state(
        id,
        |st| st.frame.lock().unwrap().height as i32,
        -1,
    )
}

#[no_mangle]
pub extern "C" fn sbm_vnc_frame(id: i64, buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let map = VNC_SESSIONS.lock().unwrap();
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

fn send_cmd(id: i64, command: VncCommand) -> i32 {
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
pub extern "C" fn sbm_vnc_pointer(id: i64, x: u16, y: u16, buttons: u8) -> i32 {
    send_cmd(id, VncCommand::Pointer { x, y, buttons })
}

#[no_mangle]
pub extern "C" fn sbm_vnc_key(id: i64, keycode: u32, down: i32) -> i32 {
    send_cmd(id, VncCommand::Key {
        keycode,
        down: down != 0,
    })
}

#[no_mangle]
pub extern "C" fn sbm_vnc_text(id: i64, text: *const c_char) -> i32 {
    let text_s = cstr_to_string(text);
    if text_s.is_empty() {
        return 0;
    }
    send_cmd(id, VncCommand::Text { text: text_s })
}

#[no_mangle]
pub extern "C" fn sbm_vnc_wheel(id: i64, x: u16, y: u16, dx: i16, dy: i16) -> i32 {
    send_cmd(id, VncCommand::Wheel { x, y, dx, dy })
}

#[no_mangle]
pub extern "C" fn sbm_vnc_refresh(id: i64) -> i32 {
    send_cmd(id, VncCommand::Refresh)
}

#[no_mangle]
pub extern "C" fn sbm_vnc_close(id: i64) {
    let removed = VNC_SESSIONS.lock().unwrap().remove(&id);
    if let Some(st) = removed {
        let _ = st.cmd_tx.send(VncCommand::Close);
    }
}

#[no_mangle]
pub extern "C" fn sbm_vnc_last_error(buf: *mut u8, cap: usize) -> i32 {
    if buf.is_null() || cap == 0 {
        return 0;
    }
    let msg = VNC_LAST_ERR.lock().unwrap().clone();
    let bytes = msg.as_bytes();
    let n = bytes.len().min(cap - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), buf, n);
        *buf.add(n) = 0;
    }
    n as i32
}
