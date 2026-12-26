"""engine.src.lua + the trained net -> engine.lua

    python pack.py [net.bin] [--out engine.lua]

Fills in the search numbers (PARAMS, the same ones as in trainer/src/eng.rs), unrolls the vector lines and writes the net as text."""
import pathlib, re, struct, sys
HERE = pathlib.Path(__file__).resolve().parent
PARAMS = dict(rfp=80, rfpd=7, razor=220, razord=3, nmpb=3, nmpd=4, nmpe=200, iir=4, lmpb=3, fut=110, futb=100, futd=7, seeq=50, seec=90,
              hpr=3500, hdiv=7000, sing=6, singm=2, dext=20, hmax=1600, hmul=160, chkr=2, qth=1)
NB = 8
ABC = [chr(c) for c in range(35, 127) if chr(c) != '\\']  # 91 printable signs: no space, quote or backslash

def enc(vals):
    """numbers as text: -30..29 in one sign, up to +-1365 in two"""
    out = []
    for v in vals:
        if -30 <= v < 30: out.append(ABC[v + 30])
        else:
            v += 1365
            assert 0 <= v < 30 * 91, 'number out of range: %d' % (v - 1365)
            out.append(ABC[60 + v // 91] + ABC[v % 91])
    return ''.join(out)

def main():
    a = [x for x in sys.argv[1:] if not x.startswith('--')]
    out = HERE / 'engine.lua'
    if '--out' in sys.argv: out = pathlib.Path(sys.argv[sys.argv.index('--out') + 1]); a = [x for x in a if x != str(out) and x != sys.argv[sys.argv.index('--out') + 1]]
    net = pathlib.Path(a[0]) if a else HERE / 'net.bin'
    d = net.read_bytes()
    n = len(d) // 2
    H = (n - NB) // (768 + 1 + 2 * NB)
    assert 768 * H + H + NB * 2 * H + NB == n and H % 3 == 0, 'strange net size'
    v = struct.unpack('<%dh' % n, d)
    NV = H // 3
    s = (HERE / 'engine.src.lua').read_text(encoding='utf-8')
    for k, x in PARAMS.items(): s = s.replace('@%s@' % k, str(x))
    def unroll(m):
        ind, kind, body = m.group(1), m.group(2), m.group(3)
        rng = range(2, NV + 1) if kind == '2' else range(1, NV + 1)
        return '\n'.join(ind + body.replace('##', str(NV + i)).replace('#', str(i)) for i in rng)
    s = re.sub(r'(?m)^([ \t]*)--@U([2E]?) (.*)$', unroll, s)
    s = s.replace('@NV@', str(NV))
    # 6 features a piece: the text comes in small parts, so that the loader can wait a frame between them
    ft = [enc(v[f * H:(f + 6) * H]) for f in range(0, 768, 6)]
    q = 768 * H
    fb = enc([x for x in v[q:q + H]])
    q += H
    outs = [enc([y for x in v[q + b * 2 * H:q + (b + 1) * 2 * H] for y in (x // 60, x % 60)]) for b in range(NB)]
    q += NB * 2 * H
    obs = enc([y for x in v[q:q + NB] for y in (x // 60, x % 60)])
    loader = '''do
	local A = {}
	do
		local n = 0
		for i = 35, 126 do if i ~= 92 then A[i] = n; n = n + 1 end end
	end
	local byte = string.byte
	local D, pos = "", 1
	local function num()
		local v = A[byte(D, pos)]
		if v < 60 then pos = pos + 1 return v - 30 end
		pos = pos + 2
		return (v - 60) * 91 + A[byte(D, pos - 1)] - 1365
	end
	local function vec() local a = num() local b = num() return vnew(a / 256, b / 256, num() / 256) end
	local function wide() local a = num() return (a * 60 + num()) / 1024 end
	local rest = opt.rest or function() end -- called between the parts: wait a frame there when it took long
	local T = {%s}
	local F = {}
	for g = 1, #T do
		D, pos = T[g](), 1
		for f = g * 6 - 6, g * 6 - 1 do local t = create(@NV@, V0) for i = 1, @NV@ do t[i] = vec() end F[f] = t end
		rest()
	end
	D, pos = "%s", 1
	for i = 1, @NV@ do FB[i] = vec() end
	T = {%s}
	for b = 1, 8 do
		D, pos = T[b](), 1
		local t = create(%d, V0)
		for i = 1, %d do local x = wide() local y = wide() t[i] = vnew(x, y, wide()) end
		OUT[b] = t
		rest()
	end
	D, pos = "%s", 1
	for b = 1, 8 do OB[b] = wide() end
	for view = 0, 1 do for mir = 0, 1 do
		local t = create(2496, false)
		for p = 1, 12 do for r = 0, 7 do for f = 0, 7 do
			local rel = (p - 1) // 6 == view and 0 or 1
			t[p * 192 + 16 * r + f + 36] = F[rel * 384 + (p - 1) %% 6 * 64 + (view == 0 and r or 7 - r) * 8 + (mir == 1 and 7 - f or f)]
		end end end
		FT[view * 2 + mir] = t
		rest()
	end end
end''' % (', '.join('function() return "%s" end' % x for x in ft), fb, ', '.join('function() return "%s" end' % x for x in outs), 2 * NV, 2 * NV, obs)
    loader = loader.replace('@NV@', str(NV))
    left = [x for x in re.findall(r'@\w+@', s) if x != '@NET@']
    assert not left, left
    s = s.replace('--@NET@', loader)
    out.write_text(s, encoding='utf-8', newline='\n')
    print('%s: %d KB, net %d numbers, hidden %d, biggest %d' % (out.name, len(s) // 1024, n, H, max(abs(x) for x in v)))
main()
