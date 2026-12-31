use davey::{DaveSession, MediaType, ProposalsOperationType};
use std::collections::HashMap;
use std::num::NonZeroU16;

const SILENCE: [u8; 3] = [0xf8, 0xff, 0xfe];
const PASSTHROUGH_SECONDS: u32 = 10;
const MOST_FAILURES: u32 = 36;

pub enum Reply {
    KeyPackage(Vec<u8>),
    CommitWelcome(Vec<u8>),
    Ready(u16),
    Invalid(u16),
}

pub struct Dave {
    user: u64,
    channel: u64,
    version: u16,
    session: Option<DaveSession>,
    transitions: HashMap<u16, u16>,
    last_transition: u16,
    failures: u32,
    recovering: bool,
}

impl Dave {
    pub fn new(version: u16, user: u64, channel: u64) -> Self {
        Self {
            user,
            channel,
            version,
            session: None,
            transitions: HashMap::new(),
            last_transition: 0,
            failures: 0,
            recovering: false,
        }
    }

    pub fn is_secure(&self) -> bool {
        self.version != 0 && self.session.as_ref().is_some_and(DaveSession::is_ready)
    }

    pub fn start(&mut self) -> Vec<Reply> {
        let Some(version) = NonZeroU16::new(self.version) else {
            if let Some(session) = &mut self.session {
                let _ = session.reset();
                session.set_passthrough_mode(true, Some(PASSTHROUGH_SECONDS));
            }
            return vec![];
        };
        let started = match &mut self.session {
            Some(session) => session
                .reinit(version, self.user, self.channel, None)
                .is_ok(),
            None => {
                self.session = DaveSession::new(version, self.user, self.channel, None).ok();
                self.session.is_some()
            }
        };
        if !started {
            return vec![];
        }
        self.session
            .as_mut()
            .and_then(|session| session.create_key_package().ok())
            .map(Reply::KeyPackage)
            .into_iter()
            .collect()
    }

    pub fn prepare_epoch(&mut self, epoch: u64, version: u16) -> Vec<Reply> {
        if epoch != 1 {
            return vec![];
        }
        self.version = version;
        self.start()
    }

    pub fn prepare_transition(&mut self, transition: u16, version: u16) -> Vec<Reply> {
        self.queue(transition, version);
        if transition == 0 {
            return vec![];
        }
        if version == 0 {
            if let Some(session) = &mut self.session {
                session.set_passthrough_mode(true, None);
            }
        }
        vec![Reply::Ready(transition)]
    }

    pub fn execute_transition(&mut self, transition: u16) {
        let Some(version) = self.transitions.remove(&transition) else {
            return;
        };
        if let Some(session) = &mut self.session {
            let _ = session.execute_transition(transition);
        }
        self.finish(transition, version);
    }

    pub fn external_sender(&mut self, payload: &[u8]) {
        if let Some(session) = &mut self.session {
            let _ = session.set_external_sender(payload);
        }
    }

    pub fn proposals(&mut self, payload: &[u8], users: &[u64]) -> Vec<Reply> {
        let (Some(session), Some((kind, proposals))) = (&mut self.session, payload.split_first())
        else {
            return vec![];
        };
        let kind = if *kind == 0 {
            ProposalsOperationType::APPEND
        } else {
            ProposalsOperationType::REVOKE
        };
        match session.process_proposals(kind, proposals, Some(users)) {
            Ok(Some(answer)) => {
                let mut message = answer.commit;
                message.extend(answer.welcome.unwrap_or_default());
                vec![Reply::CommitWelcome(message)]
            }
            _ => vec![],
        }
    }

    pub fn commit(&mut self, payload: &[u8]) -> Vec<Reply> {
        let Some((transition, commit)) = split_transition(payload) else {
            return vec![];
        };
        let Some(session) = &mut self.session else {
            return vec![];
        };
        match session.process_commit(commit, None) {
            Ok(true) => self.accept(transition),
            Ok(false) => vec![],
            Err(_) => self.recover(transition),
        }
    }

    pub fn welcome(&mut self, payload: &[u8]) -> Vec<Reply> {
        let Some((transition, welcome)) = split_transition(payload) else {
            return vec![];
        };
        let Some(session) = &mut self.session else {
            return vec![];
        };
        match session.process_welcome(welcome, None) {
            Ok(()) => self.accept(transition),
            Err(_) => self.recover(transition),
        }
    }

    pub fn encrypt(&mut self, frame: &[u8]) -> Option<Vec<u8>> {
        if self.version == 0 || frame == SILENCE {
            return Some(frame.to_vec());
        }
        let session = self.session.as_mut()?;
        session
            .encrypt_opus(frame)
            .ok()
            .map(|frame| frame.into_owned())
    }

    pub fn decrypt(&mut self, user: u64, frame: &[u8]) -> (Option<Vec<u8>>, Vec<Reply>) {
        if frame == SILENCE {
            return (Some(frame.to_vec()), vec![]);
        }
        let Some(session) = &mut self.session else {
            return ((self.version == 0).then(|| frame.to_vec()), vec![]);
        };
        if self.version == 0 && !session.can_passthrough(user) {
            return (Some(frame.to_vec()), vec![]);
        }
        match session.decrypt(user, MediaType::AUDIO, frame) {
            Ok(frame) => {
                self.failures = 0;
                (Some(frame), vec![])
            }
            Err(_) => (None, self.fail()),
        }
    }

    pub fn find_user(&mut self, frame: &[u8], users: &[u64]) -> Option<(u64, Vec<u8>)> {
        let session = self.session.as_mut().filter(|_| self.version != 0)?;
        users.iter().find_map(|user| {
            session
                .decrypt(*user, MediaType::AUDIO, frame)
                .ok()
                .map(|frame| (*user, frame))
        })
    }

    fn queue(&mut self, transition: u16, version: u16) {
        if let Some(session) = &mut self.session {
            let _ = session.prepare_transition(transition, version);
        }
        if transition == 0 {
            self.finish(transition, version);
        } else {
            self.transitions.insert(transition, version);
        }
    }

    fn finish(&mut self, transition: u16, version: u16) {
        self.version = version;
        self.last_transition = transition;
        self.recovering = false;
        self.failures = 0;
        if let Some(session) = &mut self.session {
            session.set_passthrough_mode(version == 0, Some(PASSTHROUGH_SECONDS));
        }
    }

    fn accept(&mut self, transition: u16) -> Vec<Reply> {
        self.queue(transition, self.version);
        if transition == 0 {
            vec![]
        } else {
            vec![Reply::Ready(transition)]
        }
    }

    fn fail(&mut self) -> Vec<Reply> {
        if self.recovering || !self.transitions.is_empty() {
            return vec![];
        }
        self.failures += 1;
        if self.failures > MOST_FAILURES {
            return self.recover(self.last_transition);
        }
        vec![]
    }

    fn recover(&mut self, transition: u16) -> Vec<Reply> {
        if self.recovering {
            return vec![];
        }
        self.recovering = true;
        self.failures = 0;
        let mut replies = vec![Reply::Invalid(transition)];
        replies.extend(self.start());
        replies
    }
}

fn split_transition(payload: &[u8]) -> Option<(u16, &[u8])> {
    let (transition, rest) = payload.split_at_checked(2)?;
    Some((u16::from_be_bytes([transition[0], transition[1]]), rest))
}
