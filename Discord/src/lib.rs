pub mod clean;
mod client;
mod dave;
pub mod ffi;
mod rtp;
mod voice;

pub use client::Client;
pub use rtp::Rtp;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Socket {
    Gateway,
    Voice,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Action {
    Open { socket: Socket, url: String },
    Close(Socket),
    Text { socket: Socket, text: String },
    Binary(Vec<u8>),
    OpenUdp(String),
    CloseUdp,
    Udp(Vec<u8>),
    Audio { user: u64, lost: u32, data: Vec<u8> },
    State(String),
}

fn random() -> u64 {
    let mut bytes = [0; 8];
    let _ = getrandom::getrandom(&mut bytes);
    u64::from_le_bytes(bytes)
}
