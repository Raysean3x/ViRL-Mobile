use davey::{DaveSession, MediaType, ProposalsOperationType};
use openmls::prelude::{
    tls_codec::{Deserialize, Serialize},
    *,
};
use openmls_basic_credential::SignatureKeyPair;
use openmls_rust_crypto::OpenMlsRustCrypto;
use serde_json::{json, Value};
use std::num::NonZeroU16;
use virldiscord::{Action, Client, Rtp, Socket};

const ME: u64 = 111;
const FRIEND: u64 = 222;
const SERVER: u64 = 10;
const HOME: u64 = 20;
const OTHER: u64 = 21;
const MY_SSRC: u32 = 1;
const FRIEND_SSRC: u32 = 2;
const KEY: [u8; 32] = [7; 32];
const VERSION: NonZeroU16 = NonZeroU16::new(1).unwrap();

struct Sender {
    provider: OpenMlsRustCrypto,
    group: GroupId,
    signer: SignatureKeyPair,
    sender: ExternalSender,
}

impl Sender {
    fn new(channel: u64) -> Self {
        let suite = Ciphersuite::MLS_128_DHKEMP256_AES128GCM_SHA256_P256;
        let signer = SignatureKeyPair::new(suite.signature_algorithm()).unwrap();
        let sender = ExternalSender::new(
            signer.public().into(),
            BasicCredential::new(vec![0, 1, 1, 0]).into(),
        );
        Self {
            provider: OpenMlsRustCrypto::default(),
            group: GroupId::from_slice(&channel.to_be_bytes()),
            signer,
            sender,
        }
    }

    fn package(&self) -> Vec<u8> {
        self.sender.tls_serialize_detached().unwrap()
    }

    fn propose(&self, key_package: &[u8]) -> Vec<u8> {
        let key_package = KeyPackageIn::tls_deserialize_exact_bytes(key_package)
            .unwrap()
            .validate(self.provider.crypto(), ProtocolVersion::Mls10)
            .unwrap();
        let message = ExternalProposal::new_add::<OpenMlsRustCrypto>(
            key_package,
            self.group.clone(),
            GroupEpoch::from(0),
            &self.signer,
            SenderExtensionIndex::new(0),
        )
        .unwrap();
        VLBytes::new(message.tls_serialize_detached().unwrap())
            .tls_serialize_detached()
            .unwrap()
    }
}

struct Discord {
    client: Client,
    now: u64,
    mode: &'static str,
    dave: u16,
    tell_speaker: bool,
    refuse_join: bool,
    is_online: bool,
    friend_first: bool,
    sender: Sender,
    friend: DaveSession,
    down: Rtp,
    up: Rtp,
    channel: Option<u64>,
    sequence: u16,
    voice_opens: usize,
    gateway_opens: usize,
    identifies: usize,
    resumes: usize,
    heard: Vec<(u64, u32, Vec<u8>)>,
    received: Vec<Vec<u8>>,
    unreadable: usize,
    speaking: Vec<u64>,
    state: Value,
    invalid: usize,
    gateway_up: bool,
    voice_up: bool,
    quiet: (bool, bool),
}

impl Discord {
    fn new(mode: &'static str, dave: u16) -> Self {
        Self {
            client: Client::new("Bot secret "),
            now: 1_000_000,
            mode,
            dave,
            tell_speaker: true,
            refuse_join: false,
            is_online: true,
            friend_first: false,
            sender: Sender::new(HOME),
            friend: DaveSession::new(VERSION, FRIEND, HOME, None).unwrap(),
            down: Rtp::new(mode, &KEY, FRIEND_SSRC, 65_530, 5).unwrap(),
            up: Rtp::new(mode, &KEY, 0, 0, 0).unwrap(),
            channel: None,
            sequence: 0,
            voice_opens: 0,
            gateway_opens: 0,
            identifies: 0,
            resumes: 0,
            heard: vec![],
            received: vec![],
            unreadable: 0,
            speaking: vec![],
            state: Value::Null,
            invalid: 0,
            gateway_up: false,
            voice_up: false,
            quiet: (false, false),
        }
    }

    fn run(&mut self, milliseconds: u64) {
        for _ in 0..milliseconds / 20 {
            self.now += 20;
            self.client.tick(self.now);
            self.handle();
        }
    }

    fn handle(&mut self) {
        while let Some(action) = self.client.out.pop_front() {
            match action {
                Action::Open { socket, url } => self.open(socket, &url),
                Action::Close(Socket::Gateway) => self.gateway_up = false,
                Action::Close(Socket::Voice) => self.voice_up = false,
                Action::Text { socket, text } => {
                    let message: Value = serde_json::from_str(&text).unwrap();
                    match socket {
                        Socket::Gateway if self.gateway_up => self.gateway(&message),
                        Socket::Voice if self.voice_up => self.voice(&message),
                        _ => {}
                    }
                }
                Action::Binary(message) if self.voice_up => self.voice_binary(&message),
                Action::Udp(packet) => self.udp(&packet),
                Action::Audio { user, lost, data } => self.heard.push((user, lost, data)),
                Action::State(state) => {
                    assert!(!state.contains("secret"));
                    self.state = serde_json::from_str(&state).unwrap();
                }
                Action::Binary(_) | Action::OpenUdp(_) | Action::CloseUdp => {}
            }
        }
    }

    fn open(&mut self, socket: Socket, url: &str) {
        assert!(url.starts_with("wss://"));
        assert!(!url.contains("secret"));
        match socket {
            Socket::Gateway => self.gateway_opens += 1,
            Socket::Voice => self.voice_opens += 1,
        }
        if !self.is_online {
            self.client.closed(socket, 1006);
            return;
        }
        self.client.opened(socket);
        match socket {
            Socket::Gateway => {
                self.gateway_up = true;
                self.say(json!({"op": 10, "d": {"heartbeat_interval": 41_250}}));
            }
            Socket::Voice => {
                self.voice_up = true;
                self.say_voice(json!({"op": 8, "d": {"heartbeat_interval": 13_750.0}}));
            }
        }
    }

    fn say(&mut self, message: Value) {
        self.client
            .text(Socket::Gateway, message.to_string().as_bytes());
    }

    fn event(&mut self, name: &str, data: Value) {
        self.sequence += 1;
        self.say(json!({"op": 0, "s": self.sequence, "t": name, "d": data}));
    }

    fn say_voice(&mut self, message: Value) {
        self.client
            .text(Socket::Voice, message.to_string().as_bytes());
    }

    fn say_voice_binary(&mut self, operation: u8, payload: &[u8]) {
        let mut message = vec![0, 9, operation];
        message.extend(payload);
        self.client.binary(&message);
    }

    fn gateway(&mut self, message: &Value) {
        match message["op"].as_u64().unwrap() {
            1 => self.say(json!({"op": 11})),
            2 => {
                assert_eq!(message["d"]["token"], "secret");
                self.identifies += 1;
                self.channel = None;
                self.event(
                    "READY",
                    json!({"session_id": "g", "resume_gateway_url": "wss://resume.test",
                        "user": {"id": ME.to_string(), "username": "Raysean Live"}}),
                );
                self.add_server();
            }
            4 => {
                self.quiet = (
                    message["d"]["self_mute"].as_bool().unwrap(),
                    message["d"]["self_deaf"].as_bool().unwrap(),
                );
                self.move_me(&message["d"]["channel_id"]);
            }
            6 => {
                assert_eq!(message["d"]["session_id"], "g");
                self.resumes += 1;
                self.event("RESUMED", json!({}));
            }
            other => panic!("gateway {other}"),
        }
    }

    fn add_server(&mut self) {
        self.event(
            "GUILD_CREATE",
            json!({"id": SERVER.to_string(), "name": "Friends",
                "channels": [
                    {"id": OTHER.to_string(), "type": 2, "name": "Games", "position": 2},
                    {"id": "5", "type": 0, "name": "general", "position": 0},
                    {"id": HOME.to_string(), "type": 2, "name": "Hangout", "position": 1}],
                "members": [{"nick": "Claud", "user": {"id": FRIEND.to_string(), "username": "c"}}],
                "voice_states": [{"user_id": FRIEND.to_string(), "channel_id": HOME.to_string()}]}),
        );
    }

    fn move_me(&mut self, channel: &Value) {
        let channel: Option<u64> = channel.as_str().map(|channel| channel.parse().unwrap());
        if self.channel == channel || self.refuse_join {
            if channel.is_some() && !self.refuse_join {
                self.voice_state();
            }
            return;
        }
        self.channel = channel;
        self.voice_state();
        if channel.is_some() {
            self.voice_server();
        }
    }

    fn voice_state(&mut self) {
        let channel = self.channel.map(|channel| channel.to_string());
        self.event(
            "VOICE_STATE_UPDATE",
            json!({"guild_id": SERVER.to_string(), "user_id": ME.to_string(),
                "channel_id": channel, "session_id": "v",
                "member": {"user": {"id": ME.to_string(), "username": "Raysean Live"}}}),
        );
    }

    fn voice_server(&mut self) {
        self.event(
            "VOICE_SERVER_UPDATE",
            json!({"guild_id": SERVER.to_string(), "token": "t", "endpoint": "voice.test:443"}),
        );
    }

    fn voice(&mut self, message: &Value) {
        let data = &message["d"];
        match message["op"].as_u64().unwrap() {
            0 => {
                assert_eq!(data["user_id"], ME.to_string());
                assert_eq!(data["server_id"], SERVER.to_string());
                assert_eq!(data["max_dave_protocol_version"], 1);
                self.say_voice(json!({"op": 2, "d": {"ssrc": MY_SSRC, "ip": "1.2.3.4",
                    "port": 5000, "modes": ["old", self.mode]}}));
            }
            1 => {
                assert_eq!(data["data"]["address"], "9.8.7.6");
                assert_eq!(data["data"]["port"], 4242);
                assert_eq!(data["data"]["mode"], self.mode);
                self.say_voice(json!({"op": 11, "d": {"user_ids": [FRIEND.to_string()]}}));
                self.say_voice(json!({"op": 4, "d": {"mode": self.mode, "secret_key": KEY,
                    "dave_protocol_version": self.dave}}));
                if self.tell_speaker {
                    self.say_voice(json!({"op": 5, "d": {"speaking": 1,
                        "user_id": FRIEND.to_string(), "ssrc": FRIEND_SSRC}}));
                }
            }
            3 => {
                assert!(data["seq_ack"].is_i64());
                self.say_voice(json!({"op": 6, "d": {"t": data["t"]}}));
            }
            5 => self.speaking.push(data["speaking"].as_u64().unwrap()),
            23 => {
                let transition = data["transition_id"].as_u64().unwrap() as u16;
                self.friend.execute_transition(transition).unwrap();
                self.say_voice(json!({"op": 22, "d": {"transition_id": transition}}));
            }
            31 => self.invalid += 1,
            other => panic!("voice {other}"),
        }
    }

    fn voice_binary(&mut self, message: &[u8]) {
        match message[0] {
            26 if self.friend_first => self.let_in(&message[1..]),
            26 => self.invite_friend(),
            28 => self.accept_commit(&message[1..]),
            other => panic!("voice binary {other}"),
        }
    }

    fn renew(&mut self) {
        let channel = self.channel.unwrap();
        self.sender = Sender::new(channel);
        self.friend = DaveSession::new(VERSION, FRIEND, channel, None).unwrap();
        self.friend
            .set_external_sender(&self.sender.package())
            .unwrap();
        self.say_voice_binary(25, &self.sender.package());
    }

    fn let_in(&mut self, key_package: &[u8]) {
        self.renew();
        let proposal = self.sender.propose(key_package);
        let answer = self
            .friend
            .process_proposals(
                ProposalsOperationType::APPEND,
                &proposal,
                Some(&[ME, FRIEND]),
            )
            .unwrap()
            .unwrap();
        self.friend.process_commit(&answer.commit, None).unwrap();
        self.friend.prepare_transition(3, 1).unwrap();
        let mut message = vec![0, 3];
        message.extend(answer.welcome.unwrap());
        self.say_voice_binary(30, &message);
    }

    fn invite_friend(&mut self) {
        self.renew();
        let mut message = vec![0];
        message.extend(
            self.sender
                .propose(&self.friend.create_key_package().unwrap()),
        );
        self.say_voice_binary(27, &message);
    }

    fn accept_commit(&mut self, answer: &[u8]) {
        let mut rest = answer;
        MlsMessageIn::tls_deserialize(&mut rest).unwrap();
        let commit = answer[..answer.len() - rest.len()].to_vec();
        self.friend.process_welcome(rest, None).unwrap();
        self.friend.prepare_transition(4, 1).unwrap();
        let mut message = vec![0, 4];
        message.extend(commit);
        self.say_voice_binary(29, &message);
    }

    fn udp(&mut self, packet: &[u8]) {
        if !self.voice_up {
            return;
        }
        if packet.len() == 74 {
            let mut answer = packet.to_vec();
            answer[1] = 2;
            answer[8..15].copy_from_slice(b"9.8.7.6");
            answer[72..].copy_from_slice(&4242u16.to_be_bytes());
            self.client.udp(&answer);
            return;
        }
        if packet.len() == 8 {
            return;
        }
        let packet = self.up.open(packet).expect("readable by Discord");
        assert_eq!(packet.ssrc, MY_SSRC);
        if self.dave == 0 || packet.payload == [0xf8, 0xff, 0xfe] {
            self.received.push(packet.payload);
        } else if let Ok(frame) = self.friend.decrypt(ME, MediaType::AUDIO, &packet.payload) {
            self.received.push(frame);
        } else {
            self.unreadable += 1;
        }
    }

    fn friend_says(&mut self, frame: &[u8]) {
        let packet = self.friend_packet(frame);
        self.client.udp(&packet);
        self.handle();
    }

    fn friend_packet(&mut self, frame: &[u8]) -> Vec<u8> {
        let frame = if self.dave == 0 {
            frame.to_vec()
        } else {
            self.friend.encrypt_opus(frame).unwrap().into_owned()
        };
        self.down.seal(&frame, 960).unwrap()
    }

    fn i_say(&mut self, frame: &[u8]) {
        self.client.send(frame);
        self.handle();
    }

    fn step(&self) -> &str {
        self.state["step"].as_str().unwrap()
    }

    fn problem(&self) -> Option<&str> {
        self.state["problem"].as_str()
    }

    fn joined(mode: &'static str, dave: u16) -> Self {
        let mut discord = Self::new(mode, dave);
        discord.run(100);
        assert_eq!(discord.step(), "ready");
        discord.client.join(SERVER, HOME);
        discord.run(200);
        assert_eq!(discord.step(), "joined", "{}", discord.state);
        discord
    }

    fn check_talk(&mut self) {
        self.heard.clear();
        self.received.clear();
        self.unreadable = 0;
        for index in 0..50u8 {
            self.friend_says(&[0x78, 1, index, 3, 4, 5]);
            self.i_say(&[0x78, 2, index, 9, 9]);
            self.run(20);
        }
        assert_eq!(self.heard.len(), 50);
        assert!(self
            .heard
            .iter()
            .all(|(user, lost, _)| *user == FRIEND && *lost == 0));
        assert_eq!(self.heard[7].2, [0x78, 1, 7, 3, 4, 5]);
        assert_eq!(self.received.len(), 50);
        assert_eq!(self.received[7], [0x78, 2, 7, 9, 9]);
        assert_eq!(self.unreadable, 0);
    }
}

const AES: &str = "aead_aes256_gcm_rtpsize";
const CHACHA: &str = "aead_xchacha20_poly1305_rtpsize";

#[test]
fn talks_both_ways() {
    for mode in [AES, CHACHA] {
        for friend_first in [false, true] {
            let mut discord = Discord::new(mode, 1);
            discord.friend_first = friend_first;
            discord.run(100);
            discord.client.join(SERVER, HOME);
            discord.run(200);
            assert_eq!(discord.step(), "joined");
            assert_eq!(discord.state["secure"], true);
            discord.check_talk();
        }
    }
}

#[test]
fn talks_without_call_encryption() {
    let mut discord = Discord::joined(AES, 0);
    assert_eq!(discord.state["secure"], false);
    discord.check_talk();
}

#[test]
fn shows_servers_and_people() {
    let mut discord = Discord::joined(AES, 1);
    let channels = &discord.state["servers"][0]["channels"];
    assert_eq!(channels.as_array().unwrap().len(), 2);
    assert_eq!(channels[0]["name"], "Hangout");
    assert_eq!(discord.state["people"][0]["name"], "Claud");
    assert_eq!(discord.state["people"][0]["talking"], false);
    discord.friend_says(&[0x78, 1, 2]);
    discord.run(40);
    assert_eq!(discord.state["people"][0]["talking"], true);
    discord.run(1000);
    assert_eq!(discord.state["people"][0]["talking"], false);
}

#[test]
fn finds_who_speaks_without_being_told() {
    let mut discord = Discord::new(AES, 1);
    discord.tell_speaker = false;
    discord.run(100);
    discord.client.join(SERVER, HOME);
    discord.run(200);
    discord.check_talk();
}

#[test]
fn counts_lost_and_drops_late_sound() {
    let mut discord = Discord::joined(AES, 1);
    discord.friend_says(&[0x78, 1]);
    let late = discord.friend_packet(&[0x78, 2]);
    discord.friend_says(&[0x78, 3]);
    discord.client.udp(&late);
    discord.client.udp(&late);
    discord.client.udp(&[0x80, 0x78, 1, 2, 3]);
    discord.client.udp(&[0x90; 200]);
    discord.run(20);
    let heard: Vec<_> = discord
        .heard
        .iter()
        .map(|(_, lost, data)| (*lost, data[1]))
        .collect();
    assert_eq!(heard, [(0, 1), (1, 3)]);
}

#[test]
fn ends_a_sentence_with_silence() {
    let mut discord = Discord::joined(AES, 1);
    discord.i_say(&[0x78, 1, 2]);
    discord.i_say(&[]);
    discord.run(1000);
    assert_eq!(discord.received.len(), 6);
    assert_eq!(discord.received[5], [0xf8, 0xff, 0xfe]);
    assert_eq!(discord.speaking, [1, 0]);
}

#[test]
fn comes_back_after_the_network_changes() {
    let mut discord = Discord::joined(AES, 1);
    discord.check_talk();
    for _ in 0..3 {
        discord.client.network_changed();
        discord.run(400);
        assert_eq!(discord.step(), "joined");
        discord.check_talk();
    }
    assert_eq!(discord.identifies, 1);
    assert_eq!(discord.resumes, 3);
}

#[test]
fn comes_back_after_no_network() {
    let mut discord = Discord::joined(AES, 1);
    discord.is_online = false;
    discord.gateway_up = false;
    discord.voice_up = false;
    discord.client.closed(Socket::Voice, 1006);
    discord.client.closed(Socket::Gateway, 1006);
    discord.run(120_000);
    assert_eq!(discord.step(), "joining");
    assert_eq!(discord.problem(), Some("network"));
    assert!(discord.gateway_opens < 20);
    discord.is_online = true;
    discord.run(20_000);
    assert_eq!(discord.step(), "joined");
    assert_eq!(discord.problem(), None);
    discord.check_talk();
}

#[test]
fn notices_a_dead_connection() {
    let mut discord = Discord::joined(AES, 1);
    discord.gateway_up = false;
    discord.voice_up = false;
    discord.run(130_000);
    assert_eq!(discord.step(), "joined");
    discord.check_talk();
}

#[test]
fn stays_for_an_hour() {
    let mut discord = Discord::joined(AES, 1);
    discord.run(3_600_000);
    assert_eq!((discord.gateway_opens, discord.voice_opens), (1, 1));
    discord.check_talk();
}

#[test]
fn moves_with_a_moderator() {
    let mut discord = Discord::joined(AES, 1);
    discord.channel = Some(OTHER);
    discord.voice_state();
    discord.voice_server();
    discord.run(200);
    assert_eq!(discord.state["channel"], OTHER.to_string());
    discord.check_talk();
}

#[test]
fn changes_channel_and_leaves() {
    let mut discord = Discord::joined(AES, 1);
    discord.client.join(SERVER, OTHER);
    discord.run(200);
    assert_eq!(discord.step(), "joined");
    discord.check_talk();
    discord.client.leave();
    discord.run(100);
    assert_eq!(discord.step(), "ready");
    assert_eq!(discord.channel, None);
    discord.heard.clear();
    discord.received.clear();
    discord.friend_says(&[0x78, 1]);
    discord.i_say(&[0x78, 1]);
    assert!(discord.heard.is_empty() && discord.received.is_empty());
}

#[test]
fn stops_when_removed() {
    let mut discord = Discord::joined(AES, 1);
    discord.client.closed(Socket::Voice, 4014);
    discord.channel = None;
    discord.voice_state();
    discord.run(20_000);
    assert_eq!(discord.step(), "ready");
    assert_eq!(discord.problem(), Some("removed"));
    assert_eq!(discord.voice_opens, 1);
}

#[test]
fn gives_up_on_a_channel_it_cant_join() {
    let mut discord = Discord::new(AES, 1);
    discord.refuse_join = true;
    discord.run(100);
    discord.client.join(SERVER, HOME);
    discord.run(25_000);
    assert_eq!(discord.step(), "ready");
    assert_eq!(discord.problem(), Some("join"));
}

#[test]
fn joins_the_saved_channel_at_start() {
    let mut discord = Discord::new(AES, 1);
    discord.client.join(SERVER, HOME);
    discord.run(300);
    assert_eq!(discord.step(), "joined");
    discord.check_talk();
}

#[test]
fn never_retries_a_wrong_token() {
    let mut discord = Discord::new(AES, 1);
    discord.run(20);
    discord.client.closed(Socket::Gateway, 4004);
    discord.run(600_000);
    assert_eq!(discord.step(), "failed");
    assert_eq!(discord.problem(), Some("token"));
    assert_eq!(discord.gateway_opens, 1);
}

#[test]
fn follows_a_downgrade_and_upgrade() {
    let mut discord = Discord::joined(AES, 1);
    discord.check_talk();
    discord.say_voice(json!({"op": 21, "d": {"transition_id": 9, "protocol_version": 0}}));
    discord.run(20);
    discord.dave = 0;
    discord.check_talk();
    discord.say_voice(json!({"op": 24, "d": {"epoch": 1, "protocol_version": 1}}));
    discord.dave = 1;
    discord.run(200);
    discord.check_talk();
}

#[test]
fn asks_again_after_a_bad_welcome() {
    let mut discord = Discord::joined(AES, 1);
    discord.say_voice_binary(29, &[0, 7, 1, 2, 3]);
    discord.run(200);
    assert_eq!(discord.invalid, 1);
    discord.check_talk();
}

#[test]
fn survives_rubbish() {
    let mut discord = Discord::joined(AES, 1);
    for operation in 0..40 {
        for data in [
            Value::Null,
            json!({}),
            json!([1]),
            json!("x"),
            json!({"seq": -5}),
        ] {
            let text = json!({"op": operation, "d": data}).to_string();
            if !matches!(operation, 2 | 4 | 7 | 8 | 9 | 10) {
                discord.client.text(Socket::Voice, text.as_bytes());
            }
        }
        for length in 0..60 {
            let mut message = vec![0, 1, operation];
            message.extend((0..length).map(|byte: u8| byte.wrapping_mul(37)));
            discord.client.binary(&message);
            discord.client.udp(&message);
        }
    }
    discord.client.text(Socket::Gateway, b"{");
    discord.run(1000);
}

#[test]
fn tells_discord_about_mute_and_deafen() {
    let mut discord = Discord::joined(AES, 1);
    assert_eq!(discord.quiet, (false, false));
    let opens = discord.voice_opens;
    for quiet in [(true, false), (true, true), (false, false)] {
        discord.client.set_quiet(quiet.0, quiet.1);
        discord.run(200);
        assert_eq!(discord.quiet, quiet);
        assert_eq!(discord.step(), "joined");
    }
    assert_eq!(discord.voice_opens, opens);
    discord.check_talk();
    discord.client.set_quiet(true, false);
    discord.client.leave();
    discord.run(200);
    discord.client.join(SERVER, HOME);
    discord.run(200);
    assert_eq!(discord.step(), "joined");
    assert_eq!(discord.quiet, (true, false));
}
