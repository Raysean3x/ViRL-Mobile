use virldiscord::clean::{Cleaner, FRAME};
use virldiscord::ffi::*;

fn noise(seed: &mut u32) -> f32 {
    *seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
    (*seed >> 8) as f32 / (1 << 23) as f32 - 1.0
}

fn power(frame: &[f32]) -> f32 {
    frame.iter().map(|x| x * x).sum()
}

#[test]
fn drops_hiss_and_strong_mode_drops_clicks() {
    for strong in [false, true] {
        for loud in [0.01, 0.1, 0.2] {
            let mut cleaner = Cleaner::new(strong);
            let mut seed = 7;
            let (mut heard, mut before, mut after) = (0, 0.0, 0.0);
            for index in 0..1000 {
                let mut frame = [0.0; FRAME];
                for sample in frame.iter_mut() {
                    *sample = noise(&mut seed) * if index % 40 == 0 { loud } else { 0.01 };
                }
                before += power(&frame);
                heard += u32::from(cleaner.process(&mut frame));
                after += power(&frame);
            }
            let less = 10.0 * (before / f32::max(after, 1e-9)).log10();
            println!("strong {strong}, clicks {loud}: heard {heard} of 1000, {less:.0} dB less");
            assert!(less > 15.0 || !strong && loud > 0.01);
            assert!(heard < 150 || !strong && loud > 0.01);
        }
    }
}

#[test]
fn takes_odd_input() {
    unsafe {
        let cleaner = virl_discord_clean_new(true);
        let mut samples = vec![f32::NAN; 2 * FRAME + 5];
        virl_discord_clean(cleaner, samples.as_mut_ptr(), samples.len());
        assert!(samples[..2 * FRAME].iter().all(|x| x.is_finite()));
        let mut samples = vec![9.0; 40 * FRAME];
        virl_discord_clean(cleaner, samples.as_mut_ptr(), samples.len());
        assert!(samples.iter().all(|x| x.abs() <= 1.5));
        assert!(virl_discord_clean(cleaner, std::ptr::null_mut(), 5));
        virl_discord_clean_free(cleaner);
        virl_discord_clean_free(std::ptr::null_mut());
    }
}
