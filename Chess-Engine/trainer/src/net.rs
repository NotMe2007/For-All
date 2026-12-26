// ZenX Chess Engine in Rust - the small evaluation net (768 -> H x2 -> 1, squared clipped ReLU, 8 output buckets)
use std::fs;
const fn parse(s: &str) -> usize { let b = s.as_bytes(); let mut i = 0; let mut v = 0; while i < b.len() { v = v * 10 + (b[i] - b'0') as usize; i += 1; } v }
pub const H: usize = parse(match option_env!("NN_H") { Some(s) => s, None => "48" });
pub const NB: usize = 8;
pub const QA: f32 = 256.0;
pub const QO: f32 = 1024.0;
pub const SCALE: f64 = 400.0;

pub struct Net {
    pub ft: Vec<[f32; H]>,         // 768 features (relative colour * 384 + type * 64 + square)
    pub fb: [f32; H],
    pub out: Vec<[f32; 2 * H]>,    // per bucket
    pub ob: [f32; NB],
}
impl Net {
    pub fn zero() -> Net { Net { ft: vec![[0.0; H]; 768], fb: [0.0; H], out: vec![[0.0; 2 * H]; NB], ob: [0.0; NB] } }
    pub fn load(path: &str) -> Net {
        let d = fs::read(path).unwrap_or_else(|_| panic!("no net {}", path));
        let want = 2 * (768 * H + H + NB * 2 * H + NB);
        assert!(d.len() == want, "net {} has {} bytes, H={} wants {}", path, d.len(), H, want);
        let mut n = Net::zero();
        let mut i = 0;
        let mut next = |q: f32| { let v = i16::from_le_bytes([d[i], d[i + 1]]) as f32 / q; i += 2; v };
        for f in 0..768 { for h in 0..H { n.ft[f][h] = next(QA); } }
        for h in 0..H { n.fb[h] = next(QA); }
        for b in 0..NB { for h in 0..2 * H { n.out[b][h] = next(QO); } }
        for b in 0..NB { n.ob[b] = next(QO); }
        n
    }
    pub fn save(&self, path: &str) {
        let mut d: Vec<u8> = vec![];
        let mut put = |v: f32, q: f32| { let x = (v * q).round().max(-32767.0).min(32767.0) as i16; d.extend_from_slice(&x.to_le_bytes()); };
        for f in 0..768 { for h in 0..H { put(self.ft[f][h], QA); } }
        for h in 0..H { put(self.fb[h], QA); }
        for b in 0..NB { for h in 0..2 * H { put(self.out[b][h], QO); } }
        for b in 0..NB { put(self.ob[b], QO); }
        fs::write(path, d).unwrap();
    }
}
