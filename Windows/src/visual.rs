//! All measurements in DIPs until the last layout step. Match EdgeGlowBorderView.swift.
use serde::{Deserialize, Serialize};
use std::f32::consts::TAU;

#[derive(PartialEq, Eq, Clone, Copy, Serialize, Deserialize, Default)]
pub enum Style {
    #[default]
    Pill,
    Border,
    Hud,
    All,
}
#[derive(PartialEq, Eq, Clone, Copy, Serialize, Deserialize, Default)]
pub enum Scope {
    #[default]
    Primary,
    All,
    Cursor,
    Fixed,
}
#[derive(PartialEq, Eq, Clone, Copy, Serialize, Deserialize, Default)]
pub enum Motion {
    #[default]
    Breathe,
    Static,
    Pulse,
}

pub const COLORS: [(u32, u32); 6] = [
    (0x30D158, 0x00C7BE),
    (0x0A84FF, 0x5AC8FA),
    (0xBF5AF2, 0x5E5CE6),
    (0xFF9F0A, 0xFFCC00),
    (0xFF375F, 0xFF6482),
    (0x00C7BE, 0x5E5CE6),
];
pub const AURORA: [u32; 8] = [
    0x00F5FF, 0x2E7DFF, 0x9D4EDD, 0xFF2E93, 0xFF5E3A, 0xFFCC00, 0x00F58A, 0x00F5FF,
];

#[derive(Clone, Copy, Debug)]
pub struct Strip {
    pub x: i32,
    pub y: i32,
    pub w: i32,
    pub h: i32,
}

pub fn strips(w: i32, h: i32, dpi: f32) -> [Strip; 4] {
    let b = ((32. * dpi).ceil() as i32).min(w / 3).min(h / 3);
    [
        Strip {
            x: 0,
            y: 0,
            w,
            h: b,
        },
        Strip {
            x: 0,
            y: h - b,
            w,
            h: b,
        },
        Strip {
            x: 0,
            y: b,
            w: b,
            h: h - 2 * b,
        },
        Strip {
            x: w - b,
            y: b,
            w: b,
            h: h - 2 * b,
        },
    ]
}
pub fn spring(t: f32, response: f32, z: f32) -> f32 {
    if t >= 0.8 {
        return 1.;
    }
    let a = t * TAU / response;
    let w = (1. - z * z).sqrt();
    1. - (-z * a).exp() * ((w * a).cos() + z / w * (w * a).sin())
}

pub fn rgb(n: u32) -> [f32; 3] {
    [
        ((n >> 16) & 255) as f32 / 255.,
        ((n >> 8) & 255) as f32 / 255.,
        (n & 255) as f32 / 255.,
    ]
}

// Interpolate in OKLab once. A small shared ramp avoids pow/cbrt in either
// rendering path, while preserving the bright yellow-to-mint transition.
const SAMPLES: usize = 16;
const STOPS: usize = 7 * SAMPLES + 1;
fn lab(code: u32) -> [f32; 3] {
    let [r, g, b] = rgb(code).map(|v| {
        if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
    });
    let l = (0.41222147*r + 0.53633255*g + 0.05144599*b).cbrt();
    let m = (0.21190350*r + 0.68069955*g + 0.10739696*b).cbrt();
    let s = (0.08830246*r + 0.28171884*g + 0.62997870*b).cbrt();
    [
        0.21045426*l + 0.79361779*m - 0.00407205*s,
        1.97799850*l - 2.42859221*m + 0.45059371*s,
        0.02590404*l + 0.78277177*m - 0.80867577*s,
    ]
}
fn srgb([light, a, b]: [f32; 3]) -> [f32; 3] {
    let l = (light + 0.39633778*a + 0.21580376*b).powi(3);
    let m = (light - 0.10556135*a - 0.06385417*b).powi(3);
    let s = (light - 0.08948418*a - 1.29148555*b).powi(3);
    [
        4.07674166*l - 3.30771159*m + 0.23096993*s,
        -1.26843800*l + 2.60975740*m - 0.34131940*s,
        -0.00419609*l - 0.70341861*m + 1.70761470*s,
    ].map(|v| {
        if v <= 0.0031308 { v.max(0.) * 12.92 } else { 1.055 * v.min(1.).powf(1. / 2.4) - 0.055 }
    })
}
fn palette(theme: usize) -> &'static [[f32; 4]; STOPS] {
    static PALETTES: [std::sync::OnceLock<[[f32; 4]; STOPS]>; 6] =
        [const { std::sync::OnceLock::new() }; 6];
    PALETTES[theme].get_or_init(|| {
        let (a, b) = COLORS[theme];
        let codes = if theme == 5 { AURORA } else { [0xffffff, a, b, a, 0xffffff, 0, 0, 0] };
        let colors = codes.map(lab);
        let alpha = |i: usize| if codes[i] == 0xffffff { 0.85 } else { 1. };
        std::array::from_fn(|k| {
            let i = k / SAMPLES;
            if k % SAMPLES == 0 {
                let [r, g, b] = rgb(codes[i]);
                return [r, g, b, alpha(i)];
            }
            let t = (k % SAMPLES) as f32 / SAMPLES as f32;
            let mix = |a: f32, b: f32| a + t * (b - a);
            let [r, g, b] = srgb(std::array::from_fn(|j| mix(colors[i][j], colors[i + 1][j])));
            [r, g, b, mix(alpha(i), alpha(i + 1))]
        })
    })
}

// Normalized outer/core coverage at pixel centers, fitted jointly to
// seven frames of the actual 3 pt / 75% SwiftUI Aurora window at 1x.
// z carries subpixel coverage at the inside corner of the crisp stroke.
// The remaining settings use the width- and DPI-dependent analytic model.
const MAC_PROFILE: [[f32; 4]; 21] = [
    [1., 1., 0., 0.], [1., 1., 0., 0.], [1., 1., 0., 0.],
    [0.75240, 0.315, 0.131, 0.],
    [0.68775, 0.165, 0., 0.],
    [0.62852, 0.062, 0., 0.],
    [0.54409, 0.024, 0., 0.],
    [0.46457, 0.007, 0., 0.],
    [0.39713, 0., 0., 0.],
    [0.32148, 0., 0., 0.],
    [0.26097, 0., 0., 0.],
    [0.20928, 0., 0., 0.],
    [0.16389, 0., 0., 0.],
    [0.12481, 0., 0., 0.],
    [0.09203, 0., 0., 0.],
    [0.06051, 0., 0., 0.],
    [0.04034, 0., 0., 0.],
    [0.02648, 0., 0., 0.],
    [0.01261, 0., 0., 0.],
    [0.00883, 0., 0., 0.],
    [0.; 4],
];

// Layout shared with shader.rs. All colors are premultiplied on output.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Frame {
    pub extent: [f32; 4], // physical screen and offset of this strip
    pub params: [f32; 4], // DIP scale, line thickness, glow, final alpha
    pub phase: [f32; 4],  // turns, bloom offset, number of intervals, white glint
    pub stops: [[f32; 4]; STOPS],
    profile: [[f32; 4]; 21],
}
pub struct Edge {
    pub theme: usize,
    pub glow: f32,
    pub width: f32,
    pub motion: Motion,
}
impl Edge {
    pub fn frame(&self, size: (i32, i32), dpi: f32, time: f64, age: f32, alpha: f32) -> Frame {
        let aurora = self.theme == 5;
        let spin = aurora || self.motion == Motion::Breathe;
        let turns = if spin {
            (time / if aurora { 4.2 } else { 7. }).fract() as f32
        } else {
            0.
        };
        let opacity = match self.motion {
            Motion::Static => 0.96,
            Motion::Breathe => 0.81 + 0.19 * ((time / 2.8).fract() as f32 * TAU).sin(),
            Motion::Pulse => 0.66 + 0.34 * (1. - age / 1.35).max(0.).powi(2),
        };
        Frame {
            extent: [size.0 as f32, size.1 as f32, 0., 0.],
            params: [dpi, self.width, self.glow, alpha.clamp(0., 1.) * opacity],
            phase: [
                turns,
                if aurora { 22. / 360. } else { 0. },
                if aurora { 7. } else { 4. },
                (if aurora { 0.45 } else { 0.3 }) * self.glow.max(0.35),
            ],
            stops: *palette(self.theme),
            profile: MAC_PROFILE,
        }
    }
}
impl Frame {
    fn gradient(&self, turn: f32) -> [f32; 4] {
        let p = turn.rem_euclid(1.) * self.phase[2] * SAMPLES as f32;
        let lo = (p as usize).min(STOPS - 2);
        let u = p - lo as f32;
        std::array::from_fn(|i| self.stops[lo][i] * (1. - u) + self.stops[lo + 1][i] * u)
    }

    // Approximate the two SwiftUI blurred strokes with finite-support
    // quintic profiles, calibrated at 3 pt and 75% glow. Blur the union of
    // both axes before compositing rather than folding the corner diagonally.
    fn profile(&self, i: i32) -> [f32; 4] {
        let [scale, w, g, _] = self.params;
        let d = (i as f32 + 0.5) / scale;
        let blur = |half: f32, span: f32| {
            let t = (0.5 + (half - d) / (2. * span)).clamp(0., 1.);
            t * t * t * (t * (t * 6. - 15.) + 10.)
        };
        let radius = 2.5 + 4.5 * g;
        let cover = |width: f32| ((width - d) * scale + 0.5).clamp(0., 1.);
        if self.measured() {
            let [outer, core, _, _] = self.profile[i.min(20) as usize];
            return [outer, core, cover(w), cover(0.6)];
        }
        [
            blur(2. + 0.7 * w + 4. * g - 0.05 * radius, 2.46 * radius),
            blur((0.9 * w).max(2.25), 5.68),
            cover(w),
            cover(0.6f32.max(w * 0.2)),
        ]
    }

    fn measured(&self) -> bool {
        self.phase[2] == 7. && self.params[..3] == [1., 3., 0.75]
    }

    pub fn software(&self, s: Strip, pixels: &mut [u32]) {
        let [w, h, _, _] = self.extent;
        let [_, _, glow, opacity] = self.params;
        let [phase, shift, count, glint] = self.phase;
        let g = if glow > 0.01 { glow } else { 0. };
        let halo = g * if count > 4. { 0.8 } else { 0.6 };
        let band = s.w.min(s.h);
        let ramp: Vec<_> = (0..band).map(|i| self.profile(i)).collect();
        for (i, pixel) in pixels.iter_mut().enumerate() {
            let x = s.x + (i as i32 % s.w);
            let y = s.y + (i as i32 / s.w);
            let dx = x.min(w as i32 - 1 - x);
            let dy = y.min(h as i32 - 1 - y);
            let [mut outer, mut core, mut rim, white] = ramp[dx.min(dy) as usize];
            if let Some(other) = ramp.get(dx.max(dy) as usize) {
                if self.measured() && dx == dy {
                    rim += self.profile[dx.min(20) as usize][2];
                }
                outer += (1. - outer) * other[0];
                core += (1. - core) * other[1];
            }
            if outer <= 0. && core <= 0. && rim <= 0. {
                *pixel = 0;
                continue;
            }
            let angle = (y as f32 + 0.5 - h / 2.).atan2(x as f32 + 0.5 - w / 2.) / TAU - phase;
            let c = self.gradient(angle);
            let bloom = self.gradient(angle - shift);
            let masks = [outer * halo, core * 0.9 * g, rim, white * glint];
            let mut out = [0f32; 4];
            for (col, weight) in [c, bloom, c, [1.; 4]].iter().zip(masks) {
                let a = col[3] * weight;
                for j in 0..4 {
                    out[j] += (if j == 3 { 1. } else { col[j] } - out[j]) * a;
                }
            }
            let [r, g, b, a] = out.map(|v| (v * opacity * 255.).round() as u8);
            *pixel = u32::from_le_bytes([b, g, r, a]);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn narrow_surfaces_never_overlap() {
        for (w, h, dpi) in [(3840, 2160, 1.5), (1080, 1920, 1.), (1921, 1081, 1.25)] {
            let s = strips(w, h, dpi);
            let b = s[0].h;
            assert_eq!(
                s.iter().map(|p| p.w * p.h).sum::<i32>(),
                w * h - (w - 2 * b) * (h - 2 * b)
            );
            for y in 0..h {
                for x in [0, b - 1, b, w / 2, w - b - 1, w - b, w - 1] {
                    let hits = s
                        .iter()
                        .filter(|t| x >= t.x && y >= t.y && x < t.x + t.w && y < t.y + t.h)
                        .count();
                    assert_eq!(
                        hits,
                        usize::from(x < b || x >= w - b || y < b || y >= h - b)
                    );
                }
            }
        }
    }
    #[test]
    fn timing_and_premultiplied_alpha() {
        let e = Edge {
            theme: 5,
            glow: 0.,
            width: 3.,
            motion: Motion::Breathe,
        };
        let f = e.frame((1920, 1080), 1., 4.2, 0., 1.);
        assert_eq!(f.phase[0], 0.);
        assert_eq!(f.stops[STOPS - 1], f.stops[0]);
        assert_eq!(std::mem::size_of::<Frame>(), 16 * (3 + 113 + 21));
        assert_eq!(spring(0., 0.42, 0.78), 0.);
        assert_eq!(spring(1., 0.42, 0.78), 1.);
        let strip = strips(1920, 1080, 1.)[0];
        let mut pixels = vec![0; (strip.w * strip.h) as usize];
        f.software(strip, &mut pixels);
        assert!(pixels[0] >> 24 > 0);
        assert_eq!(pixels[3 * 1920 + 100], 0);
        for p in pixels {
            let [b, g, r, a] = p.to_le_bytes();
            assert!(r <= a && g <= a && b <= a);
        }
    }

    #[test]
    fn mac_aurora_midpoints_and_glow_cross_sections() {
        let frame = Edge {
            theme: 5, glow: 0.75, width: 3., motion: Motion::Breathe,
        }.frame((740, 410), 1., 0.7, 1., 1.);
        // sRGB midpoints sampled from the Mac overlay, and alpha normalized
        // to the opaque rim (the breathing animation changes total opacity).
        let refs = [
            [24,186,255], [117,105,238], [205,74,186], [255,75,110],
            [255,152,45], [182,227,95], [0,246,201],
        ];
        for (i, expected) in refs.iter().enumerate() {
            let color = frame.gradient((i as f32 + 0.5) / 7.);
            for j in 0..3 {
                assert!((color[j] * 255. - expected[j] as f32).abs() < 2.);
            }
        }
        let strip = strips(740, 410, 1.)[0];
        let mut pixels = vec![0; (strip.w * strip.h) as usize];
        frame.software(strip, &mut pixels);
        let straight = [251,251,251,143,120,101,85,71,60,48,39,32,25,19,14,9,6,4,2,1,0];
        let corner = [212,212,212,160,135,118,105,92,81,69,58,47,38,29,22,15,10,6,3,2,0];
        for i in 0..straight.len() {
            let a = (pixels[i * 740 + 370] >> 24) as f32;
            let b = (pixels[i * 741] >> 24) as f32;
            assert!((a - straight[i] as f32 * 255. / 251.).abs() < 2.);
            assert!((b - corner[i] as f32 * 255. / 212.).abs() < 2.);
        }
    }
}
