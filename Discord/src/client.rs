use crate::voice::{id, Credentials, Stage, Voice};
use crate::{random, Action, Socket};
use serde_json::{json, Value};
use std::collections::{BTreeMap, HashMap, VecDeque};

const GATEWAY: &str = "wss://gateway.discord.gg";
const INTENTS: u64 = 1 | 1 << 7;
const VOICE_CHANNEL: u64 = 2;
const JOIN_TIMEOUT: u64 = 10_000;
const READY_TIMEOUT: u64 = 20_000;
const MOST_FIRST_JOINS: u32 = 2;
const MOST_JOINS: u32 = 5;
const ANSWER_TIMEOUT: u64 = 10_000;
const LONGEST_WAIT: u64 = 15_000;

#[derive(Clone, Copy, PartialEq, Eq)]
enum Link {
    Waiting(u64),
    Opening(u64),
    Greeting(u64),
    Ready,
    Failed,
}

struct Channel {
    name: String,
    position: i64,
}

struct Person {
    channel: u64,
    name: String,
    avatar: String,
}

#[derive(Default)]
struct Server {
    name: String,
    channels: BTreeMap<u64, Channel>,
    people: HashMap<u64, Person>,
}

#[derive(Clone, Copy, PartialEq)]
struct Target {
    server: u64,
    channel: u64,
}

struct Join {
    since: u64,
    asked: bool,
    session: Option<String>,
    access: Option<(String, String)>,
}

pub struct Client {
    pub out: VecDeque<Action>,
    token: String,
    now: u64,
    link: Link,
    failures: u32,
    heartbeat: u64,
    next_heartbeat: u64,
    acked: bool,
    beat_at: u64,
    sequence: Option<u64>,
    session: Option<String>,
    resume_url: Option<String>,
    me: Option<u64>,
    my_name: String,
    application: Option<u64>,
    servers: BTreeMap<u64, Server>,
    target: Option<Target>,
    join: Option<Join>,
    joins: u32,
    has_joined: bool,
    voice: Option<Voice>,
    problem: Option<&'static str>,
    muted: bool,
    deafened: bool,
    state: String,
}

impl Client {
    pub fn new(token: &str) -> Self {
        Self {
            out: VecDeque::new(),
            token: token.trim().trim_start_matches("Bot ").to_string(),
            now: 0,
            link: Link::Waiting(0),
            failures: 0,
            heartbeat: 0,
            next_heartbeat: 0,
            acked: true,
            beat_at: 0,
            sequence: None,
            session: None,
            resume_url: None,
            me: None,
            my_name: String::new(),
            application: None,
            servers: BTreeMap::new(),
            target: None,
            join: None,
            joins: 0,
            has_joined: false,
            voice: None,
            problem: None,
            muted: false,
            deafened: false,
            state: String::new(),
        }
    }

    pub fn tick(&mut self, now: u64) {
        self.now = now;
        match self.link {
            Link::Waiting(until) if now >= until => self.open_gateway(),
            Link::Opening(since) | Link::Greeting(since) if now > since + READY_TIMEOUT => {
                self.gateway_lost();
            }
            _ => {}
        }
        if self.heartbeat > 0 {
            if !self.acked && now > self.beat_at + ANSWER_TIMEOUT {
                self.gateway_lost();
            } else if self.acked && now >= self.next_heartbeat {
                self.beat();
            }
        }
        if let Some(voice) = &mut self.voice {
            if !voice.tick(now, &mut self.out) {
                self.rejoin();
            }
        }
        if self.link == Link::Ready {
            if let Some(join) = &self.join {
                if now > join.since + JOIN_TIMEOUT {
                    self.rejoin();
                }
            }
        }
        self.publish();
    }

    pub fn join(&mut self, server: u64, channel: u64) {
        let target = Target { server, channel };
        if self.target == Some(target) {
            return;
        }
        if let Some(old) = self.target.filter(|old| old.server != server) {
            self.ask(old.server, None);
        }
        self.end_voice();
        self.target = Some(target);
        self.problem = None;
        self.joins = 0;
        self.has_joined = false;
        self.rejoin();
    }

    pub fn leave(&mut self) {
        if let Some(target) = self.target.take() {
            self.ask(target.server, None);
        }
        self.join = None;
        self.end_voice();
    }

    pub fn set_quiet(&mut self, muted: bool, deafened: bool) {
        if (self.muted, self.deafened) == (muted, deafened) {
            return;
        }
        self.muted = muted;
        self.deafened = deafened;
        if let Some(target) = self.target {
            self.ask(target.server, Some(target.channel));
        }
    }

    pub fn network_changed(&mut self) {
        if self.link == Link::Failed {
            return;
        }
        if matches!(self.link, Link::Waiting(_)) {
            self.link = Link::Waiting(self.now);
        } else {
            self.gateway_lost();
            self.failures = 0;
            self.link = Link::Waiting(self.now);
        }
        self.restart_voice();
    }

    pub fn opened(&mut self, socket: Socket) {
        match socket {
            Socket::Gateway => {
                if matches!(self.link, Link::Opening(_)) {
                    self.link = Link::Greeting(self.now);
                }
            }
            Socket::Voice => {
                if let Some(voice) = &mut self.voice {
                    voice.opened(&mut self.out);
                }
            }
        }
    }

    pub fn closed(&mut self, socket: Socket, code: i32) {
        match socket {
            Socket::Gateway => match code {
                4004 => self.fail("token"),
                4010..=4014 => self.fail("refused"),
                _ => {
                    if matches!(code, 4007 | 4009) {
                        self.session = None;
                    }
                    self.gateway_lost();
                }
            },
            Socket::Voice => match code {
                4014 | 4022 => {
                    self.end_voice();
                    if self.target.is_some() {
                        self.join = Some(Join {
                            since: self.now,
                            asked: false,
                            session: None,
                            access: None,
                        });
                    }
                }
                4017 => self.stop("encryption"),
                4001..=4021 => self.rejoin(),
                _ => {
                    if self
                        .voice
                        .as_ref()
                        .is_some_and(|voice| voice.stage == Stage::Ready)
                    {
                        self.restart_voice();
                    } else {
                        self.rejoin();
                    }
                }
            },
        }
    }

    pub fn text(&mut self, socket: Socket, text: &[u8]) {
        let Ok(message) = serde_json::from_slice::<Value>(text) else {
            return;
        };
        match socket {
            Socket::Gateway => self.gateway(&message),
            Socket::Voice => {
                if let Some(voice) = &mut self.voice {
                    voice.text(&message, self.now, &mut self.out);
                    if voice.stage == Stage::Ready {
                        self.joins = 0;
                        self.has_joined = true;
                    }
                }
            }
        }
    }

    pub fn binary(&mut self, message: &[u8]) {
        if let Some(voice) = &mut self.voice {
            voice.binary(message, &mut self.out);
        }
    }

    pub fn udp(&mut self, packet: &[u8]) {
        if let Some(voice) = &mut self.voice {
            voice.udp(packet, self.now, &mut self.out);
        }
    }

    pub fn send(&mut self, frame: &[u8]) {
        if let Some(voice) = &mut self.voice {
            voice.send(frame, self.now, &mut self.out);
        }
    }

    fn gateway(&mut self, message: &Value) {
        if let Some(sequence) = message["s"].as_u64() {
            self.sequence = Some(sequence);
        }
        let data = &message["d"];
        match message["op"].as_u64() {
            Some(0) => self.event(message["t"].as_str().unwrap_or(""), data),
            Some(1) => self.beat(),
            Some(7) => self.gateway_lost(),
            Some(9) => {
                if data.as_bool() != Some(true) {
                    self.session = None;
                }
                self.gateway_lost();
                self.link = Link::Waiting(self.now + 1000 + random() % 4000);
            }
            Some(10) => self.greet(data),
            Some(11) => self.acked = true,
            _ => {}
        }
    }

    fn greet(&mut self, data: &Value) {
        self.heartbeat = data["heartbeat_interval"].as_u64().unwrap_or(41_250);
        self.next_heartbeat = self.now + random() % self.heartbeat.max(1);
        self.acked = true;
        self.link = Link::Greeting(self.now);
        let message = if let (Some(session), Some(sequence)) = (&self.session, self.sequence) {
            json!({"op": 6, "d": {
                "token": self.token, "session_id": session, "seq": sequence,
            }})
        } else {
            json!({"op": 2, "d": {
                "token": self.token,
                "intents": INTENTS,
                "properties": {"os": "ios", "browser": "virl-mobile", "device": "virl-mobile"},
            }})
        };
        self.send_gateway(message);
    }

    fn event(&mut self, name: &str, data: &Value) {
        match name {
            "READY" => {
                self.session = data["session_id"].as_str().map(str::to_string);
                self.resume_url = data["resume_gateway_url"].as_str().map(str::to_string);
                self.me = id(&data["user"]["id"]);
                self.my_name = person_name(&Value::Null, &data["user"]);
                self.application = id(&data["application"]["id"]).or(self.me);
                self.servers.clear();
                self.linked();
                self.end_voice();
                self.join = None;
            }
            "RESUMED" => {
                self.linked();
                if self.target.is_some() && self.voice.is_none() {
                    self.rejoin();
                }
            }
            "GUILD_CREATE" => self.add_server(data),
            "GUILD_UPDATE" => {
                if let Some(server) = id(&data["id"]).and_then(|id| self.servers.get_mut(&id)) {
                    server.name = text(&data["name"]);
                }
            }
            "GUILD_DELETE" => {
                if let Some(server) = id(&data["id"]) {
                    let gone = data["unavailable"].as_bool() != Some(true);
                    if gone {
                        self.servers.remove(&server);
                    }
                    if gone && self.target.is_some_and(|target| target.server == server) {
                        self.stop("removed");
                    }
                }
            }
            "CHANNEL_CREATE" | "CHANNEL_UPDATE" => {
                if let Some(server) = id(&data["guild_id"]).and_then(|id| self.servers.get_mut(&id))
                {
                    add_channel(server, data);
                }
            }
            "CHANNEL_DELETE" => {
                if let (Some(server), Some(channel)) = (
                    id(&data["guild_id"]).and_then(|id| self.servers.get_mut(&id)),
                    id(&data["id"]),
                ) {
                    server.channels.remove(&channel);
                }
            }
            "VOICE_STATE_UPDATE" => self.voice_state(data),
            "VOICE_SERVER_UPDATE" => self.voice_server(data),
            _ => {}
        }
    }

    fn linked(&mut self) {
        self.link = Link::Ready;
        self.failures = 0;
        self.problem = self.problem.filter(|problem| *problem != "network");
    }

    fn add_server(&mut self, data: &Value) {
        let Some(server_id) = id(&data["id"]) else {
            return;
        };
        let mut server = Server {
            name: text(&data["name"]),
            ..Default::default()
        };
        for channel in data["channels"].as_array().into_iter().flatten() {
            add_channel(&mut server, channel);
        }
        let mut names = HashMap::new();
        for member in data["members"].as_array().into_iter().flatten() {
            if let Some(user) = id(&member["user"]["id"]) {
                let avatar = person_avatar(user, &member["user"]);
                names.insert(user, (person_name(member, &member["user"]), avatar));
            }
        }
        for state in data["voice_states"].as_array().into_iter().flatten() {
            if let (Some(user), Some(channel)) = (id(&state["user_id"]), id(&state["channel_id"])) {
                let (name, avatar) = names.get(&user).cloned().unwrap_or_default();
                server.people.insert(
                    user,
                    Person {
                        channel,
                        name,
                        avatar,
                    },
                );
            }
        }
        self.servers.insert(server_id, server);
        let is_target = self.target.is_some_and(|target| target.server == server_id);
        if is_target && self.voice.is_none() && self.join.is_none() {
            self.joins = 0;
            self.rejoin();
        }
    }

    fn voice_state(&mut self, data: &Value) {
        let (Some(server_id), Some(user)) = (id(&data["guild_id"]), id(&data["user_id"])) else {
            return;
        };
        let channel = id(&data["channel_id"]);
        if let Some(server) = self.servers.get_mut(&server_id) {
            let old = server.people.remove(&user);
            if let Some(channel) = channel {
                let name = person_name(&data["member"], &data["member"]["user"]);
                let (name, avatar) = if name.is_empty() {
                    old.map(|old| (old.name, old.avatar)).unwrap_or_default()
                } else {
                    (name, person_avatar(user, &data["member"]["user"]))
                };
                server.people.insert(
                    user,
                    Person {
                        channel,
                        name,
                        avatar,
                    },
                );
            }
        }
        if Some(user) == self.me {
            self.my_voice_state(server_id, channel, data);
        }
    }

    fn my_voice_state(&mut self, server: u64, channel: Option<u64>, data: &Value) {
        let Some(target) = self.target.filter(|target| target.server == server) else {
            return;
        };
        let Some(channel) = channel else {
            if self.join.as_ref().is_none_or(|join| !join.asked) {
                self.stop("removed");
            }
            return;
        };
        if channel != target.channel {
            self.target = Some(Target { server, channel });
            self.end_voice();
            if self.join.is_none() {
                self.join = Some(Join {
                    since: self.now,
                    asked: true,
                    session: None,
                    access: None,
                });
            }
        }
        if let Some(join) = &mut self.join {
            join.asked = false;
            join.session = data["session_id"].as_str().map(str::to_string);
        }
        self.start_voice();
    }

    fn voice_server(&mut self, data: &Value) {
        let server = id(&data["guild_id"]);
        if self
            .target
            .is_none_or(|target| Some(target.server) != server)
        {
            return;
        }
        let (Some(token), Some(endpoint)) = (data["token"].as_str(), data["endpoint"].as_str())
        else {
            return;
        };
        let session = self
            .voice
            .as_ref()
            .map(|voice| voice.credentials.session.clone());
        let join = self.join.get_or_insert(Join {
            since: self.now,
            asked: false,
            session,
            access: None,
        });
        join.access = Some((token.to_string(), endpoint.to_string()));
        self.start_voice();
    }

    fn start_voice(&mut self) {
        let (Some(target), Some(user), Some(join)) = (self.target, self.me, &self.join) else {
            return;
        };
        let (Some(session), Some((token, endpoint))) = (&join.session, &join.access) else {
            return;
        };
        let credentials = Credentials {
            server: target.server,
            channel: target.channel,
            user,
            session: session.clone(),
            token: token.clone(),
            endpoint: endpoint.clone(),
        };
        self.join = None;
        self.end_voice();
        self.voice = Some(Voice::new(credentials, self.now, &mut self.out));
    }

    fn restart_voice(&mut self) {
        if let Some(voice) = self.voice.take() {
            Voice::close(&mut self.out);
            self.voice = Some(Voice::new(voice.credentials, self.now, &mut self.out));
        }
    }

    fn rejoin(&mut self) {
        self.end_voice();
        let Some(target) = self.target else {
            return;
        };
        if self.link != Link::Ready {
            self.join = None;
            return;
        }
        self.joins += 1;
        if self.has_joined && self.acked {
            self.beat();
        }
        let most = if self.has_joined {
            MOST_JOINS
        } else {
            MOST_FIRST_JOINS
        };
        if self.joins > most {
            self.stop("join");
            return;
        }
        self.join = Some(Join {
            since: self.now,
            asked: true,
            session: None,
            access: None,
        });
        if self.joins > 1 {
            self.ask(target.server, None);
        }
        self.ask(target.server, Some(target.channel));
    }

    fn stop(&mut self, problem: &'static str) {
        self.leave();
        self.problem = Some(problem);
    }

    fn end_voice(&mut self) {
        if self.voice.take().is_some() {
            Voice::close(&mut self.out);
        }
    }

    fn fail(&mut self, problem: &'static str) {
        self.leave();
        self.link = Link::Failed;
        self.heartbeat = 0;
        self.problem = Some(problem);
        self.servers.clear();
        self.out.push_back(Action::Close(Socket::Gateway));
    }

    fn ask(&mut self, server: u64, channel: Option<u64>) {
        if self.link != Link::Ready {
            return;
        }
        self.send_gateway(json!({"op": 4, "d": {
            "guild_id": server.to_string(),
            "channel_id": channel.map(|channel| channel.to_string()),
            "self_mute": self.muted,
            "self_deaf": self.deafened,
        }}));
    }

    fn open_gateway(&mut self) {
        let url = self
            .resume_url
            .as_deref()
            .filter(|_| self.session.is_some())
            .unwrap_or(GATEWAY);
        self.out.push_back(Action::Open {
            socket: Socket::Gateway,
            url: format!("{url}/?v=10&encoding=json"),
        });
        self.link = Link::Opening(self.now);
    }

    fn gateway_lost(&mut self) {
        if matches!(self.link, Link::Waiting(_) | Link::Failed) {
            return;
        }
        self.out.push_back(Action::Close(Socket::Gateway));
        self.heartbeat = 0;
        self.failures += 1;
        if self.failures > 3 {
            self.session = None;
            self.problem = Some("network");
        }
        let wait = (500 << self.failures.min(5)).min(LONGEST_WAIT);
        self.link = Link::Waiting(self.now + wait);
    }

    fn beat(&mut self) {
        self.next_heartbeat = self.now + self.heartbeat;
        self.acked = false;
        self.beat_at = self.now;
        self.send_gateway(json!({"op": 1, "d": self.sequence}));
    }

    fn send_gateway(&mut self, message: Value) {
        self.out.push_back(Action::Text {
            socket: Socket::Gateway,
            text: message.to_string(),
        });
    }

    fn publish(&mut self) {
        let state = self.describe().to_string();
        if state != self.state {
            self.state.clone_from(&state);
            self.out.push_back(Action::State(state));
        }
    }

    fn describe(&self) -> Value {
        let step = match self.link {
            Link::Failed => "failed",
            Link::Ready if self.target.is_none() => "ready",
            _ if self.target.is_none() => "connecting",
            _ if self
                .voice
                .as_ref()
                .is_some_and(|voice| voice.stage == Stage::Ready) =>
            {
                "joined"
            }
            _ => "joining",
        };
        let servers: Vec<Value> = self
            .servers
            .iter()
            .map(|(id, server)| {
                let mut channels: Vec<_> = server.channels.iter().collect();
                channels.sort_by_key(|(id, channel)| (channel.position, **id));
                let channels: Vec<Value> = channels
                    .into_iter()
                    .map(|(id, channel)| {
                        let people = server
                            .people
                            .values()
                            .filter(|person| person.channel == *id);
                        json!({
                            "id": id.to_string(),
                            "name": channel.name,
                            "people": people.count(),
                        })
                    })
                    .collect();
                json!({"id": id.to_string(), "name": server.name, "channels": channels})
            })
            .collect();
        json!({
            "step": step,
            "problem": self.problem,
            "name": self.my_name,
            "application": self.application.map(|application| application.to_string()),
            "servers": servers,
            "server": self.target.map(|target| target.server.to_string()),
            "channel": self.target.map(|target| target.channel.to_string()),
            "secure": self.voice.as_ref().is_some_and(Voice::is_secure),
            "people": self.describe_people(),
        })
    }

    fn describe_people(&self) -> Vec<Value> {
        let Some(target) = self.target else {
            return vec![];
        };
        let Some(server) = self.servers.get(&target.server) else {
            return vec![];
        };
        let mut people: Vec<_> = server
            .people
            .iter()
            .filter(|(user, person)| person.channel == target.channel && Some(**user) != self.me)
            .collect();
        people.sort_by_key(|(user, _)| **user);
        people
            .into_iter()
            .map(|(user, person)| {
                let talking = self
                    .voice
                    .as_ref()
                    .is_some_and(|voice| voice.is_speaking(*user, self.now));
                json!({
                    "id": user.to_string(),
                    "name": person.name,
                    "avatar": person.avatar,
                    "talking": talking,
                })
            })
            .collect()
    }
}

fn add_channel(server: &mut Server, data: &Value) {
    let Some(id) = id(&data["id"]) else {
        return;
    };
    if data["type"].as_u64() != Some(VOICE_CHANNEL) {
        server.channels.remove(&id);
        return;
    }
    server.channels.insert(
        id,
        Channel {
            name: text(&data["name"]),
            position: data["position"].as_i64().unwrap_or(0),
        },
    );
}

fn person_avatar(id: u64, user: &Value) -> String {
    let is_safe = |hash: &&str| hash.bytes().all(|x| x.is_ascii_alphanumeric() || x == b'_');
    match user["avatar"].as_str().filter(is_safe) {
        Some(hash) => format!("https://cdn.discordapp.com/avatars/{id}/{hash}.png?size=64"),
        None => format!(
            "https://cdn.discordapp.com/embed/avatars/{}.png",
            (id >> 22) % 6
        ),
    }
}

fn person_name(member: &Value, user: &Value) -> String {
    [&member["nick"], &user["global_name"], &user["username"]]
        .into_iter()
        .find_map(Value::as_str)
        .unwrap_or("")
        .to_string()
}

fn text(value: &Value) -> String {
    value.as_str().unwrap_or("").to_string()
}
