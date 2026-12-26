// trainer: plain CPU Adam for the small net
use crate::eng::*; use crate::net::*;
use std::fs; use std::sync::Arc; use std::time::Instant;
pub const REC: usize = 28;
pub fn pack(e: &Eng, score: i32) -> [u8; REC] {
    let mut r = [0u8; REC]; let mut occ = 0u64; let mut n = 0;
    for i in 0..64 { let p = e.board[from64(i)]; if p != 0 { occ |= 1 << i; r[8 + n / 2] |= (p - 1) << (4 * (n & 1)); n += 1; } }
    r[..8].copy_from_slice(&occ.to_le_bytes()); r[24..26].copy_from_slice(&(score as i16).to_le_bytes()); r[27] = e.side as u8; r
}
struct G { ft: Vec<[f32; H]>, fb: [f32; H], out: Vec<[f32; 2 * H]>, ob: [f32; NB], loss: f64 }
impl G { fn new() -> G { G { ft: vec![[0.0; H]; 768], fb: [0.0; H], out: vec![[0.0; 2 * H]; NB], ob: [0.0; NB], loss: 0.0 } }
    fn clear(&mut self) { for a in self.ft.iter_mut() { *a = [0.0; H]; } self.fb = [0.0; H]; for a in self.out.iter_mut() { *a = [0.0; 2 * H]; } self.ob = [0.0; NB]; self.loss = 0.0; } }
fn feats(r: &[u8], f: &mut [[u16; 32]; 2]) -> (usize, usize) {
    let mut occ = u64::from_le_bytes(r[..8].try_into().unwrap()); let us = r[27] as usize;
    let mut pc = [(0u8, 0u8); 32]; let mut n = 0; let mut kf = [0u8; 2];
    while occ != 0 { let s = occ.trailing_zeros() as u8; occ &= occ - 1; let p = r[8 + n / 2] >> (4 * (n & 1)) & 15; pc[n] = (p, s); if p == 5 { kf[0] = s & 7; } if p == 11 { kf[1] = s & 7; } n += 1; }
    for (i, c) in [us, us ^ 1].iter().enumerate() { let c = *c; let mir = kf[c] >= 4;
        for j in 0..n { let (p, s) = pc[j]; let col = (p / 6) as usize; let mut q = s; if c == 1 { q ^= 56; } if mir { q ^= 7; } f[i][j] = ((col ^ c) * 384 + (p % 6) as usize * 64 + q as usize) as u16; } }
    (n, (n - 2) / 4)
}
#[inline(never)]
fn grad(net: &Net, data: &[u8], g: &mut G, wdl: f32, back: bool) {
    let mut f = [[0u16; 32]; 2];
    for r in data.chunks_exact(REC) {
        let (n, b) = feats(r, &mut f);
        let sc = i16::from_le_bytes([r[24], r[25]]) as f32; let res = r[26] as f32 / 2.0;
        let t = (1.0 - wdl) / (1.0 + (-sc / 400.0).exp()) + wdl * res;
        let mut a = [net.fb; 2];
        for c in 0..2 { for j in 0..n { let w = &net.ft[f[c][j] as usize]; let x = &mut a[c]; for i in 0..H { x[i] += w[i]; } } }
        let o = &net.out[b]; let mut s = net.ob[b]; let mut v = [[0f32; H]; 2];
        for c in 0..2 { let (x, y) = (&a[c], &mut v[c]); for i in 0..H { y[i] = x[i].max(0.0).min(1.0); } }
        let mut acc = [0f32; 8];
        for c in 0..2 { for i in 0..H { acc[i & 7] += v[c][i] * v[c][i] * o[c * H + i]; } } for i in 0..8 { s += acc[i]; }
        let p = 1.0 / (1.0 + (-s).exp()); let d = p - t; g.loss += (d * d) as f64;
        if !back { continue; }
        let gs = 2.0 * d * p * (1.0 - p); g.ob[b] += gs; let go = &mut g.out[b];
        for c in 0..2 { let mut ga = [0f32; H];
            for i in 0..H { let q = v[c][i]; go[c * H + i] += gs * q * q; ga[i] = if a[c][i] > 0.0 && a[c][i] < 1.0 { gs * o[c * H + i] * 2.0 * q } else { 0.0 }; }
            for i in 0..H { g.fb[i] += ga[i]; }
            for j in 0..n { let x = &mut g.ft[f[c][j] as usize]; for i in 0..H { x[i] += ga[i]; } } }
    }
}
fn flat(n: &mut Net) -> Vec<*mut f32> { let mut v = vec![]; for a in n.ft.iter_mut() { for x in a.iter_mut() { v.push(x as *mut f32); } } for x in n.fb.iter_mut() { v.push(x); } for a in n.out.iter_mut() { for x in a.iter_mut() { v.push(x); } } for x in n.ob.iter_mut() { v.push(x); } v }
// train <out> <epochs> <threads> <wdl%> <init net or -> <files...>
pub fn train(a: &[String]) {
    let (outp, epochs, th, wdl) = (&a[0], a[1].parse::<f64>().unwrap(), a[2].parse::<usize>().unwrap(), a[3].parse::<f32>().unwrap() / 100.0);
    let mut data: Vec<u8> = vec![]; for f in &a[5..] { let d = fs::read(f).unwrap(); data.extend_from_slice(&d[..d.len() / REC * REC]); }
    let total = data.len() / REC; let mut rng = Rng(77);
    for i in (1..total).rev() { let j = rng.below(i + 1); if i != j { let (x, y) = data.split_at_mut(i * REC); x[j * REC..j * REC + REC].swap_with_slice(&mut y[..REC]); } }
    let nval = (total / 50).min(200000); let (val, tr) = data.split_at(nval * REC); let ntr = tr.len() / REC;
    println!("{} positions, {} for checking, H={}", total, nval, H);
    let mut net = if a[4] == "-" { let mut n = Net::zero(); let mut u = || rng.below(1 << 20) as f32 / (1 << 19) as f32 - 1.0;
        for x in n.ft.iter_mut() { for y in x.iter_mut() { *y = u() * 0.1; } } for y in n.fb.iter_mut() { *y = 0.1 + u() * 0.1; } for x in n.out.iter_mut() { for y in x.iter_mut() { *y = u() * 0.2; } } n } else { Net::load(&a[4]) };
    let bs = 16384usize; let nb = ntr / bs; let steps = (epochs * nb as f64) as usize; let np = 768 * H + H + NB * 2 * H + NB;
    let (mut m, mut v) = (vec![0f32; np], vec![0f32; np]); let mut gs: Vec<G> = (0..th).map(|_| G::new()).collect();
    let t0 = Instant::now(); let (mut lsum, mut lcnt) = (0.0, 0usize); let lr0 = if a[4] == "-" { 0.002f64 } else { 0.0007 };
    for st in 0..steps {
        let bi = st % nb; let off = (st / nb * 7919) % (ntr - nb * bs + 1); // shifts the batches a little every epoch
        let b = &tr[(off + bi * bs) * REC..(off + bi * bs + bs) * REC];
        let part = bs / th + 1; let nr = &net;
        std::thread::scope(|s| { for (i, g) in gs.iter_mut().enumerate() { let d = &b[(i * part).min(bs) * REC..((i + 1) * part).min(bs) * REC]; s.spawn(move || { g.clear(); grad(nr, d, g, wdl, true); }); } });
        let prog = st as f64 / steps as f64; let lr = (lr0 * (0.5 + 0.5 * (prog * std::f64::consts::PI).cos()) + 1e-5) * ((st + 1) as f64 / 200.0).min(1.0);
        let (b1, b2) = (0.9f32, 0.999f32); let c1 = 1.0 - 0.9f64.powi(st as i32 + 1); let c2 = 1.0 - 0.999f64.powi(st as i32 + 1); let k = (lr * c2.sqrt() / c1) as f32;
        let (g0, rest) = gs.split_at_mut(1); let g0 = &mut g0[0];
        for g in rest.iter() { for f in 0..768 { for i in 0..H { g0.ft[f][i] += g.ft[f][i]; } } for i in 0..H { g0.fb[i] += g.fb[i]; } for b in 0..NB { for i in 0..2 * H { g0.out[b][i] += g.out[b][i]; } g0.ob[b] += g.ob[b]; } g0.loss += g.loss; }
        lsum += g0.loss; lcnt += bs; let inv = 1.0 / bs as f32; let mut j = 0;
        let mut upd = |w: &mut [f32], g: &[f32], lim: f32| { let (mm, vv) = (&mut m[j..j + w.len()], &mut v[j..j + w.len()]); for i in 0..w.len() { let gg = g[i] * inv; mm[i] = b1 * mm[i] + (1.0 - b1) * gg; vv[i] = b2 * vv[i] + (1.0 - b2) * gg * gg; w[i] = (w[i] - k * mm[i] / (vv[i].sqrt() + 1e-8)).max(-lim).min(lim); } j += w.len(); };
        for f in 0..768 { upd(&mut net.ft[f], &g0.ft[f], 3.9); } upd(&mut net.fb, &g0.fb, 5.0); for b in 0..NB { upd(&mut net.out[b], &g0.out[b], 3.9); } upd(&mut net.ob, &g0.ob, 3.9);
        if (st + 1) % (steps / 12).max(1) == 0 || st + 1 == steps {
            let part = nval / th + 1; let nr = &net;
            std::thread::scope(|s| { for (i, g) in gs.iter_mut().enumerate() { let d = &val[(i * part).min(nval) * REC..((i + 1) * part).min(nval) * REC]; s.spawn(move || { g.clear(); grad(nr, d, g, wdl, false); }); } });
            let vl: f64 = gs.iter().map(|g| g.loss).sum::<f64>() / nval as f64;
            println!("step {}/{} epoch {:.1} train {:.6} check {:.6} lr {:.5} {:.0} pos/s", st + 1, steps, (st + 1) as f64 / nb as f64, lsum / lcnt as f64, vl, lr, ((st + 1) * bs) as f64 / t0.elapsed().as_secs_f64()); lsum = 0.0; lcnt = 0;
        }
    }
    net.save(outp); let _ = flat(&mut net);
    let q = Arc::new(Net::load(outp)); let mut g = G::new(); grad(&q, val, &mut g, wdl, false); println!("saved {} (rounded net check {:.6})", outp, g.loss / nval as f64);
}

// loss <wdl%> <net> <files...>: how well a net explains positions (score part, result part) + its scale against the stored scores
pub fn loss(a: &[String]) {
    let wdl = a[0].parse::<f32>().unwrap() / 100.0; let net = Net::load(&a[1]); let mut data: Vec<u8> = vec![]; for f in &a[2..] { let d = fs::read(f).unwrap(); data.extend_from_slice(&d[..d.len() / REC * REC]); }
    let n = data.len() / REC; let mut out = vec![]; for w in [wdl, 0.0, 1.0] { let mut g = G::new(); grad(&net, &data, &mut g, w, false); out.push(g.loss / n as f64); }
    println!("{} on {} positions: mix {:.6} score {:.6} result {:.6}", a[1], n, out[0], out[1], out[2]);
}
