//! Keeps a voice and drops what is around it, before it goes to a call.

use nnnoiseless::DenoiseState;
use std::collections::VecDeque;

pub const FRAME: usize = DenoiseState::FRAME_SIZE;
const FRAMES_PER_SECOND: f32 = 100.0;
const SCALE: f32 = 32768.0;
const AHEAD: usize = 5;

struct Rules {
    open: f32,
    stay: f32,
    needed: u32,
    hold: u32,
    below: f32,
    fade: f32,
    quietest: f32,
}

const STANDARD: Rules = Rules {
    open: 0.6,
    stay: 0.3,
    needed: 3,
    hold: 40,
    below: 34.0,
    fade: 40.0,
    quietest: -56.0,
};
const STRONG: Rules = Rules {
    open: 0.85,
    stay: 0.5,
    needed: 3,
    hold: 25,
    below: 15.0,
    fade: 24.0,
    quietest: -52.0,
};

pub struct Cleaner {
    denoise: Box<DenoiseState<'static>>,
    rules: &'static Rules,
    waiting: VecDeque<[f32; FRAME]>,
    voice: f32,
    run: u32,
    stays: u32,
    left: u32,
    gain: f32,
}

fn decibels(frame: &[f32]) -> f32 {
    let power = frame.iter().map(|x| x * x).sum::<f32>() / frame.len() as f32;
    10.0 * power.max(1e-12).log10()
}

impl Cleaner {
    pub fn new(strong: bool) -> Self {
        Self {
            denoise: DenoiseState::new(),
            rules: if strong { &STRONG } else { &STANDARD },
            waiting: (0..AHEAD).map(|_| [0.0; FRAME]).collect(),
            voice: -28.0,
            run: 0,
            stays: 0,
            left: 0,
            gain: 0.0,
        }
    }

    /// Cleans one frame in place. It comes out `AHEAD` frames later, so the
    /// start of a word is still there once it is known to be one. Returns
    /// whether any of it can be heard.
    pub fn process(&mut self, frame: &mut [f32; FRAME]) -> bool {
        let mut input = [0.0; FRAME];
        for (to, from) in input.iter_mut().zip(frame.iter()) {
            *to = if from.is_finite() {
                from.clamp(-1.0, 1.0) * SCALE
            } else {
                0.0
            };
        }
        let mut clean = [0.0; FRAME];
        let chance = self.denoise.process_frame(&mut clean, &input);
        clean.iter_mut().for_each(|x| *x /= SCALE);
        self.decide(chance, decibels(&clean));
        self.waiting.push_back(clean);
        *frame = self.waiting.pop_front().unwrap_or(clean);
        let to = if self.left > 0 { 1.0 } else { 0.0 };
        let seconds = if to > self.gain { 0.01 } else { 0.08 };
        let step = 1.0 / (seconds * FRAMES_PER_SECOND * FRAME as f32);
        let mut heard = false;
        for sample in frame.iter_mut() {
            self.gain += (to - self.gain).clamp(-step, step);
            *sample *= self.gain;
            heard |= self.gain > 0.0;
        }
        heard
    }

    fn decide(&mut self, chance: f32, level: f32) {
        let rules = self.rules;
        let over = |below: f32| level > rules.quietest.max(self.voice - below);
        let (near, there) = (over(rules.below), over(rules.fade));
        if chance > 0.9 && level > rules.quietest {
            let speed = match level > self.voice {
                true => 0.05,
                false if near => 0.003,
                false => 0.0004,
            };
            self.voice = (self.voice + (level - self.voice) * speed).clamp(-46.0, -14.0);
        }
        self.run = if chance >= rules.open && near {
            self.run + 1
        } else {
            0
        };
        self.stays = if chance >= rules.stay && there {
            self.stays + 1
        } else {
            0
        };
        if self.run >= rules.needed || self.left > 0 && self.stays >= rules.needed {
            self.left = rules.hold + AHEAD as u32;
        } else {
            self.left = self.left.saturating_sub(1);
        }
    }
}
