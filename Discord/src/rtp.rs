use aes_gcm::aead::{Aead, Payload};
use aes_gcm::{Aes256Gcm, KeyInit, Nonce};
use chacha20poly1305::{XChaCha20Poly1305, XNonce};

pub const OPUS_PAYLOAD: u8 = 0x78;
const TAG_LENGTH: usize = 16;
const NONCE_LENGTH: usize = 4;

enum Cipher {
    Aes(Box<Aes256Gcm>),
    ChaCha(Box<XChaCha20Poly1305>),
}

pub struct Packet {
    pub ssrc: u32,
    pub sequence: u16,
    pub timestamp: u32,
    pub payload: Vec<u8>,
}

pub struct Rtp {
    cipher: Cipher,
    ssrc: u32,
    sequence: u16,
    timestamp: u32,
    counter: u32,
}

pub fn choose_mode<'a>(modes: impl Iterator<Item = &'a str>) -> Option<&'static str> {
    let modes: Vec<&str> = modes.collect();
    ["aead_aes256_gcm_rtpsize", "aead_xchacha20_poly1305_rtpsize"]
        .into_iter()
        .find(|mode| modes.contains(mode))
}

impl Rtp {
    pub fn new(mode: &str, key: &[u8], ssrc: u32, sequence: u16, timestamp: u32) -> Option<Self> {
        let cipher = match mode {
            "aead_aes256_gcm_rtpsize" => {
                Cipher::Aes(Box::new(Aes256Gcm::new_from_slice(key).ok()?))
            }
            "aead_xchacha20_poly1305_rtpsize" => {
                Cipher::ChaCha(Box::new(XChaCha20Poly1305::new_from_slice(key).ok()?))
            }
            _ => return None,
        };
        Some(Self {
            cipher,
            ssrc,
            sequence,
            timestamp,
            counter: 0,
        })
    }

    pub fn skip(&mut self, samples: u32) {
        self.timestamp = self.timestamp.wrapping_add(samples);
    }

    pub fn seal(&mut self, payload: &[u8], samples: u32) -> Option<Vec<u8>> {
        let mut packet = Vec::with_capacity(12 + payload.len() + TAG_LENGTH + NONCE_LENGTH);
        packet.extend([0x80, OPUS_PAYLOAD]);
        packet.extend(self.sequence.to_be_bytes());
        packet.extend(self.timestamp.to_be_bytes());
        packet.extend(self.ssrc.to_be_bytes());
        self.counter = self.counter.wrapping_add(1);
        let nonce = self.counter.to_be_bytes();
        let sealed = {
            let payload = Payload {
                msg: payload,
                aad: &packet,
            };
            match &self.cipher {
                Cipher::Aes(cipher) => {
                    cipher.encrypt(Nonce::from_slice(&pad::<12>(&nonce)), payload)
                }
                Cipher::ChaCha(cipher) => {
                    cipher.encrypt(XNonce::from_slice(&pad::<24>(&nonce)), payload)
                }
            }
        }
        .ok()?;
        packet.extend(sealed);
        packet.extend(nonce);
        self.sequence = self.sequence.wrapping_add(1);
        self.timestamp = self.timestamp.wrapping_add(samples);
        Some(packet)
    }

    pub fn open(&self, packet: &[u8]) -> Option<Packet> {
        if packet.len() < 12 || packet[0] >> 6 != 2 || packet[1] & 0x7f != OPUS_PAYLOAD {
            return None;
        }
        let has_extension = packet[0] & 0x10 != 0;
        let mut header = 12 + 4 * usize::from(packet[0] & 0x0f);
        if has_extension {
            header += 4;
        }
        let end = packet.len().checked_sub(NONCE_LENGTH)?;
        if end < header + TAG_LENGTH {
            return None;
        }
        let nonce = &packet[end..];
        let payload = Payload {
            msg: &packet[header..end],
            aad: &packet[..header],
        };
        let mut payload = match &self.cipher {
            Cipher::Aes(cipher) => cipher.decrypt(Nonce::from_slice(&pad::<12>(nonce)), payload),
            Cipher::ChaCha(cipher) => {
                cipher.decrypt(XNonce::from_slice(&pad::<24>(nonce)), payload)
            }
        }
        .ok()?;
        if packet[0] & 0x20 != 0 {
            let padding = usize::from(*payload.last()?);
            payload.truncate(payload.len().checked_sub(padding)?);
        }
        if has_extension {
            let words = u16::from_be_bytes([packet[header - 2], packet[header - 1]]);
            let length = 4 * usize::from(words);
            if length > payload.len() {
                return None;
            }
            payload.drain(..length);
        }
        Some(Packet {
            ssrc: u32::from_be_bytes(packet[8..12].try_into().ok()?),
            sequence: u16::from_be_bytes([packet[2], packet[3]]),
            timestamp: u32::from_be_bytes(packet[4..8].try_into().ok()?),
            payload,
        })
    }
}

fn pad<const N: usize>(nonce: &[u8]) -> [u8; N] {
    let mut padded = [0; N];
    padded[..NONCE_LENGTH].copy_from_slice(nonce);
    padded
}

pub fn discovery_request(ssrc: u32) -> Vec<u8> {
    let mut request = vec![0; 74];
    request[1] = 1;
    request[3] = 70;
    request[4..8].copy_from_slice(&ssrc.to_be_bytes());
    request
}

pub fn discovery_answer(packet: &[u8]) -> Option<(String, u16)> {
    if packet.len() != 74 || packet[..2] != [0, 2] {
        return None;
    }
    let address = &packet[8..72];
    let end = address.iter().position(|byte| *byte == 0)?;
    let address = String::from_utf8(address[..end].to_vec()).ok()?;
    Some((address, u16::from_be_bytes([packet[72], packet[73]])))
}
