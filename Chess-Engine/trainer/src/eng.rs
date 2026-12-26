// ZenX Chess Engine in Rust. Same algorithm as engine.lua, written for speed on the PC (training data, matches).
// Squares: 16 wide mailbox, a1 = 36, h8 = 155. Pieces: 1..6 white P N B R Q K, 7..12 black, 13 = off the board.
use crate::net::*;
use std::sync::Arc;

pub const OFF: u8 = 13;
pub const INF: i32 = 32000;
pub const MATE: i32 = 30000;
pub const MATEIN: i32 = 29000;
pub const MAXPLY: usize = 100;
pub const LEAP: i32 = 1000;
pub const VAL: [i32; 14] = [0, 100, 320, 330, 500, 950, 20000, 100, 320, 330, 500, 950, 20000, 0];
#[inline(always)] pub fn sq_of(r: i32, f: i32) -> usize { (16 * r + f + 36) as usize }
#[inline(always)] pub fn file_of(s: usize) -> i32 { (s as i32 - 36) & 15 }
#[inline(always)] pub fn rank_of(s: usize) -> i32 { (s as i32 - 36) >> 4 }
#[inline(always)] pub fn s64(s: usize) -> usize { (rank_of(s) * 8 + file_of(s)) as usize }
#[inline(always)] pub fn from64(s: usize) -> usize { sq_of(s as i32 / 8, s as i32 % 8) }

// move = from + to * 256 + flag * 65536; flags: 1 double push, 2 en passant, 3 castle, 4..7 promotion N B R Q
#[inline(always)] pub fn mfrom(m: u32) -> usize { (m & 255) as usize }
#[inline(always)] pub fn mto(m: u32) -> usize { ((m >> 8) & 255) as usize }
#[inline(always)] pub fn mflag(m: u32) -> u32 { m >> 16 }

pub struct Tab {
    pub at: Vec<[i16; 256]>,      // at[piece][target - from + 128] = step (slider), LEAP (leaper) or 0
    pub dirk: [i16; 256],         // step from a to b when they share a line
    pub zp: Vec<i64>,             // additive hash keys [piece * 192 + sq]
    pub zc: [i64; 16], pub ze: [i64; 192], pub zs: i64,
    pub crmask: [u8; 192],
    pub feat: Vec<u16>,           // [persp * 2 + mirror][piece * 192 + sq] -> net feature
    pub lmr: Vec<i32>,
}
pub struct Rng(pub u64);
impl Rng {
    pub fn next(&mut self) -> u64 { self.0 = self.0.wrapping_add(0x9E3779B97F4A7C15); let mut z = self.0; z = (z ^ (z >> 30)).wrapping_mul(0xBF58476D1CE4E5B9); z = (z ^ (z >> 27)).wrapping_mul(0x94D049BB133111EB); z ^ (z >> 31) }
    pub fn below(&mut self, n: usize) -> usize { ((self.next() >> 32) * n as u64 >> 32) as usize }
}
const KN: [i32; 8] = [-33, -31, -18, -14, 14, 18, 31, 33];
const BD: [i32; 4] = [-17, -15, 15, 17];
const RD: [i32; 4] = [-16, -1, 1, 16];
const QD: [i32; 8] = [-17, -15, 15, 17, -16, -1, 1, 16];

impl Tab {
    pub fn new() -> Tab {
        let mut at = vec![[0i16; 256]; 14];
        let mut dirk = [0i16; 256];
        for &d in QD.iter() { for n in 1..8 { dirk[(d * n + 128) as usize] = d as i16; } }
        for c in 0..2usize {
            let o = c * 6;
            let up = if c == 0 { 16 } else { -16 };
            at[1 + o][(up + 1 + 128) as usize] = LEAP as i16; at[1 + o][(up - 1 + 128) as usize] = LEAP as i16;
            for &d in KN.iter() { at[2 + o][(d + 128) as usize] = LEAP as i16; }
            for &d in QD.iter() { at[6 + o][(d + 128) as usize] = LEAP as i16; }
            for n in 1..8 {
                for &d in BD.iter() { at[3 + o][(d * n + 128) as usize] = d as i16; at[5 + o][(d * n + 128) as usize] = d as i16; }
                for &d in RD.iter() { at[4 + o][(d * n + 128) as usize] = d as i16; at[5 + o][(d * n + 128) as usize] = d as i16; }
            }
        }
        // same generator as engine.lua (exact in doubles): Park-Miller, 47 bit keys
        let mut x: i64 = 20261224;
        let mut rnd = || { x = x * 48271 % 2147483647; let a = x; x = x * 48271 % 2147483647; a * 65536 + x % 65536 };
        let mut zp = vec![0i64; 13 * 192];
        for p in 1..13usize { for r in 0..8 { for f in 0..8 { zp[p * 192 + sq_of(r, f)] = rnd(); } } }
        let mut zc = [0i64; 16]; for i in 1..16 { zc[i] = rnd(); }
        let mut ze = [0i64; 192]; for r in 0..8 { for f in 0..8 { ze[sq_of(r, f)] = rnd(); } }
        let zs = rnd();
        let mut crmask = [0u8; 192];
        crmask[sq_of(0, 4)] = 3; crmask[sq_of(0, 7)] = 1; crmask[sq_of(0, 0)] = 2;
        crmask[sq_of(7, 4)] = 12; crmask[sq_of(7, 7)] = 4; crmask[sq_of(7, 0)] = 8;
        let mut feat = vec![0u16; 4 * 13 * 192];
        for persp in 0..2usize { for mir in 0..2usize { for p in 1..13usize { for r in 0..8usize { for f in 0..8usize {
            let col = (p - 1) / 6; let t = (p - 1) % 6;
            let rr = if persp == 0 { r } else { 7 - r };
            let ff = if mir == 1 { 7 - f } else { f };
            feat[(persp * 2 + mir) * 13 * 192 + p * 192 + sq_of(r as i32, f as i32)] = ((col ^ persp) * 384 + t * 64 + rr * 8 + ff) as u16;
        } } } } }
        let mut lmr = vec![0i32; 64 * 64];
        for d in 1..64 { for m in 1..64 { lmr[d * 64 + m] = (0.8 + (d as f64).ln() * (m as f64).ln() / 2.2).floor() as i32; } }
        Tab { at, dirk, zp, zc, ze, zs, crmask, feat, lmr }
    }
}

#[derive(Clone, Copy, Default)]
pub struct Tt { pub key: i64, pub mv: u32, pub score: i16, pub eval: i16, pub depth: u8, pub bound: u8 }

macro_rules! params { ($($n:ident = $v:expr),* $(,)?) => {
    #[derive(Clone)] pub struct Params { $(pub $n: i32),* }
    impl Params {
        pub fn new() -> Params { Params { $($n: $v),* } }
        pub fn set(&mut self, k: &str, v: i32) { match k { $(stringify!($n) => self.$n = v,)* _ => panic!("no param {}", k) } }
        pub fn parse(s: &str) -> Params { let mut p = Params::new(); for kv in s.split(',') { if kv.is_empty() { continue; } let (k, v) = kv.split_once('=').unwrap(); p.set(k, v.parse().unwrap()); } p }
    } } }
params! {
    rfp = 80, rfpd = 7, razor = 220, razord = 3, nmpb = 3, nmpd = 4, nmpe = 200, iir = 4,
    lmpb = 3, fut = 110, futb = 100, futd = 7, seeq = 50, seec = 90, hpr = 3500, hdiv = 7000, delta = 180,
    sing = 6, singm = 2, chkext = 0, cont = 1, cont2 = 1, asp = 25, incext = 1, cutr = 1, ttpvr = 0,
    hmax = 1600, hmul = 160, corr = 0, simple = 0, qschk = 0, dext = 20, rep = 1, badchk = 2, mthr = 0, kz = 0, kzl = 0, kzn = 1, chkr = 2, qth = 1, hm = 0, prog = 0, ptol = 25, ppct = 35, pmin = 0, qtp = 0, lmb = 80, lmd = 220,
}

pub struct Eng {
    pub lmr: Vec<i32>,
    pub t: Arc<Tab>, pub net: Arc<Net>, pub p: Params,
    pub board: [u8; 192], pub slot: [u8; 192], pub plist: [u8; 33],
    pub side: usize, // 0 white, 1 black
    pub castle: u8, pub ep: usize, pub half: i32, pub key: i64, pub pcount: i32, pub nonpawn: [i32; 2],
    // per search ply
    pub u_cap: Vec<u8>, pub u_slot: Vec<u8>, pub u_castle: Vec<u8>, pub u_ep: Vec<usize>, pub u_half: Vec<i32>, pub u_key: Vec<i64>,
    pub ck1: Vec<usize>, pub ck2: Vec<usize>,
    pub keys: Vec<i64>, pub gp: usize, // game history + search path
    pub acc: Vec<[[f32; H]; 2]>, pub accok: Vec<[bool; 2]>, pub cross: Vec<[bool; 2]>,
    pub d_add: Vec<[usize; 2]>, pub d_sub: Vec<[usize; 2]>,
    pub evals: Vec<i32>, pub k1: Vec<u32>, pub k2: Vec<u32>, pub pk: Vec<usize>, // pk = piece * 192 + to of the move that led here
    pub hist: Vec<i32>, pub ch: Vec<i16>,
    pub lists: Vec<Vec<i64>>, pub bad: Vec<Vec<i64>>, pub block: [u32; 192], pub stamp: u32,
    pub tt: Vec<Tt>, pub nodes: u64, pub hard: u64, pub stop: bool,
    pub rootbest: u32, pub rootscore: i32, pub seldepth: usize, pub rootex: Vec<u32>,
    pub corrh: Vec<i32>,
}
const LB: i64 = 1 << 19;

impl Eng {
    pub fn new(t: Arc<Tab>, net: Arc<Net>, p: Params, ttbits: usize) -> Eng {
        let n = MAXPLY + 8; let mut lmr = vec![0i32; 64 * 64]; for d in 1..64 { for m in 1..64 { lmr[d * 64 + m] = (p.lmb as f64 / 100.0 + (d as f64).ln() * (m as f64).ln() * 100.0 / p.lmd as f64).floor() as i32; } }
        Eng { lmr, t, net, p, board: [OFF; 192], slot: [0; 192], plist: [0; 33], side: 0, castle: 0, ep: 0, half: 0, key: 0, pcount: 0, nonpawn: [0; 2],
            u_cap: vec![0; n], u_slot: vec![0; n], u_castle: vec![0; n], u_ep: vec![0; n], u_half: vec![0; n], u_key: vec![0; n],
            ck1: vec![0; n], ck2: vec![0; n], keys: vec![0; 2048], gp: 0,
            acc: vec![[[0.0; H]; 2]; n], accok: vec![[false; 2]; n], cross: vec![[false; 2]; n], d_add: vec![[0; 2]; n], d_sub: vec![[0; 2]; n],
            evals: vec![0; n], k1: vec![0; n], k2: vec![0; n], pk: vec![0; n],
            hist: vec![0; 13 * 192], ch: vec![0; 832 * 832],
            lists: vec![Vec::with_capacity(256); n], bad: vec![Vec::with_capacity(64); n], block: [0; 192], stamp: 0,
            tt: vec![Tt::default(); 1 << ttbits], nodes: 0, hard: u64::MAX, stop: false, rootbest: 0, rootscore: 0, seldepth: 0, rootex: vec![], corrh: vec![0; 2 * 16384] }
    }
    pub fn newgame(&mut self) { for e in self.tt.iter_mut() { *e = Tt::default(); } for h in self.hist.iter_mut() { *h = 0; } for h in self.ch.iter_mut() { *h = 0; } for h in self.corrh.iter_mut() { *h = 0; } }
    pub fn set_fen(&mut self, fen: &str) {
        let mut it = fen.split_whitespace();
        for s in 0..192 { self.board[s] = OFF; self.slot[s] = 0; }
        for r in 0..8 { for f in 0..8 { self.board[sq_of(r, f)] = 0; } }
        self.plist = [0; 33];
        let (mut r, mut f) = (7, 0);
        for c in it.next().unwrap().chars() { match c {
            '/' => { r -= 1; f = 0; }
            '1'..='8' => f += c as i32 - '0' as i32,
            _ => { let t = "PNBRQKpnbrqk".find(c).unwrap() + 1; self.board[sq_of(r, f)] = t as u8; f += 1; }
        } }
        self.side = if it.next() == Some("b") { 1 } else { 0 };
        self.castle = 0;
        for c in it.next().unwrap_or("-").chars() { match c { 'K' => self.castle |= 1, 'Q' => self.castle |= 2, 'k' => self.castle |= 4, 'q' => self.castle |= 8, _ => {} } }
        let e = it.next().unwrap_or("-").as_bytes();
        self.ep = 0;
        if e.len() == 2 { let s = sq_of(e[1] as i32 - 49, e[0] as i32 - 97); if self.ep_ok(s, self.side) { self.ep = s; } }
        self.half = it.next().and_then(|x| x.parse().ok()).unwrap_or(0);
        self.setup();
    }
    // slots sorted pawn..king per colour (first attacker found = the cheapest one)
    pub fn setup(&mut self) {
        self.plist = [0; 33];
        self.pcount = 0; self.nonpawn = [0; 2]; self.key = 0;
        for c in 0..2usize {
            let mut s = c * 16 + 1;
            for t in 1..7usize { let p = (t + c * 6) as u8;
                for i in 0..64 { let q = from64(i); if self.board[q] == p {
                    if t == 6 { self.plist[c * 16 + 16] = q as u8; self.slot[q] = (c * 16 + 16) as u8; }
                    else { self.plist[s] = q as u8; self.slot[q] = s as u8; s += 1; }
                    self.pcount += 1; if t > 1 && t < 6 { self.nonpawn[c] += 1; }
                    self.key += self.t.zp[p as usize * 192 + q];
                } }
            }
        }
        if self.side == 1 { self.key += self.t.zs; }
        self.key += self.t.zc[self.castle as usize];
        if self.ep != 0 { self.key += self.t.ze[self.ep]; }
        self.gp = 0; self.keys[0] = self.key;
        self.root_state();
    }
    pub fn root_state(&mut self) {
        self.accok[0] = [false; 2]; self.cross[0] = [true; 2];
        let k = self.king(self.side);
        let (a, b) = self.checkers(k, self.side ^ 1);
        self.ck1[0] = a; self.ck2[0] = b;
    }
    #[inline(always)] pub fn king(&self, c: usize) -> usize { self.plist[c * 16 + 16] as usize }
    fn ep_ok(&self, e: usize, by: usize) -> bool { // can `by` take en passant on e?
        let p = if by == 0 { 1 } else { 7 }; let d: i32 = if by == 0 { -16 } else { 16 };
        self.board[(e as i32 + d - 1) as usize] == p || self.board[(e as i32 + d + 1) as usize] == p
    }
    pub fn checkers(&self, sq: usize, by: usize) -> (usize, usize) {
        let mut a = 0;
        for s in by * 16 + 1..by * 16 + 17 { let f = self.plist[s] as usize; if f != 0 {
            let d = self.t.at[self.board[f] as usize][(sq as i32 - f as i32 + 128) as usize] as i32;
            if d != 0 { let hit = if d == LEAP { true } else { let mut q = f as i32 + d; while self.board[q as usize] == 0 && q != sq as i32 { q += d; } q == sq as i32 };
                if hit { if a != 0 { return (a, f); } a = f; } }
        } }
        (a, 0)
    }
    pub fn attacked(&self, sq: usize, by: usize) -> bool {
        for s in by * 16 + 1..by * 16 + 17 { let f = self.plist[s] as usize; if f != 0 {
            let d = self.t.at[self.board[f] as usize][(sq as i32 - f as i32 + 128) as usize] as i32;
            if d != 0 { if d == LEAP { return true; } let mut q = f as i32 + d; while q != sq as i32 && self.board[q as usize] == 0 { q += d; } if q == sq as i32 { return true; } }
        } }
        false
    }
    #[inline(always)] fn slider(&self, p: u8, d: i32, by: usize) -> bool { // does piece p of colour `by` slide along d?
        let o = (by * 6) as u8; if p == 5 + o { return true; }
        if d == 1 || d == -1 || d == 16 || d == -16 { p == 4 + o } else { p == 3 + o }
    }
    // is the pseudo-legal move legal? (never makes the move, except en passant)
    pub fn legal(&mut self, m: u32, ply: usize) -> bool {
        let (from, to, fl) = (mfrom(m), mto(m), mflag(m));
        let us = self.side; let k = self.king(us);
        if from == k {
            if fl == 3 { return true; } // checked while generating
            let p = self.board[from]; self.board[from] = 0; // the king does not block
            let bad = self.attacked(to, us ^ 1); self.board[from] = p; return !bad;
        }
        if fl == 2 {
            let cap = if us == 0 { to - 16 } else { to + 16 };
            let (pf, pc, sc) = (self.board[from], self.board[cap], self.slot[cap] as usize);
            self.board[from] = 0; self.board[cap] = 0; self.board[to] = pf; self.plist[sc] = 0;
            let bad = self.attacked(k, us ^ 1);
            self.board[from] = pf; self.board[cap] = pc; self.board[to] = 0; self.plist[sc] = cap as u8;
            return !bad;
        }
        let _ = ply;
        let d = self.t.dirk[(from as i32 - k as i32 + 128) as usize] as i32;
        if d != 0 && self.t.dirk[(to as i32 - k as i32 + 128) as usize] as i32 != d {
            let mut q = k as i32 + d; while self.board[q as usize] == 0 { q += d; }
            if q == from as i32 { q += d; while self.board[q as usize] == 0 { q += d; } return !self.slider(self.board[q as usize], d, us ^ 1); }
        }
        true
    }
    pub fn make(&mut self, m: u32, ply: usize) {
        let t: &Tab = unsafe { &*Arc::as_ptr(&self.t) }; // no clone: the shared counter slowed every thread down
        let (from, to, fl) = (mfrom(m), mto(m), mflag(m));
        let us = self.side; let n = ply + 1;
        let p = self.board[from] as usize; let mut cap = self.board[to] as usize;
        self.u_castle[n] = self.castle; self.u_ep[n] = self.ep; self.u_half[n] = self.half; self.u_key[n] = self.key;
        let mut key = self.key;
        if self.ep != 0 { key -= t.ze[self.ep]; self.ep = 0; }
        if us == 0 { key += t.zs } else { key -= t.zs }
        self.half += 1;
        let mut capsq = to;
        if fl == 2 { capsq = if us == 0 { to - 16 } else { to + 16 }; cap = self.board[capsq] as usize; self.board[capsq] = 0; }
        self.u_cap[n] = cap as u8;
        let (mut sub2, mut add2) = (0, 0);
        if cap != 0 {
            let s = self.slot[capsq]; self.u_slot[n] = s; self.plist[s as usize] = 0;
            sub2 = cap * 192 + capsq; key -= t.zp[sub2]; self.half = 0; self.pcount -= 1;
            if (cap - 1) % 6 != 0 { self.nonpawn[us ^ 1] -= 1; }
        }
        let mut np = p;
        if p == 1 || p == 7 {
            self.half = 0;
            if fl == 1 { let e = (from + to) / 2; self.board[from] = 0; if self.ep_ok(e, us ^ 1) { self.ep = e; key += t.ze[e]; } }
            else if fl >= 4 { np = us * 6 + fl as usize - 2; self.nonpawn[us] += 1; }
        }
        let s = self.slot[from]; self.slot[to] = s; self.plist[s as usize] = to as u8;
        self.board[from] = 0; self.board[to] = np as u8;
        let (add1, sub1) = (np * 192 + to, p * 192 + from);
        key += t.zp[add1] - t.zp[sub1];
        let cm = t.crmask[from] | t.crmask[to];
        if self.castle & cm != 0 { key -= t.zc[self.castle as usize]; self.castle &= !cm; key += t.zc[self.castle as usize]; }
        self.cross[n] = [false; 2];
        if p == 6 || p == 12 {
            if (file_of(from) < 4) != (file_of(to) < 4) { self.cross[n][us] = true; }
            if fl == 3 {
                let (rf, rt) = if to > from { (to + 1, to - 1) } else { (to - 2, to + 1) };
                let r = self.board[rf] as usize; let s = self.slot[rf];
                self.board[rf] = 0; self.board[rt] = r as u8; self.slot[rt] = s; self.plist[s as usize] = rt as u8;
                add2 = r * 192 + rt; sub2 = r * 192 + rf; key += t.zp[add2] - t.zp[sub2];
            }
        }
        self.d_add[n] = [add1, add2]; self.d_sub[n] = [sub1, sub2]; self.accok[n] = [false; 2];
        self.pk[n] = add1;
        self.key = key; self.gp += 1; self.keys[self.gp] = key;
        // is the other king in check now?
        let ek = self.king(us ^ 1); let (mut c1, mut c2) = (0, 0);
        let d = t.at[np][(ek as i32 - to as i32 + 128) as usize] as i32;
        if d != 0 { if d == LEAP { c1 = to; } else { let mut q = to as i32 + d; while self.board[q as usize] == 0 { q += d; } if q == ek as i32 { c1 = to; } } }
        let d = t.dirk[(from as i32 - ek as i32 + 128) as usize] as i32;
        if d != 0 { let mut q = ek as i32 + d; while self.board[q as usize] == 0 { q += d; } let q = q as usize;
            if q != c1 && self.slider(self.board[q], d, us) { if c1 != 0 { c2 = q; } else { c1 = q; } } }
        if fl == 2 || fl == 3 { let (a, b) = self.checkers(ek, us); c1 = a; c2 = b; }
        self.ck1[n] = c1; self.ck2[n] = c2;
        self.side = us ^ 1;
    }
    pub fn unmake(&mut self, m: u32, ply: usize) {
        let (from, to, fl) = (mfrom(m), mto(m), mflag(m)); let n = ply + 1;
        let us = self.side ^ 1; self.side = us; self.gp -= 1;
        let s = self.slot[to]; let mut p = self.board[to];
        if fl >= 4 { p = if us == 0 { 1 } else { 7 }; self.nonpawn[us] -= 1; }
        self.board[from] = p; self.slot[from] = s; self.plist[s as usize] = from as u8; self.board[to] = 0;
        let cap = self.u_cap[n];
        if cap != 0 {
            let cs = if fl == 2 { if us == 0 { to - 16 } else { to + 16 } } else { to };
            self.board[cs] = cap; let s = self.u_slot[n]; self.slot[cs] = s; self.plist[s as usize] = cs as u8; self.pcount += 1;
            if (cap - 1) % 6 != 0 { self.nonpawn[us ^ 1] += 1; }
        }
        if fl == 3 {
            let (rf, rt) = if to > from { (to + 1, to - 1) } else { (to - 2, to + 1) };
            let s = self.slot[rt]; self.board[rf] = self.board[rt]; self.board[rt] = 0; self.slot[rf] = s; self.plist[s as usize] = rf as u8;
        }
        self.castle = self.u_castle[n]; self.ep = self.u_ep[n]; self.half = self.u_half[n]; self.key = self.u_key[n];
    }
    fn make_null(&mut self, ply: usize) {
        let n = ply + 1;
        self.u_ep[n] = self.ep; self.u_key[n] = self.key; self.u_half[n] = self.half;
        if self.ep != 0 { self.key -= self.t.ze[self.ep]; self.ep = 0; }
        if self.side == 0 { self.key += self.t.zs } else { self.key -= self.t.zs }
        self.side ^= 1; self.half = 0; // no repetitions through a null move
        self.gp += 1; self.keys[self.gp] = self.key;
        self.ck1[n] = 0; self.ck2[n] = 0; self.cross[n] = [false; 2]; self.d_add[n] = [0; 2]; self.d_sub[n] = [0; 2]; self.accok[n] = [false; 2]; self.pk[n] = 0;
    }
    fn unmake_null(&mut self, ply: usize) { let n = ply + 1; self.side ^= 1; self.gp -= 1; self.ep = self.u_ep[n]; self.key = self.u_key[n]; self.half = self.u_half[n]; }

    // squares that answer a single check
    fn mark_block(&mut self, ply: usize) -> u32 {
        self.stamp += 1; let k = self.king(self.side); let c = self.ck1[ply];
        self.block[c] = self.stamp;
        if self.ck2[ply] == 0 { let d = self.t.dirk[(k as i32 - c as i32 + 128) as usize] as i32; let p = (self.board[c] - 1) % 6 + 1;
            if d != 0 && p >= 3 && p <= 5 { let mut q = c as i32 + d; while q != k as i32 { self.block[q as usize] = self.stamp; q += d; } } }
        self.stamp
    }
    // captures and promotions; entry = score * 2^19 + move
    pub fn gen_caps(&mut self, ply: usize, out: &mut Vec<i64>) {
        out.clear();
        let us = self.side; let b = &self.board; let chk = self.ck1[ply] != 0; let dbl = self.ck2[ply] != 0;
        let (elo, ehi) = if us == 0 { (7u8, 12u8) } else { (1, 6) };
        let st = if chk { self.mark_block_ro() } else { 0 };
        let b2 = b; let blk = &self.block;
        for s in us * 16 + 1..us * 16 + 17 {
            let from = self.plist[s] as usize; if from == 0 { continue; }
            let p = b2[from]; let t = (p - 1) % 6 + 1;
            if dbl && t != 6 { continue; }
            if t == 1 {
                let up: i32 = if us == 0 { 16 } else { -16 };
                let last = rank_of(from) == if us == 0 { 6 } else { 1 };
                for d in [up - 1, up + 1] { let to = (from as i32 + d) as usize; let c = b2[to];
                    if c >= elo && c <= ehi { if !chk || blk[to] == st {
                        let base = VAL[c as usize] as i64 * 8 - 1;
                        if last { out.push((base + 7600) * LB + (from | to << 8 | 7 << 16) as i64); out.push((base - 6000) * LB + (from | to << 8 | 4 << 16) as i64); out.push((base - 7000) * LB + (from | to << 8 | 6 << 16) as i64); out.push((base - 8000) * LB + (from | to << 8 | 5 << 16) as i64); }
                        else { out.push(base * LB + (from | to << 8) as i64); } } }
                    else if to == self.ep && to != 0 { out.push(799 * LB + (from | to << 8 | 2 << 16) as i64); } }
                if last { let to = (from as i32 + up) as usize; if b2[to] == 0 && (!chk || blk[to] == st) {
                    out.push(7600 * LB + (from | to << 8 | 7 << 16) as i64); out.push(-6000 * LB + (from | to << 8 | 4 << 16) as i64); out.push(-7000 * LB + (from | to << 8 | 6 << 16) as i64); out.push(-8000 * LB + (from | to << 8 | 5 << 16) as i64); } }
            } else if t == 2 || t == 6 {
                for &d in (if t == 2 { &KN } else { &QD }).iter() { let to = (from as i32 + d) as usize; let c = b2[to];
                    if c >= elo && c <= ehi && (!chk || t == 6 || blk[to] == st) { out.push((VAL[c as usize] as i64 * 8 - t as i64) * LB + (from | to << 8) as i64); } }
            } else {
                let ds: &[i32] = if t == 3 { &BD } else if t == 4 { &RD } else { &QD };
                for &d in ds { let mut to = from as i32 + d; while b2[to as usize] == 0 { to += d; } let to = to as usize; let c = b2[to];
                    if c >= elo && c <= ehi && (!chk || blk[to] == st) { out.push((VAL[c as usize] as i64 * 8 - t as i64) * LB + (from | to << 8) as i64); } }
            }
        }
    }
    fn mark_block_ro(&self) -> u32 { self.stamp }
    pub fn gen_quiets(&mut self, ply: usize, out: &mut Vec<i64>) {
        out.clear();
        let us = self.side; let chk = self.ck1[ply] != 0; let dbl = self.ck2[ply] != 0; let st = self.stamp;
        let (k1, k2) = (self.k1[ply] as i64, self.k2[ply] as i64);
        let c1 = if self.p.cont != 0 && self.pk[ply] != 0 { cidx(self.pk[ply]) } else { 0 };
        let c2 = if self.p.cont2 != 0 && ply > 0 && self.pk[ply - 1] != 0 { cidx(self.pk[ply - 1]) } else { 0 };
        for s in us * 16 + 1..us * 16 + 17 {
            let from = self.plist[s] as usize; if from == 0 { continue; }
            let p = self.board[from] as usize; let t = (p - 1) % 6 + 1;
            if dbl && t != 6 { continue; }
            let pb = p * 192;
            macro_rules! push { ($to:expr, $fl:expr) => { { let to = $to as usize; if !chk || t == 6 || self.block[to] == st {
                let m = (from | to << 8 | ($fl << 16)) as i64; let k = pb + to;
                let sc = if m == k1 { 90000 } else if m == k2 { 80000 } else { let c = cidx(k); self.hist[k] as i64 + self.ch[c1 * 832 + c] as i64 + self.ch[c2 * 832 + c] as i64 };
                out.push(sc * LB + m); } } } }
            if t == 1 {
                let up: i32 = if us == 0 { 16 } else { -16 }; let r = rank_of(from);
                if r != (if us == 0 { 6 } else { 1 }) { let to = from as i32 + up; if self.board[to as usize] == 0 { push!(to, 0);
                    if r == (if us == 0 { 1 } else { 6 }) && self.board[(to + up) as usize] == 0 { push!(to + up, 1); } } }
            } else if t == 2 { for &d in KN.iter() { let to = from as i32 + d; if self.board[to as usize] == 0 { push!(to, 0); } } }
            else if t == 6 {
                for &d in QD.iter() { let to = from as i32 + d; if self.board[to as usize] == 0 { push!(to, 0); } }
                if !chk { let cr = if us == 0 { self.castle & 3 } else { self.castle >> 2 };
                    if cr & 1 != 0 && self.board[from + 1] == 0 && self.board[from + 2] == 0 && !self.attacked(from + 1, us ^ 1) && !self.attacked(from + 2, us ^ 1) { push!(from + 2, 3); }
                    if cr & 2 != 0 && self.board[from - 1] == 0 && self.board[from - 2] == 0 && self.board[from - 3] == 0 && !self.attacked(from - 1, us ^ 1) && !self.attacked(from - 2, us ^ 1) { push!(from - 2, 3); } }
            } else { let ds: &[i32] = if t == 3 { &BD } else if t == 4 { &RD } else { &QD };
                for &d in ds { let mut to = from as i32 + d; while self.board[to as usize] == 0 { push!(to, 0); to += d; } } }
        }
    }
    pub fn legal_moves(&mut self, ply: usize) -> Vec<u32> {
        if self.ck1[ply] != 0 { self.mark_block(ply); }
        let (mut a, mut b) = (vec![], vec![]);
        self.gen_caps(ply, &mut a); self.gen_quiets(ply, &mut b); a.extend(b);
        a.into_iter().map(|v| v.rem_euclid(LB) as u32).filter(|&m| self.legal(m, ply)).collect()
    }
    // can this remembered move be played here? (same as `possible` in engine.lua)
    fn possible(&mut self, m: u32, ply: usize) -> bool {
        let (from, to, fl) = (mfrom(m), mto(m), mflag(m)); let us = self.side;
        let (p, t) = (self.board[from], self.board[to]);
        if p == 0 || p == 13 || t == 13 || t == 6 || t == 12 || (p > 6) != (us == 1) || t != 0 && (t > 6) == (us == 1) { return false; }
        let d = to as i32 - from as i32;
        if p == 1 || p == 7 {
            let up: i32 = if us == 0 { 16 } else { -16 }; let r = rank_of(to);
            if fl == 3 || (r == 0 || r == 7) != (fl >= 4) { return false; }
            if d == up { if t != 0 || fl == 1 || fl == 2 { return false; } }
            else if d == 2 * up { if fl != 1 || t != 0 || self.board[(from as i32 + up) as usize] != 0 || r != (if us == 0 { 3 } else { 4 }) { return false; } }
            else if d == up - 1 || d == up + 1 { if fl == 2 { if to != self.ep || t != 0 { return false; } } else if t == 0 || fl == 1 { return false; } }
            else { return false; }
        } else if fl == 3 {
            if p != 6 && p != 12 || self.ck1[ply] != 0 { return false; }
            let cr = if us == 0 { self.castle & 3 } else { self.castle >> 2 };
            if d == 2 { return cr & 1 != 0 && self.board[from + 1] == 0 && self.board[from + 2] == 0 && !self.attacked(from + 1, us ^ 1) && !self.attacked(from + 2, us ^ 1); }
            return d == -2 && cr & 2 != 0 && self.board[from - 1] == 0 && self.board[from - 2] == 0 && self.board[from - 3] == 0 && !self.attacked(from - 1, us ^ 1) && !self.attacked(from - 2, us ^ 1);
        } else if fl != 0 { return false; }
        else {
            let s = self.t.at[p as usize][(d + 128) as usize] as i32;
            if s == 0 { return false; }
            if s != LEAP { let mut q = from as i32 + s; while q != to as i32 { if self.board[q as usize] != 0 { return false; } q += s; } }
        }
        if self.ck1[ply] != 0 && from != self.king(us) && fl != 2 {
            if self.ck2[ply] != 0 { return false; }
            self.mark_block(ply);
            if self.block[to] != self.stamp { return false; }
        }
        true
    }
    // does the exchange on the target square win at least `thr`?
    pub fn see(&mut self, m: u32, thr: i32) -> bool {
        let (from, to, fl) = (mfrom(m), mto(m), mflag(m));
        if fl >= 2 { return true; }
        let mut bal = VAL[self.board[to] as usize] - thr; if bal < 0 { return false; }
        bal -= VAL[self.board[from] as usize]; if bal >= 0 { return true; }
        let us = self.side; let mut stm = us ^ 1;
        let mut saved: [(usize, u8); 34] = [(0, 0); 34]; let mut ns = 1; saved[0] = (from, self.board[from]);
        self.board[from] = 0;
        let mut res = true; // result for `us` if the side to move has no attacker left
        loop {
            let mut found = 0;
            for s in stm * 16 + 1..stm * 16 + 17 { let f = self.plist[s] as usize; if f == 0 || f == to { continue; } let p = self.board[f]; if p == 0 { continue; }
                let d = self.t.at[p as usize][(to as i32 - f as i32 + 128) as usize] as i32;
                if d != 0 { if d != LEAP { let mut q = f as i32 + d; while q != to as i32 && self.board[q as usize] == 0 { q += d; } if q != to as i32 { continue; } } found = f; break; } }
            if found == 0 { break; }
            res = !res;
            let v = VAL[self.board[found] as usize];
            bal = -bal - 1 - v;
            if bal >= 0 {
                if v == 20000 { // a king can't take a protected piece
                    saved[ns] = (found, self.board[found]); ns += 1; self.board[found] = 0; let mut prot = false;
                    let o = stm ^ 1; for s in o * 16 + 1..o * 16 + 17 { let f = self.plist[s] as usize; if f == 0 || f == to { continue; } let p = self.board[f]; if p == 0 { continue; }
                        let d = self.t.at[p as usize][(to as i32 - f as i32 + 128) as usize] as i32;
                        if d != 0 { if d != LEAP { let mut q = f as i32 + d; while q != to as i32 && self.board[q as usize] == 0 { q += d; } if q != to as i32 { continue; } } prot = true; break; } }
                    if prot { res = !res; }
                }
                break;
            }
            saved[ns] = (found, self.board[found]); ns += 1; self.board[found] = 0; stm ^= 1;
        }
        for i in 0..ns { self.board[saved[i].0] = saved[i].1; }
        res
    }

    // --------------------------------------------------------------------------------------------- evaluation
    fn refresh(&mut self, ply: usize, c: usize) {
        let mir = if file_of(self.king(c)) >= 4 { 1 } else { 0 }; let base = (c * 2 + mir) * 13 * 192;
        let mut a = self.net.fb;
        for s in 1..33 { let q = self.plist[s] as usize; if q != 0 { let w = &self.net.ft[self.t.feat[base + self.board[q] as usize * 192 + q] as usize]; for i in 0..H { a[i] += w[i]; } } }
        self.acc[ply][c] = a; self.accok[ply][c] = true;
    }
    fn bring(&mut self, ply: usize, c: usize) {
        let mut q = ply;
        while !self.accok[q][c] { if self.cross[q][c] { self.refresh(ply, c); return; } q -= 1; }
        let mir = if file_of(self.king(c)) >= 4 { 1 } else { 0 }; let base = (c * 2 + mir) * 13 * 192;
        while q < ply { q += 1;
            let (lo, hi) = self.acc.split_at_mut(q); let (pa, na) = (&lo[q - 1][c], &mut hi[0][c]);
            let (ad, sb) = (self.d_add[q], self.d_sub[q]); let ft = &self.net.ft; let fe = &self.t.feat;
            if ad[0] == 0 { *na = *pa; }
            else {
                let (x, y) = (&ft[fe[base + ad[0]] as usize], &ft[fe[base + sb[0]] as usize]);
                if sb[1] == 0 { for i in 0..H { na[i] = pa[i] + x[i] - y[i]; } }
                else { let z = &ft[fe[base + sb[1]] as usize];
                    if ad[1] == 0 { for i in 0..H { na[i] = pa[i] + x[i] - y[i] - z[i]; } }
                    else { let w = &ft[fe[base + ad[1]] as usize]; for i in 0..H { na[i] = pa[i] + x[i] - y[i] - z[i] + w[i]; } } }
            }
            self.accok[q][c] = true;
        }
    }
    pub fn evaluate(&mut self, ply: usize) -> i32 {
        if self.p.simple != 0 { return self.simple_eval(); }
        if !self.accok[ply][0] { self.bring(ply, 0); }
        if !self.accok[ply][1] { self.bring(ply, 1); }
        let b = ((self.pcount - 2) / 4) as usize;
        let us = self.side; let o = &self.net.out[b];
        let (a, e) = (&self.acc[ply][us], &self.acc[ply][us ^ 1]);
        // three lanes, in the same order as the vectors in engine.lua: bit-identical results
        let mut s = [0f32; 3];
        for i in 0..H / 3 { for j in 0..3 { let v = a[i * 3 + j].max(0.0).min(1.0); s[j] += v * v * o[i * 3 + j]; } }
        for i in 0..H / 3 { for j in 0..3 { let v = e[i * 3 + j].max(0.0).min(1.0); s[j] += v * v * o[H + i * 3 + j]; } }
        let v = ((s[0] as f64 + s[1] as f64 + s[2] as f64 + self.net.ob[b] as f64) * SCALE).floor() as i32;
        // the longer nobody moves a pawn or takes, the closer it is to a draw: makes the side that is ahead push a pawn in time
        let v = if self.p.hm > 0 { v * (self.p.hm - self.half.min(100)) / self.p.hm } else { v };
        v.max(-20000).min(20000)
    }
    // only to make the very first games: material and a few simple square bonuses
    fn simple_eval(&self) -> i32 {
        let mut sc = 0; let ph = (self.nonpawn[0] + self.nonpawn[1]).min(14);
        for s in 1..33 { let q = self.plist[s] as usize; if q == 0 { continue; } let p = self.board[q] as usize; let t = (p - 1) % 6 + 1; let c = (p - 1) / 6;
            let f = file_of(q); let r = if c == 0 { rank_of(q) } else { 7 - rank_of(q) };
            let cd = (2 * f - 7).abs() + (2 * r - 7).abs(); let ctr = 14 - cd; // 0..12
            let v = match t { 1 => 100 + r * r * (16 - ph) / 6 + if (f == 3 || f == 4) && r >= 2 { 12 + r * 2 } else { 0 }, 2 => 300 + ctr * 4, 3 => 320 + ctr * 2, 4 => 500 + if r == 6 { 20 } else { 0 } + if f == 3 || f == 4 { 8 } else { 0 }, 5 => 950 + ctr, _ => if ph > 6 { if r == 0 && (f >= 6 || f <= 2) { 35 } else { -20 * r } } else { ctr * 5 } };
            sc += if c == 0 { v } else { -v };
        }
        if self.side == 0 { sc + 10 } else { -sc + 10 }
    }

    // --------------------------------------------------------------------------------------------- search
    fn is_draw(&self, ply: usize) -> bool {
        if self.half >= 100 { return true; }
        let mut seen = false; // inside the search one repeat is a draw, a position from the game before it needs the third time
        let mut i = 4; while i <= self.half as usize && i <= self.gp { if self.keys[self.gp - i] == self.key { if i <= ply || seen || self.p.rep == 0 { return true; } seen = true; } i += 2; }
        if self.pcount <= 3 { if self.pcount == 2 { return true; } // bare kings, or one minor piece
            for s in 1..33 { let q = self.plist[s] as usize; if q != 0 { let t = (self.board[q] - 1) % 6 + 1; if t == 1 || t == 4 || t == 5 { return false; } } } return true; }
        false
    }
    fn store(&mut self, mv: u32, score: i32, eval: i32, depth: i32, bound: u8, ply: usize) {
        let i = (self.key as usize) & (self.tt.len() - 1); let e = &mut self.tt[i];
        let mut mv = mv;
        if e.key == self.key { if mv == 0 { mv = e.mv; } if bound != 1 && depth < e.depth as i32 - 2 { return; } }
        let s = if score > MATEIN { score + ply as i32 } else if score < -MATEIN { score - ply as i32 } else { score };
        *e = Tt { key: self.key, mv, score: s as i16, eval: eval as i16, depth: depth.max(0) as u8, bound };
    }
    fn qs(&mut self, mut alpha: i32, beta: i32, ply: usize) -> i32 {
        self.nodes += 1; if self.nodes >= self.hard { self.stop = true; return 0; }
        if self.is_draw(ply) { return 0; }
        if ply > self.seldepth { self.seldepth = ply; }
        let chk = self.ck1[ply] != 0;
        if ply >= MAXPLY { return if chk { 0 } else { self.evaluate(ply) }; }
        let i = (self.key as usize) & (self.tt.len() - 1); let e = self.tt[i];
        let mut ttm = 0; let mut ev = -INF; let hit = e.key == self.key && e.bound != 0;
        if hit { ttm = e.mv; let mut s = e.score as i32; if s > MATEIN { s -= ply as i32 } else if s < -MATEIN { s += ply as i32 }
            if beta - alpha == 1 && (e.bound == 1 || e.bound == 2 && s >= beta || e.bound == 3 && s <= alpha) { return s; }
            ev = e.eval as i32; }
        let mut best = -MATE + ply as i32; let raw;
        if !chk {
            if !hit || ev == -INF { ev = self.evaluate(ply); }
            raw = ev;
            if hit { let s = e.score as i32; if s.abs() < MATEIN && (e.bound == 1 || e.bound == 2 && s > ev || e.bound == 3 && s < ev) { ev = s; } }
            best = ev; if best >= beta { if !hit { self.store(0, best, raw, 0, 2, ply); } return best; } if best > alpha { alpha = best; }
        } else { raw = -INF; self.mark_block(ply); }
        let a0 = alpha; let mut list = std::mem::take(&mut self.lists[ply]);
        self.gen_caps(ply, &mut list);
        let mut bm = 0; let mut quiets = false; let mut n = 0; let mut i = 0;
        loop {
            if i >= list.len() { if chk && !quiets { quiets = true; i = 0; self.stamp_again(ply); self.gen_quiets(ply, &mut list); if list.is_empty() { break; } } else { break; } }
            let mut b = i; let mut bv = list[i]; if ttm != 0 && bv.rem_euclid(LB) == ttm as i64 { bv = i64::MAX; }
            for j in i + 1..list.len() { let mut v = list[j]; if ttm != 0 && v.rem_euclid(LB) == ttm as i64 { v = i64::MAX; } if v > bv { bv = v; b = j; } }
            list.swap(i, b); let m = list[i].rem_euclid(LB) as u32; i += 1;
            if !chk { let fl = mflag(m); if fl >= 4 && fl != 7 { continue; } // only queen promotions
                let gain = VAL[self.board[mto(m)] as usize] + if fl == 7 { 850 } else if fl == 2 { 100 } else { 0 };
                if ev + gain + self.p.delta <= alpha { if best < ev + gain + self.p.delta { best = ev + gain + self.p.delta; } continue; }
                if !self.see(m, 0) { continue; } }
            else if n > 0 && quiets && best > -MATEIN { break; } // in check: once a move holds, skip the quiet ones
            if !self.legal(m, ply) { continue; }
            n += 1; self.make(m, ply);
            let s = -self.qs(-beta, -alpha, ply + 1);
            self.unmake(m, ply); if self.stop { break; }
            if s > best { best = s; if s > alpha { alpha = s; bm = m; if s >= beta { break; } } }
        }
        self.lists[ply] = list; if self.stop { return 0; }
        if chk && n == 0 && best <= -MATEIN { return -MATE + ply as i32; }
        self.store(bm, best, raw, 0, if best >= beta { 2 } else if best > a0 { 1 } else { 3 }, ply);
        best
    }
    fn kdist(&self, sq: usize, s: usize) -> i32 { let k = self.king(s); (file_of(sq) as i32 - file_of(k) as i32).abs().max((rank_of(sq) as i32 - rank_of(k) as i32).abs()) }
    // the last move brought a queen within kz squares of the king of the side to move
    fn qnear(&self, ply: usize) -> bool { let k = self.pk[ply]; if k == 0 || k == 228 && ply == 0 { return false; } let to = k % 192; self.board[to] as usize % 6 == 5 && self.board[to] != 0 && self.kdist(to, self.side) <= self.p.kz }
    // the piece that just moved to `to` attacks a queen of the side to move (and is no queen or king itself)
    fn hits_queen(&self, to: usize) -> bool { self.on_queen(self.board[to], to, self.side) }
    fn would_hit_queen(&self, from: usize, to: usize) -> bool { self.on_queen(self.board[from], to, self.side ^ 1) }
    fn on_queen(&self, p: u8, to: usize, by: usize) -> bool {
        if p == 0 || p == OFF || (p - 1) % 6 >= 4 { return false; } let q0 = (by * 6 + 5) as u8;
        for s in by * 16 + 1..by * 16 + 17 { let q = self.plist[s] as usize; if q != 0 && self.board[q] == q0 {
            let d = self.t.at[p as usize][(q as i32 - to as i32 + 128) as usize] as i32;
            if d != 0 { if d == LEAP { return true; } let mut x = to as i32 + d; while x != q as i32 && self.board[x as usize] == 0 { x += d; } if x == q as i32 { return true; } } } }
        false
    }
    fn stamp_again(&mut self, ply: usize) { self.mark_block(ply); }
    fn hist_up(&mut self, k: usize, c1: usize, c2: usize, bonus: i32) {
        let b = bonus.abs(); let h = &mut self.hist[k]; *h += bonus - ((*h * b) >> 14);
        let c = cidx(k);
        if c1 != 0 { let h = &mut self.ch[c1 * 832 + c]; *h = (*h as i32 + bonus - ((*h as i32 * b) >> 14)) as i16; }
        if c2 != 0 { let h = &mut self.ch[c2 * 832 + c]; *h = (*h as i32 + bonus - ((*h as i32 * b) >> 14)) as i16; }
    }
    pub fn search(&mut self, mut alpha: i32, mut beta: i32, mut depth: i32, ply: usize, pv: bool, cut: bool, excl: u32) -> i32 {
        let chk = self.ck1[ply] != 0;
        if depth <= 0 { return self.qs(alpha, beta, ply); }
        self.nodes += 1; if self.nodes >= self.hard { self.stop = true; return 0; }
        if ply > 0 {
            if self.is_draw(ply) { return 0; }
            if ply >= MAXPLY { return if chk { 0 } else { self.evaluate(ply) }; }
            alpha = alpha.max(-MATE + ply as i32); beta = beta.min(MATE - ply as i32 - 1); if alpha >= beta { return alpha; }
        }
        let i = (self.key as usize) & (self.tt.len() - 1); let e = self.tt[i];
        let hit = e.key == self.key && e.bound != 0 && excl == 0; let mut ttm = 0; let mut tts = 0;
        if hit { ttm = e.mv; tts = e.score as i32; if tts > MATEIN { tts -= ply as i32 } else if tts < -MATEIN { tts += ply as i32 }
            if !pv && e.depth as i32 >= depth && (e.bound == 1 || e.bound == 2 && tts >= beta || e.bound == 3 && tts <= alpha) { return tts; } }
        let mut ev = -INF; let mut raw = -INF; let mut improving = false;
        if !chk {
            raw = if hit && e.eval as i32 != -INF { e.eval as i32 } else if excl != 0 { self.evals[ply] } else { self.evaluate(ply) };
            ev = raw; self.evals[ply] = ev;
            improving = ply >= 2 && ev > self.evals[ply - 2];
            if hit && tts.abs() < MATEIN && (e.bound == 1 || e.bound == 2 && tts > ev || e.bound == 3 && tts < ev) { ev = tts; }
            if !pv && excl == 0 {
                if depth <= self.p.rfpd && !(self.p.kz > 0 && self.qnear(ply)) && ev - self.p.rfp * (depth - improving as i32) >= beta && ev < MATEIN && beta > -MATEIN { return ev; }
                if depth <= self.p.razord && ev + self.p.razor * depth < alpha { let s = self.qs(alpha, alpha + 1, ply); if self.stop { return 0; } if s <= alpha { return s; } }
                if depth >= 3 && ev >= beta && self.pk[ply] != 0 && self.nonpawn[self.side] > 0 && beta > -MATEIN {
                    let r = self.p.nmpb + depth / self.p.nmpd + ((ev - beta) / self.p.nmpe).min(3);
                    self.make_null(ply); let s = -self.search(-beta, -beta + 1, depth - 1 - r, ply + 1, false, !cut, 0); self.unmake_null(ply);
                    if self.stop { return 0; } if s >= beta { return if s > MATEIN { beta } else { s }; }
                    if self.p.mthr != 0 && s < -MATEIN && depth <= self.p.mthr { depth += 1; } // passing loses to a mate: look one deeper
                }
            }
        } else { self.evals[ply] = if ply >= 2 { self.evals[ply - 2] } else { 0 }; }
        if ttm != 0 && !self.possible(ttm, ply) { ttm = 0; }
        if depth >= self.p.iir && ttm == 0 && excl == 0 && (pv || cut) { depth -= 1; }
        self.k1[ply + 1] = 0; self.k2[ply + 1] = 0;
        let a0 = alpha; let mut best = -INF; let mut bm = 0; let mut n = 0i32;
        let c1 = if self.p.cont != 0 && self.pk[ply] != 0 { cidx(self.pk[ply]) } else { 0 };
        let c2 = if self.p.cont2 != 0 && ply > 0 && self.pk[ply - 1] != 0 { cidx(self.pk[ply - 1]) } else { 0 };
        let mut tried: [usize; 64] = [0; 64]; let mut nt = 0;
        let mut list = std::mem::take(&mut self.lists[ply]); let mut bad = std::mem::take(&mut self.bad[ply]); bad.clear();
        let mut stage = if ttm != 0 { 0 } else { 1 }; let mut idx = 0; let mut skipq = false;
        let lmpn = (self.p.lmpb + depth * depth) >> (if improving { 0 } else { 1 });
        'moves: loop {
            // next move: hash move, good captures, quiet moves, losing captures
            let m; let mut sc = 0i64;
            match stage {
                0 => { stage = 1; m = ttm; }
                1 => { if chk { self.mark_block(ply); } self.gen_caps(ply, &mut list); idx = 0; stage = 2; continue; }
                2 | 4 => {
                    if idx >= list.len() { if stage == 2 { stage = 3 } else { stage = 5; idx = 0; } continue; }
                    let mut b = idx; for j in idx + 1..list.len() { if list[j] > list[b] { b = j; } } list.swap(idx, b);
                    let v = list[idx]; idx += 1; m = v.rem_euclid(LB) as u32; sc = v.div_euclid(LB); if m == ttm { continue; }
                    if stage == 2 { if VAL[self.board[mfrom(m)] as usize] > VAL[self.board[mto(m)] as usize] && !self.see(m, 0) || mflag(m) >= 4 && mflag(m) < 7 { bad.push(v); continue; } }
                    else if skipq { stage = 5; idx = 0; continue; }
                }
                3 => { if skipq { stage = 5; idx = 0; continue; } if chk { self.mark_block(ply); } self.gen_quiets(ply, &mut list); idx = 0; stage = 4; continue; }
                _ => { if idx >= bad.len() { break 'moves; } m = bad[idx].rem_euclid(LB) as u32; idx += 1; if m == ttm { continue; } }
            }
            if m == excl { continue; }
            let to = mto(m); let from = mfrom(m); let fl = mflag(m);
            let quiet = self.board[to] == 0 && (fl < 2 || fl == 3);
            if ply == 0 && !self.rootex.is_empty() && self.rootex.contains(&m) { continue; }
            if !self.legal(m, ply) { continue; }
            n += 1;
            let k = self.board[from] as usize * 192 + to;
            if ply > 0 && best > -MATEIN && self.nonpawn[self.side] > 0 {
                if quiet && !(self.p.qtp > 0 && depth >= self.p.qtp && self.would_hit_queen(from, to)) {
                    let r = depth - self.lmr[(depth.min(63) * 64 + n.min(63)) as usize];
                    if !pv && n > lmpn { skipq = true; if stage == 4 { continue; } }
                    if !chk && r <= self.p.futd && ev + self.p.futb + self.p.fut * r.max(0) <= alpha { skipq = true; if stage == 4 { continue; } }
                    if stage == 4 && depth <= 4 && sc < -(self.p.hpr * depth) as i64 { skipq = true; continue; }
                    if depth <= 7 && !self.see(m, -self.p.seeq * r.max(0)) { continue; }
                } else if depth <= 6 && stage == 5 && !(self.p.badchk & 1 != 0 && { self.make(m, ply); let g = self.ck1[ply + 1] != 0; self.unmake(m, ply); g }) && !self.see(m, -self.p.seec * depth) { continue; }
            }
            let mut ext = 0;
            if ply > 0 && self.p.sing > 0 && depth >= self.p.sing && m == ttm && excl == 0 && e.depth as i32 >= depth - 3 && e.bound != 3 && tts.abs() < MATEIN && ply < 60 {
                let sb = tts - self.p.singm * depth;
                self.lists[ply] = std::mem::take(&mut list); self.bad[ply] = std::mem::take(&mut bad);
                let s = self.search(sb - 1, sb, (depth - 1) / 2, ply, false, cut, m);
                list = std::mem::take(&mut self.lists[ply]); bad = std::mem::take(&mut self.bad[ply]); bad.clear();
                if self.stop { break; }
                if s < sb { ext = 1; if !pv && s < sb - self.p.dext { ext = 2; } } else if sb >= beta { self.lists[ply] = list; self.bad[ply] = bad; return sb; } else if tts >= beta { ext = -1; }
            }
            self.make(m, ply);
            let gives = self.ck1[ply + 1] != 0;
            if ext == 0 && self.p.incext != 0 && gives && depth <= 8 { ext = 1; }
            let nd = depth - 1 + ext; let mut s;
            if n == 1 { s = -self.search(-beta, -alpha, nd, ply + 1, pv, !pv && !cut, 0); }
            else {
                let mut r = 0;
                if depth >= 3 && n > 1 + pv as i32 {
                    if quiet {
                        r = self.lmr[(depth.min(63) * 64 + n.min(63)) as usize];
                        if !improving { r += 1; } if pv { r -= 1; } if cut { r += self.p.cutr; } if gives { r -= self.p.chkr; } if self.p.qth > 0 && self.hits_queen(to) { r -= self.p.qth; } if self.p.kzl > 0 && self.board[to] as usize % 6 == 5 && self.kdist(to, self.side) <= self.p.kzl { r -= self.p.kzn; }
                        if m == self.k1[ply] || m == self.k2[ply] { r -= 1; }
                        else { r -= ((self.hist[k] + if c1 != 0 { self.ch[c1 * 832 + cidx(k)] as i32 } else { 0 } + if c2 != 0 { self.ch[c2 * 832 + cidx(k)] as i32 } else { 0 }).div_euclid(self.p.hdiv)).max(-2).min(2); }
                    } else if stage == 5 { r = if gives && self.p.badchk & 2 != 0 { 0 } else { 1 + (depth >= 6) as i32 }; }
                    if r > nd - 1 { r = nd - 1; } if r < 0 { r = 0; }
                }
                s = -self.search(-alpha - 1, -alpha, nd - r, ply + 1, false, true, 0);
                if r > 0 && s > alpha && !self.stop { s = -self.search(-alpha - 1, -alpha, nd, ply + 1, false, !cut, 0); }
                if pv && s > alpha && !self.stop { s = -self.search(-beta, -alpha, nd, ply + 1, true, false, 0); }
            }
            self.unmake(m, ply); if self.stop { break; }
            if s > best { best = s;
                if s > alpha { alpha = s; bm = m; if ply == 0 { self.rootbest = m; self.rootscore = s; }
                    if s >= beta {
                        if quiet {
                            if self.k1[ply] != m { self.k2[ply] = self.k1[ply]; self.k1[ply] = m; }
                            let bonus = (self.p.hmul * depth).min(self.p.hmax);
                            self.hist_up(k, c1, c2, bonus); for j in 0..nt { self.hist_up(tried[j], c1, c2, -bonus); }
                        }
                        break;
                    } } }
            if quiet && nt < 64 { tried[nt] = k; nt += 1; }
        }
        self.lists[ply] = list; self.bad[ply] = bad;
        if self.stop { return 0; }
        if n == 0 { return if excl != 0 { alpha } else if chk { -MATE + ply as i32 } else { 0 }; }
        if excl == 0 { self.store(bm, best, raw, depth, if best >= beta { 2 } else if best > a0 { 1 } else { 3 }, ply); }
        best
    }
    // iterative deepening; returns (move, score, depth)
    pub fn think(&mut self, maxd: i32, soft: u64, hard: u64) -> (u32, i32, i32) {
        self.nodes = 0; self.hard = hard; self.stop = false; self.seldepth = 0; self.root_state();
        for i in 0..self.k1.len() { self.k1[i] = 0; self.k2[i] = 0; } self.pk[0] = 228; // (not a null move; a pawn on a1 = never a real one)
        for h in self.hist.iter_mut() { *h >>= 1; }
        let mut out = (0, 0, 0); let mut score = 0;
        for d in 1..=maxd {
            let mut w = self.p.asp; let (mut a, mut b) = if d >= 5 { ((score - w).max(-INF), (score + w).min(INF)) } else { (-INF, INF) };
            let mut dd = d;
            loop {
                self.rootbest = 0;
                let s = self.search(a, b, dd, 0, true, false, 0);
                if self.stop { if self.rootbest != 0 && d > 1 && self.rootscore > a { out = (self.rootbest, self.rootscore, d); } break; }
                if s <= a { b = (a + b).div_euclid(2); a = (s - w).max(-INF); dd = d; } else if s >= b { b = (s + w).min(INF); if dd > d - 2 && dd > 1 { dd -= 1; } if self.rootbest != 0 { out = (self.rootbest, s, d); } } else { score = s; out = (self.rootbest, s, d); break; }
                w += w; if w > 600 { a = -INF; b = INF; }
            }
            if self.stop || self.nodes >= soft { break; }
            if score.abs() >= MATE - d && d > 4 { break; }
        }
        out
    }
    // think, and when nobody took anything or moved a pawn for a while and we are not worse: look at the pawn moves and captures once more,
    // and play the best of them when it is (almost) as good. Without this it walks around in positions where everything looks equal
    pub fn think_on(&mut self, maxd: i32, soft: u64, hard: u64) -> (u32, i32, i32) {
        let r = self.think(maxd, soft, hard); if self.p.prog == 0 || self.half < self.p.prog || r.0 == 0 || r.1 < self.p.pmin || r.1 > MATEIN { return r; }
        let on = |e: &Eng, m: u32| (e.board[mfrom(m)] - 1) % 6 == 0 || e.board[mto(m)] != 0;
        if on(self, r.0) { return r; }
        let ms = self.legal_moves(0); let no: Vec<u32> = ms.iter().cloned().filter(|&m| !on(self, m)).collect(); if no.len() == ms.len() { return r; }
        self.rootex = no; let q = self.p.ppct as u64; let n0 = self.nodes; let x = self.think(maxd, soft * q / 100, hard * q / 100); self.rootex.clear(); self.nodes += n0;
        if x.0 != 0 && x.1 >= r.1 - self.p.ptol { x } else { r }
    }
    pub fn play(&mut self, m: u32) { self.make(m, 0); if self.half == 0 { self.keys[0] = self.key; self.gp = 0; } self.root_state(); }
    pub fn uci(m: u32) -> String { let q = |s: usize| format!("{}{}", (97 + file_of(s) as u8) as char, rank_of(s) + 1); let mut r = q(mfrom(m)) + &q(mto(m)); let f = mflag(m); if f >= 4 { r.push(['n', 'b', 'r', 'q'][f as usize - 4]); } r }
    pub fn fen(&self) -> String {
        let mut s = String::new();
        for r in (0..8).rev() { let mut e = 0; for f in 0..8 { let p = self.board[sq_of(r, f)]; if p == 0 { e += 1; } else { if e > 0 { s += &e.to_string(); e = 0; } s.push("PNBRQKpnbrqk".as_bytes()[p as usize - 1] as char); } } if e > 0 { s += &e.to_string(); } if r > 0 { s.push('/'); } }
        s += if self.side == 0 { " w " } else { " b " };
        if self.castle == 0 { s.push('-'); } for (i, c) in "KQkq".chars().enumerate() { if self.castle >> i & 1 != 0 { s.push(c); } }
        if self.ep != 0 { s += &format!(" {}{}", (97 + file_of(self.ep) as u8) as char, rank_of(self.ep) + 1); } else { s += " -"; }
        s + &format!(" {} 1", self.half)
    }
    pub fn perft(&mut self, d: i32, ply: usize) -> u64 {
        let ms = self.legal_moves(ply); if d == 1 { return ms.len() as u64; }
        let mut n = 0; for m in ms { self.make(m, ply); n += self.perft(d - 1, ply + 1); self.unmake(m, ply); } n
    }
}
#[inline(always)] pub fn cidx(k: usize) -> usize { (k / 192) * 64 + s64(k % 192) }
