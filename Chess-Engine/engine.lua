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
for i = 0, MAXPLY + 7 do ACW[i], ACB[i] = create(16, V0), create(16, V0); LIST[i], BAD[i], TRIED[i] = create(64, 0), create(16, 0), create(64, 0) end
local KEYS, gp = create(1024, 0), 0
local BLOCK, stamp = create(192, 0), 0
local HIST, CH, ZERO = create(2496, 0), {}, create(2496, 0)
local TTN = opt.ttsize or 131072
local TK, TM, TI = create(TTN, -1), create(TTN, 0), create(TTN, 0) -- key | move + eval | score, depth, bound
local nodes, nextpoll, stop = 0, 0, false
local rootbest, rootscore, rootex = 0, 0, nil

---------------------------------------------------------------------------------------------------- net
local FT, FB, OUT, OB = {}, {}, {}, {} -- FT[view * 2 + mirror][piece * 192 + sq] = its vectors
do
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
	local T = {function() return "-VB45-M*V,9H5/OY1GM:X>ZO6>K5318*R1.(50T+MN/NKAHL*E5.)@WH?L)X4)<P/OMB,*HK7)Y-T:9)Y>H<F)DIJ4D-RVZ/-AX6VBMBQ-LYU7S'.+/46=?RR/<W4CN(*CDFD6YX?X?E7YWS/(L/L;H15.+EXVO4NV.JH0DJR)4UX+HYIE-<A)@SBE)13U9WS=)K+F@-1HFY.0GRCV2X)1ADB-Q.SE+/8A3Z/0/;C+@,4;+M,ANQNMM)DD0T=G-K*2KMK;I.T,CW>L0EQ61XC5Z82B;<<Y.V" end, function() return "P6.NUTG0@2(FC*XUX8?LHWW-*GUL<8SSZ96/Q?8AV?*KP)NA1;7E25SO*V3F.SZDY+;AI'-A(JR-0A@-K)KW+V,C(TA9XQ0+UoBLnT>o_?LSNC^oB+<JEZQ?n/<6O[n[54nPSPTnOnHPKn+oN5:ok@RoG96n`UP=IWCo`QoCnHoAPoCY=Xn^EF]ZnL:SAODRnPn8oDnLF(n3ofnK'oW>#oJA_[9?oD5Z2UnSFo[]VGoFO=90^,6NNoGnYKGoHS'J7#@n#A?n/nNH4ABO=?ToH3od&JoXGZoMNoR>J&oAGB<-oEDoD.>[$?n^[U;UDn1@%OZn)=.R2nJ)WKT547KL" end, function() return "oMnZI&oOohnMRH?n3O03C&C>oFNnYZ7O].$KnCn]6>YnR-oCF@nToQ:MoC^%OFUM9S;oBoH1O>SjNDFD5oL=/6Y,9-5LV^O2V/RHn_nW&oD9I/9=L@5nY;UW5H2[oBGC*oBnFo|8800@:IoG&M46n&]BQm%nO?SLB<oTV?>oD3ISVB:0F^:9:@oKND5]I[FI=S?7KKn>NC=m17RPnDSoI4M78+oQBCoJMWV:;0,YZob@nX8ofL[MNKJO-ZWLNX<n[G:>XnX:8.F[oBnYnQSUn4oP67oe=YoP<,nVIP<_W7onXC(XPoJV:#nYAoAoBInY6HoyQFC+nTM;XnLn5oEnW+X:=R.X24<_D" end, function() return "Y;MnACocXI#[WnHA-V^@%YoBnY1oQCXnWR5nSnO/U9mwBoDI09N<D]oX5TnMBoJ*BoKQoc=MKVNVK4J1IO*S$PnOMT?<HnQnOJXOn,3nNK6n6L>ITn[2=:L_EM+DoSn3Q/UnJ4T;^nWI)EU%LOP[)n_L)/=oGUn@9oDI>0PO9UGn^5HQM.VAoIoN7FPoDm7>4D7o{9S=N$nRnU<SVZT9oE2UIn_/nDP;E6nJ2JE>%n`F[AK=ToXFP+_nIoLKKn[n_B?FoL*]G/n3]CRn^98WN2;oWN=FRBINF521IY1;9NoHN;@WUV]NEoBE5GKnRL@@mI;TT+JoA>L6Fn`oJ@AoJ7MP4D3(O" end, function() return "oDp)8;=o[RKOPQIoL)AH<CV8n^A)QU1nTB0NVoN/n;^KnP_;3oU6RoX90(BZVn`J>oeV]n_^OoKX:^0ANZIn^EoD*N5:;m@_EofnNn3/n[)?>MJ4Z':%oA<ST:n`8ocWKnXoDTnUL6G/8@oBTn^X,JQSF>nBn[Ooc,mzER=6n_:>CSoH7oPnYMV9B/5o_>@T[K_<=9K@.KXn`nBoA>O00MnMDFoRJn$AnT@9n??<MoA(<2[8R7RJEoVnJE+Q1HF@B9HFWJn_nL>FOM*Rn]n`Mo[Ln-.T?=.7oC<Z28^nJDM23.Oo]1HEUnXR[K?[<:EN#@9QP4ZX'oDCoJBnOC1L=C6n9AM=<)QK" end, function() return "R/B<WoTA4/_2Yo]ZJ(<O?R$MPC+_.R'5LoCN2nZVTDBLW0VNJ7nTKW;ECIoYJ<1OL^YQE[=.D<nHN7@n.,VW3F[NF,M9oECCoXG<Z'=3=SoIp<(D<oYT>8TEMoE*JI;6ZFnT8,DL,nEG/MRoZ=nO?>n_PA:oT=Rof=0<IOot+69oVTISoPZoSV9AU?FoNOnPEP@J92KlhoR4ovnEnF/FA738H2YnAM60SoEW,K3oVF9mhoNLnVoDBS52nX[@nYB,1IL,Em52oAoq&nC')(12U0P^ocHoFE;]<,nS6o[=9__JZ^@_V8Fn'JnZ5;?G*0Mm@NJoYMn16ENAnGnQQ;oGn>IOIT" end, function() return "S7/F7oVnSATY8CFKoA8(nJoV@n]?M@LoL3Xm~5VoeKn&9%->-K^7oEADRnWBP#;FFoM/<GO3_oYFSCRPK-n]4<PEn<SW+DXCLnG(JPB8nWn50oGCW&QVK0@%oFoX9FBYBn`oBoPO96EF/n^VRI<oc:Z+F8o]F%1END@UY?^AT3nYAT<MLEoQD<n_V>WoNKMZF6:2nDP4<nQnTNX+BTOI0@4oHC@oWO@Y)E9;JoKp%$6?oIO+QoR<T72RNI0oC<n:;n^:Gn@nALn^oQVo`L$@=%U>BoYHoIorH9nQS_oV2G)oKHnP5o]ToMoHMoU,9B_Zn7,YFDoAnI]lloQ-p9nLnYnOGDA17<XoI(OnINX" end, function() return "oNKnQ?@oGEnWnIodE'_DoR8,nKGIn4,nN0CnInXoBmloC[oe'&<nY-E<oR';oJoW?oa%9oEnQn`*DoNI2*ocB6QoG]M29n_.kR+%=8D.Wn6-IomTn_EVMF0nFVoNoT(Mn^XDSD;=<oUn_nV7oPCSPXoR/nRn[WnDkB<,4<@+]n4oBDoRBlS:$2K:S0BoG*OW&oAX-8FZoC7=RoDnJDn?IoBBT4HnH)5+JGnDoA_nYLoMoNPnQnZNR@2nT68oNAoD).QWOW/YoU1]GZ2nVNoCoFnQ*WLnJnVJT4BoQ<oC#oF5oV?'&YJODLIoQoK8Kn`)ToI?NQGYF9+o_-LJYWoGS8Z&n=K8EnYnFZ[n`$[oAG:+n`oIG6oboC%oY,L=6N" end, function() return "oVp)#menQ=5nQ9p.%O8,Vmt_#3oOkVS8O-nFnXKEl&o]nRJKnK&nQWVCojoKSo^BnRX+Y'nJoF%YUn5n<oiMo^n-<opn,9[+oQn5oGnToO7,n<oCnJoJnNp5nG/ohLFM:3mu^@nC7-nLoNod5nIJ6OOkun4p$DnCnVoJoQmL+mGoXLk5n]n:oM:nYnPoMn2XWoSnR4Un]#>oGobIoSoFoenR5oWnToc%nPL4XHnUn8p$TCmhoKW4@]nN+kVBn*L'nJnNUmi?<o_Wn[MoNXG4nV=ZoTn;An[*oLYoIOS'oF5nONouoAnPm4IoDnF+n9oPmpkaoSnUB5Un+TnZnJ2oI4#n_/)nPBoA;OoQHAnM=4oT1XLn=N+>n]opnY3n1oVoB6X]NnCkuoZm~nM6lOoDoDn4<oGRLnUnKWoUFn`n^KLo]2900oT" end, function() return "oc*Vn#,oUn^Wm`ohnYNn$oAoQH%*5$lkW*BIoEK^nOnK(X6n_n[REIWQGZI>Bn^MJoDARNnXoL[%n0oon]Gn_N^'oH,GnVm+ZnQ*4mjoOoD8YoEoS?5<nKoMIQoa_)o]n`5HnVoG23<61F2GVR)N8+K7UUCF1RYZ?M49WMTS*@R0-B8AHUE,I2K()30I5W6FSDHIM)IIQ719DD46O0AQZ.S.TPNQL038XGO39/07@(AL4L2C+:.HVS,=PJKIV))X.;+PP2IS39VI35B?3>V:6S-?>YU(W@BE(11:6@VQ5;LKV2-9,BY-/D28>BCH508UXKA54N1," end, function() return "-.TUS=)M4G.0N(=TXC:03VVTNQ1LC<LJGM?;/43TV@<HOOSFJYDFI>V.3KCJ/-YS2NKGD[,YP=9>CL-2@MG?KDT)>>HO;*S'/K=*+G>I@(:L@<;Z,NXD)@0>?P4Q;IXHV?LCR:VU5)3UUVFPI.4B6>N/I@247Q.C+VTKMY+:8)R62OH1E/DE-7Y.D=J8>Z(DoAmwI+oWouoEoWnAoK(#U2=n>n?UQoZmoMPE]2SSlXEn9I;o`H=nYT?In[CJ':nXnH@,n[Tn_oEoBUoVnM^:nYQn^SF*GVocn#9=oAY$(nXl;n`/oJ?oX=8,oOE./WoAnU6n^nUK" end, function() return ":nAoLnUoUoJ_oknZoL(7Ln[[(7T9ojmkMLXM+2;m#n^)oAFohB-'oG::><oDnS)nQnZO;*oH(oKoT?oTnQoFn?n_*nVoE3-3Roimm<AoHM&)Km12n_oQEo^=,4PF5)HoLn`En[nNKDnCoNnS_oV[o[n]oLnB3Nn[R2.>Aoomh>@[GnZ2^l}nNnU[Noa06.E(<1VoI$EnY)HC)Tn_ZoeGoPnOoAmpnZKnYC0$G=ohn)-<oL44$oRl~,-oCNoT94)JLO8IoOnZBnD0L(-oCnOE]HoJnULn<nSYn]ODn^=%ofn(1B^nU6nUoSlr33YKoQ6+2N15n`G]nS>nH$G/nWC(3oWFoqn=oHn%+J)G>nWEn^oVn2@nYoSnEKn^oHlhoDnF_BoN,@Q90L,=og*Tn`/U" end, function() return "OnD_nMoCoTRo[n@]:#=,S4n]BXocmtWIRM+.n^l5$CoL;oWE:-oJE>1?^nS5&nENJnGoA*oJoI]oTnRoG.#[nR^n]%@5YmvD2oRW2'6m+),QAoZO#nWXE5.LoGnQ=n[nZ<KnQoNnPoCoQXoLnUoK(#?nToJ6&:oAo{mu_J_P/*&mV,n_^Hod)@'HM.93oD%=nQn_H]3[$oSoAXopnToKnS%_n]oF65I-oOmvG1oKH1,Sm#2n`Y>oaA/,G58)UoEnUBnW%ZEn[oKnUoZoC0oCnPoRnZ#VnUoA2,?Noim}oSL^:0nX[l{n[(oDJoi@>>R4;(JoH#CnWnXSH0oC&oRoSMofnWoQn3'6n_F>.H3oSn19:oL21nYoLm8nS%oQLoi4);JD<3?oEnVGnNnNS" end, function() return "E9oSnJ]oLBo_nXoUn5n]]nX*,nYGoDogm~DCDn_,nSoUl?n`/YOoe+A$O438NoG?DnS5S,HTnH]ocoCo_nRVmunEH&S;nMT6oNn;5@oInA+nVo_m;X9WOoE/nZ>O1:nYQX'9nI)UoA*FnGIo]^oM2oH+,PnTN(n_>JoZmo3)_V,&Bl3<)V,o`*A1OP>6WoAnZ@)nSRPnV_n[_oFoSocnJoX2nYI#X9.7MoYmpoQEojK)/7ls%n^o`AotL-n[S5;%5oRn`7nQnYFY'oB+^oMJoPnToK3)L#]>+<oDocmmC5ZH%(>lu-nVoW7of.=;PK6'RoJnSC.n@[[nI]nQoHoEoGoXnUoY#n^/nZQ8;25o[md]AoDG+1OlrnV1o_Ios982Q%0&SoEn]FnG/I" end, function() return "Y7oLnYoK]%oL#oRnKnWoMnTL)3BUo]mrU6oHB*n[oAl{'.oP=on6-3KV?n]BoA#H4nZXT9oJnLoIRR^n`oNnAnKD$[E&4-o^n$B?oB/>,oMm',nIoYKof)%7P954^oLn^Qn>3II@ZnYoT^NoVnRo^n]3^nV<>,F4omn+oQ8oB-&$oVlgnF+oYKow?79PM0nZFoJn^Bn`nSU>n[o^nOToLMoFn^oW#nX?,J0n]>-oLn+:=WnT6(o`lo<2oGNoW)%>QC/>DYnYDnI$RO%P.Co]]ZnCoD0nSoL$oI6'0oAoSn$oG=oLQn_7Cm2nY%ob*o^H1nQMDB(Godn_>n[n5@PnWInMO[oBoFnPoS()8(WnT7AoIo`ml@7RV)1Am-n]0oo:oq;05HA2+CoWnPOnP#^" end, function() return "UnZKnITWZoMnPoL.nRoKnUQ<*,O[mvoL;oLJ*5=lj'#oT0oi92,COKn]_oMn_BnZn[2Z'W'^VZSnFoXnT,Cn^oA)1ACoemvZ'OF<3SlunJ%oZ;op.(;U#''7oH%NnWnQoBoC/TnLoRV8o]nJoWn[nUQnUoG$<5PoKn*=DoLGnYn`oAl~-#oP@os?6<RK:n^MoLn]Fn[)DA.oCnVoLSHoAnXo]nI$Qn[F>2?>Ym{oB6U>.*oUm<nV)]Fov'*:R<*'<oFn`[nTnIoPPB^nSoJoC?XnLoLnU>oIn[Un`&/@Qn.Q1[09nKo[lw3&oN>o`57AQK89GoJ+XnHnADI4VnJTZQoQnWoW+nXo]nTC<#Mn^oRn%oECVnZ1(o[m7%2oOToi+n_3WG*nWLo_9Fn>nYU" end, function() return "Nn?9nILoPXoWn]oB6n^D'oX1n^5EoSmyoM3US%3Wlbn_0oW.odG0&]9I7[obnXRnRnPUZ>On^HoI[MnFoV<nZoIn]oAD+AVoEmi]:oBIn`>Mlon[%oM&oi?8@GR:'ToXnPGnXnG>JnZ=nRoH_oSoOnOoQ6nM=#oN-16LoRmuF$YVnX0Pl,'0o['ot@,2P5OnVPo`0Nn[nGZQ)oHnJEPSoEnMob-nZoD%]%+:ToAmuR8SBnS8Zm36n^oF/ouC(9S25n[NoZnEVnSnSMP3EnEZUG]nSoXnXnW+*oG#(1UoAm~X6oGI?n^oGlynC0oX;op'4*P>?']oZ+VnEnLWQEXnRoU^DXnVo]nYn]oGn`oL)3A[oNmzV7^AnY,oYlqn^5oWLos:n[FZB(nNAoY;]nG$I" end, function() return "R3oJn?oEXVoD&o_*nW.-TnV9B8NmxoA?U3@-oemW/)oWGom/';VHA-AoN4UnInEoA<PoFn[GN>oWn_o^0'oXnKoP%&/7oHmuX0oG8n]2oalX12+Lor;&=Z6nZ)DoGn`WnMnQToCnZ4nRYoQRoBnNoC8)76YnT8-oHo]mzoB=QV-'oEm09(okBo`8/8K9:nTMoo%PnEn=oAN01nR@oLQ;nLoM>nNW?Q=nJ6VoDmzD3oHU25oOln?n[o[nYofI,4=oG.nMToYnCoJn]n7EUn_?n2^WoLoOn-oK.nAoP/oEnN)6LVmx_6ZJ/=^ltnD4ojnJoh9#>C9Cn[Soe-[nBnWNUnT>nXWZUoFnAoY4nQ8%o^:nULQMmyF$oBTnQ&oBlrn@4oM(om6;@R2+(MoYnV^nRn>N" end, function() return "MnXEn^oJW@TnRoc(n_^&o_n[n[$JKmooC4oFU2n_oNm)nUn]Z<op?n^;Y(DnYBoP&oAnAnBOL,oEnRWoD/oJn7oW+7oUnWoDnV/@D)m~oJ0_PnE,o^mDP6oaHoi++EYHnTnXBoanV[nLn7S86oRnSDoRM^$oc;nVoW?L;n^87BmzXCHB;nWo^mknDn^]Lom%+*R<(n`HoV+oTn8nPBoBV[-VoBKoKnFo]=nIoNnV^nGn^PAUmxoEKoF9%nEogmG#HoEIolDnV@PD?nSWo_6Wn4nJO_)nZnFDoUPGnRoV@%B;Y-n2S7HmjE<oFM3Bo[lTnSBoE;oa+?GSPn^:oPobn5oJn]%oDH2n]n?BoXYn1nBoE7*:8oL1nP5B]mvoC8o^[9nVolmF'%oW/o`@/:oJ&NnQZoqnToEnUn3P" end, function() return "JnM0nM:ZMn]nCoUI&1'R3n7@>oFmuA#oH[nJn_oXm?H$oZn]ohO.KN?/nY_oon:oKnPn=PoCnJ,nRKUJMn:o^;%o[,TnNnN.n[.m|oA;oMIAn_oLl<-'ohnMomnV.<WBD.NognOoNn4nF<oBDOnLCK$Hn@od;n?oQ5oAnFnV@oM%mw^1oIMnV)odlF''S8oh45CT:6nXWobnToFn;nO[@GKn;QoC7YnMo`*nSH0Wn[nW39/m~T,oFR7n_ogmMn1n[]Coj%/(GMDn^Io^%oFn+nG?Uo^SnOIoKCZnOoa/n]oB,UnQnB=2>meoN?PO&nXofmCD7oVDohD;=oA>0n^Woc3^n=nYWTJoXn^MokFS$oJ5*PQoWnX+15:n%NBWY(;olmFUSRQoM&LGoF=+8=p*nUMn7mpN" end, function() return "o[nMn->oOoYQn^oIoL.(D@oHn,n)W#HlTBF9oMn?Loimc8nJoYoRoYG<IoIQn[@oHpVn8ok)n@?Pn/nCnQQGEXn4og<nIo]KoAnKn[OoHo]mk2'oJoBn*+oZlMnE&oan-os<nX>R']n?^oonWnYnLn=_oG#8n^>oWYnKn1oaB)Q9GnInEOoFnSmkB7o[oA)-oslI$$oz;oZ9.)QGRn>KoknYSn2nQ?QABn_OoQJ3n>o]4nDoD?o^n=n_1Hn[mxoERoGZnR5ojmGn[#[No`4nX1XnZHnUSognGoFn$n8LG,3n]YoA;In6o_#?oL+oYn1nVNVn:n$M+oP[*,ommvnQn_oh/oj7:nYO<TnQ*oinPoHmxn>oCoAVJn^oZoYoKnUn.oj@FoC6_mwnQ:^l}mWI;9Y4Roilq;n_EKod,H*oM2,n`YoYnARn>nBZ" end, function() return "RnCTmS<D8nQnKoT)n5okFot6n#MXLmk#1KVn[8o_mA*n`o`Po^JJLoICU,3ownGDn&n[UKUTnBSnOZoFmxoZnYMobn`oJ3nK>3nXmzTT#InR@oGlu484=oTQ?<Sn:En[,ox/oOn,n^oY'4oHn_EU&ohn6ZF/oJnQRR+n(0oCn$oqouoeO.n`AlT#nQoXNoFoEnYm[^V'4EoJ6DnMn2H(nVR0_oHoHov6oQ@EoTn22nR-YJWl0oH%ENnS'Wl;nJnSLIo[n`7nDoTGn</:Zn;HMn/oH6nVoFnZoAP]oInDoYGnZLnW4+/nU@oZmu^[oKI21Pm*,$oVOoe[+nUoYDnE9LoH(=nJ5)4nYoCnXYoFFof5o`nT)Zn=oD5n_V/o_mQY&S@n]nOZmn#nBoK:ofnJ27JE8nV@XnGFCn=T" end, function() return "CnOoEnQoBLHo^n<oTn6n;QnLT<0nT9oYmpoAoJoQ:1'oAl]nMn]ohDod5.5J:n^,CoG$EnH)?.-^,n[SQo`6oNn&@oNnOTn`n]Y+oTmi0nRoDn`-nZoNm<n)B[<oZ+13GX?nW*oDnI>1nHQMnJOnPoA?AoQn9oUm%n`YnPW*5nVKotmm_oTo^nGVnXoQme$n]oTOoY.(%O>8nL#o`)]nD/>3n]2n[2T]oI.oGnSnXo[nBLoP%oW(okmyoh+oPmq$5o_mWn_1NEoMnO)9S*nM*oIoQn=oG9n5_=n8oAn=PoOHp%5oP:EoanH;nRnQoI]oCmjQ2msI=6Kl]n[1D2oR?/n;oDPnR%=oGmpZNnKoE2%oKnV[KKoonHo`InVWn^oAI+n7AoTmdofobo`@.'4m*nLnToEDodoJ#nToNInS:FoR7JnYnO6" end, function() return "HnVoJCoAUoJoY8oY=FZn;oBn^,oDCo`l>oB)V?(n`FmBnKnWoNBojnQ.%R^#nN=oEnIGKn<[EnSoNnSoIIVoYnFo`5n=PnKU3;nN0o[mtoGoIoP?.4]l8nVnVo[JojC:,M6nY0DoC#FnE5=Fn`Y3^L8oYAoUn:,[nCX5([CoTmcWnPoBB5nToMmRn<0oW?obn^).KK8nEDTnLB;nE[CnUoInRoE8Docn?oPmVnRCnWVnV2nN4oYn#WoKoP&7nYoKlTn`nZojHob932IH1.:o[$YnI:G(-M%@]Uo^-oTn@DoPnD>oE$oJConmzomn[oDn./*o[mfnH(RGoU--*V7*$YoXnJP;nCoDH/Y&GNT_nLoV/n[_nVT(nJn`+obn5FoNoKmEM#o]m(nG+oHDoQ37nJPNn@%QoJ'oHnU;@" end, function() return "W$oBnPIBPoCmqo_:*<nUCBn`nU^o`mpoRoSoaM.4Bm@-AS7oU.n_n2oBE&4?oX6LnW*8HnPoKn7QQ_ohn]oa;:YnR.n`*EZ[l0[%ooA:65m42$U9ojV0(^FnI%@oHnDNUnAZS(oLnUoG,NoT'oY>nTYnQ_C1n2CoWmYoZo`oO?/nWAlynBnTo_;oh5&nPIS4$CoH)MnRnX=[n^oFAoIVoJo^+o[73oGnCS4?PnUoWlMoEnJoC:#n`oAm^n3(o];oo%@4Q*nKnWGoDn?D?nH[oC.oPnIoE*n^oXnOoanQnG_nWoBnY<nI=odn#oPToP16nVoGlSnQn[ozJoe=(-KT3nS%oO-AnXAF=(Y1oHCXo_$oSm]nSRnKSoA0oK:oXmRo[$oGnW(*oYmh-nNo^JofnR/<PFnD6YoJn5I<n;oR" end, function() return "O&_nK_=QoBnZo[m|1InU/@'nO0okn)oRQPmzL1o]len;&oe:ob;4#PQnVnTJoD.MnVCBGDoG%LQSoj&oZ,JWnG(4n[oO:oNmioH;SmOnM)oXl7nRMoFDobnA-3PNnMnWSoE7M.nEX9n3InKJoMoBoEJoR=<[n^oE=n`In`oGmIU0)BnW0Hl:..MnYob#=/]N.nWoGoLn)I<n9oMUnYJnOX4ToOmloZ7nHRnV[4.nTZoRm_oWRoGBAn^Cl3nC6oW9o_4nXnYSN/n]2oS2GnT4'<(Tn6QYoGoV4oW66InNQ&)FCXm;oAnToG?n[%TmY#)o_1oi==3RF#n[OoMn&LFn@oBYnSoF0oB9D_n:obn^nOUnV].6n8No^mloPUoI3Yn`NlYn7&oiDom9nHn^N1n]11oM+AnIn`0" end, function() return "Q2SnD^PGom/oY-AoDnC=.6R8oCmFoF,oHnZn7nVoHmWnInRo[Bog.R6RMnQnP8oLn:?Ln[oQK(oDnFY;HUn[ohnZnPoBn[:4nYn=@oRn$oEMTnSOn[oPlcn6%o^Eoh(nS.LXnR9IoC/LnG0BNFT5oMCoEoRnYo]nP]oX$=.-N4oPldoQ6W(nB#o]mj%$oU7olnI@7QDnQnJ;oBnXN-n0oE/:oUn?(?<oJ#oYmsn'CnCoQ(%n`2SmuoDXoGnAZ&o`lHnM/o^Go_n`#5PMnY>^oVAJnA$DHnSoAnOZ+NoHn3o_nUnBoPnQR2nXnVPoKmhoXoDoWD;n_Ll9n>&os@o`4n_nWSG/-JoM*RnT.;K(@nQQoEoEV-oU-BXnN_.n^X7oLmPCn^oG<nH3oFm+nV1On_oe*6DVI0n`oPoJn9@<nHoF" end, function() return "RnGQnZoC0VoBn-obnWn?oGnXV6;nKRoUmfoPWoB:LnSWm(n9%oT2of-,)IM'nT4oMAUn@$.L7KnRXU[o[4oR.9oJnSP2,X1Ym3oPn[VnWnD&oDmQ,nQoY*og:3.P,3nPCoOn4IAnIoPS+HnUYB?oBnTof4nO^nPWnQ.n3SoCmso[ToOn^oAnW]lan*&oCGoh.%n^HR$GCoM>En7nV3<;QnZoOLoLo]n[oPEBoXn]Un`.MC^lH[0oCn^nQ)oZmu5nZo[;oe.0.OLn^n(0oKnMPAn6oJCn]obn@D0IoFn^odn[nEoAnZTnQ4nTLYmzoQUO4Vn^oYlOnU-oTHoa1$-QLnS9FoJ8=nCnZJMnYM*oA:^oc#oUnZ2_nFB5nWY>]mSR?O2nTnJoPl;0*oJHoZnB;/VFnVnPoB^nEI/n/oP" end, function() return ":)[nUQoB]]0oXnR:oM*oE.nZE*oRm@XnZoD9n[/oWl@nQ-_0ob35;_M.n^oJZn:DDnIoJQn`ZnDP5SoAn4oWnVnTRnOM5#nPMo_mqOToI49&oMlvn>$o[9o^)&%GMn]nXIoR%OnJ$0:19&QoH[oVnUoTnS'oRnXUFn^YBoQmMYnNEnVnF#oLm71nP_#o_+(6LF#n]ToKn<K>n?oIBnYPn9N:D?nQo^:nGoBnGO:n]nGRoNmlo_oATnM<n_oClbnL.[0o]12nKKJnZ4BoE0[n6)<B*OnZoC;CoPnZoT9=o[nNG,nVTToBm9oB$X%-n_oQmS*)oL(oc64n^WH6nKAoAnG[KmuoOB%oSnTQ9@OnLoe1nUoAnVoG9&n39]mpoQoAoI:;nLoLlRn+(oaIodD'nGN]2.@X&On2$<" end, function() return "C4oDnYYLoCojn^oPFHoTn&Bn]'M?oNlDoJ9J3n]&oSlBnY#oBIo^nVGnZRBn-nP?]nGP>n8oC>+oKn1SHJoJnSoV<n[3n@ZnYnTnU;WmtO[oE/I'oSl6'=oRNo],nW1]NnA5YoJ/>nI+AYMJnVI9LXn(o^nCn06nWS1nZnIoAo_mvoVoKoF&H#o`l^n@?ot/oX$nW#?U5nN:oXFPnU*F<n]J-NANFn_oS.'MnSWBnT_/o_mXoKnZ[nGnY(odmI*nXo]2o]@>C]FnSnRPoEmkJ4muoWOFAn_T-W;n/o]&nMoPnI=+nHnBDoDmuoIYoHnNH%oPm*n%*oj<o`'nJn^DNn[0X]+QnHnZ>8LDnIYETHn@oU6GohnQS?nLO4oAmNW:Kn`nG.o^lA&nXoLn5ofnRD9T5nGnXSYn8S&n1oD" end, function() return "8/Un?U5WoOn:oW6&SnZS,nJnDoJnTmtX[QHLnLoUlfn&0oV1o[KnHn;PP./<oI8Fn:nJ;G/oPnHXUUoVnToH8@oNnB8n`nUGC0mF].V=nJ$oLlM--of/oR5=nPVJnNnWUQn0^An:V:n^oJn-?DBoK(ob<nZXn:T4nIn/DKmnoaUoAAUnUoGlzn.*oJDo^LnYnJQRnR00^,Mn;nS,M.oFBoP8oEou4ob6nNoDnWJ/1oHnXPlbo[3Y:nGn]oYl5nZ)oK8ogn_C0JPnCnJNGnSR.nBU]O,n>IP9oLn^o`nE7On>nSDnAZ*oZmUoZnIoEnH'1oYmT1)=;oYnXFKYP&+oU'nHWAn3oGBoSOnRUn`F0n6oa()LnB=Mn5nOMFmqoqO^n9F0omlvmon^oz-oemnn_n[?oRB$E@n`9n^nXK" end, function() return "@R5n`oH8Z:n]oR7BoTnUYn_nUA$oCleEOQnRnK)oolE,nSo_6oVnN,H[K7nE6oMn7Mn`n#oT10oRnMT)]/n<oV.nXYnPoDnTnH+ZFmvoGPW9=nXonldmg8@BoOR$n^R6*3L]&=nTnEN8-2nB]IoE;nRoYEGoSnFZnUnD6n`.mMoQCR;nJ6oplC,1oI-oan_8n_[oGnVn_Y0n;/.m|oGF&Vn3L=OoCnIo^>&oFnQoT(n5n[+,mloRKQ=PnMoUl9n-?]+oGP'n0_oB,4+3(In-n9GG=oRnNY<CoRnDoX54P+2n]nK0'*m>Zn^1@nV$obl?1nXo[nHo^]WnPW_(nE5oBn5:nSnKXnYn<WnKI-Do[nZoZ.7EnF8?nJn4(LmXo{oao[]Qn]ZlBn543JoTE(n`]L3KYoLnPDmqn^Q" end, function() return "oHnE]nPNowoZod*p1+'oSnEUnLmu;oCoVmzKnWoAn`nFLoMn-1KL*og@?m~nKEnGDJoX)%n<n>YoMnJoC-OoyoE]nLp0+8o^n:Zn=mq&ZoOmvoQ/6nUn[IUm`BnRoE6ogoI$nDoD7nF8oBoonW&nY)oKoNnNoJn_Xp$To[n`p7*nIocn:HnJmmnSKoBmpoA$XnVnRFoSl{n[nMoEJoanNKn]obO$nUQod&6@nRoKYnQoU5Np'oFoH*p<0nIoGn:oQnDn-nKQoSmnoHn]YnZnUEo[msnL,oKXoen[Dn]oQoln_n`Lojn?<n^'SoOn[oX/Sp+oroJ5p;2nRoPn5oGnEn,nT3oImroBnYS%nT;oemznS9MWofn_BnRoKoCn_nVTolnPL#n__oXn]oPn`Cp&oPoL0p>'nWo[n/oZnXn1nQDoSmeoOnUoC$n^Xolmh+)oCToenP?#oRLnMnMVonn[7nD*U" end, function() return "oRnMoNnZRp$oEoQ&p?53oWn'oZnEn-n^MZm}WnPoJnU(Foqm2nG+oCXolnYT#oPV%nWLog#6nQnZoF^nPoQnVoGo{oJoG%p7>nUoFn%oKnDn0nKFoQmo[n[^n?nTIopl^n^CoKYomnW93oQQ0nUFohnO4nJnZW]n9oF&Np)oLoP%p+6%oWn2,nGn)+oHoWmxPn_Qn_nJ0Gmk;nZoQnHofT2nD$@n=IXoh>n]nUnLoCoFn/^3Tp3oAoS)p0.*ojn?Xn;n+&FoLmnoJ6%$nY@Omb;n=oHn[oc,.n?oT=nN/oDornR#('_oOn@oO-oBp)oDoSnTp50n/ofn=[nLn'nMPoXmeoP(oGn_nXLSm'n]nRoL>o_*DnQoTZn[nYOod/-;n]_oCnUoM/Pp/oJoT6p>9nToOn6oPnGn.nW]oNmZoEn[oDn`nR@oMmmnNn]oZQogn`<n^oBoanRnZNoinO94#oI" end, function() return "oNnIoP1oEp.omoG4p8:nJo`n7oDn?n5nHFoTmqoK%Wn`nWIoan$nN&[Sodn^;nToDVnXn__omnUD)(RoTnQoN+9p1oRoT7p9+nRocn/oSn^n=nXJoYmioInQoGn`nPQohmG,nYoQPo`nS;nYoKBnDnMNos&0nX+oCoOnCoGn[Jp-oGoT*p:2n[ofmvoWnHn2nXWoAmmFn[oMn[.Loem`nNnToBNoinLF+oK>&&Gotn`-nQ$WoHnHoInZCp.oIoU#p/6,ogm{oUnRn4nHGoBmdFnQoQnAnTQojlbnT*oISoa&A-oQH7#9onnP)nLn[YoAn$oK*Yp)]osBp6CnGoLnEoVn@n<n`.oUm]oGn[n[5nH$FmYnYEoUnUojUHnJoIUn]-Moe(4n?n<oDoTn2oc7Sp/oOo^#p4Cn=oOn@oQnWnBn>MoKmaoT+oA*nZC@m_nZ@oK)ob7FnJoKRn[nLUojnS/nO'O" end, function() return "odnCoY7Mp.oOoW+p73n4oan.oHn@n*nRVoSmZNnKZ&nOCTm6nA=oE8o^1MnLoMoA'nBNoU&;4n_oHoGnRoN5[p)oJoLn]p=9nIQn8oXnRn/nFoAoRmdoW#_n_nUDoAmsnDAoJQoj;?nSoHoVnXnV[ojnN8nS,YoNnQo^4_p-oboK5p3<nOoQn6oNnEn:nSKoIm`oInTZ&nKHo^mbnE:oDHoi0CnR]oEnYn]ZoinNB+nVoHoZnTo`3Pp2oRoJ4p3.nHoZn+oan=nCnUHoKmhWnXXnYn@Soem[n`:oPMo^)?nPoISnDnB[ot(8nI3UoOnM^-Qp'oLoW2p<4n>oZn)o_nHn;&P^mdGnRoNnVnTHoom?nO,OQog*FnUoHM*nWRojn]:nInPoIZnMoM-Rp'oNoOn_p/:nBocmtog#n=n[CoRmdGnHoHnCnLKoum%n]4oNPof1=&oKO;%ColnM=n8n[R" end, function() return "oVn(og.Yp)oQoe+p6:nGoOnJoFnMn6nPOoFmkoIn^oC:nX9oCmg%OoQ#ohSOn.oFXnLnZJojnY)nEnG]oknEoI2Zp%oNo`)p=2nEoXnAo`nJn8nSG^m^oPn[C-*IUmwn[F[n]ob2KnEoPVn`n=UoynV*nU#oFofn_o^nZTp*oEoW$p6n[m}oMn;oKnXn$nFUoPmjog'oS)nVD^n1nJ4oF3o]9_nCoIVn^n@Oohn_,'n`oAoQ#o_1Qp*oLoPnZp<+nNMn:oOnEn'n[]oLmdoInWUn[*FoSmyn@IoG:of1AnEoIoRnEnWMosnF.4n^oJocnYoa&oJp)oPoJ$p8$nLZn;oWnCn5n?7oBm]oP*Xn_nN?oem|nQFSDoe3GnUoCXnJnY[olnJ:%'XocnZog5oFp-oNoa0p6$n[oFn0oYnInN&=oJm`ofn_^n`nHCoom'nTDTAoanYDnNoAUn3n5[or%,n]nToK" end, function() return "o`nKo^:oEp-oGU#p63n9ojn2oenCn9$MoHmYoH%Zn@n^FowlmnW*SKob(VnIoPRnKnVSosnN-nIn_^oVnXoc$]p,oLoK&p1<nOo]n(oJnOn<nY;oXm^oCnVoCn2nGDoum&n[;oUIog4<nZoFT'nTNoonG/nTnXoAofn#oU)Bp.oJoe7p77nOGnCoGnXn.nHIoFmboOnMX1#2oOm{n`;oQn]odFTn/oBZnQ#Tox$+nFnEoBoon>oWnZQp*oJoR#p97nCojnF]nOn1nNKXmVoV&S1/MoOn+nZGoZnJob(Gn;oBoB(nHWp+nG'nWnR^oinLoVnPAp-_oE$p41n/oYnFXnUn.n]JoHmXoHnR^-$DoKmcnK:oO(oZ/On^oN^nQnPoFo}nV/.n]oKoS,oRn[Sp*oQRnVp?4nBoTnBoRnIm~nN@YmXoP#[+nP7oUn5nL7oC6ognX6nR^oKnVnOXo{nS<nX+V" end, function() return "oXn`oO$Xp.oIQnWp7,nGoFnAoFnEn'nSDRmdoQnSW%nU5ojn7nLIoH=of.=nUoFoCnJn[[olnKAn[nFoPocnLoc(Xp.oHoB0p<nZnE[nFo[n@n7nNAYmgoO&Yn_nUBovmh)H]Doc'AnPoETn@n=]oyn^;nCn^Zo^nVo]-_p-VoC,p;)n>osn7Xn>n7)FWmgoU,oBnN$=oxlWnP:oKJo_n`NnEoFoGn6n?Ip$nR/nInMoMoZnHognWOp+oHoO.p4;nMoen*oBnMn9nUAoEm_oLnYVn+nQLozm9nR4oOOof.>nWoG[nWnXZownB2nEn^oEo[mqoBn]Fp2oK]&p5FnMojn=oXnBm|n^QoAmcoTnW^*nZCojm[nW;oX*ob04n7oERn_n[[p#n`4nAnOZoen._nWJp)oGY/p<AnWo[nCoLn3m|n[XoFmUoFnRX5nRPoXmt+Ao_n[oa/;nMoSFnXnITp+nK1nMnHT" end, function() return "oPn9OnCRp(oR[n:p3/n>oanKoZn)minZoP_mVoFnU_(n^Ko[mlnC9ot(oe1/nSoKKn`nRXp&nW5nUnSXoFnAoJnKPp/oW]nPp9<nVUnCognEmn$oI=m[oBnR]'n;/ofl@n]6o^Foc'<n`oAXnV%Wo|nOEnLnVoDoPnR['oIp'_NnSp<*nMo[nJonn=mqnAFGmgoPnXXn^n[:oqn)nU8oN9ol42n_oCNn[nX_otnKLnCnLZo_nNoJ%Up.oF]nZp8nUnZoRn9oenCmrnY:GmloEnH[n[n.Co~l5&CoO?oc/HnIoKMn9n>KoxnRFnEnYoMo]n@oTnTSp*RY-p:&nGoun3oMn.n*nVVoCmdoNn_UnL2FoymJn]?oQ:o`%LnPoGRnCnOIo}nTOnAnR]oUnKoF#Up,oEoO'p5=nTozn)oQnGn(nY7SmboDnY[n,nJFo{m&nL>o[?oi7CnWoFXnSnU[o}nD@nAnNoF" end, function() return "oTn%oYnSHp1oAoIn]p<;nYonnIofn>n#n[T^mKQnToE)nLHodmnn<;of2og7>n?TP%nOoEo{n^Gn;nSYoRn?oInJSp+oOoDnWp8JnWosnDoen3mknOPQmUJnT]2&Ioen%n`4p(#oh?BnZoDWnZnSVo}nE+n3nEGoUnVoHnHTp,oGoCnPp4<nAoenCogn1m`nQoEUmLJnYoE.n>PoXmpnD8or1oc/:nToHA%nZoGovnJBnRnKoDoQnXoFnZZp/oPVnCp;=nIoZnDoan%monQXAmWoCnPZ#nLIocn5n@5ovKoh0CnToAoAnO*Rovn?An8n[ToMn^oB#oFp2oIQn]p56nIoWnDocn(munCSGmboEnP^n`nH3oin1nW5odFoe>4nSWWnXnLXotnFJnLnJoCoWnQoZ,^p.oI_*p9n]nIohn?oln5mvnIN8mjoCnEOn]nGEoxn(n`=oiDod.@nPoDHn>n@QoxnYCn8nL_" end, function() return "oVnUoIn_oBp*oEP(p:,nKotn9oRn6mqnZ]TmdPnWRnG$Eozm['0oa7od,QnEoALnInB5oynRNn9nNoHoRnBoL$_p1oEoT)p3;nQp/n5oZnAn-n[:JmYTnLSn3nDBosmhnQ;o`Cod:BnT^InTnRoDoxnBLn9nRoCoHn+oWn/Vp-oGoC+p74nFoVnLo_n7mln^oP_mQoC#UnWnCQoimzn;9ocJog:5n:_oEn`)oKo|nFGn+nZYoPn)oV%Sp'oONnOp3Bn^ounIocn3me.QoAmTXnJoCn^n^>ofmS%$oN$od:JnUoL^nKnJVp$nARn8n0_oUn=oGnAWp.oDP'p16nKoRnEokn,m]nHY]mGoTnLO#nXCoim)nH+og4ob6;nToI[nTnXoOo|nS9nInI_oGnKoWnZMp-oKT&p;8nX_nHoknBmmnQZHmMoVnF^n^nH4ojmrnK(oSMog9?nR^oFnAnW^p#n<Wn=n9oM" end, function() return "oIn:oWnUYp,oEX4p;0nXo]nComn.mxn7MoBmYoVnTMn`n].olmsnM&^Dog32nGSRnSnBoDp#nBYn;nJ[oNnJoTn`Sp.oOoCCp8n_nNQn:oon2mynTLSmloNnJOn]nBBo}mPn^7oBAoa-;nIZYn9nAoAp&nIJn7n<oQoOn9oRn2Pp%ZoH6p96/oln:odn:mynVoMYmioPnXYnG41owlin:#oQ(od1In@ZCnCn>Ip%nZGn.nSoCoQn/oP(Wp+oNoQ6p0;nLosn2oSn@m}n`JWm[QnT]n8nI?o|l}nL7oH6oc;3nToFVnKnZoKownGDn=n@oHoHmyo|n.o|p]ojp%nCp3=nFoZnEoen7mCn*Vp:mjp?'ownMn7n[oOn4mv-os6oG;In6oJoGmznWo_p'm~ommqmWog_nPp+n.o]pgo]o^m|p<oEnPofn'oEm~m;nGoJp=mHp%nU?n3n@&o[n0n]nRo`;o]n[@nOp4oimsn6obp:mkobn?myob" end, function() return "Pn/o~n2o`pgoboyn#p8[n8opm|obn*mSn2_oymGp)nNo_n?nAn_oZn8nAnDoYEo[&?n7p:o]n)n/obp5mrodn7mroiTn7own@oVpKopo|n)pVYn3opmvo}n/mZn1oIp%m@p2n>oZn7nAnVokn;n?nCp*BoknT@n;p,ozn/m~oXp?mioWn1n%oGEmfozn=oJpAo~p(n&pN]m}ommxp'n1mxn'Ip(mQoyn<ojn=nLnZopn7n1nJoy?obnUAnCo~oXn'm~oSpCmcoemvmzoM_mso~n6oPpOopp#n,pMoCn5oqn$p,n>mVn8Op0mLp$n7ojn:nO,o|n*n(nLo^IoUnW?nPp+obn5n+obpEmioamxn(oQoMmvoqn/oUpVomo~n'pIoEnDogn$p8n-men-^ormEp%nDoonKnPn[p*nAn0nRoaGoZnN@nZp&o[n4n+oKpImpopm|n'oToEnMolmzoPpSogp+mupQTnHormno|nBm_n7oQp.mIp6nCopn5nL%p2n3n*n`okKoQnRBnQp)oPn5n'oipMmrojn$n'ob" end, function() return "Wmcovmlovo~obp3n2pM@nGo~n*oamxmdn8:p#mnoun=$nInBn[oTn<nVn^o](o`J4n;ono[m`nCohp'm~o^n)mqoMGn#p#n4ovpPoko{mqp>^n<p#m{orn1mYn-^p#mipOn`oCn=nG3OnFnPnFp#6o]2;nAp-oen+n0oepAmwo`n:mjoiZn/p%nFoxpLohp'n+pEMn-oomtp'n2mZn9[p+m_p9n>o`n:n?nSoCn7n@nFp0Aod%En=p.oin0n'odp6n%ocn5m{oLMmrp5nKogpHopp(n0pONn&ormup$n0mpn.oCp)mep-nDojn=n<$oXnFn8nGo}Fob*Hn<o{oin+n+oXp?mjoin1n)oc[moovnHoypMp&p$n8pNZn-osmqp%n1min4oBp+map-n5ohnAnP*opn?m~nKoxBoonZAn.o}oan@n$opp?n%ocn+n*oK^myp'n<o^pEoqp(n&p]Mn,o~m|p(n@mln*]p2m`p)n=omn5nH+ozn8n.n>onGoinWAn=o}oWn*n,oVpDmhopn#n.oU" end, function() return "^m|ozn6o_p?ooo}n+pSRnEp*map5n;min3oHp$mjp3n7oun,nH,p,n<n-n;ocHoanRAnDp*oUn8n1odpHn#omn,n3o][m|p0n5oWpAoiomn&pJOnAp%mfp8n9mhn0Soxmgorn;oon(nJ(p0n/n&nWohGoGn[AnVp%o]n3n-oQp@msopn-n.oKoImxo}n:ozpJokp1m}pQIn.oum}p%n6m]n8oBp'mmp0n:YnDn;nSoKn6nI3od-oj3Ampo~odn+n.oPp;n-omn&n)okoLn#p+n3p%p:oip&n%pbUn(ojmvp$n4mfmyoAp#mnp4n6oOn?nH$SnCnCn]o_Co{0Dn'p&omn3n+o^p4mkodn3mwoHoKn(p4nIoqpHoop$n0pZUn0otmpp'n/mvmxoAp&mip:nBocnAnEn_WnGn6nSp$<oo%An2otoon,m}oYp<mnoon;m|oooPn8p,nKp-pHorp$n5p[Yn/p%mfp3n8mwn&oCo}mepKn8odn:n=n[oOnBmzn[ox@o~+Jn6osoen/n$oip9mzohn0n*oT" end, function() return "oEn+p.nEoxp?onp&n3pSIn%o{mmp7n0m~n+Xp$mfp4n<opn:nCnZofn7m}nOp0Dou(=n)ouojn.m|oYpAmvoin;n-ogoAn3p+nCoup8ovp#n,pOFn*ormgp1n;msn3oKo{msp@n:ojn#n:(ounEn#nDo}KoenU;n0otobn'n(orp5n#oon)n4oURn$o}n5oap:oooun2p_]n3p#mPp'nBmqn+Wo|mnp1n/oln(nF%p)n@mwnIosEoy'?n8oyo`n'n(o^p;mpoqn'n2oYTn.p-n?otpDopp,n$pUEn%oomWp*n:mcn?oHoymvp'n4ofn$n4n_p.n$n0nSohLoj$@nAo}oWn5n.obp=mtoomxn-oNoTmwp&n5oypLokoyn.p^Hn/o^mvp(n)m]n)>p%mwp'n6oFn-n6n[oWn>nN,o|0ox*Dmxp%oln1n,osp9m|oen0myo`o]n8p&nAp&pCovoqmnp`Qn'ojm{p0n:mYn'Xp$mqp3n6oYn<n?%]n@n9'o}=o{$Cmup#okn+n#oTp7msodn1mzoc" end, function() return "oYn2p.n0p#pIonp'n+p`Tn)ojmvp5n+mon*oHoumjpCn,odn4n@&oEn9n6nVp:4oz4En(osofn6m}ojp=myoen3n-ogobn'p:nOovpAohotm{pjUn'o`mgp)n0mqn#oEoomjp;n1o^n=nLn`oRn7n6n_p6=p%nY=n(omokn'm}oXpAmyoin;n#oko_n'p%n6p'p;obo}n5peOn2ormlp$n$mtn)^owmipAn:ohn,n4nUoin;mwnVp1Bp%(Dn>osofm~mxokp;m~ojn8nAoioMn*p7nFo{pAomopn.p^Jn)p-mfp2n%mxn'^onmsp8n<oen.nD0p&n?mxnKo|?otnY7n2ouodmxn+ogp:myomn$n$omoNn1p*n8o~p8oyo~n'p_Tn;otmep+n6mcn0Rotmwp=n5o^myn:nYp*nNn/nKosAo{nV;n/oxo[mxn&o`pCn+ohn)n3oYSm|p5n.obpEomozn)pgTmsoZmnpEn'mtn.Xormgp.n=onmsn@.p6nAn>nZotHoyn[=nJoxo]m{n4ohpDmcomn*n$ob" end, function() return "oQmpp0n;obpSojodm~phEmzoWmsp#n4mUn2Hp,mzp0n9oen6n;nQo_mtn<nQp@:ox(Nmjp&oln(n%oVpFmtomn%msofoin-p1n:oupHoeodn.pnEn3ozmxp%n,m^n-Hovmnp1n+oZn1nIn`oUn0nF'oz3o}#Rmpp$ocn?n-ojpCmqo_n$n(oVo^n<p5n8oxp>oooZmnpj^m{p*mjp$n;mkn/oEonmsp2n-okn2n;nWoWm{n.nWp<6p)'Cmnoroin,m|okpDmsoon&n.oiomn>p$n/p#p4omo]n-pkXn.ohmmp#n$m`mroAopmop?mnoYn)n6#o]m}n6nMpC>o}nW9mRoso[n9n)o]pCmsohn6n2oiodmhp-n,osp7odohn3pmOn(onmxo~n+mnmvoKo[m{p4n/o_n-nBnRoan5mynWp0DoznX9n#onomn1n)o]pEmxohmvn#ohoSn%p4nAp-p;oloimtpdVn9p1mmp0n%mcm~Rodm{pCn8oYn+n9(p$n$n4nPp.Co}nZBn3ouokmymwogp<msoon2mloc" end, function() return "oOn7pFn:o{p8oeomn2paOn,onmwo~n$mmn.^okm}p-n:o[n&n4,p5nDn/nSoe>or+?n=oyobmkn.ojpHm}oin$n2ojoQn6p*n;osp9okp+n,pgSn.oKmvp#n6men2Uopm{p6n2o]mvn9n]p3n%n#nIp'?ownV,n,oto]n-n)oppJmyopm|n%o`oYnCp#n9oWpJo[o^n4pjUmzowmsp:n,mRn+@p&mmp5n4o^n;n>nQojm|n)nZp+9oz6Fmmo~o[n$n,oppEmxoYm|mwo[oZmpoymyo]p>omoPm}pxFn2oxn#p=mrmfn,Xoumvp$n2opn9n?n]oqmxn/nOpI-p-nH:mZouoan%n%oZpNmroymzm{o]ohn4p+nFompIomovmwplPn&p-mip5mVmimw[opmvp.mwo_n7nA=ofmynJn]o~.oz)=n-o{o]n/n&oppMm}opmpm_ojoamsp0mzp$pDosoQn*pkQmzo`mkp2mtmbn,oYoamwp:mwoXn$n3nYoun4m~nYp8Hoz-;m~oroTn(n&oapFm{ormin*ol" end, function() return "ojm|oon8p0p@obokn.ph]n(oMn&p1mymImtoNokmqp8n,oKn$n*/o}n<mznRpV6ox14mdotoYn-n)oipDmrokn,mkomoWn+p<n-p$pEo`ogn-phXn6orn(p+mtmcmfRodmup0m}oRn)n>*p)n8mxnXp<;ox+(n%ovodmjn$obpJmrovmym{onoOm~p3n=p&pAoaoun'pk^n6o|mwp#mkmSn*_osmkpDn6oRn#n4nZp/n>n$nGp@=p1n]Hn,oxo[mjn)oppFn#oqn#mwoZWn)p1n+o[p@okoxn,paTn2oWmtp&n+mem|]opmnp'n:oWn%n4(p:mtn/nOp6>ox5;n3oxo_n(n$oppOmvocm|n#owoTmop(nCojpTocoDmeph=n$p@mrpOmam[n)To]msp6n@oon;n,nDp2n/n7nYp*5os8?mup(o]mtn/ompFn4opmomroSo`mxoumeo|pSohoOmapnIn?p&mip'mwmMn%oaopmrp.mwotn;nFn^o~m~nUnXov;ow8Jn:p(oWmzn5oxpCm{ojm{mmop" end, function() return "oemholn%o|pQotoGn5phUn+ozmdp9mdmHmroIofmvonmioin.n<(own?mrnZpR?ovnP&n0oqobmxn-olpOn)otmrmkoaolmop$n'p0pUoqo[mtpgQn=ogmmpImnmFmpoFoJn$p3msoKn,mf6o~n3mlnOpFBou%Kn$oxoUmpn1ogpKmtofmxmwogo[mzp.mko}p_obojmwpaXn.oamzp;mhmTmhoPoamyp)mloTmvn0n_o}n7mgnVpY=ot51n,omogmvn'onpPmhosn*mromoZn>p.m{p-pNoeoen5pkoHn2owmnp5mnmSmpWoSmxp6m{oFn.n&n]p-nHn4nKpJAoq.An$p#okmom~ogpOmooumkm[ohoNmzp5n#p,pMoioon9ptWn0oin,p%mzmZm{oPoPmwp<n*oPm~nPn`o|n@mwnXp+Koy%@mworo`mpm~oapJmqommqm~ouoIn8p%n4p-pFooo|mvpiXn:p-n$p9n2mfn+oBoamlp<n7oTn1mu*p6n7n'nPp>Dp%#In,oyo]mxn3oopPmioim|n%or" end, function() return "odmsp'mfosp<oYojm>pWJnWp<n3orm_m`n.oLoYmpp=mwodn/n:n`p2nKmpnDpaZognZ(m|o|oImcnGodpUm`ouman/oFofmro~n%ozp-o[p(mgp_oCnLpUn-p6mqm[n$oDoWmcojn1obn2n5-p:n?m_nCpe*om01n/p$Umvn%oFpMmYoxmZmSoQo_meo|n'owp6oZoim{pdLn=pNmxp5mUmqmrocoymvowmpoan1n(3p(n?mYnSpTGoynN.mwoqNmon6oMpUm|osmgmtoSokn#otn'owpCoioUn*ploAn$p7n%p;mkmkn)oNofmsp+n%oan'n1nZp&nBmknLp`Vp&)1n'oio`msn-oWpImVp.mdmuo_o`n4p1m|oupEoWoim}pjRn;p5n+p-mpmmmmUomm~p'mtoZn-n1nRp)nGm|nDpc+o~nX9m>opoTmymso[pMmzp)mumroGoSn1p(n3p#pFo_oumyp^QmzocmwpImimumuFo^mropmwoZn$n(nTp/nGn5nEpd)ot1=mcoooHmomgoUpMmTp+mimdoX" end, function() return "ogn+p4mMp*p6ocotmzp[oBn9otn>p$n%m]m{o]oYmio|n$oBn,nE)p'n<n/nPpdHoa0CmWo|oRmwm}oNpOm^o|momjolodn6p/muo|pEo[oqmnpaQnDosn?p#mzm]mrToJmjp:n0oYn-n4n[p8nDn''pEFotn`3mbo~o[mkn8o^pUm]odmmm~o{*D[=27CoD@/oELEI;@oCobV>]^E(R]?8oXUXE6HI@n8oWWoCFDMNG=OD(YoJ(LC?oDC:[E1YPJoF^:HX_LBPP?;oaUoK9=?^En_oTYQZ?JSC.J/$[oS4VD9[F?ZTn^UoBIXoJ$RUJOLIPn]?oMWoL;+EoC7@<oLFUARDF=DT%RoV?oC?#OA@#+'SWAGRn;YoD_oFC9BnPnVoGSU4nCKGIOlLETJK_FKO]4" end, function() return "7IBSA8TPJQ6//EVLEH?T0<V)4+ZR)L0YNM6ISBVDM5PQB>I*)>ZQ2EBAHHQH*A30FH+JZ>>O;3JZ5,T2SIUW/DW7G29A7=1BKH7:.(-ZB>5+<9Q,4P*X)Z<8M7<(LE0KTB[2M.?7EI.88;>X3L@YXX:)4OTSIXI,1.GA.+LJ:/;-B*+)TR2R*,F)/S,@0P7(B<oE@?CNoFHCoAFoARKNoUVoD;WoDKDEND=oVQVTPH3Mn$oEQoQAI>Y<._+=EoI<OFWoZ7B^GKO_No^oHVQUA:VGS=:oOoDZ:OHUFnMHoGMJ1GX>HOS" end, function() return "BNoY:oCH5[FHNH2XoK>oO>@XUYILDW%=oHoBM:;KE@3nAYNDERKFToE,BRoTB_GnYNMH/:*OoE:oP<nToDYWN;2DnRnWYUL9nDKADLkY-1I;oB0?oMSoC)U6R(<AV/T1BMTE5L1WB;;FJ.?:3OPGF,Z0V68V9.?7W=,D+>U,X;FLDGCE)FZ*X)P-GST?Y-D5BU-A5(M9*+R0=T6=@GN.QVQXL=G>T/*E,0UCD8Q+0:B+,Z1ZEJ?YCF;/QIA.<4NVXO0M=9;U*3@ZU7ZAD(X2ISI?37I)DP8Q7VP7EXAC-(:9<U13K/S8Y" end, function() return "G:OQ;GZoEWAWW;YQOoQYoDEXR>=IDNFoHoG>oHoHK'NmpJXoIA=<Q9LBRNH];TMSW>GXH>TRFoQ@_>Z^@ID[?7oBW<Y_MF@n.n]]MC6>R.IoD-QD]EWM?NGNK><WQAoL7?JYDA*B?+A^Y:LFMCN3mIMKA6M@%oLT_oIJoOHoAGnP4LO)5.PK6oZn[nQCoFoK@*5InYn_]:J7(J,KIkLn?:EKU4nToW[?42VV44L3WZ>+2P1--4UG>H15TO61K8-9.:CL9KUN600.E)80A39TDQ?PEM**VJV8962QC7VAYVCS)@7YUOHZCK5QK=)X1Z:O" end, function() return "(E8DEC)R*9GV.+KNVDUFDZ[XOB?;V7Q.G=MC=)52LCDFR:+A>+:?-;0Z;(.E,Y4Z2WEPQ1R-2O*8M:</QWK5?G/[;YZ.SG22oD6BA1OUn7JGWoMFYSX[@S<oFoFB4GoCU3YH4_o^G+OnK?L_HRJOn`=M2oB-nYoT?QoA28NSYGUGNZKT@[GE0DCJ4[Q7XoAQ*NnMm{SMJANPn`VSXoC.B<LO<nZMTJQQVIEV6):oDT=,AM7(oM<AoBSQAH=lP,FIIOBnKoE_/oD@HLXKn`nPLT/=6R:0_#n<IoE#;*=]+nSoB:?BCQnM=Om$nNCG=[5nCoLLoJ" end, function() return "Z<,3-.0?76,9Y,,*)K,GU@IH@LL=H4AA,V)61E0L?;?A0CXV,/:F6(/<X*V830.>9Y*(ENK2)MZNH0KCGX+LB(XF*L7JN5R7K<M@Z1*;Q-OVE4EE@LGX>4*C?GO@N.U83NI:.H6+;KYN.H9281P17SKX85NBMQ/XAE@OFEHOM2/H3E@JZ70OJ-FO(*U=S=D(oJ$nVoQ&KoNnMoDOPoCoVZZRDQoOT_7L@E]oEnCKnWnUVojNn$=Pn`@GHE__n`YMZoK)n5]FFZn9oNTNoQo__[IBJWJ]2IC@IoDn=UmynS^oZZnD2Mmc3LQoDTV,LQ2" end, function() return "oJFmvoIHQYn5BPIToH[=7.J:N^n6R7>QNnBXmgn^oEoQXmn@Gkbn^8EIXVnN@UoCoKoT'VWWnInOoEM5VoPoDE8;N$EoBnVC;>>?n+Zn>nVPoFWl(;Nm*n*=BNoC=nRH]:4S=+V<LDHDWO-(ZA),Z0ARWU:'LLZ23442:P.H,..OBJF278K=K1=9*SGU8V+/7SR/(9U:OFUYR+UBW6B6,+-,)/)D(D7VL1S+LE<Y,SJ.V<.M+>JD=:UTZAE.Q=+E4DWL;LJKZ0+/UF6O:JEE:<8-:GHI7O;6RR(K??=+IY1X?KQ*H<F<IZ*,6S57(9SO<H" end, function() return "oJnUlFon=1oTlX[NQ_oUPokoS%oQZoSoNnQKPB3oGmeHmFn,oCox]nH,YnP*?9oX_o]2ZPToP0m(oZS6o]mToNVJoSoRoGQCnSoFYAZn<oYLB7oXmoJmDmIoJo_oHmd4YmunTDSUoEWnZ<F[oS?m5oiTDJmVoRW?oOoYoHoW=nK^SKZnS_I?,oRn&Qm@mToEoWoDlx3YmWn)7H_oEoF6R0=oBolmwo^^M2n,oWT7oEoSoIoFnQmhYn4CZn4oF1:;oCm|Tm9mg_YoCmI7Tn/nE>FOoKUC7JoaPC/7O.=X4J8/7)-7K*QCFXBV1O6/>,2;Z<*I39EQ53RL6GUGGRWEM*W7/ZFDB4-L+CO6D,6.3P*J6:F(G8ONA;ASIOG>FL94" end, function() return "HB?EC7Z9HS.R2:ZRPC8<[+ZY:>WC/IC=I-5P=J1PMMTP6S51H/<NDJF6J)2,F/JR9-</U>DC.QPY;.HS?FJ66GL2YW3J6Q.AoH5lgoSE9oSmPQ@HM]_oSomJoPMoQogmqJ^Jn1ocmxMl_m0oUoV^mcmrOnK,3n`oJ;oh]N_YoYnQk}oqDnToXmcorYVoPoQoJoYoNl1oY-oJoDnSoLPF4o`m^OlMmOoioNoGlu#oHn*(nJnXoMO[EIJNVHmQojU0oNm>ocXMoIoToSoEWm-Yn_oDoA*oXOA(o^mRImGlooMoKoJm]0oFn0n:1;oC]_0SVo]^oRl%oaNE<m3oZZ7o]KoKoPNmMo`58]@U.-nPoelc4l}lwoa;oGl3EPnNmfn]USZoIVCBoM" end, function() return "S(FF4:FYE@?GVL5:J.IUPQ[P?5<8+@847XRATUXR:?L+C,:/D9,D.V2T-RWAFC<.1:V,C75SP>/)Z3D+G<2TY=K?8E-:S16A7B8L7(IQT-OWP1XN+@E;UD2CZQ@XB/YO0TQ(*GP7NJ,>3X-W07IEGG*7-UB=9KBU+Q?VV(==*U*=RZ(FD;.RYRNOY4U.Q4W3n23mWoToEnOoem?^nX/Lp0oQoJoyoKoNoBp,oqnTGmJ>Hoqm$MlJlWp2;MnALoLn^m>(mXoan`oaoIDoW[(Qm-oeCnSonm}o`EoBoLo`oXp&okm/]_oOoUmHOY7n9oqmsAlqlWo|OoGmAnPoDn$%n+m]od1o_WoOSoW" end, function() return "6?l[osKnVoan4owQZoZn_oXp%oVm=Jmyo[oKnJoZoE,(oomH-m0l[os/ZmLmoZYn9n/<o`KoQoEMCoLEYk~omL;=mtoqJGo`nXo[omoBn9oNoMBoBnOotL'<odmJnTm6mAoz(YlD+NDnB]Lo]oFoUoRQ<o^W*-RW54GSON84G>M23L+U6HF8(3BKDU.:A=Q1=J89X@(:4K=94/.L1U@<NK8.2CA1G=S5:JZ)MZ552J1Q3O23>.=@=V7X:MA=FWV5L)DYXTF.)>W@G+'I+=8456HGV0WA>5XQ-GTWI<<666;+S7)QRBTFG*QY2SOXZEJEH:5Q@=XYX0UP2M3IHZ12A65A;RE" end, function() return "IFD.FW=:DP28>(35U4L>OFJ3J:?TU>2B/HQJH?0M=.QL5A?OLLC3/V(1;:)7GL9)HB3BX;X4-4/MN*G/,C6;Y6J)3VJ,;T,11((X0TUQ7=1N@:ZI+?Y27X*VR[AM6=M65>;S9,@ANYY*@3ILD5?8T8BMC@*7@05VA.@N5M.+(9@Q9;K5;YPWAQ2MHP7)143=T(NU/:L7TA+R4+NXD4<+O6:710C;M<U.51VSE<Z1C=TF-Q>KVU@(6+U4BTDXN25>>CYPCP17K2)*8FJ)WR0)5BU720TG-05Y" end, function() return "K+V,-JDXCJ7;7H.V44WTXT?E/?<88E=5S,@EQW8IBUBC01JW)J)3;+?)LB4G7-JZ8@,IT+-552IZ*YIVAK)1L57GBR1U4=,Ln1oO[_m}P?VoJn`FSoooFlM_n3n0oRn?RRoOn[B#B6NY3nX6Dp4Wp)pYLnE?>mLn]'oB4:mmoJFoKoR4ZpBT?<nXIoE]=nHn^WlboTUoHn3LEoFRnFT+A4LoRoIoOp6I<VnXn=79@KnUn5Op#oBob$@Mp45BKmSoV9CnYVoW1_mXjwoD[]oF=n.En8kvSRoHoNZn5Wo_C9*G3nT2An6GoloIonVn`OM$oYoKn#[oONDEm}om^)]:ToLom@lQS-?HFVVnWn6nUoC8n^<oV=nSnUnV" end, function() return "$oc=7ov3nN?P4p-o]8oMn>oPnCoV8oZoPm|9(>ofoe=nDSn_0nZ4<oYUnUnHoNTSTCR'nRRn@oY26KoOA5n_nOpQ9YoiNGnJ6nA#oPnIoS8oK^oQ1nZoKnX^$n`GoPNn]Qo_odn<R&-nX6GnHo]nK;Q6nVnQZ1p'n3ouotn#=nXoSSo`oC'K@p/nIV1n[oDoHC*nSoXnIoS*nYZoP)TnRoDoQ'?nL+n>DnSKSZ0n6nIoIp7p,$QnSEmwnSoGBoG:puo[23<nX&oLnN+oOoKKn`@)8Ln-B?ZYDBolRoIn_<InR[2>CodG&Ln:Jo`$oMQIDJJ3+JnD:RnCHp58pAn7H18GmtoCHE2/nEoMn#^X(oGp&oPB=S:oF,n^n*oQnLn8^5oOoMHFG.mJnBRIn^ConGoo)ID,nN(,A;nMP" end, function() return "NoXJotoR#LmN2;5On1[JEn>Mp9KoS7oU*@oBoQ>nBnUoFlfoD=oQ,MnToGUDQn:[5n.*n_FLJ@oLGoIY^;_o^n:oB/Sn&o]n@/UEoHIAHoiFnVnW@9J8DV5/mdoJ.9XoN=nXnXY<oCnN_on1mW-NIoxZ@oN-En?XokoLoAM]8CoWo{9nAoZ:,?6(P9B4XQA[oL(-4S7PUPo_NWFoDGp[4mioj;;n_o`%muoB(Y=M7S8n4+P9G1?X:-WodV;UEEMUNn]oF5X^52nYoLCoym]oZo|n%Mn_IYo`UoEoLnSp74oL3mnoETnYA.<nSM8@RoIJF+FH[@8N5M9?FBS&:0oLp,&I&oB/nLoICP9pr[B.n`.=(6*WoD35P?MoNHGDPoCU" end, function() return "n_pH*^nU+@*ZJB9FI[?7E9@_K:n-CD2;K;KoG$Hoj?om9L?LN#IL>GL%o[$]TnWS<GG69>TnZDAFnLn>_NoHO@>W(l?DSWn[AVNoP2;>.)*0:JB')o_(oFA#,nBoIB-PFND&-DoV5oF1?nBLoBoE<l>2]@;:Y5B0oJS/oB3:6oFFR9U@oSK)o]nZ^HHKIO,T:n[nF*oC>oPn[BQoO8l?@M1H>8L/2miN>>H]+S(.6Kn]oHoIn^mU9oJVo^QRoX4oKAoRoNA[-JE9OoU@lYR=IJEBCBBoKL?n^oBOnP_MQ9QSQoCHT<oOXp5,3oaA.ASAnOW7T4JGoL<lOQH1@?8UK1HBM_ET?RoJP" end, function() return "+E,UoH5<nIoMVokn5oLovnWZ>oEJ]oBoEB%ohR]9lUKH'B=6+K7PT]#<J?ToMD:D@P?1=KPGB4oEox<NGO5n`oN?F;pKLR;n_=<2<9PUN9EXXoP7IHM^KnSp.GRnXnX6nZoBZ<7oAHMRM;*>oF@AG=>08YOE?&KoIOoG?DJMoF*?P7C@$ob,WRnBFB]L:7HLn^BO/3,oH@=0AXK(lAICo^nPGVNU0=P*#)*EIL4nL]1UHnM<0&I>1oWG9QN2?nSoAnYQ4BZoB/l@FVN.BODA/XD1oa1F0oAP4nUO[<9n_^nOTWM;BKAZNI,E]EC#>[Z5lAHTX@7YOC9n#@K'9(%o^HG" end, function() return "8@nE_U5nPKoWoB_SUoA5ZG&W<_nLoHNGN_AlV=OT@AD>E<S5SF*PnIUT3n^8N^F:J*oBoDoTMoDoHFAX^D1[3P+H4V=lV5M3AI:RE5=*)N;Q:YZV9G5PoJ9Dn_oAoFoKnEoAol5=X^KToCM@7oGNoK9lUU><BM4@B6D?W$8LBMoG32IDO8'7XSoAL0Vop5TWQ23oOED5otNR>n[C53BHOMH6IS]oY7DEKVQnTofRI&nJ.:oBU@;LWDTWC>FoBQ:OAG#:XJ=E#@oFT^A<DNO4HW?ELn`ok7XSnC<>EM;/UF0MX:9n`oI-P2DVJ1n[oA=oEnH?oGGM4D_$;52EG90" end, function() return "nCM>HoFnB@HFFD2oYLLZLE'2]n`21@IT7l@HJYnZ@OML/9JJG/2:oNPBnLLoL=DnYK,5ZB;YN<YC0oGFoEILn[A]Q2lN.MT07AC9/n75L$2I*T^7)CnC=oH5-KYZBT:WFCCL7BoEnT@W>EN8m-YOJFEK>V:E/5K6<nY_H;nXC0LoD$F:oS_KBoA_T3R0TMoAn[M5HO_?lmoBP5AQGIM;,>GH6T>HEG026XR/E(oEoJQnXQoR8HXoDN@^<M/QPR;lYI;2=OALG39A8+=WE@PE2P1OA&;^NXP2UoS7K_K/DUKF?oBMS>nUF-nZCPEHJ5CUXoS0AMDQG" end, function() return "nTonRJ*24?VN;86]GYYJ4JSK@QCA';MK9D-QoIP^ABESS;JZ=CJ/ox4P[n[ACSEBCCL$KMC1n[oI1D9CR=9nLEATnLU[GT2MM;22=ADW/nUoB@LFnL>Q-@B+FS;GI:#/oF.K6FQT>lD7M]#3MDJ65K8[0G:_IPnIoB[2(nW;2JoBQB;C@=ICU@oSV=%?O<8mb?GI:%MAV,nYB5n^48:QG:-Gn5QoA.'<5oBED(U.L=6nA@oG4CT?<C?m6DKX<@DBD8E5PE%D7IH3.GFI;781[OJBoCoDDDGLGEoB?=;KC[;mEWO?A?KMH=;0,U:I=GS:" end, function() return "6A8UQ5CnWV^A-LoM*3UN?BoENF3RXW8mBoA@2B_>RL4BBCn`3IAFKA/X@RA<:YU[M5RoW6VoAJ-CRHJ;YJQ>n5;0&CRKFP6GVRoQ8>QBN@*ZZAJ<.(.;5S2C;AT3<YZBRIXQ;AL+PJJYPU*:49(:+MG3/R3.7PR3S5.HT.5ZXJ0*;Q02CUH@*M=[9+?D*O)S4M(MSS/4XT.LK?,QS)W03Z2@1I37SP2*R:U036F;)74HE+X5,1-OI<4F6Y,>X,+Y?6Z@MURD1?(:Y(+HX=W)<8E+<)>KLZ,Q*EFI-)9)5Y" end, function() return "AEW5Z7=BT)1Z72X+3SY4W2GY5TD>;9IFNZ4A5Y/81CRM,7/TL*J*6BL(KW+TNV.Y6Z<HS(CFY=FW</77123TB<JRZ)PI:SL1<M4:+@X)CVPNJZM3N*?H587(M@/-LTVFN5TF7I;MCHH6MG90PJ(2E6=RMQG9/*ST3OQ58H8L9()N(ES2PCM(S,16Z8GM.1)9UoJEp,n?+;DSoCnZnSoE=E6mdJ)Z0Y[)nMoJn0OnRCSmqp))D:oSo^o^;nN3kZoMV5_oL6An_oF4nOn66pGnYFRmhoH4n2n9;oRXnZoI7@Hn3oWZn,otIp6n_n4OUoRBn>oBoC0nL]oYoG8oL" end, function() return ":oxnWounD6n2myoD-/n=ltoKnM$nSoJmpn[/;Y<;ocoEVmwHOof5n-K$3nF,TlO&N+p,n^#nQIoDnFGnDn_n:n0p<>7BmWoW4C0?(n`$nZoDn7n]J]Um{VoB):n%n?oC2nSo`o]4J.6oaWPD>oDnWoL$:n]nLoM,#GmLosQoFO^n[n_n^WWnOEoboZHn&JoJnKBn(7CnVn[JoHQoL@+o^2Y(n_oOn<<n<(*mooA--oDn5T0O<PoAnM1[SnS5oPoS&n=>Y6ImxToG(ODUI36n[oloOU)@Zn`Hn(nM6nLI7n`min:oQ:oB)DoM:%n<oWn>8oToY,mOMnVPnOnKL*QN+,oC=EoWohWoR2FoynWoDm,nHn`)o_ISI(ojn`nRn[oI@nS9BWnUnPnUnV7n17nSmb.nMo_oW/oFn`K:_2FoWJF:" end, function() return "Jp&nUoin9?nN6opnKmeoYkU_8n;n(_BnKnX9Cm}oD^GoEmvoWoV%Vmi*9Y=ocMm]-.-BYoGS@oanKoVnD8n*n0oI=nRmomOoanDoDn?6oQn,-FogYnAATDm_oGn]m@oCn$JoFGoBn9>n424oFoUSnE>Nod%ofn`>nDn6oZ+:oDl?oOE:n^VnXn-n`9@nVMoEQQm&_oVn@HmsJDQ,2oDJnR.8^WUKOod;oEnV.nOn>oK,85mDoh)0O-nYnB&OoFBD[oKTmq_Y9^m}]oTJ)-=N=5oFoLWoEC@ZnIoLnA$nMnEo]5$oImYo]@En^oBn_nRn`3?nOAoVoCHn$ZoFnW8n4nVJM+KoCF46=ZoQoG>oJ1nSoDnR6n_#D,1LnYof)<S;On(&8oPnRH;oL8nX5ohnSVmu[oU_=nVUoCJ2GPoGon;" end, function() return "7?nXoXn6+n[#oj27?n9oRnUoK6[oO'n`PRnV?oOoPnNn1NWnYnDn-040<?oASP0SGoVW:A-nZoTnUnK6nC00PRm(oD.6KJFn4nWnUoMn@:HoV$n(n[F,4nCEoMoBNDJoTNK:oSoNoW7NoonXUnS<nMn^oR3nTo[6oKnAoE-LOnW.'oU7E7^?mZo[oGn5Sn#nD_OnX&ETK?CoNZGAGof'o`n58nTn3o^*nWoEn:oP,0nM]1n=#*7nWTToD:m[oEoSnP>mxoUMV/?n5oTn^$oWLoNoE4VoZnPoTnQ>nDn8oN%)oAm{oXn$CnEU3mun]nANnD(ZT<nPO_n+Kmo6D9n]nToAE1DoBoHo^X,FoL*otnO7nSn?X,9Wmqo]/V.JnNnAnZnMMn2JOoD:m}oOoanILmzFoD;?6ZS&DoBCoGU>" end, function() return "NoKnSoWnQ@n>n;o]&.oCn2oQnYS)E.n7nV/W'LPoC4mmoMoT2Gn-/]EA2oRT9CoEJoBoJ'AYnYo]nG+,nJoA'.;n$oXn[X5VOnXnX'VnTNoIoR*n8oBUn`Lm{2[Y+LIoBD;TMoJoJEP>nWQn?n^>nMoT0B^nToanE87LWmtn]4TnLKSo[n[n=<oIn_JmwYXoF6RoIC;n`NHoRof/=n`n^oLn2n`3nKoB>/nZn6o[+oOLoB<n[2SSnA0ToH(nJ*MnFn^n&<67UFPoRI>GAoWoJ@Zol&oM#BnRn8p'nLAoAnYoNnRoJ'BVn<nYnM>n[?=XJl|WoIn>Dm_#oZD8ARXLn[oBWV)<;oYnQo|nMDnZ%oGnZIoHn&oI;@54$nInZ0BnJAoV2=n*oao_n`Pn$]@S,@E?nO'oLPAo`," end, function() return "GoR+EnEInSn9odnQKoBnRoKn)oLn_IQnDn^nLoM)>OICm1oCoOn9Xm{-oLH84_NB1oEWoWL7=oM-p*nL8#nIoCn^3oCn]oZ3K;FnN/%.Jn]>oRoC:mDoIo^n,LmdEAA?'9ZnS*LCoAoH#OUnNSnK8nE4ojn[/oDnKoVnQ*:M=nTn[nNoHn]H?Z7mgYoNnENmbFoOH:AoCC2/oC?oToa?=HnVo[nB6+nLoin[=KmzoY'oM9HnZn`nK;FnQKoEoK%n,oCoGn]9m~7?I<LUV9$Z?oC^*A4nHoRn].4nG[':^n;oRn^1HYUnR#&Q'E?_n]n+@oFnGDn.[oYIJ6oM]1ASVoao^1V31oEn8+?n]oV)>n`n_oL7S>H:n3nW-I#IoGoUnVn+oH@n`Dn,R1oCAUoMoC70PWoWoE*" end, function() return ";oR0oT#Bn]nZoFnWNB@_2oGXn_nVnV'9<';oDH6n(oVT*oGmyoRoG^C;;;3%oa]oDB5=_nWo^nV8nFn]om#&o]n_oA-PEU.nW/n^InP=VCBmQoKo[n4HmXnAJK/)oJ?4nZEZoJoPBDoe+oVnU=nRn^oGnVOGnHoO+oMT%InZnY/En]>oT[2mFMo`nTQn(oAoVM6@*S)nZoTIoHoDnW0oTnRoSnEBn^n_oqnNEoYm{oCnYQ8F&nIn[<NnZ=R?9mpoHoSnMFn)7BB80oK51%WLo`oT?<DnXoenI3nQnU]nR6T'oRnWoCT;70n`2Y&JXoH)mqoIoJn+Nn#:oNNCA/oSD0_DoToD(BY3oFnZ.;n]oin[FXn`oRnH^OU(nZnW&>n_LZoO-mpoI_nI=n*oGI;?DoE./&QJofod." end, function() return "I.n]oXnI(4(oX',#nPoSnI6ZN,$nZ.oBnRLPWnOn?YUnHKm{5XoA3MQoV;$oGDoNoL5CInXoJnW+;n[oOn`FLnHoE2oU]O@n[nM>/$GDoI*my)E21m|ZKI5Q_PQ(JNoUo[16oh#o`n6.+,oR(>oBn/[A?Z53nGn=,'nY7oD=+mtoDoInWRnI[NO0OFJ=nSo_YToC6JoF,oA&3n_nSo]nQ>oCn_XnKoQU*3nI30S8=J_0m^oZK&Hmw7oL874_73nXYLoEM&7ZnYoenL:nXnVTnTF]2oA;FW9n^nW(*%nL;oWH&n(oGoPnPEn,CHG56OJ.nXoUKoQoQF7Z:Sn^@nVn[oRnTE_n]oDnHoLT8UnHnYBoAn`<IoD)mmoMYnIHmwEoOA34BH.n^UNoXo`n_" end, function() return "=SnVoanZ8*nYo^nO<WnOoJnNoGODnUnZnU57n[DoVZnYmqNoKnA?n$@CJ3GHV8nO[IoY_::F#oQnW.#nWoHnZ@oNn[oJC>oB;?nEn_$P/E'Z#n>VQ%;n:IoKQ33JKF#ZMoIon%NJn[oInL+%n`oS'595oHnVoF]R2n`nN@7n[GoLYnXm}D[+9n7>DS6JSoG&6oJEoU_8An[-oEnP1*nRX)4Y0o[4FoC@5nFnO)2(M7oGnZms_X-8n=[^oA5JoCU>2PoAoRoX+=],oSn^n]n`/oE3=oJ/[3BoQA=nS49GnRIJT1nMoESnWOn%E<I5FYL'nYoQoEoN^=8Y/oV*3)&oY)QV1oA9[oF5nTnU%5*nL7^L&n;oFFnVHnAoDoGU/AFI9nMoLVoHT9" end, function() return "4oBn]oYn`0nW$oEnZBoInPU,U[>'nL%<Kn`EHX)mp^EnRAn/GGP,>oECAnYoBFoNoG64N'oFnQ:n[n[oHnYG[nTW&RoF?AnOnX(-nZ@oLJ#m[<_nGGn5EoIQ1D?U=&oOQoHoH29L'oGnU.(n[oCnU<oHnUoB(U[4n_nLnX&?nSBNZnYnIoIPnR8n5NEH.=SH/n`]VoKoV*?8*oMnE/%)oOnL7K6oB.GoKT:nSnUC>nZDLoBnXn8PoCnOBm}AoEoC13C[0/oMJoDoA763nYoF(-$nZoB*<%(oC7NoDG:n6nY0>(LMoDnSn;oODn>9nGSCD-SoJN+n_Q[XoE#5A#oFn_#1/R2'oD5oIGRoIP1nLnK9?+QG]nVn(?LKAnT=RZ7<NY.&_^oJoZ#" end, function() return "UoonLoCnQ*nU(of3nDol=<(GoEI*nH-n`6-KDPnXn8TC'GmeJH891UX;nUZoGoPoOL9Z*oGnN&nTnUK&0oHnQ[2>oP8EnO%=7nS?oFKnTn3OYnYFn;BGJ5CJF&n]oToE^Z75F+oC)/nQ0oU$8oEn^Un`SoHN/nZn24R'FWU%m^oASn]Jn8OWR55]A<n`oDZoCoP4@E)oYnV1nZ/Zn`9K@Y1SoMH(n[n`58nYDoJWnQn:;Jn>En4LRR,OUG2n[oQSoHV54L(oEn^4+/oN&?oB%X'KoPN0nPnU9Fn[B5NnWn)]FnZFn@Z^M0?oB:A'oCZXoQ7CB'oRnO/n`-oFnY-F*I%SoNWn`n^nR;0n_UoPVn[mp1Dn7;n<DIS'AUoJ<nUoCUYoI)" end, function() return "=HnZ^('*n^NnTKoEnKoC3IoR?)n=0/7)A=Kn[nUNP13nABOP+BJE<+oAoFoJoYn^3nT3oBn;n](nRVn`nPoE?o_JMo[Ln_n;nRoCnSnOoJoQ[nSm{6H3@n>XJoD?*SoD)=oRM[+GJY%oL+(#n-U(n:oR(oJ$*+oZoAn6nOnMn]n=<oAS'nUoQoHn<InBnD6InH>3BHn-7ZoUoPnHnRYnHU3/<5#nXnFoHn[og3oZ(,n[nEnUnWooSGFoFUnBoMV(9n>oGZQnQ.oKo[nNnZQoVCoHoLnVK&YnG1n%m8oN$=m]n;oQ9J0ocn^S/CMnYL8&Qm]CUnZ3mfnTYnYIEoG0InXGoXo^Hmwn<oDnMp#nN>nIn4Sn^n87l|o{'DSHnNnLn>&RnNAW]A*oLH%Zm_;X3OHZoan](OoN2Soc" end, function() return "nRo{6oe(7mvn=o[n`CoanPXGoKFN>n;1^Kn0G3nZ7n*WoAn]Cmm%Vn3DJoNoGAnJnQo^oNoHmnn/ow%WnX<$n4Mn]>+nLoVn[oKE@8n4nF:I>EoDS1)oD<nP6n'oQOF<FoAoCn]nWoGoUGoeoM1oNGoA()n1nUoanZ+oY[LD_<oUoCnNn[/-nEIZnSn[n#XMmIPn7I?T;8^]5nGoKoFoOoGmnnI3IJ'D,?oEnR0Sn3oVnDnA9oBGn2n=mwoKn`,ZBnQnZ0On29n)M7L=?UoBnWnAoToFMp0oKn@oM:WnK9?nYoDnL:6n)olmaof=$Hn3nQn.Uo^nY8Q6)oU<#ocm}]XoC/%=oJn^(NoNFBoL;]n2oT48nTn8oTn`0Hn&oKN9nUoC&n@nX-*n#>TH3m/oNocmkoLn#nWTIMPQ4MnTOoA_oAm]" end, function() return "&A+oRnJ6nYn*oAnZnATn/oon'@6D=n2nDn`Z3NT[B+oAoH+oAmqBXC.9oNoTAn2^oQ<oFom#o|nUoln_2nPn<oGnZSoWn;PNU0oHCnS)oEGn;AF9>n>STn`NmrnUS6/4oCXHnKoDCoSZmknTo^nRoZn]=nXnIYnT,1mroenDZ6BJn%n;+oK46;oH%(o^LnZ[mkoBoC<<5oAoZ,nYoJ_;o_oX-oY-oJ*/n[nGoNnU5oUnFoBHoE4oCIn9nY;5nXJSH-nELInTFmtHED8HoT[oGnKPDoYoHmsnUoI4T(=-nToDnW;Cmfo[nVA3<Dn&n?nH_n`]?^nN%oHInDEmzoFY].D_[nFnSoNVOohoT1Un`oMnW8n]3FnN&oTnToQnDT;oEoF&nQ^,n3RD7n^n.BNnJJn#QBN=)oQXSnCoH?oONn<" end, function() return "3ofnLoN,>n`n<oxnN%oMn(oDS9nWoF:n;(I*n3UDJ:mLYoLnBNmz:U=*U_oDMnSXOoF7mfnLoSnGomnX7nMnHoGnQnHUnCoInKGnQJAn1n7nMoLJ6IoC-$osUn6Vm|oDIR0.KoR)nZoPQ2oJoa1oTnNorD1n%mNobnQnIoPn,[>Am{ZWn:-#CmyE^EDmnobWnISmwnQ_58Ko]E]nNQSofJm`nVoFnOonnZ@;nMZnV%[n*obn5oWnRF#n*nVnRoI4HFoI/:oSoGnQTm{oQoI79)OoJ+n`oOUDoZoS2oYnYor',nTn+oWnO7oNn`oB1WnSoERnOnYB=n6=SG0n;oEoGn[KmqKPOBMoCoBNnNoA9ocoHmin]oHn`oRn]>6nNoCnN4*moo]nWQ'VJmpn6nC^&S0oC%$oA]nSNmtoFMB:*oFoM&nIoD@YoyoX" end, function() return "7Gn]oL*=nZnT]nUAoN%oP6L2^[nDnON=nDoBTWnWnRRMnZ<mj>[I1Eo_oEKnTW5oFoDmpnMTnZoA*:-nKDnR<2nFok(oE6K/n@n0nPX6LoBoQn^n`oPEnGIn+oNPoF<P]oOnC)oEoB>oSoWnWoWn_oTnH<6nFoBnU'W*obn8oSEEBn>nFnJoDEFPW*3oJoHnGVmkoBM5L7T]nX:o]oC5oJo`+onnQojL;nQnUovn8:oYnDoCI<*NMn;)I+n9O^:0mJo^UmoLmO'YN;;oMVEnSEBoIoLmgnOof$oVn^D0n=oMnBD<nSoanLoLnTHn_m~nKnVoUoBB>oE5?oaoCnDSmuoHoDU4<ZQ)nMoWUMoNob<oV$oy:0nQn%obnI:oF%oF6O)]*1nY9n_n4NoHO>m|oKoZnBMmy*oB937_oDCnGQ@oVoDm]" end, function() return "&oLnXoA#C*&oUnL2Im~o^nNWn^Q2n5nOn$oR(T+V1.oPoSnTWm{oSYK*CX^nZnXoRJLp&oJ-RnLoXnY9n`nLoSnN-ZnHoM/S#oQ_nVnTKAn<ZWW&nKoBoHnBDmqFOD>6oEUYnN[3oU]msn]WnWoU'=7nV]n>-6n=o_nVJ3F?nFn>nSR-LXoN$)oZKn/Cm^oMoHN=:oGocnNn_VCSohoMDoF/oa92nYn?JnZAoP2oL,oF=XoMn=nX*9nB=AQ*nQNUnL-n$MUM@6oTH_nTNLoTZmpEoinKoZ/8*nXovnGKoXnRW>K;N<n6n_OnOnAOoE6.n<oI[nXMml-oDR<:FoAInNXFoR^monToo-oO(6&n`_n@IVnQo^nPoiD6:nAnKnGoJ0BXU$6oVSnWJmgoBVU;FURnUnUoKXHoaoT" end, function() return ";ob+o[>;&nXoUn?E^5oG:V7T5nGn]:&n=FoCZ+mqoKoMnNHme;]S=>_XKn?oF=oboFm|nHo[3oBnUCn`nJoVnF8Mn(o`nToJ181nLn=nRoD9NDT(1o^oM.Tn&oJGN,@oG[nSn[oM?TowoSEoGnYom.C*n>oOnH0oGn]oRnXoC3oAnT#nR-(nEXR]?n/oIo`nMAm{&oN;,FRoEoFnBL/o`Ymwn`oDnYoAn[>'nNoMn<,F<oTnRoP7?7nSnKnZX-TVoD32odoSnLJmooP^L2<KRn^nJoN@HovoN<oEnYo_08*n.[nG(VnNoY5W;oLPn^n_/<nHRRR&n`oFoCn^@mxCWF94oM[]nMW<o[Pn)%oA$oCnY97nAoCnI1@8oa.^L38nJn7nRN+JUoW#nUoZPnBJmyoQPKI1oXocnM0IKVogoO" end, function() return "nZojnXoJ&)?6]nVAVnEo[nUoWMToEnDnV*oH(JAT$:obTn^Vn1oONZ1?W^nS%oeSSoOoU9o^#o[6*/nRoanODoN9[(oAC]=n.nU-)n@EVU(n%oVOnQ8mtHW_3<oB[oBn<Z;oNZn,nVoL'oLn]=/nKZnH<Gn?oX#QJ99nMn;nLHn]QJ_n](oPoA.An)oBIP1-oDWnInSoaGZo[oO0oW&oR4AnVn_oQnFBoCnXoJ*^<OVnH$=-nFSSL&n1U]nLFmoD^E2<oFoGPnWoA<oOoGmynOoHnToU&<'n.oAnE0Un@oUnWoG::n`n]n;nQL;PQ[+-ocXnPTn/ZVX18oC[nXnYoKLPoUoW@oFnCoM;8#nOUnR0oH,oO6U>oUOn]n[nAnYnVLDoA.nFoUoMn?Jn'1oGG5+oBDTnK_=oEoTm~" end, function() return "nUNnWOnS?n`n;oMnDnW@:o^n[ZA6In6nB+W&LoNoA'+ogoJnNFmroXYS,=oMoSn^nJoOBHoSoZ:oCnHoZ?:(n(^nJ/oQ)oX<oM(oCSnSn_=;n^SSD'nS@oGnJ>n1GWN<Ao^[6nUJJoW]m{Boe7oB6($n`osn]&oS8oK8SNoKEnDnRnXn`nFJ=Y(nDR6nEAn3IRV:=PoVoLnOoNEXoOn?n`[#oS,>;nMoEnSAYnJoK1FUJ6nIn;nS[n]UN]&$oMRnL8n3oCHoH0<[UnOnTo]ECoQoIDoF#oF79n]'^nX4oBn^oF,TUZRn?nQ8/nJUPOn[n5^]nY>n'>UK11oS]LnVoT=oV^n;nOoBnVoMn^;$nKWnH<NnZoL&oHHHQnNn,nZK,QToDn^&oCoCn>Gn)oHT^0C[oPnWn[oWHSoVoN" end, function() return "+oLnZoKF.(nUoQnO9oU,oN-UJS>nDn_/2nNRDR)n3oPoEn>Mn&IPS4-oQRMnL^QoR^n*n_Vn]ognX2n_n-[nO/^:oX+oET=;nTn?n`FAMMoD&)oQT#Tn5VWU(/oB_,nTo]GAoWoP?]nEoGK'n]nMAnT;SnSoEAQ=ohQnFnUnBnZnZI]S)nIo]]n-Gn=4oOI44oTMGnRGG]oQn<nT&$Q#D$nJCnRn_oB&oaCoBJ)oFn0nB+L.J^ZnW,on[n>Xn8oNJoB,1o[o`%n;ULIoBoTD[,oE/]4n@oPnH(L:oP@4oDU*nCnGn?[nXWCoInXnZ3oBnQ=mjoD6^-NoCYn>nZoaQ@oNS?T2ofnY5n_+Xn^2oHoEoI2JMoZ[nAnR57nPTEUnN-oINnO:mt:oJQ1?]oAWnMSIoCNnD" end, function() return "'oEnQoTn[A0nEHnL?RnUoS#oIKALnHn<&N0^DoCn[0oToFnHCm}_NW0FoRoPn[nWo^SRoOoJ5oHnWoDB<n_n_YnX;oS&oB3VZoE?nInY.&nOMEEn^n6^XnPFm}CTU29oCYPnUoFRoJoKnEn_R5oKnZB)nSoAnBBP2oNn_oFUB<nNn;n^J%GXoBnR*_TnPKmioETO/AoBoAnUnPoSMOoFoM2oP$oI9(nYnQoYnK0oAn`oO2WSoG,n9)<+nLLFJ'nVoFoCnIOmwCS[1<oRMEnUoCT_oBn.n95/o_n^D(n6KnW&R&oQFoGY>DnDn4)HEWZY((oG>nXXnFM[KnZ4o^oJAnVoKL3oXoKFPn7RR-'nB4&n^oJnRoLB]IoPoHnTnYmnnRnPPYZnWnYoaoGnEAn9']S6'obJKnJBOoAoWnA" end, function() return "+ojn5oLnXm~-nSo^nD3oLn_o_nOoO7oBoHnS)*oK2Oo_OoAm[oLor1oHnGoJTSFIoZ_0nRo]]oMY//otn,oN#m~68[n?7obnDohnUom.oLGnZ44oKJGoKJSm8oZoU3oDnNoZoBoD_3oW>+nJoboIoNZ(nZosnCoSn]m~3&Ln<4o]nUobnXo_-RQ40@oS@IoNRZmIoUo_nMoDnLod^oE%<oFoG:nJo[KoAoC3-oQn6oUnTn&>nGo[n74oVnTom$od,oVHn],CoCOCoPKIm<oKo^$YnFo^oEoLnW/oVoCAnOoLUZoB4:oJn&o]'n)%nUoNn81oNnVosnJoM1oT[$))oN0LoS]Hm=oKoi/PnGoSQZnU1ogoQUnToRoEoAoB<3oWn-o]n[n)2nPoQn;nWoVnIopnRoL*o^Hn<,7oR<ToK[Em<oQov1FnFoUMoInYMoMoR5n_oHRoIL;" end, function() return "7opn8oKnOn,n^nPoRn=nHod-oqn4oW-oWoU9,nWoY+LodN8m=oYod#@nJoUXoJn^6oPoN3*o[oUoIoB-(ogn$olnSn(G&oEn7FoE+oZnHoS7oU6nXn]4oa-n`A^6lXoSo}n]EnIo[8oJ-KoNoW4nPoT]oWO7'oTnBoDnWn',#oLn:$]nZojn`ohAoXoEn_.$Y9GoNK]mESo~4oIn;oJoLT-Lo[oN)nQoLUQ]$nVojn6od$my7<Fn<*oNnIoonFot$oEMnM.nFoQ/Coa>UmUoNoj9oOn>op=oT7ZoPT#nSoXo]?oU+*obn5]nHm{#n>oKn>#oSnAom&o^n`oPNn^(2^nV@oEEUmUoDoR#]n;IoBoF;KocoG+nNoW[XTn[*o^n<oUn^n%4nNoEn4-oNnBoqn_od=oX4%#n]oF6@oXB=lvoUoj1Wn9ocWoR;n_oWoCn_nRoLoF+oK0" end, function() return "/o_n%oE2n&nMn?oEn6$o_nAoqnUo_CoUC6$n^oP4GoWNAl~oUoh-An=oMX_B/ojoF;nUoKTXoG()oanFoX3n'1nUoGn5nNoGn1osnMoaBoT/nP*nUoR'IoKoB6m/o`orn[Kn<o[MoFB;oIoN*n]oEoCR^2(olnDoR'n$*nDWn4nJolnTopn9o]Co`E@0)oWnZEoZ;/m)oOounSCnAo_oF_B>oUoM)&oPoDoNV-/oen4oi-n#4nMoLn0$]nMomn4odNoVA.(%o^$nXKT/m(oPo}nK2nCoU?oL>@o]oJ=nWoJoDoD]:)oQnKoJnPn'7#oan?/Tn<ocnCohJRoGnO/$oKD;oPMVmNXoqnRoIn@IR_R-oIZ6nWoY[oKoCn`n_odnQoVnZmx8n[Yn;%^m~oln>ow3oHTnI9nTRT9oZJGmDoKo]#oKnAoFRoG:=oAVn`nCoKoD^_nU" end, function() return "%oi#oPnSmyn_nQYn>#oInHoonHoiKGN(('oX2H_PGmAo^oan?_n=WoFoE?GoLoJ3nQoUoBT^).oW$oh&n'>%oSn/+oBn=o{nJopYoJ*n],nNI19oUM8lvo[ob*]n9oOoJoK9nSoLoB;nMP^QoKnZ.oYnAoH#m|nD)o^n4&oInBotnGoa]YC5,nSoD5Ao]I6m3oeoa1FnAoJXTA4oYoE5nMoLIZoO$)oinIoI)n&'n[oUn=n^[n/ownIov[oH5&*nWU0AoVU*m:o[oenWLnDoKYoC??oHoK7nU^YoJoA1)ohnIS/n&*nOoQn3n_oWn+opn'oWoFoCCC12oSn]Ao[On_m.oQoenN9nNoMVoFE<oLoS.n]oEVoRoN+3ofn;oT+m~2n_oOn/-Xn:onn(ohoLoF86--oJ#n_H]%m=oRonn8=nEoGIoLBAoRoOJnU[VoZoM;" end, function() return "-obnDXnJn'4*oNn<n`oRnOodnZoaQDMnH1*B);_REmEoao]&oVnAnJ^^>$oVW9nOoPoGo]oOn^n]oMnNoInVn/0+Pn<5oTn+ocn&o~HANnH3nZSJCoCF0m;ocoL2oZnCM]oM1#ZYn_nLoZ^oLoM&)oanOUn>mtn[$oXn;&oin,odnDo_LNDnV,n_D5@oW6,m^oYo_n(oCn?*oBoA;6oP[6nIoKOoXoNnT/o_nSoPnOms%n^oAnD0o_nPohn;onoKI,9n])Z:EoSLnXm6ogo]nRoFnEFoAoI=nFWoP&nNX[_o[nW/obn?X#n#nK9oRn=4oYn9otn.o^oFoE<>#nOT;AoTJ$m6oVoP5InJ[M[C)oToC.nOoYQojoO&%oWnOoDn^n#%$oPn<&[m|ovn%oWoES84,nAoDnRFoHoEnXm?ofoKnMEnHQKoJ=:oEoi1nVoBoAoFoU#" end, function() return ",ofn<X&m|n`n[oFn63oan^ormuoboBYDA.+PnWJoLTnLm:[oTn_AnJoAQoJ;AoNoS2nYoMoAoVo[*/o[n3oL'n#'nYoIn14oEnLoyn2o_oKUA).4oA*AL[nEm@o_o[nRCnCPEoK<:oHoXJnWoNoGoXoL7*p+n5Tn;m~.*oAn7$oMn`oenUoOTSUn]3nQJ5E_oA9m@oUoCnXoYn:5MoL3n[o_N9nLoZoToI_n]&oqnHYnOm}-.oKn62oanWo]nIobVEEnB9nV-86oR>.m)obNnRoSn@>UoG0-oP[nUnKodoHoBoGnOnYo`n@oCn6m~nZ+oBn2<o_n:oPnQocOKK#7nV?%?[=nYmzogoE5oJnE=oBoQ8n_[W*nLoboJ][nRnUoWnHZnHn&$1oKn@;oWnPomn=ogoAoGE%+n`B2DoPSn]m:o[U1UnEYoBoRAnAoAoK'nLoANoBoS#" end, function() return "%oRn.oKnRn#nH1o]nC6oLnVownB]oLR>>*nHS9FoHUnVm5oTQ#@nHZLoA3*oWoH(nPo]UoEoKnU#oTn4oE$n&+'oNn:7ZnPo{n5oWoG[86/n[Rn^LoE_nOmboL[n]CnJXBoL:8oUoa+nYoMoDoIoA1&oUn?oAn[n**nMoAn:+oW&p'n1oNoMSJE.n_KnZT^UnImCoOSn^DnLoJPoM=BoYoSn_$oZoHoNoO(n_oWn,oJ*n#-*oOn/6oHn_p$n?oXoCoL@n_03Z'UHUn@m0oJoFnZEnAGBoI2>oEoO8nWofoHoDoD/nZp1n9VnOn'2nR_n8n[oc&oc-oF]oEY(7/]2>oBoN'm-EoX/o]nC.@oL,'oLoG&nJoXoVoBoP$n`pCn2^$m|45oEn4<oY5obnIoV[UZnF7*E?EoCR-m2oNZ&o_nFZSoQ&(oS_nJnIonoPoBRnT" end, function() return "nFobn@oFnKn($nZo^n34oj/o[nYoaSZMn]2'E(CY8n]mXo[LnToCnIHToD4n`oToO@nBoXoQWoF$n[oLn>ocnXn&-nY[n6GoZ6oknHoWoG[Fn^,0M5H[]nQm/oLK+XnIUoAoM6n@oGoA$nIoWoDNoJnX%oEn(Sn_n%nX3oJn6AoX+ornIoKoOoMJ**nYJ3IoPUnKm,oB_n`OnI_JoC5+oX[nZnSog]oGoM(nRUn<oNn^n%*n`^n;=oCn_o{nRoVoCoBOn`$n]_-KoJWnHm6oHQnYRnLoCEoS7/oZoj0nSoGoQoDX)n^oVn3oR2n$.nPoBn+:okn`o~n@opoFoGU.1:T%_ANnCm7.oKnLMnFoA?Z51oXoKn]nUoUoQoRoQ-(oTn>oB.m|+-oDn/:oVn`p(nOoKoNoIEnX5n_]1oERSn7m9oGoOnUJn?UFoK/)oEoI<nSocoToZoM0" end, function() return ")p1n4XnLmz,n]oCn<n]oPnVofnIoF^ZI$44oA<IoAoZn[m0oMocnRoVn@>HoS'1oKX?nMoJo`oV[6%p+n2Y$n)86oCn-5oX3obn8oZ_UBnH()F6E_ZnPm=oIoZnQo]n@RNoS)4OoJ%nKonoLoOoB'nSomnBoKn]n'/nXoYn$3ol)oXn>ob[]GnW:n`[%DWNnQmoo^oAnVoGnELWoC6;oIoD9nFoNoGWoG)nRo[nHoQnZn,5n]oSn,9o[)oVnEoUoPoEG$@3L/CoB_nImgoY_nZXnDZUoO6nWoJoB0nEo]YYoB0&oWn,Zn^n%nV'oGn1:oMnVocnFoKoKoHG(.nZO7JoHZnEm?oJ^nNPnDoCPQ69odoB7nKodWoBoM(nUoVn?oC-n#.nWZn,?oCnVoonJo^oBoEF'4&[/KoRZnCmQoC^nWQnQoFGoF77o[oe<nQoIoIoR^*" end, function() return "*o]nDoD$n$#nKoIn*Eoln_oqnBo^oQLE&3:Q,oFLoAnDm<ZoNn`NnAoBJ_7>oMoO)nVoUoMo^oK#-o`nHoCnVn$)(oRn&9oPn`oon@oToQoE9nTA;])oAURn9mKLoUnIJn>OAN+BXoC?nVogoTo`oPn`nVovn:Un<n1nZnKoGn5(oWnVotnQoFXGAn^,?W4KoCoUn^lS_o]n@oGnFEGoS+5oJ_AnJoDoQoPoO1)p%n+^+n36&Qn36oPn`o`n(oVWU@nAnZ.K=H^Xn`m;oKo_nCocnSNHoQ+=oEoGn^nFoioToU[nZnLoinM]nOmr)1oXn03oj-o_nHo]oL^Bn]nQ%R)M[InKmAoYoInAoKnWTQoX7.oBoIBnKoSoAToL*nLoanNoOnNm|.nYoJn,<o[n^oTnMo^oJoCTnY$/U+J[oAnKm+o[oCnJWnPYSoK;$oM^,nKoOWoDoE-" end, function() return "%oXn.oG&n*n_n`oFn/>oGnYocnFoPoJoK6n_n]$V7NoMYnKm0oDoDn5RnNWO]::oZoE7nNoe[oCoJ(nRo^n<oFn]n$(nVTn,CoC#oinPoWoB_Dn]0&[4NoHXnImG_oAn;TnR_BoJ=4o]of<nN_oEoVoB)n_oknBoDn^n(*nR_n/:op$oln;ocoBRNn^*3Q+^PUnHm@VoPn2NnMoADW4?oJoKn^nNoYoKo[oSn]n^ohn?oBnWn&n_,oHn-=oNn`ojnFoJoCoA7nN$<S/oH[_nDm/oMoTn5NnHSKoI/8RoF;nNo^oPoYoHn`nVovmoorn4lRnSmppBmXn=oYm?pen8oO2oJAnKl+nIoUn>oCp'UpGn[ofpKnBp&mDnUYoUoEoCp*oEn]nJoTofp%oinRnJpOmgoVn=k7An.ojmWnVomn*p_mrpCoDoJWn2,n=oSn]oJokFp6Pp3pDn+p#mioiodoEYQofoHnPnRo^oboSo`nS" end, function() return "n[p3m;]n0l%@mrormcn:osn/phn'oqAozZnNn`nPoSnP@otoUp>IoupWn,oZmOZXBoDQoko]nEn=oioaoRp*n8nWpLmXo`n?ke8n*oFmZnTo`mvpdmxoyRom1m}#n@oi?Tom[p25p/pOn:o]m=odNoBoC7oQoxn.n5oNoZoGoynVn`pGmRoan>kq#m_obmVnOo~msphn5os;oaMn,nTn?oTnV_onWp.4p1pDnDoKmHo[IQoCPohovnFn-o`o^okoXnAnQo}mb^n=l.9mroamXnLo_mhpkn%o{_oo0n@%n5od6^ohOo~>p/pKn*oNmeox=oIoJOoLo}n$n8odokokoVnPnXp;mgoTn9ks*mloMmV#o{nJplmkow8owQnSnNn2oSn]oPobUou9p;p6nBoFmLo}GoboEYoZocn5n/oMp%p%oEn)nQpCmhoxn/kt,n.orm`n><n$pymbofKog1nCkimwojn[oGo_o]oM%p2p>n<oFmSotJodoCTHotn*n'oRp0^oVnT" end, function() return "3p)n2oyn8lcnPmwp7m]mroom>pWmio{oDoa?mynSnQo];Zo}4pJ@o_p<n/p)mUOoGDnFn^oioPn^nBohoPJo{n`&odmcounCl>,n/odmSnAp<mOpWn;ov;oboAmx'n2ogn@ZozFp>?p%p@mwolmWo}oGoNoDn?oop'nQn5oCoeoBoWnU*p=mMoin.kdCn$o[mLnFopn-pUmcovKocoGmjn`nBoonSoAokHp?KoqpV,p#mcoYoJXoIAohoinSn5oroQoRou'n^pBm`oZn>ka6m{oymTn[p&n9pJn@o|4owAn>7nHoc+So|Pp-nZp&pWnGoemZoaVToQ:oNoen=n4oUoEo]o`n@n^p2mWo_n>l23mxoLmN%orn8pfmro}DokYn1:nLou1WolToy6p0p9n`o_mgouG]oGDoZp$nAn&oeoM[oRnZ(p;m_oPnHkg<m~odmPnVp'mlpOn0oz;ozoAn-8n>o]n[ZogPofLp'pFnRoTmgoWJO^Oo_ownCn/ohoSotoHn4" end, function() return "nOp$m]ocn1lP6n%oImTnIormtp]mlo{=obVn2nLn0p(nToBo_8]nYp-pBnQoEmdojIoUPUoNopn$n0ocofo]]nF*p&mZobn4l{:m{oemPn@osn%pfm`p&Tp%^nLnTnQopnRQoADO*o}pPnOoJmdoWOPTTohoknPn4oboLolYn?(ogn&oym|k8nKn'p*mpnPormmpXmgopNo[oBmy&nLoLnPLopEpC9p3o`n#p@mh9oDIoB=ouoin^mwomo^ojohn7n]p@mronn)l(3n9ormKnGolmzpjmsp0CoQNn.*n8or+[olMp=.onp.n8p#mE_^oCMGoeoUnIn0oyoL]o~nJnGp/m_obn5kF*mxp&m[nRp$mzpMn*p5n:ot3n>-n8o^/RogDp/n`p/pCl`osmdCPPoK%oOo`n@m}oNZorodn(nTpNmhodn.k09n6oXmIn^onmmpWm[p/NoeNn-;n&od$MofWp'=p'p@n6osmTo`[J_n_oMonn@n$o^oJoVodnW" end, function() return "n^opmUoXn6m'4mhogmQ+oomgp^n&ox6ovXn9BnAofnUYolIooKp,pJn<oVmHoOYoDoBUoiozn>m}oW^oPoZm}n_p9m`o_n&l}>n(oRmPnUormkpam{p(KocQn,=n-ot&oGoloAoW=o|pCm|oRmio]DoPYGoXown7mxoaoHoPoWnUn_p)msoTn3mR5mvo`mNnRp+mvpamvogoCoroOn/+nOohnUoFog+_)o|pDn2oPmloQNXMKokoon?n0oVoMor_n1nPoqmVocn*m>9n#oimTn]oYmipNmfp*oFoXUn4nRnCovnZKo^MGn^p3pLn'oGmzo[<o]NLoXp1nEn5oUoZonoXnS,pUn)oin%m),n.ormV.oun5pBmso}oKoKTm},nCoq&YoaTp/>osp)mqp:mlWVW]6oUo`n:n*oxoPoaolnHnBp:mzown*lt'n)p(mRn`p-m=pTmsp7YohQn$<n:oW'Soj8p0,o{ocnDp)mdQToERIo`oYn=mzo_oDo|obn(" end, function() return "nKp;myo_n-l'2n&ormH&osmppTmrp4oAoN2n:Cn/oi5_oqJp)5owp*mxoxmjoBP[SJoUomnKmmoyoFo[osnCnQp7mqoan-la)mvoymZ(p'mspQn(p*Wos(nC:nFoSnKSohGowAp'pGn1oem|HoCoTZFoTokn9mxo[oDosoVn#nXp6mloHn$lk>n.oZmS/opmwpTmvo{oIofMn7>msopn`TogTohCp,pBn%ofmwoSXoFPDobovn9n$odoNoSownHnYp&mloLn+mI.mqoimRn`oymypTm}p(oIofYnC?nAoTnUoJog]oR=p5p7mzoXmkoFMoSS?oXp)nFn(oVoOoso^n1nXozmYoOmumC/m|obmWnOp*n(pkmooyoHoMRn6+n8ot&oOopV[Ioqp4maoGmmoPOoRL;oop1n1n/o[oRo`ojnK7oWmZojn2lt/mpodmTnGp.mvpemnp+oEomSn3nVnGo^n[ZoKKH.ohpEn1oImfoNB^PMocoknKn.oeo]p$oYn2" end, function() return "3p`moofmtl~-n3p+m^nZp2n$pQn+oooLoUWm}/nAoPnMoBooSp'Aoroon4p5m^EMoAMCofo`n:n#ofoTp&ocn6n]pAm~oim}m).n@okmJnQp.mvpYmlp;oiTHm~Cn<og,ZoaGot?p(obn+p3m[XRoUFFoao`n:n1oooKolosnMn^p<mzofn%m=nZn1oymJnZp?mlpFn.p&oXofPn/;nAoMnSoBohForGosoin$ormqRToIJAodoknDmpoeoGp$oXn-nSp;m}oOmmls2n,ozmMnZozmapLmhp'oZoO:n38n*od,^oiQo^Ep&p)n(okn'oEQoMCBofoon9mqop]oaoznFnXozmno]m{mJn`m}onmX$p,mzpIn$ovoWoo<nJ;n@oAnO_odXoYHo}p*mfodmoQ]oZE?o]oxnLmpo[_ozoen(nZp+maoQm}m<1n%o^mOnYo|n4pTmzp+o^oV;nC7n5oh#oEogoGZLp%p,mvo^meoJLoZG=oaoxnMn'o^oEoYownG" end, function() return "n`ojmgodn2m@+mwoimWnVp*n9pan#p&oSojQn6;n>oRn_oQocF^Oo}p'n%oTmioND_MCovovn<n0oioSozoZn+n]odmUoTn'mA,msoYm^nPp'm|p_n-ouo_oJTn,nJn=olnZoLo_oA:Np'p=n+oXmV[<omN<oap/nCn;oloVorolnN6pZn$obmrlz=n1oamYn>p7n9pTmxo{onoHNn,$n>ovnV_oboGot?onokn'p8mfUMoI:HoRornBn2ocoGopovnK*pNmyodn3m/8n7p,mZnXp.n)pKn&p+o]oo^mt*n=oSnTYoboIog;okomn5p+mgoJOoVDFoaoon:mnoxoHowobn;nZp>n$o^n'mH'n*p%mWnQp-mwpEm{p%oooMQn+6n8oknXoDobXo[Ho|osmhoxmvXQoSB8oionnDmvosoKofoknOnZp3mqoqm{mR-n'p$man[p.mspKn+ozoqodKn6:nKoKnRoIof_oULomommsoqmzZSoF@BokotnFmxoloDoqo]n*" end, function() return "n[p(mooan(mP-mxonmR&p(mkpJm{ozosoUHn9,n.o`'_obZoKHp$oxm]otmxoGOoUC<oxoqnCn$opoQo_ornOn`oxmboZn,mL%m}ommWnYp*m|pQn9ozoeouPn3(n@oB%oNohoA[Qp$p%mioamoTQoQG8ototnOmzoboHorofn1%p%mdo[n-mH/mno`mVnUp0n1pHn/p&ocoLWn+*n9oan]oNog]TForp2m]o[muoPNoXB<opp'n8n&ohoPomosnO%ommhoen=mV,mnodmUnHp>mvp^n6p*oMo_RmunUnAo`n^oToVOQ<o^p4n*oUm`oFEXJDorovnBn+oboQo|obn7/pbm|obmilw$m}o~mZmup6n8pCn)opoloZNn)lnnAoRnPoFohoboh1odo{mzp$mVKBoP6Lo`orn_mioaoPp4onnE6pGmpodn,ls=n:oym_nCp'm~p=mzomovZEm{nUn?o`nToJoaoJo[Gooojmip-mm^Hoa>AoRovnAmqp.oFojotnS" end, function() return "$p9m{o[n/m9'n1o}mg'p9m|p?n&p#onoePn(&n@oPnMoFoY[oEHoyokmfo}n%oBXo]B:onolnPmyor_oqo]nNnVo~mxogn$mC,m~oym`n^p%mqpHn2o~oxoZQn04n5obnYoJoh^oIVosokmYown&oLPobAOopoqnAm~oxoAo]oqnR(oymvoin'm2,n$o{men^p/mypCn&ovovoeDn.4n>oMnSoKocoAoGPonormYonn#_VoT@9p#ornOm{ocoLoro`n:*p'mhojn)mI+mqocmX(oxmopHn3p4oioPKn,n`n<oY&oGoc_]Qoio{mkogmtoELoeB;oqosnQmyozoIobo{nF'ommooUn*m0&mnobm^nYp4mdp?n1ozoaokWn&KnGoD$oVof]OoBoeo}mfocms_Uo]HBouoln@n#o]oJo~osn4-p&mnoSmwmEn`moohmenPoxm~pWn)p*oeoL@mo6n@obnVoKooU;ToupAmdobmXoENoNCFoho{n=n,o_oYodo}nH" end, function() return "nVq%mzotm|m=&mmo{m[n.o_m~pFmzojoMQ2m|lInFoonFoAoaoXoc3o^p&mup(mOM5ocBIo`oNnLn)oLoSoyo`nT1phmmogmrm.4n8o|mUnLolmvp_n%p$owofEmtn_nNoN#o`o_oB_Bo[orm{p/mcoKPoe<oCocoPnEmwosoUp#oan8'p*mwo]n/mU(n6p(mhnIp1mopQn5p&p&oLBn1nRn?odnZoIo]oEL@otommWp'mu_LoZFHohoynHmzopoLoloonYn]p$m|ogmym?,n,o{mm)p,m`p:n6p#ouogNm}1nFoWnRoHoZoBVKokoun+ovmxoAPoVDUoqojnFn%osoIojoknE-ormuobn%m87mxodmZnZovm~p;n1orp%oLCn.An5obnT^oi^oAOojoxmYoimroBLoM>?ovolnGn#osoLonoknG)oimvohmum:n`muo{m_*ozmopGn3ozoko[Nn-,nIoPnToMo]]oEToeommeoqm~oHLo_HEo}osnVmwoaoPo~o[n7" end, function() return "nYp)mno[mxmK%mkogm^nTp+mzpLn1p)ouYRmvFn>o]n_oPoT^K_oTo}mVodn(oCGoL<HowomnFm{oroYomovn>nVoymkoTm|mP#mtojmin[opn2pUn/o}oRo|Wmpn5nNoSnVoEo]oB?DoYp6mpo^ml[MoDHNoWoYnNn(oaoNo|oxn0AoVp.A6m6n(lTnVoKn.mJocoQ^n_3p2lZpGoXm8_&nXn:nMoQ_n+oa$nEoForou*TpioVoHoTmqnAp'manInVojog.nFTm1-E,]M;o]oXo_n;I;l}o]o]mq@nJ/LoJ=OMoJoz.oCmTo`VnB3N=7<mkoaoN&oHoy,nKm_KmDoHoF9[[+ZogoGn7o_?nLo_o`n,oUoAFDopnFOIoppS4oJ'G.)oeo^G6n'nBoQnDnYWoEnH-nBAm-oqWoSoCo`oAmhoH=n+C3m_@oKmzB-7]owJA?oWp7n$oRn]oj%Np]Y3Slo>WnCnXoB" end, function() return "oGn9524mSoKJp,ToBnZJo[<?/9:oKoLLoq-GKW8DQW_n`oG$S-JoVoD@0n4LobC9<oR1;#nRmooTUTVQJ(oEp4nC[oUnB<oYoVIBGn8A8AnMoXol0oJ7S30o`UGnWm-@oN(_Jo]n`n=4&md$oKGRZ[+oLoun[n>BP[oWoDoFoYCoC.n6J0LoUnJoDnYK>GWZOn0n:]^AVnX.n]nK-6m.C]KSoZoLlbnDoynIn^,o]_oMoxou6&oVoJn^^1oM4nFoAmvnORoEn<oOXmjmaoELmgn@n]okoIoInD*m,m]D?oBmj@oD_oR/2oBpBo|ogl^p+nAn#7R5oBoh_SoZWnY58nN*nOoe^nAmWOoenQoKoGoZ'oOGm1%oQE[-n]^oPnSm^oHm{mLoRoan^oNnC:WR5CoZoQodnWoEllM[o^,/DoBJmooLoDnG;" end, function() return "oA@5R6mKoBQUVHoFocoK]msoFW+oIo_/o|n>QoFoLoENoooYoinXoD,A7oAovV8n[mz5ogmqmyoNoOnNH0NmdoU:oQZoPoN:]CmvIoE;o`oZ/oHnT9Vo^?FoYoLo|HoJ1oU3LoZoK8/n64od&nGKoAn[oG=EmsoUJoYLSoF^oU+HKH,nXo]ofoFCKHoIn^CoPo_oj?oFA7+W@Gn`;mnPoL:P^oYnHoFn_-mloMFZQ[FAoLocnSOoH+)oURA*JYoJ>IZZoO$^'/'9oO787n,_JPoM$Z&oIn)nXmb^ISQ]LA]oCn%3oF6=oToVB=GXH/HO]Z9oB+A8FoC$:n]n9^IXoLQKnU&K%m-%ZTMoPVn3Nos#'CK_oRU5oR98In`NFTUn][mI*4(HWJn??UJKoKn^" end, function() return "oNPZV9mZ-nTLoGnUSXoNLn>.9oLopodXonnG7RnXQGoZoORnDZ8>JoDW?oSof3+oPEnZLBIoFZWnGnOZoLZ@RoXoNn;nE_EGSo^o|pV_DOZ^Jouol4m|^CYToJUXQoTKn)oF;n/oiJ]ogBOn?N&TBYMoUoVQnFoFVoYXob_o['@oLoANPorohol9VD6KQobULoanL3oYJ.-+nYoC6L%om?oNBVoC]oF6nH9oH)oDo_AoUoUHNoKWHoeo_o_oEZ/^,oUo^oFFoM%Boc73_oI8o^$LnWoE3oOOV=oEoK30HoLO@oVOoBLDoDoX(HoIoWoJBXF<+UogC<A,oEoV+O=Q#oLnP3n0oY[oZRXD'oIoDnW]oH(:oRoDE=NSoF;L[[oP<]2G,?oS6636oETZoSO" end, function() return "oBnMVnO%mqIWoK]X2nBoBSnQZNn_oQoLX6-SoF[.HoFHo`)_07@;oG>>nVBoBQZoS3ZnTL$nYmsD5ZNoM:nEEoPn`JM'FoPO-oC23=nLEMN^#Yn_nS9.oI^G>LPoHoDoG65o[NDLFMIPNn^JnO]SNSM'PoQ[oOojnY(n]W=PoRDn&N=oBQUoF@oFoFoKPoK34oBOo_oU]oE08HPD2K%oRM:TD<oNoSoAocoC0R:FFoKo]Sm_KXoML_oNFFoV94o`,O)*Bok=X9oA616TKPoS^MMOLoLoN5oZop<_P:GoTo`oGWDELIoWoLoCQoa#DomUJoD3Do`4V;oK=[B^N<XoF8RoKFoXoKn^o[oT=QoF6=oPo]oIYPBXKoLoWRMoIFCoiVG3" end, function() return "DHofMH:oNGoGL[I?oIE:]XAoCoGHoITFoEoJ5?]oP>=NF<<EoTA7EQoNo[NoF^O0oJ;35]]_RYKAoHI$WoA>oFoFoEYCN_oC<HUEoJ7PIB@/]?3OSoBo^JS@M%TO3nVoCoI_U]6%oCUHoFU/oKoFNQ<N]R#KMAoF/Y2C36R8L%VYoIIoQHXn][$nSnF<oPoLRoAHn>R3JOU?oFoDoKJGFV=nZF<GoW.Vn]nP:.KRUCoFToDIZ:>oIP]SL<oRoGL<On8[_XS41L^JMoEnY;nHF=?MO)F4TH1+K1QoDoAoB_C?.Y_SXC-^Z?=_)]RZR/9I[oDSoAn_N.7AFXInT???P7B>ETXSoFPoAJ" end, function() return "<]oW@[G<UN;SX?W@oDSN>][;S^-VO:FIToC.@IMWKPA5ZMXo`UV14OoNHPG]UH@SJCOoBX^TIoVWCNX3SW&5>ToG?IB@EOYUSNGVomXoBIJBoAEE?UoFoGJToCDToCWZKHoQY=oGP5<WnV=COKnPI>;<G^KHTUoHofSoCHF1_BI8oFoS[JoA=I^:9WVAoHZNoHHJ_Y3JF@Z3P:D6AT>DBRoHoOLoHSI0V<.:FoD[HYInVYARXYJoG^RKNJBQ5>-H_.L6=/4G@TSYN_YXKNn_oAF.8@o]WBoC'nGX6NoA.A^oCoAI/QHR,H?Xos0Mn^<=)5SQRXMRPoCO" end, function() return "Go[F9NT(oHWE7Z-QXGE40RFKOJ.JnZ9C*O@G6C=MnY(J@G^oF2GL8HoFFIUQ+oDL<@^NPNFL=+AIEQCn`E@5:AD@*7CGPn]7G:NXRJYBC8]SITO9oM?<HESOQZJ<=WIJL5*NJn_898E-9;DJ(1HHCUZoPRSD;BoBGNHCoJ=EOPDTGoAVQ]oFQOMD1MMnSA><W9D6HA/LGMH_]oZoGM;K@MJBCKVYJMS_NXYT62XR@PX>MA);8=C3F+;@IPIA<ZoIoi>oSLQ0JP<BIUWKUMRSRGRLDoBNJJQDDNn_<<@U6F9?/6CAB2XQoOFO@" end, function() return "J.[>:CCJMHJ2PYQDZG8YTYV<OMV-L7HoI1I2E/':?L@_SMIoBMSBJ;B?.X<J@E7[MFVL:GWKUOM:UnV?:XoHCI021&1CRI^C.JPGPoWF:RoB/BXG>Y5CoI?FE.@A>OG5A%<V8K7N1LDDn`0PECoFoEnJNJMQoN<I[_3OL9DoAFB[8B<+6EOP@2Q9;P,=)61:BInZ/KIF[HnVFVGWRLLUZ1O6?FSRNTFKB7@G<H:2GG,G28997?HJ&0OC?oAX=VHKLBSQMR9TAGL?oAJXOSI:KFCL88L:n`?27ZA=<CB)YFIAoCSoADYJ" end, function() return "^D^[CHESBNEYoCL_QQB6@JOGK:B1689-=9>>B97FG?@oBWoHMHFV7LN;GKPNIJIVNoHJM<45MLCEPCG-E;EK;DAC81:AA;ZU<;^MM1XLJP:G;>?H:SoC6CL//N[GNLKG)N5>oA@?FK'(';V7_4(@THP?XVSOHA6E>>MV[LL@nY8IR?AP:T0T2SoK9IL:.+1JX<[+nPRRJoBoEK@NoI>?EF8oA?:oI@WH15L:N=8B(5V4T;Z->B@,5FUT]oKn7IUUT_LWToG;1B@@W6HoNBOK,@H<U?6H45oD?J#G%AFQ+5NJN]RnFKTP" end, function() return "VOJXToB>OE?DJVMoCALI0A;=PB5M2$L09<E)@J@+7LNI^L)AVIQ=oCYWR>G:JAXSHoGF[QI:L>M:9I2nTE=*GI<;LK3VKPI_DnZBSUoJ8WVOQTMGJTYZHoBIT>*9NGU?8InY,En_,*D<A?B<>MSP]R7EZQT>^XGUAK>I4RGJoLCTK:<^EPJE@=2V58<C7HD63=HE9[B3APMZNoAWGNCQ8P:W4WoHJIL9.NIP<MK70oL,L>C9GK64:QU?YGnQ@]RoDOoPXRGEF$B%oN7YoASOG+3BGA>D0J2N>RoW?5L;/8,WTMW2nGWKO" end}
	local F = {}
	for g = 1, #T do
		D, pos = T[g](), 1
		for f = g * 6 - 6, g * 6 - 1 do local t = create(16, V0) for i = 1, 16 do t[i] = vec() end F[f] = t end
		rest()
	end
	D, pos = "p-LofFSn,oBTFnJ]n`-ovoYn`o~oVATo|Ko[O*oL-n3pBPnRoAKWCOHnVoR.-oAp'2)oMoWR", 1
	for i = 1, 16 do FB[i] = vec() end
	T = {function() return "=oY>o^@[=VPPoeTFYAoG<MoOJ3oN:oJBoX:oZ?Q1oZCoP@SCoFDoO(Z>o_AVCY,G?oJ7TCoY]oE8]=WEoB=oLnXoQJP=]1oYBoDAF;D4oPFC?oX5ZBoJ?B<oNBoBDYBoPAoJDoU2Nn@oK<MAPEoTnSSN]GoR>oOGPBHUJ>GAoU>N=o[ZPCC@Y>IXoIBMKNEo]%LJPFoT<oNEoBoFoL6oODHQoO>oYAXGYOQ;oDBWMFB^CEE_?M" end, function() return "DV>oFCY=oYHoKMo^FKDL>OIoC8oX9oCCoX;o_AoP=P=oF<oTEBDoZ.oCCoU>HDE2oL>Z7N@oR^oS=oA;oABN<oK/CCoI<R6oBGoFD_;F:OEHDoF:ZDoE=[>DFoK=oUCV>_DT9N4]<S>MCoU9MIoOHoG=o^FB?o^EHDREC=oD=RTV>QCoQ=oSRICoFKTM]n`ADoXHC?oIFZRU>HEoDLoW;F=oOFo^HH<oH>DGoUAGDoMCo^;C" end, function() return "FoV>o^E[>WFoQC^GoJET=oQEF:^;ZCE<oQDT<o^:oK:o]E]EY4LEoV<oEFT5oP<M9oD9T>A=oC:oQBH:K:M?oK;N8oOK_F]:R;oLFJE[;UFoZ<oJ=^HI;BBoZ<XCoQ:oO>oW:oR=DDC=oCHGGJ>oJEB=]E]FoSGE=B<o]NoC<oDE_;oJNoMEoVHoJTWCEEDIO?oCIRFoXBGFoTIoX7D<SGoSFoO;oG=NFoN?o[EoFDoG9W" end, function() return "GoK?[FU=MEoAAoOHIFM<oSCH;oD<CBoN>CE_<U:W9oWEoMEoD@oRFV:oOGoG7oO;H;P4oH?oG<o_:oRBK7oY=oF=oF:S:oOLPGoG:o[;oGFoMDoY;^IoG;oO<_HY:XBZ;oKDoN<D@oE:]<LDoW>oVFoPFoJ?CCoN<PFKFoHHQ<oI=CBoT<OG[:oEKoWFoXFoFUXBoMEoAHoS?oGKPDHDZGoQGoN5oP;PGPFo[;R=[F]<oAF]EoL9M" end, function() return "Go^?]GK;oIECAoPHOFoD;oWAoZ;oD;o^BoI>oPFE;oE:oB9oGEoZF]LPFoM9[HA8Q:oR;Z4oM@o_=B;oJBQ5oV?oX<M9[;oMKo_HoB;O:o]GHDE;oJKK:oZ;oNHN:XBU;AF[<_@oB:A;oQEo[?oGFoTF^?KCF;oXFoGFWHoK<N<L5W;oVHoE:NJ^GTFoHSoFAo_EQFo[?oHM_DoCFFHoMFoK5oL:MFoWG[;E>BFQ:EGEFU9oA" end, function() return "GY?TGoC:oTDoRBLGoDFoS;KAX;W<RBoJ>oXFE;oA:oC:UEoLGDBXFoO9oLGo_9oY:o[;T5oR>oM=V<oPBoR4oZ@o_;]9C<XJoPHoD;[:oSFo_C_<NLE:oK;VGoC:o_B^:oEGR<oT?oV:Y;oHFoR@IFo[Eo_?KCA;o^FoCF_GoV<O;VA];oSH[:TILGLFoJPW@UDoWEY?JNoU@MFoYIKEoQ6oT:BFoKGY;R>oCEoC8oRGSFoO:Q" end, function() return "FF?RG]:oLDRBo[FoPFoZ;QAoL:oF<oICH>oZFA<I:O;LDoMGYAoGFA:oTGoO;X;];oN7^?o_=oH=oKCoO5C?oT;G9O<oGIUGoR;oG;LF[CN<WKoV;L;oAFR<GBoK:oQGoI=oI?E;C;TFoU@HGo^EoF>oOCD<FEo_FoPFo_=A:oK@T<oCGL:oGGDFoOFNLo]BoADoDDZ>UOFBPGFIFEU8R:oGF_FoZ;o]>oIEV8oEFoSFoJ;oE" end, function() return "C_?_FoK:oWCKC]Eo^FoF<IAoY:S=_CoB?MEO=A;oQ<YCoRGA>oFDoC<]GB>oX<]<W8N>oK=oW>oEDoB6oA>oU;oK9o^=JHoBFo]<O<NEoECG<oAKoS<L<GDoW?HBoF;]G]>oS>oC;oY;oGFK@PFoEDoH>VBoT<oNEFEoQEoG=oP;HCQ=oXE];OBoREoGEoGKZ>HDHCoL=oVMoNBRFoFHRDoV9P;oXEoVEo^<oZ>^ES8oMEoWFF=H" end}
	for b = 1, 8 do
		D, pos = T[b](), 1
		local t = create(32, V0)
		for i = 1, 32 do local x = wide() local y = wide() t[i] = vnew(x, y, wide()) end
		OUT[b] = t
		rest()
	end
	D, pos = "@oWAAA^BJBoUBoZB_Ao^", 1
	for b = 1, 8 do OB[b] = wide() end
	for view = 0, 1 do for mir = 0, 1 do
		local t = create(2496, false)
		for p = 1, 12 do for r = 0, 7 do for f = 0, 7 do
			local rel = (p - 1) // 6 == view and 0 or 1
			t[p * 192 + 16 * r + f + 36] = F[rel * 384 + (p - 1) % 6 * 64 + (view == 0 and r or 7 - r) * 8 + (mir == 1 and 7 - f or f)]
		end end end
		FT[view * 2 + mir] = t
		rest()
	end end
end

local function refresh(ply, c)
	local k = PL[c * 16 + 16]
	local w = FT[c * 2 + (FILEHI[k] and 1 or 0)]
	local a = (c == 0 and ACW or ACB)[ply]
	for i = 1, 16 do a[i] = FB[i] end
	for s = 1, 32 do
		local q = PL[s]
		if q ~= 0 then
			local x = w[B[q] * 192 + q]
			for i = 1, 16 do a[i] = a[i] + x[i] end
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
			for i = 1, 16 do n[i] = p[i] end
		else
			local x, y = w[a1], w[SUB1[q]]
			if s2 == 0 then
				n[1] = p[1] + x[1] - y[1]
				n[2] = p[2] + x[2] - y[2]
				n[3] = p[3] + x[3] - y[3]
				n[4] = p[4] + x[4] - y[4]
				n[5] = p[5] + x[5] - y[5]
				n[6] = p[6] + x[6] - y[6]
				n[7] = p[7] + x[7] - y[7]
				n[8] = p[8] + x[8] - y[8]
				n[9] = p[9] + x[9] - y[9]
				n[10] = p[10] + x[10] - y[10]
				n[11] = p[11] + x[11] - y[11]
				n[12] = p[12] + x[12] - y[12]
				n[13] = p[13] + x[13] - y[13]
				n[14] = p[14] + x[14] - y[14]
				n[15] = p[15] + x[15] - y[15]
				n[16] = p[16] + x[16] - y[16]
			else
				local z = w[s2]
				local a2 = ADD2[q]
				if a2 == 0 then
					n[1] = p[1] + x[1] - y[1] - z[1]
					n[2] = p[2] + x[2] - y[2] - z[2]
					n[3] = p[3] + x[3] - y[3] - z[3]
					n[4] = p[4] + x[4] - y[4] - z[4]
					n[5] = p[5] + x[5] - y[5] - z[5]
					n[6] = p[6] + x[6] - y[6] - z[6]
					n[7] = p[7] + x[7] - y[7] - z[7]
					n[8] = p[8] + x[8] - y[8] - z[8]
					n[9] = p[9] + x[9] - y[9] - z[9]
					n[10] = p[10] + x[10] - y[10] - z[10]
					n[11] = p[11] + x[11] - y[11] - z[11]
					n[12] = p[12] + x[12] - y[12] - z[12]
					n[13] = p[13] + x[13] - y[13] - z[13]
					n[14] = p[14] + x[14] - y[14] - z[14]
					n[15] = p[15] + x[15] - y[15] - z[15]
					n[16] = p[16] + x[16] - y[16] - z[16]
				else
					local v = w[a2]
					for i = 1, 16 do n[i] = p[i] + x[i] - y[i] - z[i] + v[i] end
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
	v = clamp(a[2], zero, one) s = s + v * v * o[2]
	v = clamp(a[3], zero, one) s = s + v * v * o[3]
	v = clamp(a[4], zero, one) s = s + v * v * o[4]
	v = clamp(a[5], zero, one) s = s + v * v * o[5]
	v = clamp(a[6], zero, one) s = s + v * v * o[6]
	v = clamp(a[7], zero, one) s = s + v * v * o[7]
	v = clamp(a[8], zero, one) s = s + v * v * o[8]
	v = clamp(a[9], zero, one) s = s + v * v * o[9]
	v = clamp(a[10], zero, one) s = s + v * v * o[10]
	v = clamp(a[11], zero, one) s = s + v * v * o[11]
	v = clamp(a[12], zero, one) s = s + v * v * o[12]
	v = clamp(a[13], zero, one) s = s + v * v * o[13]
	v = clamp(a[14], zero, one) s = s + v * v * o[14]
	v = clamp(a[15], zero, one) s = s + v * v * o[15]
	v = clamp(a[16], zero, one) s = s + v * v * o[16]
	v = clamp(e[1], zero, one) s = s + v * v * o[17]
	v = clamp(e[2], zero, one) s = s + v * v * o[18]
	v = clamp(e[3], zero, one) s = s + v * v * o[19]
	v = clamp(e[4], zero, one) s = s + v * v * o[20]
	v = clamp(e[5], zero, one) s = s + v * v * o[21]
	v = clamp(e[6], zero, one) s = s + v * v * o[22]
	v = clamp(e[7], zero, one) s = s + v * v * o[23]
	v = clamp(e[8], zero, one) s = s + v * v * o[24]
	v = clamp(e[9], zero, one) s = s + v * v * o[25]
	v = clamp(e[10], zero, one) s = s + v * v * o[26]
	v = clamp(e[11], zero, one) s = s + v * v * o[27]
	v = clamp(e[12], zero, one) s = s + v * v * o[28]
	v = clamp(e[13], zero, one) s = s + v * v * o[29]
	v = clamp(e[14], zero, one) s = s + v * v * o[30]
	v = clamp(e[15], zero, one) s = s + v * v * o[31]
	v = clamp(e[16], zero, one) s = s + v * v * o[32]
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
			if depth <= 7 and ev - 80 * (improving and depth - 1 or depth) >= beta and ev < MATEIN and beta > -MATEIN then return ev end
			if depth <= 3 and ev + 220 * depth < alpha then
				local s = qs(alpha, alpha + 1, ply)
				if stop then return 0 end
				if s <= alpha then return s end
			end
			if depth >= 3 and ev >= beta and PK[ply] ~= 0 and mynp > 0 and beta > -MATEIN then
				local r = (ev - beta) // 200
				r = 3 + depth // 4 + (r > 3 and 3 or r)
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
	if ttm == 0 and depth >= 4 and excl == 0 and (pv or cut) then depth = depth - 1 end
	K1[ply + 1], K2[ply + 1] = 0, 0
	local a0, best, bm, n = alpha, -INF, 0, 0
	local L, bad, tried, nt, nbad = LIST[ply], BAD[ply], TRIED[ply], 0, 0
	local stage, idx, cnt, skipq = ttm ~= 0 and 0 or 1, 1, 0, false
	local oq, oq2 = -1, 0 -- their queens (looked up when needed)
	local lmpn = improving and 3 + depth * depth or (3 + depth * depth) // 2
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
					if go and not chk and r <= 7 and ev + 100 + 110 * r0 <= alpha then
						skipq = true
						if stage == 4 then go = false end
					end
					if go and stage == 4 and depth <= 4 and sc < -3500 * depth then skipq = true; go = false end
					if go and depth <= 7 and fl < 2 and not see(from, to, -50 * r0) then go = false end
				elseif stage == 5 and depth <= 6 and fl < 2 and not see(from, to, -90 * depth) then go = false end
			end
			if go then
				local ext = 0
				if ply > 0 and depth >= 6 and m == ttm and excl == 0 and ttd >= depth - 3 and bound ~= 3 and tts < MATEIN and tts > -MATEIN and ply < 60 then
					local sb = tts - 2 * depth
					local s = search(sb - 1, sb, (depth - 1) // 2, ply, false, cut, m)
					if stop then return 0 end
					if s < sb then
						ext = 1
						if not pv and s < sb - 20 then ext = 2 end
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
							if gives then r = r - 2 end
							if m == K1[ply] or m == K2[ply] then r = r - 1
							else
								local h = (hk[k] + ck1[k] + ck2[k]) // 7000
								r = r - (h > 2 and 2 or h < -2 and -2 or h)
							end
							if r > 0 and TYPE[B[to]] < 5 then -- a move that attacks a queen is searched deeper (queen traps)
								if oq < 0 then oq, oq2 = queens(side) end
								if oq ~= 0 and (hits(B[to], to, oq) or oq2 ~= 0 and hits(B[to], to, oq2)) then r = r - 1 end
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
								local bonus = 160 * depth
								if bonus > 1600 then bonus = 1600 end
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
