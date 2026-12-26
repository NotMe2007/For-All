mod eng; mod net; mod train;
use eng::*; use net::*; use std::sync::{Arc, Mutex, atomic::{AtomicU64, AtomicBool, Ordering::Relaxed}}; use std::io::Write; use std::time::Instant;
const START: &str = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";
fn load(p: &str) -> Arc<Net> { Arc::new(if p == "-" { Net::zero() } else { Net::load(p) }) }
fn params(net: &str, s: &str) -> Params { let mut p = Params::parse(s); if net == "-" { p.simple = 1; } p }
// a random opening that is not lost for either side. OPEN=<file>: 60 of 100 games start from its lines instead ("B" = book line, "L" = one of our lost games, cut at a random place + a few random moves)
fn opening(e: &mut Eng, r: &mut Rng, plies: usize) -> bool {
    static LINES: std::sync::OnceLock<Vec<(bool, Vec<String>)>> = std::sync::OnceLock::new();
    let ls = LINES.get_or_init(|| match std::env::var("OPEN") { Ok(f) => std::fs::read_to_string(f).unwrap().lines().filter(|l| l.len() > 3).map(|l| (l.starts_with('L'), l[2..].split_whitespace().map(|x| x.to_string()).collect())).collect(), _ => vec![] });
    e.newgame(); e.set_fen(START); let mut n = plies; let mut lim = 150;
    if !ls.is_empty() && r.below(100) < 60 {
        let lost = r.below(3) == 0; let c: Vec<&(bool, Vec<String>)> = ls.iter().filter(|x| x.0 == lost).collect(); let (lo, hi) = if lost { (8, 36) } else { (5, 10) };
        let l = &c[r.below(c.len())].1; let hi = hi.min(l.len()); let k = lo.min(hi) + r.below(hi - lo.min(hi) + 1);
        for u in &l[..k] { let ms = e.legal_moves(0); let x = ms.into_iter().find(|&x| Eng::uci(x) == *u).expect("bad line"); e.play(x); }
        n = if lost { 1 + r.below(2) } else { 2 + r.below(3) }; if lost { lim = 250; }
    }
    for _ in 0..n { let m = e.legal_moves(0); if m.is_empty() { return false; } let x = m[r.below(m.len())]; e.play(x); }
    if e.legal_moves(0).is_empty() { return false; }
    let (_, s, _) = e.think(20, 3000, 9000); s.abs() <= lim
}
// solve <net> <params> <threads> <nodes> <suite file>: how many mates and tactics are found; lines "key <move> <fen>" = nodes needed until the move is found and kept
fn solve(a: &[String]) {
    let t = Arc::new(Tab::new()); let net = load(&a[0]); let p = params(&a[0], &a[1]); let th: usize = a[2].parse().unwrap(); let nd: u64 = a[3].parse().unwrap();
    let ls: Vec<String> = std::fs::read_to_string(&a[4]).unwrap().lines().filter(|l| l.len() > 9).map(|x| x.to_string()).collect(); let next = AtomicU64::new(0); let out: Mutex<Vec<(usize, String, bool, u64)>> = Mutex::new(vec![]);
    std::thread::scope(|s| { for _ in 0..th { let (t, net, p, ls, next, out) = (t.clone(), net.clone(), p.clone(), &ls, &next, &out);
        s.spawn(move || { let mut e = Eng::new(t, net, p, 18); loop { let id = next.fetch_add(1, Relaxed) as usize; if id >= ls.len() { break; }
            let w: Vec<&str> = ls[id].split_whitespace().collect(); let k = w[0]; let (mv, f) = if k == "tactic" { (w[1], 4) } else if k == "key" { (w[1], 2) } else { ("", 1) }; let fen = w[f..].join(" ");
            if k == "key" { let mut from = 0u64; let mut b = 25000u64; while b <= nd { e.newgame(); e.set_fen(&fen); let (m, _, _) = e.think(60, b, b); if Eng::uci(m) == mv { if from == 0 { from = b; } } else { from = 0; } b *= 2; } out.lock().unwrap().push((id, k.to_string(), from > 0, from)); }
            else { e.newgame(); e.set_fen(&fen); let (m, sc, _) = e.think(60, nd, nd); let ok = if k == "tactic" { Eng::uci(m) == mv } else { sc > MATEIN }; out.lock().unwrap().push((id, k.to_string(), ok, e.nodes)); }
        } }); } });
    let mut o = out.into_inner().unwrap(); o.sort(); let mut ks: Vec<String> = o.iter().map(|x| x.1.clone()).collect(); ks.dedup(); let mut line = format!("{:28}", a[1]);
    for k in ks { if k == "key" { line += &format!(" | key {}", o.iter().filter(|x| x.1 == k).map(|x| if x.3 == 0 { "-".to_string() } else { format!("{}k", x.3 / 1000) }).collect::<Vec<_>>().join(" ")); } else { line += &format!(" {} {}/{}", k, o.iter().filter(|x| x.1 == k && x.2).count(), o.iter().filter(|x| x.1 == k).count()); } }
    println!("{}", line);
}
fn gen(a: &[String]) { // gen <net> <params> <threads> <positions> <soft nodes> <seed> <out prefix>
    let t = Arc::new(Tab::new()); let net = load(&a[0]); let p = params(&a[0], &a[1]); let th: usize = a[2].parse().unwrap(); let want: u64 = a[3].parse().unwrap(); let soft: u64 = a[4].parse().unwrap(); let seed: u64 = a[5].parse().unwrap();
    let cnt = AtomicU64::new(0); let games = AtomicU64::new(0); let res = [AtomicU64::new(0), AtomicU64::new(0), AtomicU64::new(0)]; let t0 = Instant::now(); let done = AtomicBool::new(false);
    std::thread::scope(|s| {
        for i in 0..th { let (t, net, p) = (t.clone(), net.clone(), p.clone()); let (cnt, games, res, done) = (&cnt, &games, &res, &done); let path = format!("{}_{}.bin", a[6], i);
            s.spawn(move || { let mut e = Eng::new(t, net, p, 16); let mut r = Rng(seed * 1000003 + i as u64 * 7717); let mut f = std::io::BufWriter::new(std::fs::OpenOptions::new().create(true).append(true).open(path).unwrap());
                while !done.load(Relaxed) {
                    let n = 7 + r.below(4); if !opening(&mut e, &mut r, n) { continue; }
                    let mut recs: Vec<[u8; train::REC]> = vec![]; let (mut wc, mut dc) = (0, 0); let mut out = 1; // white's result 0 1 2
                    for ply in 0..320 {
                        let (m, sc, _) = e.think(40, soft, soft * 6); let w = if e.side == 0 { sc } else { -sc };
                        if m == 0 { let c = e.ck1[0] != 0; out = if c { if e.side == 0 { 0 } else { 2 } } else { 1 }; break; }
                        let q = e.board[mto(m)] == 0 && (mflag(m) < 2 || mflag(m) == 3);
                        if e.ck1[0] == 0 && q && sc.abs() < 3000 { recs.push(train::pack(&e, sc)); }
                        if w.abs() >= 1500 { if (w > 0) == (wc > 0) || wc == 0 { wc += w.signum(); } else { wc = w.signum(); } } else { wc = 0; }
                        if w.abs() <= 8 && ply > 70 { dc += 1; } else { dc = 0; }
                        if wc.abs() >= 5 { out = if w > 0 { 2 } else { 0 }; break; } if dc >= 12 { break; }
                        e.play(m); if e.half >= 100 || e.pcount == 2 { break; }
                        let k = e.key; let mut rep = 0; let mut j = 2; while j <= e.gp { if e.keys[e.gp - j] == k { rep += 1; } j += 2; } if rep >= 2 { break; }
                    }
                    for x in recs.iter_mut() { x[26] = if x[27] == 0 { out } else { 2 - out }; f.write_all(x).unwrap(); }
                    res[out as usize].fetch_add(1, Relaxed); games.fetch_add(1, Relaxed); if cnt.fetch_add(recs.len() as u64, Relaxed) >= want { done.store(true, Relaxed); }
                } }); }
    });
    println!("{} positions, {} games, white wins {} draws {} black wins {}, {:.0} pos/s", cnt.load(Relaxed), games.load(Relaxed), res[2].load(Relaxed), res[1].load(Relaxed), res[0].load(Relaxed), cnt.load(Relaxed) as f64 / t0.elapsed().as_secs_f64());
}
// a training record back to a FEN
fn rec_fen(r: &[u8]) -> String {
    let mut occ = u64::from_le_bytes(r[..8].try_into().unwrap()); let mut b = [0u8; 64]; let mut n = 0;
    while occ != 0 { let q = occ.trailing_zeros() as usize; occ &= occ - 1; b[q] = (r[8 + n / 2] >> (4 * (n & 1)) & 15) + 1; n += 1; }
    let mut s = String::new(); for rk in (0..8).rev() { let mut e = 0; for f in 0..8 { let p = b[rk * 8 + f]; if p == 0 { e += 1; } else { if e > 0 { s += &e.to_string(); e = 0; } s.push("PNBRQKpnbrqk".as_bytes()[p as usize - 1] as char); } } if e > 0 { s += &e.to_string(); } if rk > 0 { s.push('/'); } }
    s + if r[27] == 0 { " w - - 0 1" } else { " b - - 0 1" }
}
// proof by trying everything (no engine search involved): can the side to move force mate in n moves? checks: only checking moves for the attacker
fn mate_in(e: &mut Eng, n: i32, ply: usize, checks: bool) -> Option<u32> {
    let ms = e.legal_moves(ply);
    for m in ms { e.make(m, ply); let chk = e.ck1[ply + 1] != 0; let ok = if checks && !chk { false } else if n == 1 && !chk { false } else { mated_in(e, n - 1, ply + 1, checks) }; e.unmake(m, ply); if ok { return Some(m); } }
    None
}
fn mated_in(e: &mut Eng, n: i32, ply: usize, checks: bool) -> bool {
    let ms = e.legal_moves(ply); if ms.is_empty() { return e.ck1[ply] != 0; } if n == 0 { return false; }
    for m in ms { e.make(m, ply); let ok = mate_in(e, n, ply + 1, checks).is_some(); e.unmake(m, ply); if !ok { return false; } } true
}
// suite <net> <threads> <count per kind> <files...>: a test set of proven mates and clear tactics from our own games
fn suite(a: &[String]) {
    let t = Arc::new(Tab::new()); let net = load(&a[0]); let p = params(&a[0], ""); let th: usize = a[1].parse().unwrap(); let want: usize = a[2].parse().unwrap();
    let mut data: Vec<u8> = vec![]; for f in &a[3..] { let d = std::fs::read(f).unwrap(); data.extend_from_slice(&d[..d.len() / train::REC * train::REC]); }
    let tot = data.len() / train::REC; let out: Mutex<Vec<(usize, String)>> = Mutex::new(vec![]); let done = AtomicBool::new(false); let t0 = Instant::now();
    std::thread::scope(|s| { for i in 0..th { let (t, net, p, data, out, done) = (t.clone(), net.clone(), p.clone(), &data, &out, &done);
        s.spawn(move || { let mut e = Eng::new(t, net, p, 18); let mut r = Rng(4242 + i as u64);
            while !done.load(Relaxed) && t0.elapsed().as_secs() < 240 { let k = r.below(tot); let mut fen = rec_fen(&data[k * train::REC..(k + 1) * train::REC]); e.newgame(); e.set_fen(&fen); if e.pcount < 7 { continue; }
                let nr = 1 + r.below(3); let mut bad = false; for _ in 0..nr { let ms = e.legal_moves(0); if ms.is_empty() { bad = true; break; } let x = ms[r.below(ms.len())]; e.play(x); } if bad { continue; } // a few random moves = blunders = tactics
                fen = e.fen(); e.newgame(); e.set_fen(&fen);
                let (m, sc, _) = e.think(40, 12000, 40000); if m == 0 { continue; }
                let mut add = |kind: usize, l: String| { let mut o = out.lock().unwrap(); if o.iter().filter(|x| x.0 == kind).count() < want { o.push((kind, l)); } if (0..5).all(|k| o.iter().filter(|x| x.0 == k).count() >= want) { done.store(true, Relaxed); } };
                if sc > MATEIN { let n = (MATE - sc + 1) / 2; if n < 2 || n > 5 { continue; }
                    // the shortest forced mate, proven by brute force (mate in 4-5: only when a line of checks does it)
                    e.set_fen(&fen); if n <= 3 { if (1..n).any(|q| mate_in(&mut e, q, 0, false).is_some()) || mate_in(&mut e, n, 0, false).is_none() { continue; } } else if mate_in(&mut e, n, 0, true).is_none() { continue; }
                    add(n as usize - 2, format!("mate{} {}", n, fen)); }
                else if sc >= 150 && sc < 900 { // tactic: one move wins, every other move gives (much) less, and it does not look best at a glance
                    e.newgame(); e.set_fen(&fen); let (m1, s1, _) = e.think(2, u64::MAX, 100000); if m1 == m || s1 > sc - 120 { continue; }
                    e.newgame(); e.set_fen(&fen); let (m2, s2, _) = e.think(40, 1000000, 2500000); if m2 != m || s2 < 150 { continue; }
                    e.newgame(); e.set_fen(&fen); e.rootex = vec![m]; let (_, s3, _) = e.think(40, 1000000, 2500000); e.rootex.clear(); if s3 > s2 - 150 || s3 > 60 { continue; }
                    add(4, format!("tactic {} {} {} {}", Eng::uci(m), s2, s3, fen)); }
            } }); } });
    let mut o = out.into_inner().unwrap(); o.sort(); for x in o { println!("{}", x.1); }
}
// match <netA> <paramsA> <netB> <paramsB> <threads> <pairs> <nodesA> <nodesB> [seed] : every opening is played with both colours
fn mtch(a: &[String]) {
    let t = Arc::new(Tab::new()); let nets = [load(&a[0]), load(&a[2])]; let ps = [params(&a[0], &a[1]), params(&a[2], &a[3])]; let th: usize = a[4].parse().unwrap(); let pairs: u64 = a[5].parse().unwrap(); let nd: [u64; 2] = [a[6].parse().unwrap(), a[7].parse().unwrap()]; let seed: u64 = a.get(8).map(|x| x.parse().unwrap()).unwrap_or(1);
    let next = AtomicU64::new(0); let st = Mutex::new(([0u64; 3], [0u64; 5], [0u64; 3])); let t0 = Instant::now();
    std::thread::scope(|s| { for _ in 0..th { let (t, nets, ps, next, st) = (t.clone(), nets.clone(), ps.clone(), &next, &st);
        s.spawn(move || { let mut es = [Eng::new(t.clone(), nets[0].clone(), ps[0].clone(), 17), Eng::new(t.clone(), nets[1].clone(), ps[1].clone(), 17)];
            loop { let id = next.fetch_add(1, Relaxed); if id >= pairs { break; } let mut r = Rng(seed * 99991 + id * 31337); let n = 8 + r.below(2); let mut tries = 0; while !opening(&mut es[0], &mut r, n) { tries += 1; if tries > 500 { panic!(); } } let fen = es[0].fen();
                let mut pts = 0; let (mut mv, mut sh) = (0u64, [0u64; 2]);
                for g in 0..2 { es[0].newgame(); es[1].newgame(); es[0].set_fen(&fen); es[1].set_fen(&fen); let (mut wc, mut dc) = (0i32, 0); let mut out = 1; // A's result
                    for ply in 0..400 { let w = (es[0].side ^ g) as usize; let (m, sc, _) = es[w].think_on(60, nd[w], nd[w] * 4); mv += 1; if es[w].half >= 24 && sc >= -30 { sh[w] += 1; } let as_ = if w == 0 { sc } else { -sc };
                        if m == 0 { out = if es[w].ck1[0] != 0 { if w == 0 { 0 } else { 2 } } else { 1 }; break; }
                        if as_.abs() >= 1000 { if (as_ > 0) == (wc > 0) || wc == 0 { wc += as_.signum(); } else { wc = as_.signum(); } } else { wc = 0; }
                        if as_.abs() <= 8 && ply > 70 { dc += 1; } else { dc = 0; }
                        if wc.abs() >= 6 { out = if as_ > 0 { 2 } else { 0 }; break; } if dc >= 12 { break; }
                        es[0].play(m); es[1].play(m); let e = &es[0]; if e.half >= 100 || e.pcount == 2 { break; }
                        let k = e.key; let mut rep = 0; let mut j = 2; while j <= e.gp { if e.keys[e.gp - j] == k { rep += 1; } j += 2; } if rep >= 2 { break; } }
                    pts += out; let mut l = st.lock().unwrap(); l.0[out] += 1; }
                { let mut l = st.lock().unwrap(); l.1[pts] += 1; l.2[0] += mv; l.2[1] += sh[0]; l.2[2] += sh[1]; }
            } }); } });
    let (w, p, z) = *st.lock().unwrap(); let n = (w[0] + w[1] + w[2]) as f64; let sc = (w[2] as f64 + w[1] as f64 / 2.0) / n;
    let np = p.iter().sum::<u64>() as f64; let mean = p.iter().enumerate().map(|(i, &c)| i as f64 / 4.0 * c as f64).sum::<f64>() / np; let var = p.iter().enumerate().map(|(i, &c)| (i as f64 / 4.0 - mean).powi(2) * c as f64).sum::<f64>() / np; let se = (var / np).sqrt();
    let el = |x: f64| -400.0 * (1.0 / x.max(0.0005).min(0.9995) - 1.0).log10();
    println!("moves a game {:.1}, moves after 12+ quiet moves each while not worse: A {:.2}, B {:.2} a game", z[0] as f64 / n / 2.0, z[1] as f64 / n, z[2] as f64 / n);
    println!("A: +{} ={} -{} of {}  score {:.1}%  Elo {:+.0} (95%: {:+.0} .. {:+.0})  {:.0}s", w[2], w[1], w[0], n, sc * 100.0, el(sc), el(mean - 1.96 * se), el(mean + 1.96 * se), t0.elapsed().as_secs_f64());
}
// agree <net> <threads> <count> <nodesA> <nodesB> <files...>: how often a strong search (B) plays the move A likes best, and what B's move costs in A's eyes
fn agree(a: &[String]) {
    let t = Arc::new(Tab::new()); let net = load(&a[0]); let p = params(&a[0], ""); let th: usize = a[1].parse().unwrap(); let want: u64 = a[2].parse().unwrap(); let (na, nb): (u64, u64) = (a[3].parse().unwrap(), a[4].parse().unwrap());
    let mut data: Vec<u8> = vec![]; for f in &a[5..] { let d = std::fs::read(f).unwrap(); data.extend_from_slice(&d[..d.len() / train::REC * train::REC]); }
    let tot = data.len() / train::REC; let next = AtomicU64::new(0); let st = Mutex::new((0u64, 0u64, 0i64, vec![]));
    std::thread::scope(|s| { for _ in 0..th { let (t, net, p, data, next, st) = (t.clone(), net.clone(), p.clone(), &data, &next, &st);
        s.spawn(move || { let mut e = Eng::new(t, net, p, 18);
            loop { let id = next.fetch_add(1, Relaxed); if id >= want { break; } let mut r = Rng(777 + id * 31337); r.below(9);
                let fen = loop { let k = r.below(tot); let f = rec_fen(&data[k * train::REC..(k + 1) * train::REC]); e.newgame(); e.set_fen(&f); if e.pcount >= 8 && e.legal_moves(0).len() > 2 { break f; } };
                e.newgame(); e.set_fen(&fen); let (ma, sa, _) = e.think(60, na, na); if ma == 0 || sa.abs() > 600 { continue; }
                e.newgame(); e.set_fen(&fen); let (mb, _, _) = e.think(60, nb, nb);
                let mut loss = 0; if mb != ma { e.newgame(); e.set_fen(&fen); e.play(mb); let (_, s2, _) = e.think(60, na, na); loss = (sa + s2).max(0); }
                let mut l = st.lock().unwrap(); l.0 += 1; l.1 += (ma == mb) as u64; l.2 += loss.min(300) as i64; l.3.push(loss); } }); } });
    let l = st.into_inner().unwrap(); println!("{} positions, same move {:.1}%, average cost {:.1} cp", l.0, 100.0 * l.1 as f64 / l.0 as f64, l.2 as f64 / l.0 as f64);
}
// review <net> <nodes> <uci moves...>: score (white's side) and best move at every ply of a game
fn review(a: &[String]) {
    let t = Arc::new(Tab::new()); let p = params(&a[0], ""); let mut e = Eng::new(t, load(&a[0]), p, 20); let nd: u64 = a[1].parse().unwrap(); e.newgame(); e.set_fen(START);
    for (i, u) in a[2..].iter().enumerate() { let w = e.side == 0; let (m, s, d) = e.think(60, nd, nd); let ms = e.legal_moves(0); let x = ms.into_iter().find(|&x| Eng::uci(x) == *u).expect("bad move");
        println!("{:3} {} played {:5} best {:5} score {:+} d{}{}", i + 1, if w { "w" } else { "b" }, u, Eng::uci(m), if w { s } else { -s }, d, if x == m { "" } else { "  *" }); e.play(x); }
}
// cand <net> <params> <prefix moves, comma separated> <candidates, comma separated or -> <nodes,...>: score of each candidate (side to move's view) after a search of its own, and the free choice
fn cand(a: &[String]) {
    let t = Arc::new(Tab::new()); let net = load(&a[0]); let p = params(&a[0], &a[1]); let nds: Vec<u64> = a[4].split(',').map(|x| x.parse().unwrap()).collect(); let pre: Vec<&str> = a[2].split(',').collect();
    let go = |e: &mut Eng, u: &str| { let ms = e.legal_moves(0); let x = ms.into_iter().find(|&x| Eng::uci(x) == *u).expect(u); e.play(x); };
    for nd in nds { let mut e = Eng::new(t.clone(), net.clone(), p.clone(), 20); e.newgame(); e.set_fen(START); for u in &pre { go(&mut e, u); }
        let (m, s, d) = e.think(60, nd, nd); let mut line = format!("{:>5}k free {} {:+} d{}", nd / 1000, Eng::uci(m), s, d);
        if a[3] != "-" { for c in a[3].split(',') { let mut e = Eng::new(t.clone(), net.clone(), p.clone(), 20); e.newgame(); e.set_fen(START); for u in &pre { go(&mut e, u); } go(&mut e, c); let mut pv = vec![]; let (m, s, d) = e.think(60, nd, nd); let mut x = m; for _ in 0..6 { if x == 0 { break; } pv.push(Eng::uci(x)); e.play(x); let (n, _, _) = e.think(60, nd / 8, nd / 8); x = n; }
            line += &format!(" | {} {:+} d{} ({})", c, -s, d, pv.join(" ")); } }
        println!("{} {}", a[0].rsplit('/').next().unwrap(), line); }
}
// rescore <uci engine> <threads> <nodes> <scale, 1 = keep> <max positions a file, 0 = all> <out folder> <files...>: a stronger engine gives the stored positions new scores ("cp" * scale, mates +-3000).
// the result of the game stays. Files that are done are skipped, so it can be stopped and started again
fn rescore(a: &[String]) {
    use std::io::{BufRead, BufReader, Read}; use std::process::{Command, Stdio};
    let th: usize = a[1].parse().unwrap(); let nd = &a[2]; let k: f64 = a[3].parse().unwrap(); let maxp: usize = a[4].parse().unwrap(); let next = AtomicU64::new(0); let files = &a[6..]; let t0 = Instant::now(); let cnt = AtomicU64::new(0);
    let sums = Mutex::new((0f64, 0f64, 0f64, 0u64)); // to compare the two scales: old*new, new*new, |difference|, count
    std::thread::scope(|s| { for _ in 0..th { let (next, cnt, sums) = (&next, &cnt, &sums); s.spawn(move || {
        let mut c = Command::new(&a[0]).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().expect("engine"); let mut w = c.stdin.take().unwrap(); let mut r = BufReader::new(c.stdout.take().unwrap()); let mut l = String::new();
        w.write_all(b"uci\nsetoption name Threads value 1\nsetoption name Hash value 16\nisready\n").unwrap(); while !l.starts_with("readyok") { l.clear(); if r.read_line(&mut l).unwrap() == 0 { panic!("engine stopped"); } }
        loop { let id = next.fetch_add(1, Relaxed) as usize; if id >= files.len() { break; } let name = files[id].replace('\\', "/"); let name = name.rsplit('/').next().unwrap(); let out = format!("{}/{}", a[5], name); if std::path::Path::new(&out).exists() { continue; }
            let mut d = vec![]; std::fs::File::open(&files[id]).unwrap().read_to_end(&mut d).unwrap(); let mut n = d.len() / train::REC; if maxp > 0 { n = n.min(maxp); } d.truncate(n * train::REC); let mut o: Vec<u8> = Vec::with_capacity(d.len()); let mut z = (0f64, 0f64, 0f64, 0u64);
            for q in d.chunks_exact(train::REC) { let old = i16::from_le_bytes([q[24], q[25]]) as f64;
                w.write_all(format!("position fen {}\ngo nodes {}\n", rec_fen(q), nd).as_bytes()).unwrap(); let mut sc: Option<f64> = None;
                loop { l.clear(); if r.read_line(&mut l).unwrap() == 0 { panic!("engine stopped"); } if l.starts_with("bestmove") { break; }
                    if let Some(i) = l.find(" score ") { let mut x = l[i + 7..].split_whitespace(); let kind = x.next().unwrap(); let v: f64 = x.next().unwrap().parse().unwrap(); if !l.contains("bound") || sc.is_none() { sc = Some(if kind == "mate" { if v > 0.0 { 3000.0 } else { -3000.0 } } else { (v * k).clamp(-3000.0, 3000.0) }); } } }
                let Some(v) = sc else { continue }; let mut y = q.to_vec(); y[24..26].copy_from_slice(&(v.round() as i16).to_le_bytes()); o.extend_from_slice(&y);
                if old.abs() < 600.0 && v.abs() < 1500.0 { z.0 += old * v; z.1 += v * v; z.2 += (old - v).abs(); z.3 += 1; } cnt.fetch_add(1, Relaxed); }
            let tmp = out.clone() + ".part"; std::fs::write(&tmp, &o).unwrap(); std::fs::rename(&tmp, &out).unwrap(); let mut t = sums.lock().unwrap(); t.0 += z.0; t.1 += z.1; t.2 += z.2; t.3 += z.3; }
        let _ = w.write_all(b"quit\n"); let _ = c.wait(); }); } });
    let t = sums.lock().unwrap(); let n = cnt.load(Relaxed); println!("{} positions, {:.0} a second, best scale to match our scores {:.3}, average difference {:.0}", n, n as f64 / t0.elapsed().as_secs_f64(), t.0 / t.1 * k, t.2 / t.3.max(1) as f64);
}
fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect(); let t = Arc::new(Tab::new());
    match a.get(0).map(|s| s.as_str()).unwrap_or("") {
        "perft" => { let bad = AtomicU64::new(0); std::thread::scope(|sc| {
            for (n, fen, want) in [("start", START, vec![20u64, 400, 8902, 197281, 4865609, 119060324]), ("kiwipete", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", vec![48, 2039, 97862, 4085603, 193690690]), ("pos3", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", vec![14, 191, 2812, 43238, 674624, 11030083]),
                ("pos4", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", vec![6, 264, 9467, 422333, 15833292]), ("pos5", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", vec![44, 1486, 62379, 2103487, 89941194]), ("pos6", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", vec![46, 2079, 89890, 3894594, 164075551])] {
                let (t, bad) = (t.clone(), &bad); sc.spawn(move || { let mut e = Eng::new(t, load("-"), Params::new(), 10);
                for (d, w) in want.iter().enumerate() { e.set_fen(fen); let k = e.key; let g = e.perft(d as i32 + 1, 0); let ok = g == *w && e.key == k; if !ok { bad.fetch_add(1, Relaxed); } if d + 1 == want.len() || !ok { println!("{} depth {}: {} {}", n, d + 1, g, if ok { "ok" } else { "WRONG" }); } } }); } });
            println!("{}", if bad.load(Relaxed) == 0 { "all ok" } else { "FAILED" }); }
        "bench" => { let p = params(&a[1], a.get(3).map(|s| s.as_str()).unwrap_or("")); let mut e = Eng::new(t, load(&a[1]), p, 17); let d: i32 = a[2].parse().unwrap(); let mut n = 0; let t0 = Instant::now();
            for fen in FENS.iter() { e.newgame(); e.set_fen(fen); let (m, s, dd) = e.think(d, u64::MAX, u64::MAX); n += e.nodes; println!("{:6} {:6} d{} nodes {} sel {}  {}", Eng::uci(m), s, dd, e.nodes, e.seldepth, fen); }
            println!("total {} nodes, {:.0} nps", n, n as f64 / t0.elapsed().as_secs_f64()); }
        "eval" => { let p = params(&a[1], ""); let mut e = Eng::new(t, load(&a[1]), p, 10); for fen in FENS.iter() { e.set_fen(fen); println!("{} {}", e.evaluate(0), fen); } }
        "gen" => gen(&a[1..]), "rescore" => rescore(&a[1..]), "solve" => solve(&a[1..]), "cand" => cand(&a[1..]), "loss" => train::loss(&a[1..]), "suite" => suite(&a[1..]), "agree" => agree(&a[1..]), "review" => review(&a[1..]), "train" => train::train(&a[1..]), "match" => mtch(&a[1..]),
        _ => println!("perft | bench | eval | gen | rescore | train | loss | match | solve | suite | agree | review | cand"),
    }
}
pub const FENS: [&str; 16] = ["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", "r1bq1rk1/pp2bppp/2n1pn2/2pp4/3P1B2/2PBPN2/PP1N1PPP/R2QK2R w KQ - 0 8", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
    "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", "4rrk1/pp1n3p/3q2pQ/2p1pb2/2PP4/2P3N1/P2B2PP/4RRK1 b - - 7 19", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", "2r3k1/pppR1pp1/4p3/4P1P1/5P2/1P4K1/P1P5/8 w - - 0 1",
    "6k1/6p1/6Pp/ppp5/3pn2P/1P3K2/1PP2P2/3N4 b - - 0 1", "8/8/1p1k4/p1p2p2/P1P2P2/1P1K4/8/8 w - - 0 1", "r1bqkb1r/pp3ppp/2np1n2/1B2p3/4P3/1NN5/PPP2PPP/R1BQK2R b KQkq - 1 7", "r2q1rk1/1b1nbppp/p2ppn2/1p6/3NPP2/1BN1B3/PPPQ2PP/2KR3R b - - 3 12", "3r1rk1/p3qppp/2bb4/2p5/3p4/1P2P3/PBQN1PPP/2R2RK1 w - - 0 18", "8/5pk1/6p1/R6p/5P1P/r5P1/6K1/8 b - - 0 40", "1r3rk1/3qbppp/p2p1n2/1p2pP2/4P3/1PNQB3/2P3PP/R4RK1 w - - 0 20", "r5k1/5ppp/1p6/2p1q3/2P5/1P3Q2/P4PPP/3R2K1 w - - 0 25"];
