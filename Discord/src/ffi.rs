#![allow(clippy::missing_safety_doc)]

use crate::clean::{Cleaner, FRAME};
use crate::{Action, Client, Socket};
use std::panic::{catch_unwind, AssertUnwindSafe};

pub struct VirlDiscord {
    client: Client,
    broken: bool,
    current: Vec<u8>,
}

#[repr(C)]
pub struct VirlDiscordAction {
    pub kind: i32,
    pub socket: i32,
    pub user: u64,
    pub lost: u32,
    pub data: *const u8,
    pub length: usize,
}

unsafe fn bytes<'a>(data: *const u8, length: usize) -> &'a [u8] {
    if data.is_null() || length == 0 {
        &[]
    } else {
        std::slice::from_raw_parts(data, length)
    }
}

fn to_socket(socket: i32) -> Socket {
    if socket == 0 {
        Socket::Gateway
    } else {
        Socket::Voice
    }
}

unsafe fn with(client: *mut VirlDiscord, run: impl FnOnce(&mut Client)) {
    let Some(client) = client.as_mut() else {
        return;
    };
    if client.broken {
        return;
    }
    if catch_unwind(AssertUnwindSafe(|| run(&mut client.client))).is_err() {
        client.broken = true;
        client.client.out.clear();
        client.client.out.extend([
            Action::Close(Socket::Voice),
            Action::Close(Socket::Gateway),
            Action::CloseUdp,
            Action::State(r#"{"step":"failed","problem":"broken"}"#.to_string()),
        ]);
    }
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_new(token: *const u8, length: usize) -> *mut VirlDiscord {
    let token = String::from_utf8_lossy(bytes(token, length));
    Box::into_raw(Box::new(VirlDiscord {
        client: Client::new(&token),
        broken: false,
        current: vec![],
    }))
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_free(client: *mut VirlDiscord) {
    if !client.is_null() {
        drop(Box::from_raw(client));
    }
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_tick(client: *mut VirlDiscord, now: u64) {
    with(client, |client| client.tick(now));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_join(client: *mut VirlDiscord, server: u64, channel: u64) {
    with(client, |client| client.join(server, channel));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_leave(client: *mut VirlDiscord) {
    with(client, Client::leave);
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_set_quiet(
    client: *mut VirlDiscord,
    muted: bool,
    deafened: bool,
) {
    with(client, |client| client.set_quiet(muted, deafened));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_network_changed(client: *mut VirlDiscord) {
    with(client, Client::network_changed);
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_opened(client: *mut VirlDiscord, socket: i32) {
    with(client, |client| client.opened(to_socket(socket)));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_closed(client: *mut VirlDiscord, socket: i32, code: i32) {
    with(client, |client| client.closed(to_socket(socket), code));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_text(
    client: *mut VirlDiscord,
    socket: i32,
    data: *const u8,
    length: usize,
) {
    let data = bytes(data, length);
    with(client, |client| client.text(to_socket(socket), data));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_binary(
    client: *mut VirlDiscord,
    data: *const u8,
    length: usize,
) {
    let data = bytes(data, length);
    with(client, |client| client.binary(data));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_udp(
    client: *mut VirlDiscord,
    data: *const u8,
    length: usize,
) {
    let data = bytes(data, length);
    with(client, |client| client.udp(data));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_send(
    client: *mut VirlDiscord,
    opus: *const u8,
    length: usize,
) {
    let opus = bytes(opus, length);
    with(client, |client| client.send(opus));
}

#[no_mangle]
pub unsafe extern "C" fn virl_discord_next(
    client: *mut VirlDiscord,
    action: *mut VirlDiscordAction,
) -> bool {
    let (Some(client), Some(action)) = (client.as_mut(), action.as_mut()) else {
        return false;
    };
    let Some(next) = client.client.out.pop_front() else {
        return false;
    };
    let mut user = 0;
    let mut lost = 0;
    let mut socket = Socket::Voice;
    let (kind, data) = match next {
        Action::Open { socket: which, url } => {
            socket = which;
            (0, url.into_bytes())
        }
        Action::Close(which) => {
            socket = which;
            (1, vec![])
        }
        Action::Text {
            socket: which,
            text,
        } => {
            socket = which;
            (2, text.into_bytes())
        }
        Action::Binary(data) => (3, data),
        Action::OpenUdp(address) => (4, address.into_bytes()),
        Action::CloseUdp => (5, vec![]),
        Action::Udp(data) => (6, data),
        Action::Audio {
            user: speaker,
            lost: missing,
            data,
        } => {
            user = speaker;
            lost = missing;
            (7, data)
        }
        Action::State(state) => (8, state.into_bytes()),
    };
    client.current = data;
    *action = VirlDiscordAction {
        kind,
        socket: i32::from(socket == Socket::Voice),
        user,
        lost,
        data: client.current.as_ptr(),
        length: client.current.len(),
    };
    true
}

/// Makes a filter that keeps a voice and drops what is around it.
#[no_mangle]
pub extern "C" fn virl_discord_clean_new(strong: bool) -> *mut Cleaner {
    Box::into_raw(Box::new(Cleaner::new(strong)))
}

/// # Safety
/// The filter comes from `virl_discord_clean_new` and isn't used again.
#[no_mangle]
pub unsafe extern "C" fn virl_discord_clean_free(cleaner: *mut Cleaner) {
    if !cleaner.is_null() {
        drop(Box::from_raw(cleaner));
    }
}

/// Cleans 48 kHz samples in place, in steps of 480. Returns whether any of them
/// can be heard.
///
/// # Safety
/// The filter comes from `virl_discord_clean_new`, and `samples` holds `length`
/// samples.
#[no_mangle]
pub unsafe extern "C" fn virl_discord_clean(
    cleaner: *mut Cleaner,
    samples: *mut f32,
    length: usize,
) -> bool {
    let (Some(cleaner), false) = (cleaner.as_mut(), samples.is_null()) else {
        return true;
    };
    let mut heard = false;
    for chunk in std::slice::from_raw_parts_mut(samples, length).chunks_exact_mut(FRAME) {
        let mut frame = [0.0; FRAME];
        frame.copy_from_slice(chunk);
        heard |= cleaner.process(&mut frame);
        chunk.copy_from_slice(&frame);
    }
    heard
}
