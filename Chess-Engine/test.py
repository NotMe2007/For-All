"""Runs a test against the engine with the plain Luau program, with the fast builtins off.

    python test.py perft            move counts of 6 well known positions
    python test.py bench 9          fixed depth on 16 positions: nodes and speed (compare with the Rust trainer)
    python test.py speed            depth + nodes after 0.5 / 1 / 2 s
    python test.py suite            119 proven mates in 2-5 and clear tactics: how many are solved per number of positions searched
    options: --engine <file>  --fast (builtins on)  --codegen"""
import pathlib, shutil, subprocess, sys, tempfile, os
from concurrent.futures import ThreadPoolExecutor
HERE = pathlib.Path(__file__).resolve().parent
LUAU = os.environ.get('LUAU') or shutil.which('luau') or sys.exit('luau was not found: put it on the PATH or set LUAU')
FENS = ["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", "r1bq1rk1/pp2bppp/2n1pn2/2pp4/3P1B2/2PBPN2/PP1N1PPP/R2QK2R w KQ - 0 8", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
    "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", "4rrk1/pp1n3p/3q2pQ/2p1pb2/2PP4/2P3N1/P2B2PP/4RRK1 b - - 7 19", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", "2r3k1/pppR1pp1/4p3/4P1P1/5P2/1P4K1/P1P5/8 w - - 0 1",
    "6k1/6p1/6Pp/ppp5/3pn2P/1P3K2/1PP2P2/3N4 b - - 0 1", "8/8/1p1k4/p1p2p2/P1P2P2/1P1K4/8/8 w - - 0 1", "r1bqkb1r/pp3ppp/2np1n2/1B2p3/4P3/1NN5/PPP2PPP/R1BQK2R b KQkq - 1 7", "r2q1rk1/1b1nbppp/p2ppn2/1p6/3NPP2/1BN1B3/PPPQ2PP/2KR3R b - - 3 12", "3r1rk1/p3qppp/2bb4/2p5/3p4/1P2P3/PBQN1PPP/2R2RK1 w - - 0 18", "8/5pk1/6p1/R6p/5P1P/r5P1/6K1/8 b - - 0 40", "1r3rk1/3qbppp/p2p1n2/1p2pP2/4P3/1PNQB3/2P3PP/R4RK1 w - - 0 20", "r5k1/5ppp/1p6/2p1q3/2P5/1P3Q2/P4PPP/3R2K1 w - - 0 25"]
PERFT = [("start", FENS[0], [20, 400, 8902, 197281]), ("kiwipete", FENS[1], [48, 2039, 97862]), ("pos3", FENS[3], [14, 191, 2812, 43238, 674624]),
    ("pos4", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467, 422333]), ("pos5", FENS[6], [44, 1486, 62379, 2103487]), ("pos6", FENS[4], [46, 2079, 89890, 3894594])]

def arg(n, d=None): return sys.argv[sys.argv.index(n) + 1] if n in sys.argv else d
ENGINE = pathlib.Path(arg('--engine', HERE / 'engine.lua')).read_text(encoding='utf-8')

def run(body, opts='', timeout=600):
    """body sees the engine as E and `slow` tells that the fast builtins are off"""
    src = ('' if '--fast' in sys.argv else 'loadstring("getfenv()")()\n') + 'local E = (function(...)\n' + ENGINE + '\nend)({' + opts + '})\n' + body
    fd, name = tempfile.mkstemp('.lua'); os.close(fd)
    pathlib.Path(name).write_text(src, encoding='utf-8')
    try:
        r = subprocess.run([str(LUAU), '-O2'] + (['--codegen'] if '--codegen' in sys.argv else []) + [name], capture_output=True, text=True, timeout=timeout)
        return r.stdout + r.stderr
    finally: os.unlink(name)

def par(jobs, n=6):
    with ThreadPoolExecutor(n) as p: return list(p.map(lambda a: run(*a), jobs))

if __name__ == '__main__':
    what = sys.argv[1] if len(sys.argv) > 1 else 'perft'
    if what == 'perft':
        jobs = [('local bad = 0 for d, w in ipairs({%s}) do assert(E.position("%s")) local k = E.key() local t = os.clock() local g = E.perft(d) if g ~= w or k ~= E.key() then bad = bad + 1 print("%s depth", d, g, "WANT", w) elseif d == %d then print("%s depth " .. d .. ": " .. g .. " ok", math.floor((os.clock() - t) * 10) / 10 .. " s") end end if bad > 0 then print("FAILED") end' % (','.join(map(str, w)), f, n, len(w), n),) for n, f, w in PERFT]
        print(''.join(par(jobs)))
    elif what == 'bench':
        d = int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2].isdigit() else 8
        body = 'local n, t0 = 0, os.clock() for _, f in ipairs({%s}) do E.clear() assert(E.position(f)) local r = E.search({ depth = %d }) n = n + r.nodes print(string.format("%%-6s %%6d d%%d nodes %%d", r.uci, r.score, r.depth, r.nodes)) end print("total " .. n .. " nodes, " .. math.floor(n / (os.clock() - t0)) .. " nps")' % (','.join('"%s"' % f for f in FENS), d)
        print(run(body, 'ttsize = 131072'))
    elif what == 'eval':
        print(run('for _, f in ipairs({%s}) do assert(E.position(f)) print(E.eval()) end' % ','.join('"%s"' % f for f in FENS)))
    elif what == 'speed':
        body = 'for _, s in ipairs({0.5, 1, 2}) do local n, ds = 0, {} for _, f in ipairs({%s}) do E.clear() assert(E.position(f)) local r = E.search({ time = s }) n = n + r.nodes ds[#ds + 1] = r.depth end table.sort(ds) local a = 0 for _, d in ipairs(ds) do a = a + d end print(s .. " s: " .. math.floor(n / #ds / s) .. " nps, depth " .. ds[1] .. " to " .. ds[#ds] .. ", average " .. math.floor(a / #ds * 10) / 10) end' % ','.join('"%s"' % f for f in FENS)
        print(run(body))
    elif what == 'suite':
        L = [l.split() for l in (HERE / 'suite.txt').read_text().split('\n') if l.strip()]
        items = []
        for l in L:
            if l[0].startswith('mate'): items.append('{"mate", %s, "%s"}' % (l[0][4:], ' '.join(l[1:])))
            elif l[0] == 'tactic': items.append('{"tactic", "%s", "%s"}' % (l[1], ' '.join(l[4:])))
        body = '''local good, all, short, tm = {}, {}, 0, 0
for _, x in ipairs({%s}) do
	E.clear() assert(E.position(x[3]), x[3])
	local t = os.clock()
	local r = E.search({ nodes = %d })
	tm += os.clock() - t
	local ok
	if x[1] == "mate" then ok = r.mate ~= nil and r.mate > 0 if ok and r.mate <= x[2] then short += 1 end else ok = r.uci == x[2] end
	local k = x[1] == "mate" and "mate in " .. x[2] or x[1]
	all[k] = (all[k] or 0) + 1 good[k] = (good[k] or 0) + (ok and 1 or 0)
end
local o = {} for k in all do o[#o + 1] = k end table.sort(o)
local s = "" for _, k in o do s ..= k .. ": " .. good[k] .. "/" .. all[k] .. "   " end
print("%d positions each:  " .. s .. "(shortest mate: " .. short .. ")  " .. math.floor(tm / #%s * 1000) .. " ms each")'''
        lst = ','.join(items)
        print(''.join(par([(body % (lst, n, n, '{' + ','.join('0' for _ in items) + '}'),) for n in (10000, 25000, 50000, 100000, 200000)], 5)))
