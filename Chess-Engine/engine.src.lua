--!optimize 2
-- ZenX Chess Engine: an offline chess engine in one Luau file. Written from scratch, no code or tables from other engines (the net learned from Stockfish scores of our own positions).
-- Built for Luau without native code and with slow builtins, so the hot code only uses
-- tables, + - * // % and vector math. engine.lua is generated: edit engine.src.lua, then run pack.py
--
-- squares: 16 wide board, a1 = 36, h8 = 155. pieces 1..6 = white P N B R Q K, 7..12 = black, 13 = off the board.
-- move = from + to * 256 + flag * 65536. flags: 1 double push, 2 en passant, 3 castle, 4..7 promotion N B R Q.
local opt = ... or {}
local floor, log, clock = math.floor, math.log, opt.clock or os.clock
local create = table.create
local vlib = vector
local vnew, vclamp
if vlib and vlib.create and vlib.clamp then vnew, vclamp = vlib.create, vlib.clamp
else
	vnew = Vector3.new
	vclamp = function(v, a, b) return v:Max(a):Min(b) end
end
local V0, V1 = vnew(0, 0, 0), vnew(1, 1, 1)

local OFF, INF, MATE, MATEIN, MAXPLY, LEAP, LB = 13, 32000, 30000, 29000, 100, 1000, 524288
local VAL = { 100, 320, 330, 500, 950, 20000, 100, 320, 330, 500, 950, 20000, 0 }
VAL[0] = 0
local V8 = {}
for p = 1, 12 do V8[p] = VAL[p] * 8 end

---------------------------------------------------------------------------------------------------- tables
local KN, BD, RD, QD = { -33, -31, -18, -14, 14, 18, 31, 33 }, { -17, -15, 15, 17 }, { -16, -1, 1, 16 }, { -17, -15, 15, 17, -16, -1, 1, 16 }
local AT, DIRK = {}, create(256, 0) -- AT[piece][target - from + 128]: step (slider), LEAP or 0
for p = 1, 13 do AT[p] = create(256, 0) end
for i = 1, 8 do for n = 1, 7 do DIRK[QD[i] * n + 128] = QD[i] end end
for c = 0, 1 do
	local o, up = c * 6, c == 0 and 16 or -16
	AT[1 + o][up + 1 + 128], AT[1 + o][up - 1 + 128] = LEAP, LEAP
	for i = 1, 8 do AT[2 + o][KN[i] + 128] = LEAP; AT[6 + o][QD[i] + 128] = LEAP end
	for n = 1, 7 do
		for i = 1, 4 do
			AT[3 + o][BD[i] * n + 128], AT[5 + o][BD[i] * n + 128] = BD[i], BD[i]
			AT[4 + o][RD[i] * n + 128], AT[5 + o][RD[i] * n + 128] = RD[i], RD[i]
		end
	end
end
local SLIDE = {} -- SLIDE[step + 18][piece] = colour (0 / 1) when that piece slides along the step
for i = 1, 36 do SLIDE[i] = create(13, 2) end
for i = 1, 4 do
	local b, r = SLIDE[BD[i] + 18], SLIDE[RD[i] + 18]
	b[3], b[5], b[9], b[11] = 0, 0, 1, 1
	r[4], r[5], r[10], r[11] = 0, 0, 1, 1
end
local TYPE, FILEHI, RANK = {}, create(192, false), create(192, 0) -- FILEHI: files e..h
for p = 1, 12 do TYPE[p] = (p - 1) % 6 + 1 end
local ENEMY = { [0] = create(13, false), create(13, false) }
for p = 1, 6 do ENEMY[1][p] = true; ENEMY[0][p + 6] = true end
local SQ64, IDX64 = {}, create(192, 0)
for r = 0, 7 do for f = 0, 7 do
	local s = 16 * r + f + 36
	SQ64[r * 8 + f] = s; IDX64[s] = r * 8 + f; RANK[s] = r; FILEHI[s] = f >= 4
end end
local JUMP, STEP = {}, {} -- knight and king targets per square
for i = 0, 63 do
	local s = SQ64[i]
	local a, b = {}, {}
	for j = 1, 8 do
		local t = s + KN[j]; if t > 0 and t < 193 and (t - 36) % 16 < 8 and t >= 36 and t <= 155 then a[#a + 1] = t end
		t = s + QD[j]; if (t - 36) % 16 < 8 and t >= 36 and t <= 155 then b[#b + 1] = t end
	end
	JUMP[s], STEP[s] = a, b
end
-- additive hash keys: plain sums of 47 bit numbers stay exact in a double (no slow bit32 calls)
local ZP, ZC, ZE, ZS = create(2496, 0), create(16, 0), create(192, 0), 0
do
	local x = 20261224
	local function rnd() x = x * 48271 % 2147483647; local a = x; x = x * 48271 % 2147483647; return a * 65536 + x % 65536 end
	for p = 1, 12 do for i = 0, 63 do ZP[p * 192 + SQ64[i]] = rnd() end end
	for i = 2, 16 do ZC[i] = rnd() end
	for i = 0, 63 do ZE[SQ64[i]] = rnd() end
	ZS = rnd()
end
local CR = create(192, false) -- castling rights left after a move from / to a square
do
	local function keep(sq, mask)
		local t = {}
		for c = 0, 15 do t[c + 1] = bit32.band(c, 15 - mask) end
		CR[sq] = t
	end
	keep(40, 3); keep(43, 1); keep(36, 2); keep(152, 12); keep(155, 4); keep(148, 8)
end
local LMR = create(64 * 64, 0)
for d = 1, 63 do for m = 1, 63 do LMR[d * 64 + m] = floor(0.8 + log(d) * log(m) / 2.2) end end

---------------------------------------------------------------------------------------------------- state
local B, SL, PL = create(192, OFF), create(192, 0), create(32, 0) -- board, slot of a square, square of a slot
local side, castle, ep, half, key, pcount, np0, np1 = 0, 0, 0, 0, 0, 0, 0, 0
local function plies() return create(MAXPLY + 8, 0) end
local UCAP, USLOT, UCAS, UEP, UHALF, UKEY = plies(), plies(), plies(), plies(), plies(), plies()
local CK1, CK2, PK, EV, K1, K2 = plies(), plies(), plies(), plies(), plies(), plies()
local ADD1, ADD2, SUB1, SUB2 = plies(), plies(), plies(), plies()
local OKW, OKB, XW, XB = plies(), plies(), plies(), plies() -- accumulator done / king crossed the middle (white, black view)
local ACW, ACB, LIST, BAD, TRIED = {}, {}, {}, {}, {}
for i = 0, MAXPLY + 7 do ACW[i], ACB[i] = create(@NV@, V0), create(@NV@, V0); LIST[i], BAD[i], TRIED[i] = create(64, 0), create(16, 0), create(64, 0) end
local KEYS, gp = create(1024, 0), 0
local BLOCK, stamp = create(192, 0), 0
local HIST, CH, ZERO = create(2496, 0), {}, create(2496, 0)
local TTN = opt.ttsize or 131072
local TK, TM, TI = create(TTN, -1), create(TTN, 0), create(TTN, 0) -- key | move + eval | score, depth, bound
local nodes, nextpoll, stop = 0, 0, false
local rootbest, rootscore, rootex = 0, 0, nil

---------------------------------------------------------------------------------------------------- net
local FT, FB, OUT, OB = {}, {}, {}, {} -- FT[view * 2 + mirror][piece * 192 + sq] = its vectors
--@NET@

local function refresh(ply, c)
	local k = PL[c * 16 + 16]
	local w = FT[c * 2 + (FILEHI[k] and 1 or 0)]
	local a = (c == 0 and ACW or ACB)[ply]
	for i = 1, @NV@ do a[i] = FB[i] end
	for s = 1, 32 do
		local q = PL[s]
		if q ~= 0 then
			local x = w[B[q] * 192 + q]
			for i = 1, @NV@ do a[i] = a[i] + x[i] end
		end
	end
	if c == 0 then OKW[ply] = 1 else OKB[ply] = 1 end
end
local function bring(ply, c, OK, X, AC)
	local q = ply
	while OK[q] == 0 do
		if X[q] == 1 then refresh(ply, c); return end
		q = q - 1
	end
	local w = FT[c * 2 + (FILEHI[PL[c * 16 + 16]] and 1 or 0)]
	while q < ply do
		local p = AC[q]
		q = q + 1
		local n = AC[q]
		local a1, s2 = ADD1[q], SUB2[q]
		if a1 == 0 then
			for i = 1, @NV@ do n[i] = p[i] end
		else
			local x, y = w[a1], w[SUB1[q]]
			if s2 == 0 then
				--@U n[#] = p[#] + x[#] - y[#]
			else
				local z = w[s2]
				local a2 = ADD2[q]
				if a2 == 0 then
					--@U n[#] = p[#] + x[#] - y[#] - z[#]
				else
					local v = w[a2]
					for i = 1, @NV@ do n[i] = p[i] + x[i] - y[i] - z[i] + v[i] end
				end
			end
		end
		OK[q] = 1
	end
end
local function evaluate(ply) -- side to move, centipawns
	if OKW[ply] == 0 then bring(ply, 0, OKW, XW, ACW) end
	if OKB[ply] == 0 then bring(ply, 1, OKB, XB, ACB) end
	local b = (pcount - 2) // 4 + 1
	local o, a, e = OUT[b], nil, nil
	if side == 0 then a, e = ACW[ply], ACB[ply] else a, e = ACB[ply], ACW[ply] end
	local clamp, zero, one = vclamp, V0, V1
	local v = clamp(a[1], zero, one)
	local s = zero + v * v * o[1]
	--@U2 v = clamp(a[#], zero, one) s = s + v * v * o[#]
	--@UE v = clamp(e[#], zero, one) s = s + v * v * o[##]
	local r = (s.x + s.y + s.z + OB[b]) * 400 // 1
	if r > 20000 then return 20000 elseif r < -20000 then return -20000 end
	return r
end

---------------------------------------------------------------------------------------------------- board
local function attacked(sq, by) -- does colour `by` attack sq?
	local b, at = B, AT
	for s = by * 16 + 1, by * 16 + 16 do
		local f = PL[s]
		if f ~= 0 then
			local d = at[b[f]][sq - f + 128]
			if d ~= 0 then
				if d == LEAP then return true end
				f = f + d
				while f ~= sq and b[f] == 0 do f = f + d end
				if f == sq then return true end
			end
		end
	end
	return false
end
local function checkers(sq, by)
	local a = 0
	for s = by * 16 + 1, by * 16 + 16 do
		local f = PL[s]
		if f ~= 0 then
			local d = AT[B[f]][sq - f + 128]
			if d ~= 0 then
				local q = sq
				if d ~= LEAP then
					q = f + d
					while q ~= sq and B[q] == 0 do q = q + d end
				end
				if q == sq then
					if a ~= 0 then return a, f end
					a = f
				end
			end
		end
	end
	return a, 0
end
local function epOk(e, by)
	local p, d = 1, -16
	if by == 1 then p, d = 7, 16 end
	return B[e + d - 1] == p or B[e + d + 1] == p
end
-- legality of a pseudo-legal move without making it
local function legalSlow(from, to, fl)
	local us = side
	local k = PL[us * 16 + 16]
	if from == k then
		if fl == 3 then return true end
		local p = B[from]
		B[from] = 0 -- the king does not block
		local bad = attacked(to, 1 - us)
		B[from] = p
		return not bad
	end
	if fl == 2 then
		local cap = us == 0 and to - 16 or to + 16
		local pf, pc, sc = B[from], B[cap], SL[cap]
		B[from], B[cap], B[to], PL[sc] = 0, 0, pf, 0
		local bad = attacked(k, 1 - us)
		B[from], B[cap], B[to], PL[sc] = pf, pc, 0, cap
		return not bad
	end
	local d = DIRK[from - k + 128]
	if d ~= 0 and DIRK[to - k + 128] ~= d then
		local q = k + d
		while B[q] == 0 do q = q + d end
		if q == from then
			q = q + d
			while B[q] == 0 do q = q + d end
			return SLIDE[d + 18][B[q]] ~= 1 - us
		end
	end
	return true
end
local function make(from, to, fl, ply)
	local b = B
	local us, n = side, ply + 1
	local p, cap = b[from], b[to]
	UCAS[n], UEP[n], UHALF[n], UKEY[n] = castle, ep, half, key
	local ky = us == 0 and key + ZS or key - ZS
	if ep ~= 0 then ky = ky - ZE[ep]; ep = 0 end
	local hf = half + 1
	local capsq = to
	if fl == 2 then
		capsq = us == 0 and to - 16 or to + 16
		cap = b[capsq]
		b[capsq] = 0
	end
	UCAP[n] = cap
	local sub2, add2 = 0, 0
	if cap ~= 0 then
		local s = SL[capsq]
		USLOT[n] = s
		PL[s] = 0
		sub2 = cap * 192 + capsq
		ky = ky - ZP[sub2]
		hf = 0
		pcount = pcount - 1
		if cap ~= 1 and cap ~= 7 then if us == 0 then np1 = np1 - 1 else np0 = np0 - 1 end end
	end
	local np = p
	if p == 1 or p == 7 then
		hf = 0
		if fl == 1 then
			local e = (from + to) / 2
			b[from] = 0
			if epOk(e, 1 - us) then ep = e; ky = ky + ZE[e] end
		elseif fl >= 4 then
			np = us * 6 + fl - 2
			if us == 0 then np0 = np0 + 1 else np1 = np1 + 1 end
		end
	end
	half = hf
	local s = SL[from]
	SL[to] = s
	PL[s] = to
	b[from] = 0
	b[to] = np
	local add1, sub1 = np * 192 + to, p * 192 + from
	ky = ky + ZP[add1] - ZP[sub1]
	if castle ~= 0 then
		local a, c = CR[from], CR[to]
		if a or c then
			ky = ky - ZC[castle + 1]
			if a then castle = a[castle + 1] end
			if c then castle = c[castle + 1] end
			ky = ky + ZC[castle + 1]
		end
	end
	XW[n], XB[n], OKW[n], OKB[n] = 0, 0, 0, 0
	if p == 6 or p == 12 then
		if FILEHI[from] ~= FILEHI[to] then if us == 0 then XW[n] = 1 else XB[n] = 1 end end
		if fl == 3 then
			local rf, rt = to - 2, to + 1
			if to > from then rf, rt = to + 1, to - 1 end
			local r, rs = b[rf], SL[rf]
			b[rf] = 0
			b[rt] = r
			SL[rt] = rs
			PL[rs] = rt
			add2, sub2 = r * 192 + rt, r * 192 + rf
			ky = ky + ZP[add2] - ZP[sub2]
		end
	end
	ADD1[n], ADD2[n], SUB1[n], SUB2[n] = add1, add2, sub1, sub2
	PK[n] = add1
	key = ky
	gp = gp + 1
	KEYS[gp + 1] = ky
	-- is the other king in check now?
	local ek = PL[(1 - us) * 16 + 16]
	local c1, c2 = 0, 0
	if fl == 2 or fl == 3 then
		c1, c2 = checkers(ek, us)
	else
		local d = AT[np][ek - to + 128]
		if d ~= 0 then
			if d == LEAP then c1 = to
			else
				local q = to + d
				while b[q] == 0 do q = q + d end
				if q == ek then c1 = to end
			end
		end
		d = DIRK[from - ek + 128]
		if d ~= 0 then
			local q = ek + d
			while b[q] == 0 do q = q + d end
			if q ~= c1 and SLIDE[d + 18][b[q]] == us then if c1 ~= 0 then c2 = q else c1 = q end end
		end
	end
	CK1[n], CK2[n] = c1, c2
	side = 1 - us
end
local function unmake(from, to, fl, ply)
	local b, n, us = B, ply + 1, 1 - side
	side = us
	gp = gp - 1
	local s, p = SL[to], b[to]
	if fl >= 4 then
		p = us == 0 and 1 or 7
		if us == 0 then np0 = np0 - 1 else np1 = np1 - 1 end
	end
	b[from] = p
	SL[from] = s
	PL[s] = from
	b[to] = 0
	local cap = UCAP[n]
	if cap ~= 0 then
		local cs = to
		if fl == 2 then cs = us == 0 and to - 16 or to + 16 end
		b[cs] = cap
		local c = USLOT[n]
		SL[cs] = c
		PL[c] = cs
		pcount = pcount + 1
		if cap ~= 1 and cap ~= 7 then if us == 0 then np1 = np1 + 1 else np0 = np0 + 1 end end
	end
	if fl == 3 then
		local rf, rt = to - 2, to + 1
		if to > from then rf, rt = to + 1, to - 1 end
		local rs = SL[rt]
		b[rf] = b[rt]
		b[rt] = 0
		SL[rf] = rs
		PL[rs] = rf
	end
	castle, ep, half, key = UCAS[n], UEP[n], UHALF[n], UKEY[n]
end
local function makeNull(ply)
	local n = ply + 1
	UEP[n], UKEY[n], UHALF[n] = ep, key, half
	if ep ~= 0 then key = key - ZE[ep]; ep = 0 end
	key = side == 0 and key + ZS or key - ZS
	side, half = 1 - side, 0
	gp = gp + 1
	KEYS[gp + 1] = key
	CK1[n], CK2[n], XW[n], XB[n], ADD1[n], ADD2[n], SUB1[n], SUB2[n], OKW[n], OKB[n], PK[n] = 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
end
local function unmakeNull(ply)
	local n = ply + 1
	side = 1 - side
	gp = gp - 1
	ep, key, half = UEP[n], UKEY[n], UHALF[n]
end

---------------------------------------------------------------------------------------------------- moves
local function markBlock(ply) -- squares that answer a single check
	stamp = stamp + 1
	local c = CK1[ply]
	BLOCK[c] = stamp
	if CK2[ply] == 0 then
		local k = PL[side * 16 + 16]
		local d, t = DIRK[k - c + 128], TYPE[B[c]]
		if d ~= 0 and t >= 3 and t <= 5 then
			local q = c + d
			while q ~= k do BLOCK[q] = stamp; q = q + d end
		end
	end
end
-- captures and promotions into L; entry = score * 2^19 + move. returns the count
local function genCaps(ply, L)
	local b, us, n = B, side, 0
	local en, chk, dbl, blk, st = ENEMY[us], CK1[ply] ~= 0, CK2[ply] ~= 0, BLOCK, stamp
	for s = us * 16 + 1, us * 16 + 16 do
		local from = PL[s]
		if from ~= 0 then
			local t = TYPE[b[from]]
			if dbl and t ~= 6 then
			elseif t == 1 then
				local up, last = 16, 6
				if us == 1 then up, last = -16, 1 end
				last = RANK[from] == last
				for d = up - 1, up + 1, 2 do
					local to = from + d
					local c = b[to]
					if en[c] then
						if not chk or blk[to] == st then
							local m, v = from + to * 256, V8[c] - 1
							if last then
								L[n + 1] = (v + 7600) * LB + m + 458752
								L[n + 2] = (v - 6000) * LB + m + 262144
								L[n + 3] = (v - 7000) * LB + m + 393216
								L[n + 4] = (v - 8000) * LB + m + 327680
								n = n + 4
							else
								n = n + 1
								L[n] = v * LB + m
							end
						end
					elseif to == ep then
						n = n + 1
						L[n] = 799 * LB + from + to * 256 + 131072
					end
				end
				if last then
					local to = from + up
					if b[to] == 0 and (not chk or blk[to] == st) then
						local m = from + to * 256
						L[n + 1] = 7600 * LB + m + 458752
						L[n + 2] = -6000 * LB + m + 262144
						L[n + 3] = -7000 * LB + m + 393216
						L[n + 4] = -8000 * LB + m + 327680
						n = n + 4
					end
				end
			elseif t == 2 or t == 6 then
				local tl = t == 2 and JUMP[from] or STEP[from]
				for i = 1, #tl do
					local to = tl[i]
					local c = b[to]
					if en[c] and (not chk or t == 6 or blk[to] == st) then
						n = n + 1
						L[n] = (V8[c] - t) * LB + from + to * 256
					end
				end
			else
				local ds = t == 3 and BD or t == 4 and RD or QD
				for i = 1, #ds do
					local d = ds[i]
					local to = from + d
					local c = b[to]
					while c == 0 do to = to + d; c = b[to] end
					if en[c] and (not chk or blk[to] == st) then
						n = n + 1
						L[n] = (V8[c] - t) * LB + from + to * 256
					end
				end
			end
		end
	end
	return n
end
-- quiet moves scored by history
local function genQuiets(ply, L)
	local b, us, n = B, side, 0
	local chk, dbl, blk, st = CK1[ply] ~= 0, CK2[ply] ~= 0, BLOCK, stamp
	local h, c1, c2 = HIST, CH[PK[ply]] or ZERO, ply > 0 and CH[PK[ply - 1]] or ZERO
	for s = us * 16 + 1, us * 16 + 16 do
		local from = PL[s]
		if from ~= 0 then
			local p = b[from]
			local t = TYPE[p]
			local pb = p * 192
			if dbl and t ~= 6 then
			elseif t == 1 then
				local up, last, first = 16, 6, 1
				if us == 1 then up, last, first = -16, 1, 6 end
				local r = RANK[from]
				if r ~= last then
					local to = from + up
					if b[to] == 0 then
						if not chk or blk[to] == st then
							local k = pb + to
							n = n + 1
							L[n] = (h[k] + c1[k] + c2[k]) * LB + from + to * 256
						end
						if r == first then
							to = to + up
							if b[to] == 0 and (not chk or blk[to] == st) then
								local k = pb + to
								n = n + 1
								L[n] = (h[k] + c1[k] + c2[k]) * LB + from + to * 256 + 65536
							end
						end
					end
				end
			elseif t == 2 or t == 6 then
				local tl = t == 2 and JUMP[from] or STEP[from]
				for i = 1, #tl do
					local to = tl[i]
					if b[to] == 0 and (not chk or t == 6 or blk[to] == st) then
						local k = pb + to
						n = n + 1
						L[n] = (h[k] + c1[k] + c2[k]) * LB + from + to * 256
					end
				end
				if t == 6 and castle ~= 0 and not chk then
					local cr = us == 0 and castle % 4 or castle // 4
					if cr % 2 == 1 and b[from + 1] == 0 and b[from + 2] == 0 and not attacked(from + 1, 1 - us) and not attacked(from + 2, 1 - us) then
						local k = pb + from + 2
						n = n + 1
						L[n] = (h[k] + c1[k] + c2[k]) * LB + from + (from + 2) * 256 + 196608
					end
					if cr >= 2 and b[from - 1] == 0 and b[from - 2] == 0 and b[from - 3] == 0 and not attacked(from - 1, 1 - us) and not attacked(from - 2, 1 - us) then
						local k = pb + from - 2
						n = n + 1
						L[n] = (h[k] + c1[k] + c2[k]) * LB + from + (from - 2) * 256 + 196608
					end
				end
			else
				local ds = t == 3 and BD or t == 4 and RD or QD
				for i = 1, #ds do
					local d = ds[i]
					local to = from + d
					while b[to] == 0 do
						if not chk or blk[to] == st then
							local k = pb + to
							n = n + 1
							L[n] = (h[k] + c1[k] + c2[k]) * LB + from + to * 256
						end
						to = to + d
					end
				end
			end
		end
	end
	-- killers first
	local x, y = K1[ply], K2[ply]
	if x ~= 0 then
		for i = 1, n do
			local m = L[i] % LB
			if m == x then L[i] = 90000 * LB + m elseif m == y then L[i] = 80000 * LB + m end
		end
	end
	return n
end
-- static exchange: does the capture / move win at least thr?
local function seeFind(stm, to) -- cheapest attacker of `to` (slots are sorted by value)
	local b = B
	for s = stm * 16 + 1, stm * 16 + 16 do
		local f = PL[s]
		if f ~= 0 and f ~= to then
			local p = b[f]
			if p ~= 0 then
				local d = AT[p][to - f + 128]
				if d ~= 0 then
					if d == LEAP then return f end
					local q = f + d
					while q ~= to and b[q] == 0 do q = q + d end
					if q == to then return f end
				end
			end
		end
	end
	return 0
end
-- the queens of colour `by` (up to two squares, 0 = none)
local function queens(by)
	local w, a = by * 6 + 5, 0
	for s = by * 16 + 15, by * 16 + 1, -1 do
		local f = PL[s]
		if f ~= 0 and B[f] == w then
			if a ~= 0 then return a, f end
			a = f
		end
	end
	return a, 0
end
-- does piece p on `from` attack square `sq`?
local function hits(p, from, sq)
	local d = AT[p][sq - from + 128]
	if d == 0 then return false end
	if d == LEAP then return true end
	local q = from + d
	while q ~= sq and B[q] == 0 do q = q + d end
	return q == sq
end
local SQS, SPS = create(40, 0), create(40, 0)
local function see(from, to, thr)
	local b = B
	local bal = VAL[b[to]] - thr
	if bal < 0 then return false end
	bal = bal - VAL[b[from]]
	if bal >= 0 then return true end
	local stm, ns, res = 1 - side, 1, true
	SQS[1], SPS[1] = from, b[from]
	b[from] = 0
	while true do
		local f = seeFind(stm, to)
		if f == 0 then break end
		res = not res
		local v = VAL[b[f]]
		bal = -bal - 1 - v
		ns = ns + 1
		SQS[ns], SPS[ns] = f, b[f]
		b[f] = 0
		stm = 1 - stm
		if bal >= 0 then
			if v == 20000 and seeFind(stm, to) ~= 0 then res = not res end -- a king can't take a protected piece
			break
		end
	end
	for i = 1, ns do b[SQS[i]] = SPS[i] end
	return res
end

---------------------------------------------------------------------------------------------------- search
local poll -- clock, frame budget and cancel (set below); called every few nodes
local function isDraw(ply)
	if half >= 100 then return true end
	if half >= 4 then
		local k, g, seen = key, gp + 1, false
		for i = 4, half < gp and half or gp, 2 do
			if KEYS[g - i] == k then -- inside the search one repeat is a draw, a position from the game before it needs the third time
				if i <= ply or seen then return true end
				seen = true
			end
		end
	end
	if pcount <= 3 then
		if pcount == 2 then return true end
		for s = 1, 32 do
			local q = PL[s]
			if q ~= 0 then local t = TYPE[B[q]]; if t == 1 or t == 4 or t == 5 then return false end end
		end
		return true
	end
	return false
end
-- table entry: TI = (score + 32768) * 1024 + depth * 4 + bound (1 exact, 2 at least, 3 at most); TM = (eval + 32768) * 2^19 + move
local function store(mv, score, eval, depth, bound, ply)
	local i = key % TTN + 1
	if TK[i] == key then
		if mv == 0 then mv = TM[i] % LB end
		if bound ~= 1 and depth < TI[i] % 1024 // 4 - 2 then return end
	end
	if score > MATEIN then score = score + ply elseif score < -MATEIN then score = score - ply end
	TK[i], TM[i], TI[i] = key, (eval + 32768) * LB + mv, (score + 32768) * 1024 + depth * 4 + bound
end
local function qs(alpha, beta, ply)
	nodes = nodes + 1
	if nodes >= nextpoll then poll() if stop then return 0 end end
	if isDraw(ply) then return 0 end
	local chk = CK1[ply] ~= 0
	if ply >= MAXPLY then return chk and 0 or evaluate(ply) end
	local i = key % TTN + 1
	local hit, ttm, ev, ts, bound = TK[i] == key, 0, -INF, 0, 0
	if hit then
		local x, y = TM[i], TI[i]
		ttm = x % LB
		ev = x // LB - 32768
		bound = y % 4
		ts = y // 1024 - 32768
		local s = ts
		if s > MATEIN then s = s - ply elseif s < -MATEIN then s = s + ply end
		if beta - alpha == 1 and (bound == 1 or bound == 2 and s >= beta or bound == 3 and s <= alpha) then return s end
	end
	local best, raw = -MATE + ply, -INF
	if not chk then
		if ev == -INF then ev = evaluate(ply) end
		raw = ev
		if hit and ts < MATEIN and ts > -MATEIN and (bound == 1 or bound == 2 and ts > ev or bound == 3 and ts < ev) then ev = ts end
		best = ev
		if best >= beta then
			if not hit then store(0, best, raw, 0, 2, ply) end
			return best
		end
		if best > alpha then alpha = best end
	else
		markBlock(ply)
	end
	local a0, L = alpha, LIST[ply]
	local cnt = genCaps(ply, L)
	local bm, quiets, n, j = 0, false, 0, 1
	while true do
		if j > cnt then
			if not chk or quiets then break end
			quiets = true
			j = 1
			markBlock(ply)
			cnt = genQuiets(ply, L)
			if cnt == 0 then break end
		end
		local bi, bv = j, L[j]
		if ttm ~= 0 then
			if bv % LB == ttm then bv = 1e18 end
			for q = j + 1, cnt do
				local v = L[q]
				if v % LB == ttm then v = 1e18 end
				if v > bv then bv = v; bi = q end
			end
			bv = L[bi]
		else
			for q = j + 1, cnt do local v = L[q] if v > bv then bv = v; bi = q end end
		end
		L[bi] = L[j]
		L[j] = bv
		j = j + 1
		local m = bv % LB
		local from, to, fl = m % 256, m // 256 % 256, m // 65536
		local go = true
		if not chk then
			if fl >= 4 and fl ~= 7 then go = false
			else
				local gain = ev + VAL[B[to]] + 180
				if fl == 7 then gain = gain + 850 elseif fl == 2 then gain = gain + 100 end
				if gain <= alpha then
					go = false
					if best < gain then best = gain end
				elseif fl < 2 and VAL[B[from]] > VAL[B[to]] and not see(from, to, 0) then go = false end
			end
		elseif n > 0 and quiets and best > -MATEIN then break end -- in check: once a move holds, skip the quiet ones
		if go then
			local k = PL[side * 16 + 16]
			if from == k or fl == 2 or DIRK[from - k + 128] ~= 0 then go = legalSlow(from, to, fl) end
			if go then
				n = n + 1
				make(from, to, fl, ply)
				local s = -qs(-beta, -alpha, ply + 1)
				unmake(from, to, fl, ply)
				if stop then return 0 end
				if s > best then
					best = s
					if s > alpha then
						alpha = s
						bm = m
						if s >= beta then break end
					end
				end
			end
		end
	end
	if chk and n == 0 and best <= -MATEIN then return -MATE + ply end
	store(bm, best, raw, 0, best >= beta and 2 or best > a0 and 1 or 3, ply)
	return best
end
local function histUp(k, c1, c2, bonus, b)
	local h = HIST[k]
	HIST[k] = h + bonus - h * b // 16384
	if c1 then h = c1[k]; c1[k] = h + bonus - h * b // 16384 end
	if c2 then h = c2[k]; c2[k] = h + bonus - h * b // 16384 end
end
local function contRow(pk)
	if pk == 0 then return nil end
	local t = CH[pk]
	if not t then t = create(2496, 0); CH[pk] = t end
	return t
end
-- can this remembered move be played here? About once in a billion positions two of them share a place in the memory;
-- a wrong move from there could take a king and break the board
local function possible(m, ply)
	local from, to, fl = m % 256, m // 256 % 256, m // 65536
	local p, t, us = B[from], B[to], side
	if p == 0 or p == 13 or t == 13 or t == 6 or t == 12 or (p > 6) ~= (us == 1) or t ~= 0 and (t > 6) == (us == 1) then return false end
	local d = to - from
	if p == 1 or p == 7 then
		local up = us == 0 and 16 or -16
		local r = (to - 36) // 16
		if fl == 3 or (r == 0 or r == 7) ~= (fl >= 4) then return false end
		if d == up then if t ~= 0 or fl == 1 or fl == 2 then return false end
		elseif d == up + up then if fl ~= 1 or t ~= 0 or B[from + up] ~= 0 or r ~= (us == 0 and 3 or 4) then return false end
		elseif d == up - 1 or d == up + 1 then
			if fl == 2 then if to ~= ep or t ~= 0 then return false end
			elseif t == 0 or fl == 1 then return false end
		else return false end
	elseif fl == 3 then
		if p ~= 6 and p ~= 12 or CK1[ply] ~= 0 then return false end
		local cr = us == 0 and castle % 4 or castle // 4
		if d == 2 then return cr % 2 == 1 and B[from + 1] == 0 and B[from + 2] == 0 and not attacked(from + 1, 1 - us) and not attacked(from + 2, 1 - us) end
		return d == -2 and cr >= 2 and B[from - 1] == 0 and B[from - 2] == 0 and B[from - 3] == 0
			and not attacked(from - 1, 1 - us) and not attacked(from - 2, 1 - us)
	elseif fl ~= 0 then return false
	else
		local s = AT[p][d + 128]
		if s == 0 then return false end
		if s ~= LEAP then
			local q = from + s
			while q ~= to do
				if B[q] ~= 0 then return false end
				q = q + s
			end
		end
	end
	if CK1[ply] ~= 0 and from ~= PL[us * 16 + 16] and fl ~= 2 then -- in check: it has to stop the check
		if CK2[ply] ~= 0 then return false end
		markBlock(ply)
		if BLOCK[to] ~= stamp then return false end
	end
	return true
end
local function search(alpha, beta, depth, ply, pv, cut, excl)
	if depth <= 0 then return qs(alpha, beta, ply) end
	local chk = CK1[ply] ~= 0
	nodes = nodes + 1
	if nodes >= nextpoll then poll() if stop then return 0 end end
	if ply > 0 then
		if isDraw(ply) then return 0 end
		if ply >= MAXPLY then return chk and 0 or evaluate(ply) end
		if alpha < -MATE + ply then alpha = -MATE + ply end
		if beta > MATE - ply - 1 then beta = MATE - ply - 1 end
		if alpha >= beta then return alpha end
	end
	local i = key % TTN + 1
	local hit, ttm, tts, ttd, bound, ev, raw = excl == 0 and TK[i] == key, 0, 0, 0, 0, -INF, -INF
	if hit then
		local x, y = TM[i], TI[i]
		ttm = x % LB
		raw = x // LB - 32768
		bound = y % 4
		ttd = y % 1024 // 4
		tts = y // 1024 - 32768
		if tts > MATEIN then tts = tts - ply elseif tts < -MATEIN then tts = tts + ply end
		if not pv and ttd >= depth and (bound == 1 or bound == 2 and tts >= beta or bound == 3 and tts <= alpha) then return tts end
	end
	local improving, mynp = false, side == 0 and np0 or np1
	if not chk then
		if raw == -INF then raw = excl ~= 0 and EV[ply] or evaluate(ply) end
		ev = raw
		EV[ply] = ev
		improving = ply >= 2 and ev > EV[ply - 2]
		if hit and tts < MATEIN and tts > -MATEIN and (bound == 1 or bound == 2 and tts > ev or bound == 3 and tts < ev) then ev = tts end
		if not pv and excl == 0 then
			if depth <= @rfpd@ and ev - @rfp@ * (improving and depth - 1 or depth) >= beta and ev < MATEIN and beta > -MATEIN then return ev end
			if depth <= @razord@ and ev + @razor@ * depth < alpha then
				local s = qs(alpha, alpha + 1, ply)
				if stop then return 0 end
				if s <= alpha then return s end
			end
			if depth >= 3 and ev >= beta and PK[ply] ~= 0 and mynp > 0 and beta > -MATEIN then
				local r = (ev - beta) // @nmpe@
				r = @nmpb@ + depth // @nmpd@ + (r > 3 and 3 or r)
				makeNull(ply)
				local s = -search(-beta, -beta + 1, depth - 1 - r, ply + 1, false, not cut, 0)
				unmakeNull(ply)
				if stop then return 0 end
				if s >= beta then return s > MATEIN and beta or s end
			end
		end
	else
		raw = -INF
		EV[ply] = ply >= 2 and EV[ply - 2] or 0
	end
	if ttm ~= 0 and not possible(ttm, ply) then ttm = 0 end
	if ttm == 0 and depth >= @iir@ and excl == 0 and (pv or cut) then depth = depth - 1 end
	K1[ply + 1], K2[ply + 1] = 0, 0
	local a0, best, bm, n = alpha, -INF, 0, 0
	local L, bad, tried, nt, nbad = LIST[ply], BAD[ply], TRIED[ply], 0, 0
	local stage, idx, cnt, skipq = ttm ~= 0 and 0 or 1, 1, 0, false
	local oq, oq2 = -1, 0 -- their queens (looked up when needed)
	local lmpn = improving and @lmpb@ + depth * depth or (@lmpb@ + depth * depth) // 2
	local hk, ck1, ck2 = HIST, CH[PK[ply]] or ZERO, ply > 0 and CH[PK[ply - 1]] or ZERO
	local d64 = (depth > 63 and 63 or depth) * 64
	while true do
		-- next move: hash move, good captures, quiet moves, losing captures
		local m, sc = 0, 0
		if stage == 0 then
			stage = 1
			m = ttm
		else
			if stage == 1 then
				if chk then markBlock(ply) end
				cnt = genCaps(ply, L)
				idx = 1
				stage = 2
			end
			if stage == 2 then
				while idx <= cnt do
					local bi, bv = idx, L[idx]
					for q = idx + 1, cnt do local v = L[q] if v > bv then bv = v; bi = q end end
					L[bi] = L[idx]
					L[idx] = bv
					idx = idx + 1
					m = bv % LB
					if m == ttm then m = 0
					else
						local fl = m // 65536
						if fl < 2 then
							local f, t = m % 256, m // 256
							if VAL[B[f]] <= VAL[B[t]] or see(f, t, 0) then break end
						elseif fl == 2 or fl == 7 then break end
						nbad = nbad + 1
						bad[nbad] = m
						m = 0
					end
				end
				if m == 0 then stage = 3 end
			end
			if stage == 3 then
				if skipq then stage = 5
				else
					if chk then markBlock(ply) end
					cnt = genQuiets(ply, L)
					stage = 4
				end
				idx = 1
			end
			if stage == 4 then
				while idx <= cnt do
					if skipq then break end
					local bi, bv = idx, L[idx]
					for q = idx + 1, cnt do local v = L[q] if v > bv then bv = v; bi = q end end
					L[bi] = L[idx]
					L[idx] = bv
					idx = idx + 1
					m = bv % LB
					if m ~= ttm then sc = bv // LB; break end
					m = 0
				end
				if m == 0 then stage = 5; idx = 1 end
			end
			if stage == 5 then
				if idx > nbad then break end
				m = bad[idx]
				idx = idx + 1
				if m == ttm then m = 0 end
			end
		end
		local go = m ~= 0 and m ~= excl
		local from, to, fl = m % 256, m // 256 % 256, m // 65536
		if go then
			if ply == 0 and rootex and rootex[m] then go = false
			else
				local k = PL[side * 16 + 16]
				if from == k or fl == 2 or DIRK[from - k + 128] ~= 0 then go = legalSlow(from, to, fl) end
			end
		end
		if go then
			n = n + 1
			local quiet = B[to] == 0 and (fl < 2 or fl == 3)
			local k = B[from] * 192 + to
			local red = LMR[d64 + (n > 63 and 63 or n)]
			if ply > 0 and best > -MATEIN and mynp > 0 then
				if quiet then
					local r = depth - red
					local r0 = r > 0 and r or 0
					if not pv and n > lmpn then
						skipq = true
						if stage == 4 then go = false end
					end
					if go and not chk and r <= @futd@ and ev + @futb@ + @fut@ * r0 <= alpha then
						skipq = true
						if stage == 4 then go = false end
					end
					if go and stage == 4 and depth <= 4 and sc < -@hpr@ * depth then skipq = true; go = false end
					if go and depth <= 7 and fl < 2 and not see(from, to, -@seeq@ * r0) then go = false end
				elseif stage == 5 and depth <= 6 and fl < 2 and not see(from, to, -@seec@ * depth) then go = false end
			end
			if go then
				local ext = 0
				if ply > 0 and depth >= @sing@ and m == ttm and excl == 0 and ttd >= depth - 3 and bound ~= 3 and tts < MATEIN and tts > -MATEIN and ply < 60 then
					local sb = tts - @singm@ * depth
					local s = search(sb - 1, sb, (depth - 1) // 2, ply, false, cut, m)
					if stop then return 0 end
					if s < sb then
						ext = 1
						if not pv and s < sb - @dext@ then ext = 2 end
					elseif sb >= beta then return sb
					elseif tts >= beta then ext = -1 end
				end
				make(from, to, fl, ply)
				local gives = CK1[ply + 1] ~= 0
				if ext == 0 and gives and depth <= 8 then ext = 1 end
				local nd, s = depth - 1 + ext, 0
				if n == 1 then
					s = -search(-beta, -alpha, nd, ply + 1, pv, not pv and not cut, 0)
				else
					local r = 0
					if depth >= 3 and (n > 2 or not pv) then
						if quiet then
							r = red
							if not improving then r = r + 1 end
							if pv then r = r - 1 end
							if cut then r = r + 1 end
							if gives then r = r - @chkr@ end
							if m == K1[ply] or m == K2[ply] then r = r - 1
							else
								local h = (hk[k] + ck1[k] + ck2[k]) // @hdiv@
								r = r - (h > 2 and 2 or h < -2 and -2 or h)
							end
							if r > 0 and TYPE[B[to]] < 5 then -- a move that attacks a queen is searched deeper (queen traps)
								if oq < 0 then oq, oq2 = queens(side) end
								if oq ~= 0 and (hits(B[to], to, oq) or oq2 ~= 0 and hits(B[to], to, oq2)) then r = r - @qth@ end
							end
						elseif stage == 5 then r = gives and 0 or depth >= 6 and 2 or 1 end
						if r > nd - 1 then r = nd - 1 end
						if r < 0 then r = 0 end
					end
					s = -search(-alpha - 1, -alpha, nd - r, ply + 1, false, true, 0)
					if r > 0 and s > alpha and not stop then s = -search(-alpha - 1, -alpha, nd, ply + 1, false, not cut, 0) end
					if pv and s > alpha and not stop then s = -search(-beta, -alpha, nd, ply + 1, true, false, 0) end
				end
				unmake(from, to, fl, ply)
				if stop then return 0 end
				if s > best then
					best = s
					if s > alpha then
						alpha = s
						bm = m
						if ply == 0 then rootbest = m; rootscore = s end
						if s >= beta then
							if quiet then
								if K1[ply] ~= m then K2[ply] = K1[ply]; K1[ply] = m end
								local bonus = @hmul@ * depth
								if bonus > @hmax@ then bonus = @hmax@ end
								local a, b = contRow(PK[ply]), ply > 0 and contRow(PK[ply - 1]) or nil
								histUp(k, a, b, bonus, bonus)
								for q = 1, nt do histUp(tried[q], a, b, -bonus, bonus) end
							end
							break
						end
					end
				end
				if quiet and nt < 64 then nt = nt + 1; tried[nt] = k end
			end
		end
	end
	if n == 0 then return excl ~= 0 and alpha or chk and -MATE + ply or 0 end
	if excl == 0 then store(bm, best, raw, depth, best >= beta and 2 or best > a0 and 1 or 3, ply) end
	return best
end

---------------------------------------------------------------------------------------------------- API
local E = {}
local busy = false -- true while a search runs. Still true at the next E.position = it broke off with an error: start clean
local PCH = { P = 1, N = 2, B = 3, R = 4, Q = 5, K = 6, p = 7, n = 8, b = 9, r = 10, q = 11, k = 12 }
local function rootState()
	OKW[0], OKB[0], XW[0], XB[0], PK[0] = 0, 0, 1, 1, 228
	CK1[0], CK2[0] = checkers(PL[side * 16 + 16], 1 - side)
end
local function sqName(s) return string.char(97 + (s - 36) % 16) .. tostring((s - 36) // 16 + 1) end
local function uciOf(m)
	local fl = m // 65536
	return sqName(m % 256) .. sqName(m // 256 % 256) .. (fl >= 4 and string.sub("nbrq", fl - 3, fl - 3) or "")
end
local function legalList()
	if CK1[0] ~= 0 then markBlock(0) end
	local L, out = LIST[0], {}
	local function take(n)
		for i = 1, n do
			local m = L[i] % LB
			if legalSlow(m % 256, m // 256 % 256, m // 65536) then out[#out + 1] = m end
		end
	end
	take(genCaps(0, L))
	take(genQuiets(0, L))
	return out
end
local function setFen(fen)
	for i = 1, 192 do B[i], SL[i] = OFF, 0 end
	for i = 0, 63 do B[SQ64[i]] = 0 end
	for i = 1, 32 do PL[i] = 0 end
	local w = {}
	for x in string.gmatch(fen, "%S+") do w[#w + 1] = x end
	local r, f, kings = 7, 0, { 0, 0 }
	for i = 1, #w[1] do
		local c = string.sub(w[1], i, i)
		if c == "/" then r = r - 1; f = 0
		elseif tonumber(c) then f = f + tonumber(c)
		else
			local p = PCH[c]
			if not p or r < 0 or f > 7 then return false end
			B[16 * r + f + 36] = p
			if p == 6 then kings[1] = kings[1] + 1 elseif p == 12 then kings[2] = kings[2] + 1 end
			f = f + 1
		end
	end
	if kings[1] ~= 1 or kings[2] ~= 1 then return false end
	side = w[2] == "b" and 1 or 0
	local cs = w[3] or "-"
	castle = 0
	-- only rights that fit the board count (king and rook at home)
	if string.find(cs, "K", 1, true) and B[40] == 6 and B[43] == 4 then castle = castle + 1 end
	if string.find(cs, "Q", 1, true) and B[40] == 6 and B[36] == 4 then castle = castle + 2 end
	if string.find(cs, "k", 1, true) and B[152] == 12 and B[155] == 10 then castle = castle + 4 end
	if string.find(cs, "q", 1, true) and B[152] == 12 and B[148] == 10 then castle = castle + 8 end
	ep = 0
	local e = w[4] or "-"
	if #e == 2 then
		local s = 16 * (string.byte(e, 2) - 49) + string.byte(e, 1) - 97 + 36
		if s > 36 and s < 155 and epOk(s, side) then ep = s end
	end
	half = tonumber(w[5]) or 0
	pcount, np0, np1, key = 0, 0, 0, 0
	for c = 0, 1 do
		local s = c * 16 + 1
		for t = 1, 6 do
			for i = 0, 63 do
				local q = SQ64[i]
				if B[q] == t + c * 6 then
					if t == 6 then PL[c * 16 + 16] = q; SL[q] = c * 16 + 16
					elseif s > c * 16 + 15 then return false
					else PL[s] = q; SL[q] = s; s = s + 1 end
					pcount = pcount + 1
					if t > 1 and t < 6 then if c == 0 then np0 = np0 + 1 else np1 = np1 + 1 end end
					key = key + ZP[(t + c * 6) * 192 + q]
				end
			end
		end
	end
	if side == 1 then key = key + ZS end
	key = key + ZC[castle + 1]
	if ep ~= 0 then key = key + ZE[ep] end
	gp = 0
	KEYS[1] = key
	rootState()
	return true
end
local function play(m)
	make(m % 256, m // 256 % 256, m // 65536, 0)
	if half == 0 or gp > 900 then KEYS[1] = key; gp = 0 end
	rootState()
end
local function find(uci) -- the legal move behind "e2e4" / "e7e8q", nil when there is none
	local a, b, c, d, e = string.byte(uci, 1, 5)
	if not d then return nil end
	local want = 16 * (b - 49) + a - 97 + 36 + (16 * (d - 49) + c - 97 + 36) * 256
	local promo = e == 110 and 4 or e == 98 and 5 or e == 114 and 6 or e == 113 and 7 or 0
	local l = legalList()
	for i = 1, #l do
		local m = l[i]
		if m % 65536 == want and (promo == 0 and m < 262144 or m // 65536 == promo) then return m end
	end
	return nil
end
local START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
-- set the position: start fen (nil = normal start) + the moves played. false when something does not fit
local lastFen, line = nil, {} -- the position on the board now: the next one in the same game only plays the new moves
function E.position(fen, ucis)
	fen, ucis = fen or START, ucis or {}
	if busy then busy, lastFen = false, nil E.clear() end
	local same = lastFen == fen and #line <= #ucis
	for i = 1, same and #line or 0 do if line[i] ~= ucis[i] then same = false break end end
	if not same then
		lastFen, line = nil, {}
		if not setFen(fen) then return false end
	end
	lastFen = fen
	for i = #line + 1, #ucis do
		local m = find(ucis[i])
		if not m then lastFen = nil return false end
		play(m)
		line[i] = ucis[i]
	end
	return true
end
function E.legal(uci) return find(uci) ~= nil end
function E.moves() local l, o = legalList(), {} for i = 1, #l do o[i] = uciOf(l[i]) end return o end
function E.idle() -- the moves that are neither a pawn move nor a capture {uci = true}, and how many others there are
	local o, n = {}, 0
	for _, m in ipairs(legalList()) do
		if (B[m % 256] - 1) % 6 ~= 0 and B[m // 256 % 256] == 0 then o[uciOf(m)] = true else n = n + 1 end
	end
	return o, n
end
function E.play(uci) local m = find(uci) if not m then return false end play(m) line[#line + 1] = uci return true end
function E.side() return side == 0 and 1 or -1 end
function E.inCheck() return CK1[0] ~= 0 end
function E.eval() return evaluate(0) end
function E.key() return key end
function E.nodes() return nodes end
function E.halfmove() return half end
function E.pieces() return pcount end
function E.clear()
	for i = 1, TTN do TK[i] = -1 end
	for i = 1, 2496 do HIST[i] = 0 end
	CH = {}
end
function E.perft(d)
	local function go(dd, ply)
		if CK1[ply] ~= 0 then markBlock(ply) end
		local ms, L = {}, LIST[ply]
		local function take(n) for i = 1, n do local m = L[i] % LB if legalSlow(m % 256, m // 256 % 256, m // 65536) then ms[#ms + 1] = m end end end
		take(genCaps(ply, L))
		take(genQuiets(ply, L))
		if dd == 1 then return #ms end
		local n = 0
		for i = 1, #ms do
			local m = ms[i]
			make(m % 256, m // 256 % 256, m // 65536, ply)
			n = n + go(dd - 1, ply + 1)
			unmake(m % 256, m // 256 % 256, m // 65536, ply)
		end
		return n
	end
	return go(d, 0)
end

-- limits of the running search
local hard, deadline, sliceEnd, slice, cancelled, yield, every = 1e18, 1e18, 1e18, 0.006, nil, nil, 64
poll = function()
	if nodes >= hard then stop = true; return end
	nextpoll = nodes + every
	if nextpoll > hard then nextpoll = hard end
	local t = clock()
	if t >= deadline or cancelled and cancelled() then stop = true; return end
	if yield and t >= sliceEnd then
		local s = yield(t) -- waits a frame; may give a new slice length
		if s then slice = s end
		t = clock()
		sliceEnd = t + slice
		if t >= deadline or cancelled and cancelled() then stop = true end
	end
end
local function limits(o)
	nodes, stop, busy = 0, false, true
	hard = o.nodes or 1e18
	local t = clock()
	deadline = o.time and t + o.time or 1e18
	cancelled, yield = o.cancelled, o.yield
	slice = o.slice or slice
	sliceEnd = t + slice
	nextpoll = hard < every and hard or every
	for i = 0, MAXPLY + 7 do K1[i], K2[i] = 0, 0 end
	for i = 1, 2496 do HIST[i] = HIST[i] // 2 end
	rootState()
end
local function pvLine(first, max) -- best line from the hash table
	local line, done, m = {}, {}, first
	while m and #line < max do
		line[#line + 1] = uciOf(m)
		done[#done + 1] = m
		make(m % 256, m // 256 % 256, m // 65536, #done - 1)
		if isDraw(#done) then break end
		local i, ply = key % TTN + 1, #done
		m = nil
		if TK[i] == key and TM[i] % LB ~= 0 then
			local want = TM[i] % LB
			if CK1[ply] ~= 0 then markBlock(ply) end
			local L = LIST[ply]
			for q = 1, 2 do
				for j = 1, q == 1 and genCaps(ply, L) or genQuiets(ply, L) do
					if L[j] % LB == want and legalSlow(want % 256, want // 256 % 256, want // 65536) then m = want end
				end
				if m then break end
			end
		end
	end
	for i = #done, 1, -1 do local x = done[i] unmake(x % 256, x // 256 % 256, x // 65536, i - 1) end
	return line
end
-- o: depth, time (s), soft (s, no new depth after it), nodes, softNodes, cancelled(), yield(t), slice (s), onDepth(res), exclude {uci = true}
-- result: uci, score (side to move, cp), mate (moves, + = we mate), depth, nodes, pv {uci...}. nil when there is no move
function E.search(o)
	limits(o)
	rootex = nil
	if o.exclude then rootex = {} for u in pairs(o.exclude) do local m = find(u) if m then rootex[m] = true end end end
	local t0, bm, bs, bd, score = clock(), 0, 0, 0, 0
	local function result()
		local r = { uci = uciOf(bm), score = bs, depth = bd, nodes = nodes }
		if bs > MATEIN then r.mate = (MATE - bs + 1) // 2 elseif bs < -MATEIN then r.mate = -((MATE + bs) // 2) end
		if r.mate == 0 then r.mate = -1 end
		return r
	end
	local maxd = o.depth or 60
	if o.single and #legalList() == 1 then maxd = maxd < 5 and maxd or 5 end -- only one legal move: no need to think
	for d = 1, maxd do
		local w, a, b, dd = 25, -INF, INF, d
		if d >= 5 then
			a, b = score - w, score + w
			if a < -INF then a = -INF end
			if b > INF then b = INF end
		end
		while true do
			rootbest = 0
			local s = search(a, b, dd, 0, true, false, 0)
			if stop then
				if rootbest ~= 0 and d > 1 and rootscore > a then bm, bs, bd = rootbest, rootscore, d end
				break
			end
			if s <= a then
				b = (a + b) // 2
				a = s - w
				if a < -INF then a = -INF end
				dd = d
			elseif s >= b then
				b = s + w
				if b > INF then b = INF end
				if dd > d - 2 and dd > 1 then dd = dd - 1 end
				if rootbest ~= 0 then bm, bs, bd = rootbest, s, d end
			else
				score = s
				bm, bs, bd = rootbest, s, d
				break
			end
			w = w + w
			if w > 600 then a, b = -INF, INF end
		end
		if stop or bm == 0 then break end
		if o.onDepth then o.onDepth(result) end
		local soft = o.soft -- a number, or a function(result so far) that returns the seconds (it may change after each depth)
		if type(soft) == "function" then soft = soft(bm ~= 0 and result() or nil) end
		if nodes >= (o.softNodes or 1e18) or soft and clock() - t0 >= soft then break end
		if d > 4 and (score >= MATE - d or score <= d - MATE) then break end
	end
	rootex = nil
	local r
	if bm ~= 0 then
		r = result()
		r.pv = pvLine(bm, o.pv or 6)
		r.stopped = stop
	end
	busy = false
	return r
end
-- every legal move with its own full score at a fixed depth, best first: { {uci =, score =} }. nil when stopped before depth 1 was done
function E.scores(o)
	limits(o)
	local ms, last = legalList(), nil
	for d = 1, o.depth or 1 do
		local cur = {}
		for i = 1, #ms do
			local m = ms[i]
			make(m % 256, m // 256 % 256, m // 65536, 0)
			local s = -search(-INF, INF, d - 1, 1, true, false, 0)
			unmake(m % 256, m // 256 % 256, m // 65536, 0)
			if stop then break end
			cur[i] = { uci = uciOf(m), score = s, move = m }
		end
		if stop then break end
		table.sort(cur, function(x, y) if x.score ~= y.score then return x.score > y.score end return x.move < y.move end)
		for i = 1, #cur do ms[i] = cur[i].move end
		last = cur
	end
	busy = false
	return last
end
return E
