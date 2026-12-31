use crate::dave::{Dave, Reply};
use crate::rtp::{choose_mode, discovery_answer, discovery_request, Rtp};
use crate::{random, Action, Socket};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet, VecDeque};

const FRAME_SAMPLES: u32 = 960;
const FRAME_MILLISECONDS: u64 = 20;
const SILENCE: [u8; 3] = [0xf8, 0xff, 0xfe];
const SILENT_FRAMES: u32 = 5;
const KEEP_ALIVE: u64 = 5000;
const STEP_TIMEOUT: u64 = 10_000;
const DISCOVERY_AGAIN: u64 = 1000;
const SPEAKING: u64 = 300;
const MOST_LOST: u16 = 5;

#[derive(Clone, PartialEq)]
pub struct Credentials {
    pub server: u64,
    pub channel: u64,
    pub user: u64,
    pub session: String,
    pub token: String,
    pub endpoint: String,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Stage {
    Opening,
    Identifying,
    Discovering,
    Selecting,
    Ready,
}

struct Speaker {
    user: u64,
    sequence: Option<u16>,
    heard: u64,
}

pub struct Voice {
    pub credentials: Credentials,
    pub stage: Stage,
    since: u64,
    heartbeat: u64,
    next_heartbeat: u64,
    missed: u32,
    sequence: i64,
    ssrc: u32,
    mode: &'static str,
    asked: u64,
    rtp: Option<Rtp>,
    dave: Option<Dave>,
    users: HashSet<u64>,
    speakers: HashMap<u32, Speaker>,
    speaking: bool,
    silent: u32,
    last_sent: u64,
    keep_alive: u64,
    keep_alive_count: u32,
}

impl Voice {
    pub fn new(credentials: Credentials, now: u64, out: &mut VecDeque<Action>) -> Self {
        out.push_back(Action::CloseUdp);
        out.push_back(Action::Open {
            socket: Socket::Voice,
            url: format!("wss://{}/?v=8", credentials.endpoint),
        });
        Self {
            credentials,
            stage: Stage::Opening,
            since: now,
            heartbeat: 0,
            next_heartbeat: 0,
            missed: 0,
            sequence: -1,
            ssrc: 0,
            mode: "",
            asked: 0,
            rtp: None,
            dave: None,
            users: HashSet::new(),
            speakers: HashMap::new(),
            speaking: false,
            silent: SILENT_FRAMES,
            last_sent: 0,
            keep_alive: 0,
            keep_alive_count: 0,
        }
    }

    pub fn close(out: &mut VecDeque<Action>) {
        out.push_back(Action::Close(Socket::Voice));
        out.push_back(Action::CloseUdp);
    }

    pub fn is_secure(&self) -> bool {
        self.dave.as_ref().is_some_and(Dave::is_secure)
    }

    pub fn is_speaking(&self, user: u64, now: u64) -> bool {
        self.speakers.values().any(|speaker| {
            speaker.user == user && speaker.heard + SPEAKING > now && speaker.heard > 0
        })
    }

    pub fn opened(&mut self, out: &mut VecDeque<Action>) {
        if self.stage != Stage::Opening {
            return;
        }
        self.stage = Stage::Identifying;
        send(
            out,
            json!({"op": 0, "d": {
                "server_id": self.credentials.server.to_string(),
                "channel_id": self.credentials.channel.to_string(),
                "user_id": self.credentials.user.to_string(),
                "session_id": self.credentials.session,
                "token": self.credentials.token,
                "max_dave_protocol_version": davey::DAVE_PROTOCOL_VERSION,
            }}),
        );
    }

    pub fn tick(&mut self, now: u64, out: &mut VecDeque<Action>) -> bool {
        if self.stage != Stage::Ready && now > self.since + STEP_TIMEOUT {
            return false;
        }
        if self.heartbeat > 0 && now >= self.next_heartbeat {
            if self.missed >= 2 {
                return false;
            }
            self.missed += 1;
            self.next_heartbeat = now + self.heartbeat;
            send(
                out,
                json!({"op": 3, "d": {"t": now, "seq_ack": self.sequence}}),
            );
        }
        if self.stage == Stage::Discovering && now >= self.asked + DISCOVERY_AGAIN {
            self.asked = now;
            out.push_back(Action::Udp(discovery_request(self.ssrc)));
        }
        if self.stage == Stage::Ready {
            if self.silent < SILENT_FRAMES && now >= self.last_sent + FRAME_MILLISECONDS {
                self.silent += 1;
                self.send_frame(&SILENCE, now, out);
                if self.silent == SILENT_FRAMES {
                    self.set_speaking(false, out);
                }
            }
            if now >= self.keep_alive + KEEP_ALIVE {
                self.keep_alive = now;
                self.keep_alive_count = self.keep_alive_count.wrapping_add(1);
                let mut packet = self.keep_alive_count.to_le_bytes().to_vec();
                packet.extend([0; 4]);
                out.push_back(Action::Udp(packet));
            }
        }
        true
    }

    pub fn text(&mut self, message: &Value, now: u64, out: &mut VecDeque<Action>) {
        if let Some(sequence) = message["seq"].as_i64() {
            self.sequence = sequence;
        }
        let data = &message["d"];
        match message["op"].as_u64() {
            Some(2) => self.handle_ready(data, now, out),
            Some(4) => self.handle_description(data, now, out),
            Some(5) => {
                if let (Some(user), Some(ssrc)) = (id(&data["user_id"]), number(&data["ssrc"])) {
                    self.set_speaker(ssrc, user);
                }
            }
            Some(6) => self.missed = 0,
            Some(8) => {
                self.heartbeat = data["heartbeat_interval"].as_f64().unwrap_or(0.0) as u64;
                self.next_heartbeat = now + self.heartbeat / 2;
            }
            Some(11) => {
                for user in data["user_ids"].as_array().into_iter().flatten() {
                    self.users.extend(id(user));
                }
            }
            Some(12) => {
                if let (Some(user), Some(ssrc)) =
                    (id(&data["user_id"]), number(&data["audio_ssrc"]))
                {
                    if ssrc != 0 {
                        self.set_speaker(ssrc, user);
                    }
                }
            }
            Some(13) => {
                if let Some(user) = id(&data["user_id"]) {
                    self.users.remove(&user);
                    self.speakers.retain(|_, speaker| speaker.user != user);
                }
            }
            Some(21) => {
                let replies = self.dave.as_mut().map(|dave| {
                    dave.prepare_transition(short(&data["transition_id"]), version(data))
                });
                self.reply(replies, out);
            }
            Some(22) => {
                if let Some(dave) = &mut self.dave {
                    dave.execute_transition(short(&data["transition_id"]));
                }
            }
            Some(24) => {
                let replies = self.dave.as_mut().map(|dave| {
                    dave.prepare_epoch(data["epoch"].as_u64().unwrap_or(0), version(data))
                });
                self.reply(replies, out);
            }
            _ => {}
        }
    }

    pub fn binary(&mut self, message: &[u8], out: &mut VecDeque<Action>) {
        if message.len() < 3 {
            return;
        }
        self.sequence = i64::from(u16::from_be_bytes([message[0], message[1]]));
        let payload = &message[3..];
        let mut users: Vec<u64> = self.users.iter().copied().collect();
        users.push(self.credentials.user);
        let replies = self.dave.as_mut().map(|dave| match message[2] {
            25 => {
                dave.external_sender(payload);
                vec![]
            }
            27 => dave.proposals(payload, &users),
            29 => dave.commit(payload),
            30 => dave.welcome(payload),
            _ => vec![],
        });
        self.reply(replies, out);
    }

    pub fn udp(&mut self, packet: &[u8], now: u64, out: &mut VecDeque<Action>) {
        if self.stage == Stage::Discovering {
            if let Some((address, port)) = discovery_answer(packet) {
                self.stage = Stage::Selecting;
                send(
                    out,
                    json!({"op": 1, "d": {"protocol": "udp", "data": {
                        "address": address, "port": port, "mode": self.mode,
                    }}}),
                );
            }
            return;
        }
        let Some(packet) = self.rtp.as_ref().and_then(|rtp| rtp.open(packet)) else {
            return;
        };
        if packet.payload.is_empty() {
            return;
        }
        let Some(dave) = &mut self.dave else {
            return;
        };
        let Some(speaker) = self.speakers.get_mut(&packet.ssrc) else {
            let known: HashSet<u64> = self.speakers.values().map(|speaker| speaker.user).collect();
            let users: Vec<u64> = self.users.difference(&known).copied().collect();
            if let Some((user, frame)) = dave.find_user(&packet.payload, &users) {
                self.set_speaker(packet.ssrc, user);
                self.heard(packet.ssrc, packet.sequence, now, frame, out);
            }
            return;
        };
        let (frame, replies) = dave.decrypt(speaker.user, &packet.payload);
        self.reply(Some(replies), out);
        if let Some(frame) = frame {
            self.heard(packet.ssrc, packet.sequence, now, frame, out);
        }
    }

    pub fn send(&mut self, frame: &[u8], now: u64, out: &mut VecDeque<Action>) {
        if self.stage != Stage::Ready {
            return;
        }
        if frame.is_empty() {
            if self.speaking && self.silent == SILENT_FRAMES {
                self.silent = 0;
            }
            return;
        }
        self.silent = SILENT_FRAMES;
        self.set_speaking(true, out);
        self.send_frame(frame, now, out);
    }

    fn send_frame(&mut self, frame: &[u8], now: u64, out: &mut VecDeque<Action>) {
        let (Some(rtp), Some(dave)) = (&mut self.rtp, &mut self.dave) else {
            return;
        };
        let quiet = now.saturating_sub(self.last_sent) / FRAME_MILLISECONDS;
        if self.last_sent > 0 && quiet > u64::from(SILENT_FRAMES) {
            rtp.skip((quiet as u32).wrapping_mul(FRAME_SAMPLES));
        }
        self.last_sent = now;
        if let Some(packet) = dave
            .encrypt(frame)
            .and_then(|frame| rtp.seal(&frame, FRAME_SAMPLES))
        {
            out.push_back(Action::Udp(packet));
        }
    }

    fn set_speaking(&mut self, on: bool, out: &mut VecDeque<Action>) {
        if self.speaking == on {
            return;
        }
        self.speaking = on;
        send(
            out,
            json!({"op": 5, "d": {"speaking": u8::from(on), "delay": 0, "ssrc": self.ssrc}}),
        );
    }

    fn set_speaker(&mut self, ssrc: u32, user: u64) {
        if self
            .speakers
            .get(&ssrc)
            .is_some_and(|speaker| speaker.user == user)
        {
            return;
        }
        self.speakers.retain(|_, speaker| speaker.user != user);
        self.speakers.insert(
            ssrc,
            Speaker {
                user,
                sequence: None,
                heard: 0,
            },
        );
    }

    fn heard(
        &mut self,
        ssrc: u32,
        sequence: u16,
        now: u64,
        data: Vec<u8>,
        out: &mut VecDeque<Action>,
    ) {
        let Some(speaker) = self.speakers.get_mut(&ssrc) else {
            return;
        };
        let mut lost = 0;
        if let Some(last) = speaker.sequence {
            let step = sequence.wrapping_sub(last);
            if step == 0 || step > u16::MAX / 2 {
                return;
            }
            lost = step - 1;
        }
        speaker.sequence = Some(sequence);
        if data == SILENCE {
            return;
        }
        speaker.heard = now;
        out.push_back(Action::Audio {
            user: speaker.user,
            lost: if lost > MOST_LOST { 0 } else { lost.into() },
            data,
        });
    }

    fn handle_ready(&mut self, data: &Value, now: u64, out: &mut VecDeque<Action>) {
        let modes = data["modes"].as_array().into_iter().flatten();
        let (Some(ssrc), Some(host), Some(port), Some(mode)) = (
            number(&data["ssrc"]),
            data["ip"].as_str(),
            data["port"].as_u64(),
            choose_mode(modes.filter_map(Value::as_str)),
        ) else {
            return;
        };
        self.ssrc = ssrc;
        self.mode = mode;
        self.stage = Stage::Discovering;
        self.asked = now;
        out.push_back(Action::OpenUdp(format!("{host}:{port}")));
        out.push_back(Action::Udp(discovery_request(ssrc)));
    }

    fn handle_description(&mut self, data: &Value, now: u64, out: &mut VecDeque<Action>) {
        if self.stage != Stage::Selecting {
            return;
        }
        let key: Vec<u8> = data["secret_key"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|byte| byte.as_u64().map(|byte| byte as u8))
            .collect();
        let mode = data["mode"].as_str().unwrap_or(self.mode);
        self.rtp = Rtp::new(mode, &key, self.ssrc, random() as u16, random() as u32);
        if self.rtp.is_none() {
            return;
        }
        let mut dave = Dave::new(
            data["dave_protocol_version"].as_u64().unwrap_or(0) as u16,
            self.credentials.user,
            self.credentials.channel,
        );
        let replies = dave.start();
        self.dave = Some(dave);
        self.stage = Stage::Ready;
        self.keep_alive = now;
        self.reply(Some(replies), out);
    }

    fn reply(&mut self, replies: Option<Vec<Reply>>, out: &mut VecDeque<Action>) {
        for reply in replies.into_iter().flatten() {
            match reply {
                Reply::KeyPackage(data) => send_binary(out, 26, &data),
                Reply::CommitWelcome(data) => send_binary(out, 28, &data),
                Reply::Ready(transition) => {
                    send(out, json!({"op": 23, "d": {"transition_id": transition}}));
                }
                Reply::Invalid(transition) => {
                    send(out, json!({"op": 31, "d": {"transition_id": transition}}));
                }
            }
        }
    }
}

pub fn id(value: &Value) -> Option<u64> {
    value.as_str()?.parse().ok()
}

fn number(value: &Value) -> Option<u32> {
    value.as_u64()?.try_into().ok()
}

fn short(value: &Value) -> u16 {
    value.as_u64().unwrap_or(0) as u16
}

fn version(data: &Value) -> u16 {
    short(&data["protocol_version"])
}

fn send(out: &mut VecDeque<Action>, message: Value) {
    out.push_back(Action::Text {
        socket: Socket::Voice,
        text: message.to_string(),
    });
}

fn send_binary(out: &mut VecDeque<Action>, operation: u8, payload: &[u8]) {
    let mut message = vec![operation];
    message.extend(payload);
    out.push_back(Action::Binary(message));
}
