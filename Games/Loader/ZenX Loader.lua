--[[
	ZenX Studio public loader
	-------------------------------------------------------------------------------
	One loadstring for every ZenX game. Finds the game's scripts by GameId:
	  - one script  -> loads it straight away
	  - more        -> a small picker; the first entry (the main hub) loads by
	                   itself after AUTO_SECONDS unless the user hovers / clicks
	Served as plain source from For-All: Games/Loader/ZenX Loader.lua
	The jnkie script (Luraph-obfuscated) sets the For-All key gate's
	Script__Key___ and loadstrings this file, so adding a game or an extra =
	edit this table + push. No jnkie dashboard.
	This file holds NO key: the For-All builds stay gated, so their raw URLs
	(and this file run on its own) load nothing without the jnkie script.

	Skip the picker: getgenv().ZenX_Pick = "Booth Sniper" (entry name or number)
	before the loadstring.

	Game with no ZenX script (V11): a game picker lists every game in GAMES that
	has a START_PLACES entry, each with a Teleport button. queue_on_teleport
	re-runs the official loadstring after the teleport (only in that game), so
	the right hub loads there through the jnkie stub = the key gate still applies.
	  getgenv().ZenX_NoGamePicker = true      -> just the notification, no picker
	  getgenv().ZenX_TeleportSource = "<lua>" -> queue that instead of the loader
	Run without the key (no jnkie stub, e.g. the beta test line) in a supported
	game: hands over to the official line once instead of failing.
	V12 (Discord: "takes about 20-30 sec to teleport"): most of that is Roblox's
	own join + the game's load. What ZenX added on top is cut: the queued script
	starts downloading the game's main hub while the game is still loading
	(G.__ZENX_PREFETCH, run() takes it), shows a "Loading ZenX"
	toast, and a game with a script picker (PS99) loads its main hub at once
	instead of the 15 s countdown (G.__ZENX_TP_FAST, once).
	V13: a "support ZenX" donate popup (Ko-fi / Buy Me a Coffee) when a hub loads. Never in the
	way: the hub loads under it, it closes by itself if nobody touches it. At most
	once an hour per PC: the time it may show again goes in SUPPORT_FILE before
	it opens, so closing and reopening Roblox does not bring it back. "Don't show
	for a week" pushes that time 7 days out. Off while SUPPORT_URL is empty (or
	not a ko-fi.com / buymeacoffee.com page), and on executors without readfile / writefile
	(no way to keep the hour there). The link is locked against other scripts
	(see supportLinkOk / CLIPBOARD).
	V14: a small progress file, ZenX_Studio/loader_progress_<UserId>.txt: which step the
	load got to and when (loader started, download started, download done + size,
	compiled by loadstring, script called, script running = it reached its first wait,
	outdated question open, menu made, menu shown, script ready). A freeze or crash leaves it at the
	step it died on; the next run says so once and keeps that log in the file. Fixed
	step texts only: never the key, a username or an error text. No file functions =
	nothing happens.
	V17: the donate button's cup sits on a dark round badge (it was yellow on yellow).

	Entry sources:
	  jnkie  = "<hash>"   -> api.jnkie.com/.../luascripts/public/<hash>/download
	  forall = "Games/..." -> raw For-All file (key-gated build, spaces ok)
	  url    = "https://..."
	ownKey = true: the script has its own key window, leave SCRIPT_KEY alone.
	needs  = function -> false shows `hint` instead of loading.
	Game flag quiet = true: the game uploads the console (ERLC) -> no print/warn.
]]

if not game:IsLoaded() then game.Loaded:Wait() end

local G = (getgenv and getgenv()) or _G
if G.__ZENX_PUBLIC_LOADER then return end
G.__ZENX_PUBLIC_LOADER = true

local LOADER_VERSION = "V20"
local JNKIE = "https://api.jnkie.com/api/v1/luascripts/public/%s/download"
local FORALL = "https://raw.githubusercontent.com/NotMe2007/For-All/main/"
local OFFICIAL_URL = "https://jnkie.com/loaders/zenx-studios"   -- the public line (jnkie stub sets the key)
local AUTO_SECONDS = 15
local KEY_NAME = "Script__Key___"   -- the For-All gate reads getgenv()[KEY_NAME], then _G

-- V13 support popup (section above main). SUPPORT_URL = "" turns it off.
local SUPPORT_URL = "https://ko-fi.com/zenxstudio"   -- the donate page (ko-fi.com / buymeacoffee.com only), "" = off
local SUPPORT_DISCORD = "https://discord.com/invite/2H4eVzUXR8"   -- ZenX Studio (permanent invite): Copy Discord button, "" = none
local SUPPORT_EVERY = 60 * 60                 -- at most once an hour per PC
local SUPPORT_SNOOZE = 7 * 24 * 60 * 60       -- "Don't show for a week"
local SUPPORT_DELAY = 4                       -- s after the hub starts, so it opens on top of it
local SUPPORT_AUTOCLOSE = 60                  -- s, closes by itself if nobody touches it
local SUPPORT_DIR = "ZenX_Studio"
local SUPPORT_FILE = SUPPORT_DIR .. "/support_next.txt"   -- os.time() it may show again

-- V14 progress file (section above run)
local PROGRESS_ALIVE = 20                     -- s after the script was called: still here = no freeze
local PROGRESS_WATCH = 180                    -- s to look for the script's menu after the call

-- The donate link can't be swapped by another script: it is a local here (never read
-- from getgenv / shared), it must be a real ko-fi.com / buymeacoffee.com page (else no
-- popup), the box that shows it snaps back if something edits it, and Copy uses the
-- clipboard function as it was BEFORE any hub ran (a cloned copy where the executor
-- can), so a script loaded later can't replace what gets copied by hooking setclipboard.
-- Honest limit: code that runs before this file (autoexec) or a reupload of it can
-- still change anything. Only a For-All push changes the real one.
local DONATE_HOSTS = { ["ko-fi.com"] = true, ["www.ko-fi.com"] = true,
	["buymeacoffee.com"] = true, ["www.buymeacoffee.com"] = true }
local function supportLinkOk(u)
	if type(u) ~= "string" then return false end
	local host = u:match("^https://([%w%.%-]+)/[%w_%-%.]+/?$")
	return host ~= nil and DONATE_HOSTS[host] == true and not u:find("..", 1, true)
end
local function discordLinkOk(u)
	return type(u) == "string" and (u:match("^https://discord%.gg/[%w%-]+/?$")
		or u:match("^https://discord%.com/invite/[%w%-]+/?$")) ~= nil
end
local CLIPBOARD = (function()
	local f = setclipboard or toclipboard or (syn and syn.write_clipboard)
	if type(f) ~= "function" then return nil end
	if type(clonefunction) == "function" then
		local ok, c = pcall(clonefunction, f)
		if ok and type(c) == "function" then return c end
	end
	return f
end)()

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local quiet = false   -- set once the game is known

local function notify(text)
	if not quiet then warn("[ZenX] " .. text) end
	task.spawn(pcall, function()   -- SetCore can yield for seconds; never block on it
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "ZenX Studio", Text = text, Duration = 8,
		})
	end)
end

-- the booth sniper spends diamonds; with no settings it runs on its defaults
-- (huges up to 12M), so only start it once the user has set it up
local function sniperConfigured()
	if type(G.BoothSniper) == "table" then return true end
	local ok, yes = pcall(function()
		return isfile and isfile("ZenX_BoothSniper/" .. tostring(LP.UserId) .. "/config.json")
	end)
	return ok and yes == true
end
-- V18: HELLMET runs in its missions place only (never the menu, never Versus)
local function inHellmetMission() return game.PlaceId == 13943784614 end
local HELLMET_HINT = "HELLMET only works inside a mission. Start one, then run the loader again. It never loads in Versus."
local SNIPER_HINT = "Set your getgenv().BoothSniper settings first (it spends diamonds), then run the loader again."

-- GameId (universe) -> { name, { entries } [, quiet = true] }
-- forall = the key-gated For-All build (needs Script__Key___ from the jnkie stub).
-- Every main hub loads from For-All (V6, 12-04: the 12 hubs that still loaded their old
-- jnkie copy broke when those jnkie scripts were switched off). Only the booth snipers
-- stay on jnkie: their free / VIP keys are jnkie keys.
local GAMES = {
	[383310974] = { "Adopt Me!", {
		{ "Main hub", forall = "Games/Misc/Adopt Me.lua" },
	} },
	[6682487255] = { "Anime Card Clash", {
		{ "Main hub", forall = "Games/Misc/Anime Card Clash.lua" },
	} },
	[10774333764] = { "Anime Nexus RNG", {
		{ "Main hub", forall = "Games/Misc/Anime Nexus RNG.lua" },
	} },
	[6409513651] = { "Anime Warriors III", {
		{ "Main hub", forall = "Games/Misc/Anime Warriors 3.lua" },
	} },
	[4658598196] = { "Attack on Titan Revolution", {
		{ "Main hub", forall = "Games/Misc/AOT.lua" },
	} },
	[2619619496] = { "BedWars", {
		{ "Vape V4 (revived)", forall = "Games/Misc/BedWars Vape.lua" },
	} },
	[601130232] = { "Bee Swarm Simulator", {
		{ "Main hub", forall = "Games/Misc/BSS.lua" },
	} },
	[4777817887] = { "Blade Ball", {
		{ "Main hub", forall = "Games/Misc/Blade Ball.lua" },
	} },
	[7848646653] = { "Break Your Bones", {
		{ "Main hub", forall = "Games/Misc/Break Your Bones.lua" },
	} },
	[9091133975] = { "Catch And Tame", {
		{ "Main hub", forall = "Games/Misc/Catch And Tame.lua" },
	} },
	[10008606756] = { "Claw Fishing", {
		{ "Main hub", forall = "Games/Misc/Claw Fishing.lua" },
	} },
	[1831550657] = { "Creatures of Sonaria", {
		{ "Main hub", forall = "Games/Misc/Creatures of Sonaria.lua" },
	} },
	[1202096104] = { "Driving Empire", {
		{ "Main hub", forall = "Games/Misc/Driving Empire.lua" },
	} },
	[903807016] = { "Emergency Response: Liberty County (ERLC)", {
		{ "Main hub", forall = "Games/Misc/ERLC.lua" },
	}, quiet = true },
	[8243724761] = { "Farm a Fish", {
		{ "Main hub", forall = "Games/FarmAFish/FarmAFish.lua" },
	} },
	[9551044479] = { "Final Swarm", {
		{ "Main hub", forall = "Games/Misc/Final Swarm.lua" },
	} },
	[5750914919] = { "Fisch", {
		{ "Main hub", forall = "Games/Misc/Fisch.lua" },
	} },
	[10673920146] = { "Gorilla Warfare (Survive a Million Monkeys)", {
		{ "Main hub", forall = "Games/Misc/Gorilla Warfare.lua" },
	} },
	[10200395747] = { "Grow a Garden 2", {
		{ "Main hub", forall = "Games/Misc/Grow a Garden 2.lua" },
	} },
	[8108508529] = { "Hatch 99 Chickens", {
		{ "Main hub", forall = "Games/Misc/Hatch 1 Million Chicken.lua" },
	} },
	[4791585001] = { "HELLMET", {
		{ "Main hub", forall = "Games/Misc/HELLMET.lua", needs = inHellmetMission, hint = HELLMET_HINT },
	} },
	[9195537400] = { "Hunt Giant Fish", {
		{ "Main hub", forall = "Games/Misc/Hunt Giant Fish.lua" },
	} },
	[10155360168] = { "Illegal Soccer", {
		{ "Main hub", forall = "Games/Misc/Illegal Soccer.lua" },
	} },
	[6760085372] = { "Jujutsu: Zero", {
		{ "Main hub", forall = "Games/Misc/Jujutsu Zero.lua" },
	} },
	[10779087032] = { "Loot Pixel Dungeons!", {
		{ "Main hub", forall = "Games/Misc/Loot Pixel Dungeons.lua" },
	} },
	[9929870476] = { "My Cafe", {
		{ "Main hub", forall = "Games/Misc/My Cafe.lua" },
	} },
	[10647180866] = { "Pay Your Debts!", {
		{ "Main hub", forall = "Games/Misc/Pay Your Debts.lua" },
	} },
	[3317771874] = { "Pet Simulator 99", {
		{ "Main hub", forall = "Games/Misc/PS99.lua" },
		{ "Booth Sniper", "trading plaza sniper, hops servers (free key)",
			jnkie = "9de577cc4b8c88f3311b1383c0a9b60a3f4277c0cf12f1e4e4d6c1b73aa4376b",
			ownKey = true, needs = sniperConfigured, hint = SNIPER_HINT },
		{ "Booth Sniper VIP", "same sniper, no limits (VIP key)",
			jnkie = "136f660b3ad4794bdc53aca0a395d188806b81dabd8b6a31594044a7f01c3b84",
			ownKey = true, needs = sniperConfigured, hint = SNIPER_HINT },
	} },
	[2316994223] = { "Pet Simulator X", {
		{ "Main hub", forall = "Games/Misc/Pet Simulator X.lua" },
	} },
	[10503838245] = { "Pop & Collect (Pop Bubbles)", {
		{ "Main hub", forall = "Games/Misc/Pop Bubbles.lua" },
	} },
	[10776119038] = { "Prison Prestige", {
		{ "Main hub", forall = "Games/Misc/Prison Prestige.lua" },
	} },
	[9511524806] = { "Reeled", {
		{ "Main hub", forall = "Games/Misc/Reeled.lua" },
	} },
	[10773907070] = { "RoChess!", {
		{ "Main hub", forall = "Games/Misc/RoChess.lua" },
	} },
	[7599404611] = { "Route 06", {
		{ "Main hub", forall = "Games/Misc/Route 06.lua" },
	} },
	[8942664819] = { "Route 06", {
		{ "Main hub", forall = "Games/Misc/Route 06.lua" },
	} },
	[10768172922] = { "RoWorld", {
		{ "Main hub", forall = "Games/Misc/RoWorld.lua" },
	} },
	[1442319803] = { "Soul Eater: Resonance", {
		{ "Main hub", forall = "Games/Misc/Soul Eater Resonance.lua" },
	} },
	[10124456377] = { "Soul Hero", {
		{ "Main hub", forall = "Games/Misc/Soul Hero.lua" },
	} },
	[10563114921] = { "Steal An Egg", {
		{ "Main hub", forall = "Games/Misc/Steal An Egg.lua" },
	} },
	[6067859303] = { "The Lost Land", {
		{ "Main hub", forall = "Games/Misc/The Lost Land.lua" },
	} },
	[10768934591] = { "TrenchLine: Tower Defense", {
		{ "Main hub", forall = "Games/Misc/TrenchLine.lua" },
	} },
	[4957566524] = { "Ultra Unfair", {
		{ "Main hub", forall = "Games/Misc/Ultra Unfair.lua" },
	} },
	[7174773198] = { "Vox Seas", {
		{ "Main hub", forall = "Games/Misc/Vox Seas.lua" },
	} },
	[4987856151] = { "Wanted", {
		{ "Main hub", forall = "Games/Misc/Wanted.lua" },
	} },
	[9582636207] = { "Watch Number Go Up", {
		{ "Main hub", forall = "Games/Misc/watch numbers go up.lua" },
	} },
	[10509003146] = { "Wingblade Arena", {
		{ "Main hub", forall = "Games/Misc/Wingblade Arena.lua" },
	} },
	[985731078] = { "World // Zero", {
		{ "Main hub", forall = "Games/Misc/World Zero.lua" },
	} },
	[3498637623] = { "Zach's Service Station", {
		{ "Main hub", forall = "Games/Misc/Zachs Service Station.lua" },
	} },
}

-- other universes that use a game's scripts
local ALIAS = {
	[9753559254] = 4777817887,   -- Blade Ball: March Battles (place 101792363513541)
	[6706783149] = 4777817887,   -- Blade Ball Event (places 130710618219168, 97797226605681)
	[6894451805] = 4777817887,   -- Blade League (place 80316691895873)
}

-- PlaceId -> GameId, for when GameId reads 0 (tester loader + old jnkie loader places)
local PLACES = {
	-- Adopt Me!
	[920587237] = 383310974,
	-- Anime Card Clash
	[110829983956014] = 6682487255,
	-- Anime Warriors III
	[18923620224] = 6409513651,
	-- Attack on Titan Revolution
	[13379208636] = 4658598196, [13379349730] = 4658598196,
	-- BedWars (lobby, match, mega, micro)
	[6872265039] = 2619619496, [6872274481] = 2619619496, [8444591321] = 2619619496, [8560631822] = 2619619496,
	-- Bee Swarm Simulator
	[1537690962] = 601130232,
	-- Blade Ball
	[13772394625] = 4777817887, [15144787112] = 4777817887, [15185247558] = 4777817887,
	[15234596844] = 4777817887, [16281300371] = 4777817887, [16456370330] = 4777817887,
	[16581648071] = 4777817887, [97204747083036] = 4777817887, [101792363513541] = 4777817887,
	[130710618219168] = 4777817887, [97797226605681] = 4777817887, [80316691895873] = 4777817887,
	-- Break Your Bones
	[123821081589134] = 7848646653,
	-- Catch And Tame
	[96645548064314] = 9091133975,
	-- Claw Fishing
	[128931272139211] = 10008606756,
	-- Creatures of Sonaria
	[5233782396] = 1831550657,
	-- Driving Empire
	[3351674303] = 1202096104, [5918142776] = 1202096104, [12633809000] = 1202096104,
	[71775212858107] = 1202096104, [99421106727783] = 1202096104,
	-- Emergency Response: Liberty County (ERLC)
	[2534724415] = 903807016,
	-- Farm a Fish
	[91296119701853] = 8243724761, [103967585774012] = 8243724761,
	-- Final Swarm
	[79787558257549] = 9551044479, [99521272836282] = 9551044479,
	-- Fisch (first sea: main, new players, deep sea; second sea: main, deep sea)
	[16732694052] = 5750914919, [131716211654599] = 5750914919, [106011698424775] = 5750914919,
	[72907489978215] = 5750914919, [70451556031302] = 5750914919,
	-- Gorilla Warfare (Survive a Million Monkeys)
	[99409088950210] = 10673920146,
	-- Grow a Garden 2
	[77085202503540] = 10200395747, [97598239454123] = 10200395747,
	-- Hatch 99 Chickens (was Hatch 1 Million Chickens)
	[112781992170158] = 8108508529,
	-- HELLMET (menu, missions, Versus)
	[13815196156] = 4791585001, [13943784614] = 4791585001, [15940080619] = 4791585001,
	-- Hunt Giant Fish
	[115511501544785] = 9195537400,
	-- Illegal Soccer
	[126987974021910] = 10155360168,
	-- Jujutsu: Zero
	[70619325627859] = 6760085372, [79798556893707] = 6760085372, [95895371078599] = 6760085372,
	[106439364164364] = 6760085372, [122227472089439] = 6760085372, [128451689942376] = 6760085372,
	[136466184104099] = 6760085372,
	-- Loot Pixel Dungeons!
	[122896380254082] = 10779087032,
	-- My Cafe
	[133345376331809] = 9929870476,
	-- Pay Your Debts!
	[76717770497649] = 10647180866,
	-- Pet Simulator 99
	[8737899170] = 3317771874, [13764885284] = 3317771874, [15502339080] = 3317771874,
	[15588442388] = 3317771874, [16498369169] = 3317771874, [17503543197] = 3317771874,
	[90139951126997] = 3317771874, [95635359880599] = 3317771874, [99703032952567] = 3317771874,
	[119454325063278] = 3317771874, [131952481663528] = 3317771874, [140403681187145] = 3317771874,
	-- Pop & Collect (Pop Bubbles)
	[72390882197205] = 10503838245,
	-- Prison Prestige
	[118498056395882] = 10776119038,
	-- Reeled
	[137783946150684] = 9511524806,
	-- Route 06
	[87162678228509] = 8942664819, [110282325450706] = 8942664819,
	-- Route 06
	[92141204718989] = 7599404611, [126877010217117] = 7599404611,
	-- Soul Eater: Resonance
	[4505214429] = 1442319803, [15173896058] = 1442319803,
	-- Soul Hero
	[99388466709359] = 10124456377,
	-- Steal An Egg
	[107778070777162] = 10563114921,
	-- The Lost Land
	[17715563868] = 6067859303,
	-- TrenchLine: Tower Defense (lobby, match)
	[127959636828836] = 10768934591, [123751707515386] = 10768934591,
	-- Ultra Unfair
	[14339696091] = 4957566524,
	-- Wanted
	[14438406081] = 4987856151,
	-- Watch Number Go Up
	[78491332555415] = 9582636207,
	-- Wingblade Arena
	[131914532531025] = 10509003146,
	-- World // Zero
	[2727067538] = 985731078, [2978696440] = 985731078, [4310463616] = 985731078,
	[14400549310] = 985731078,
	[137151641329864] = 10768172922, -- RoWorld
	-- Anime Nexus RNG
	[85829558919037] = 10774333764, [79484052673102] = 10774333764, [115997801898774] = 10774333764, [137653907539722] = 10774333764,
	-- Pet Simulator X
	[6284583030] = 2316994223, [7722306047] = 2316994223, [10321372166] = 2316994223, [11430944331] = 2316994223, [11725212117] = 2316994223, [12610002282] = 2316994223,
	-- RoChess!
	[130878180532794] = 10773907070,
	-- Vox Seas
	[104067066727140] = 7174773198, [75378822052755] = 7174773198, [133155692415120] = 7174773198,
	-- Zach's Service Station
	[9359839118] = 3498637623, [97567008472573] = 3498637623, [9594767667] = 3498637623, [9680555963] = 3498637623, [9681393225] = 3498637623, [9688668750] = 3498637623, [9688772801] = 3498637623, [9688773770] = 3498637623, [10398759279] = 3498637623, [16377988146] = 3498637623,
}

-- Universal scripts: run in any game, listed on top of the game picker with a Run button.
-- They load without the key: ungated For-All files, or a third-party script straight from its
-- author's GitHub (never a scriptblox / reupload wrapper). Third-party ones checked 12-13:
-- readable source, nothing sent out except their own GitHub loads.
local UNIVERSAL = {
	{ "Dex++", url = FORALL .. "Universal/dex.lua" },
	{ "SimpleSpy (remote spy)", url = "https://raw.githubusercontent.com/78n/SimpleSpy/main/SimpleSpyBeta.lua" },
	{ "Emote GUI", url = "https://raw.githubusercontent.com/7yd7/Hub/refs/heads/Branch/GUIS/Emotes.lua" },
}

-- GameId -> the place the game picker's Teleport button sends you to (the game's
-- start place = games.roblox.com rootPlaceId, checked 12-12). No entry = not listed.
-- route_test checks every one maps back to its game through PLACES.
local START_PLACES = {
	[383310974] = 920587237,          -- Adopt Me!
	[6682487255] = 110829983956014,   -- Anime Card Clash
	[10774333764] = 85829558919037, -- Anime Nexus RNG
	[6409513651] = 18923620224,       -- Anime Warriors III
	[4658598196] = 13379208636,       -- Attack on Titan Revolution
	[2619619496] = 6872265039,        -- BedWars (lobby)
	[601130232] = 1537690962,         -- Bee Swarm Simulator
	[4777817887] = 13772394625,       -- Blade Ball
	[7848646653] = 123821081589134,   -- Break Your Bones
	[9091133975] = 96645548064314,    -- Catch And Tame
	[10008606756] = 128931272139211,  -- Claw Fishing
	[1831550657] = 5233782396,        -- Creatures of Sonaria
	[1202096104] = 3351674303,        -- Driving Empire
	[903807016] = 2534724415,         -- ERLC
	[8243724761] = 91296119701853,    -- Farm a Fish
	[9551044479] = 99521272836282,    -- Final Swarm
	[5750914919] = 16732694052,       -- Fisch
	[10673920146] = 99409088950210,   -- Gorilla Warfare (Survive a Million Monkeys)
	[10200395747] = 97598239454123,   -- Grow a Garden 2
	[8108508529] = 112781992170158,   -- Hatch 99 Chickens
	[4791585001] = 13815196156,       -- HELLMET (menu)
	[9195537400] = 115511501544785,   -- Hunt Giant Fish
	[10155360168] = 126987974021910,  -- Illegal Soccer
	[6760085372] = 128451689942376,   -- Jujutsu: Zero
	[10779087032] = 122896380254082,  -- Loot Pixel Dungeons!
	[9929870476] = 133345376331809,   -- My Cafe
	-- Pay Your Debts! (10647180866): the games API shows it as unavailable (12-12), left out
	[3317771874] = 8737899170,        -- Pet Simulator 99
	[10503838245] = 72390882197205,   -- Pop & Collect (Pop Bubbles)
	[10776119038] = 118498056395882,  -- Prison Prestige
	[9511524806] = 137783946150684,   -- Reeled
	[10773907070] = 130878180532794, -- RoChess!
	[7599404611] = 92141204718989,    -- Route 06 (8942664819 is its dev build, left out)
	[10768172922] = 137151641329864,  -- RoWorld
	[1442319803] = 4505214429,        -- Soul Eater: Resonance
	[10124456377] = 99388466709359,   -- Soul Hero
	[10563114921] = 107778070777162,  -- Steal An Egg
	[6067859303] = 17715563868,       -- The Lost Land
	[10768934591] = 127959636828836,  -- TrenchLine: Tower Defense (lobby)
	[4957566524] = 14339696091,       -- Ultra Unfair
	[7174773198] = 104067066727140, -- Vox Seas
	[4987856151] = 14438406081,       -- Wanted
	[9582636207] = 78491332555415,    -- Watch Number Go Up
	[10509003146] = 131914532531025,  -- Wingblade Arena
	[985731078] = 2727067538,         -- World // Zero
	[3498637623] = 9359839118, -- Zach's Service Station
	[2316994223] = 6284583030, -- Pet Simulator X
}

local function sourceUrl(e)
	if e.jnkie then return JNKIE:format(e.jnkie) end
	if e.forall then return FORALL .. e.forall:gsub(" ", "%%20") end
	return e.url
end

local function done()
	G.__ZENX_PUBLIC_LOADER = nil
end

-- ─── progress file (V14) ─────────────────────────────────────────────────────
-- First line = "NOT FINISHED, last step: ..." until the load is through, so a freeze or
-- crash leaves it that way. Written before every step that can hang. One file per
-- account: two Roblox windows on one PC share the folder.
local progress = nil   -- this run's log, nil = off
local PROGRESS_BEFORE = "\n\nThe run before this one did not finish:\n"

local function step(text, finished)
	local p = progress
	if not p or G.__ZENX_PROGRESS ~= p then return end   -- off, or a newer run owns the file
	local at = os.clock() - p.t0
	p.rows[#p.rows + 1] = ("%7.1f s  %s"):format(at, text)
	pcall(function()
		writefile(p.path, ("%s%s (%.1f s)\n%s\n%s%s\n"):format(
			finished and "FINISHED: " or "NOT FINISHED, last step: ", text, at,
			p.head, table.concat(p.rows, "\n"), p.before and (PROGRESS_BEFORE .. p.before) or ""))
	end)
end

-- starts this run's log. Returns the step (and game) the last run died on, if it did
local function progressStart(gameName)
	if type(isfile) ~= "function" or type(readfile) ~= "function" or type(writefile) ~= "function" then return nil end
	local last = G.__ZENX_PROGRESS   -- set = this window already ran the loader, so it did not crash
	local p = { t0 = os.clock(), rows = {}, path = SUPPORT_DIR .. "/loader_progress_" .. tostring(LP and LP.UserId or 0) .. ".txt" }
	local exec = "unknown executor"
	pcall(function()
		local name, ver = (identifyexecutor or getexecutorname)()
		exec = (tostring(name) .. " " .. tostring(ver or "")):gsub("[^%w%.%-_ ]", ""):sub(1, 40)
	end)
	local okD, at = pcall(function() return os.date("!%Y-%m-%d %H:%M:%S") .. " UTC" end)
	p.head = ("%s | ZenX loader %s | %s | %s"):format(gameName, LOADER_VERSION, exec, okD and at or tostring(os.time()))

	local stopped, stoppedGame
	if type(last) == "table" then
		p.before = last.before
	else
		pcall(function()
			if not isfile(p.path) then return end
			local old = readfile(p.path):sub(1, 1500):gsub("\r", "")
			local cut = old:find(PROGRESS_BEFORE, 1, true)
			if cut then old = old:sub(1, cut - 1) end
			local s = old:match("^NOT FINISHED, last step: ([^\n]+)")
			if s then
				stopped, stoppedGame = s:sub(1, 80), (old:match("^[^\n]+\n([^|\n]+) |") or "ZenX"):sub(1, 40)
				p.before = old:gsub("%s+$", "")
			end
		end)
	end
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(SUPPORT_DIR) then
			makefolder(SUPPORT_DIR)
		end
	end)
	progress = p
	G.__ZENX_PROGRESS = p
	step("loader started")
	return stopped, stoppedGame
end

-- What the called script gets to, seen from outside (nothing in the hubs reports to this).
-- The first tick only runs once the script waits for the first time, so "script called" as
-- the last step = it hung before that. st = { returned, failed, menu }, filled by run() too.
local function progressWatch(st)
	local p, t0 = progress, os.clock()
	if not p then return end
	local live, old, said = G.__SeneXLive, {}, {}
	local function eachGui(f)
		pcall(function()
			local cg = game:GetService("CoreGui")
			for _, root in ipairs({ gethui and gethui() or cg, cg, cg:FindFirstChild("RobloxGui") }) do
				for _, g in ipairs(root:GetChildren()) do f(g) end
			end
		end)
	end
	eachGui(function(g) old[g] = true end)
	local function once(text, finished)
		if not said[text] then said[text] = true step(text, finished) end
	end
	local function look()
		if st.failed or st.menu or G.__ZENX_PROGRESS ~= p or os.clock() - t0 > PROGRESS_WATCH then return end
		if not st.returned then once("script running") end
		local asks = type(G.__zx_vcheck) == "table" and G.__zx_vcheck[game.GameId]   -- ZenX Version Check's open question
		if type(asks) == "table" and not asks.done and not st.returned then once("outdated question open") end
		if G.__SeneXLive ~= live and G.__SeneXLive ~= nil then
			once("menu made", st.returned)
			eachGui(function(g)
				if st.menu or old[g] or not g:IsA("ScreenGui") or not g.Enabled then return end
				local main = g:FindFirstChild("Main")
				if main and main.Visible then
					st.menu = true
					once("menu shown", true)
				end
			end)
			if st.menu then return end
		end
		task.delay(0.1, look)
	end
	task.delay(0, look)
end

local function run(e, gameName)
	-- jnkie stubs kick when SCRIPT_KEY is not a string; the service is keyless
	if e.jnkie and not e.ownKey and type(G.SCRIPT_KEY) ~= "string" then
		G.SCRIPT_KEY = "KEYLESS"
	end
	if e.forall then
		-- the gated build returns silently without its key; say why instead
		local key = G[KEY_NAME]
		if key == nil then key = _G[KEY_NAME] end
		if key == nil then
			step("not started from the official line", true)
			done()
			return notify("Load ZenX with the official loadstring from the ZenX Studio Discord.")
		end
		G[KEY_NAME] = key   -- hubs read it from getgenv to requeue themselves on hops
	end
	local url = sourceUrl(e)
	step("download started")
	local ok, body = false, nil
	-- V12: the game picker's teleport started this download while the game loaded
	local pf = G.__ZENX_PREFETCH
	G.__ZENX_PREFETCH = nil
	if type(pf) == "table" and pf.url == url and type(pf.await) == "function" then
		local okP, s = pcall(pf.await)
		if okP and type(s) == "string" and #s > 0 then ok, body = true, s end
	end
	if not ok then ok, body = pcall(game.HttpGet, game, url) end
	if not ok or type(body) ~= "string" or #body == 0 then
		step("download failed", true)
		done()
		if e.jnkie then
			return notify(e[1] .. " is hosted on jnkie and jnkie did not send it. Try again later.")
		end
		return notify("Could not download " .. e[1] .. " for " .. gameName .. ". Try again in a bit.")
	end
	step(("download done, %.2f MB"):format(#body / 1048576))
	local fn, err = loadstring(body)
	if not fn then
		step("loadstring failed", true)
		done()
		return notify(e[1] .. " failed to start: " .. tostring(err))
	end
	step("compiled by loadstring")
	done()   -- before running, so a script that re-runs the loader is not blocked
	local st = {}
	progressWatch(st)
	step("script called")
	-- a hub that never returns (own loop) still counts as fine once this fires; a frozen game never gets here
	task.delay(PROGRESS_ALIVE, function()
		if not st.failed then
			step(("still running after %d s, %s"):format(PROGRESS_ALIVE, st.menu and "menu shown" or "no menu seen"), true)
		end
	end)
	local okRun, runErr = pcall(fn)
	st.returned, st.failed = true, not okRun
	step(okRun and "script ready" or "script stopped with an error", true)
	if not okRun then
		notify(e[1] .. " stopped with an error: " .. tostring(runErr))
	end
end

-- ─── picker ──────────────────────────────────────────────────────────────────
local function guiRoot()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and typeof(h) == "Instance" then return h end
	local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
	if ok2 and cg then return cg end
	return nil
end

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

-- where the panels go: gethui / CoreGui, else PlayerGui. Returns holder, own ScreenGui (or nil)
local function openHolder()
	local root = guiRoot()
	if root and root:IsA("LayerCollector") then
		return root, nil                  -- some executors hand back a ScreenGui
	end
	local gui = make("ScreenGui", {
		Name = "ZenXLoader", ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000,
	}, nil)
	pcall(function() gui.Parent = root end)
	if not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end
	return gui, gui
end

local function picker(gameName, list)
	local holder, gui = openHolder()

	local TEXT, DIM, BTN, BTN_HOVER = Color3.fromRGB(235, 235, 240), Color3.fromRGB(150, 150, 160),
		Color3.fromRGB(38, 38, 46), Color3.fromRGB(52, 52, 64)

	local frame = make("Frame", {
		Name = "ZenXLoader", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(320, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(22, 22, 28), BorderSizePixel = 0, Active = true, Draggable = true,
	}, holder)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
	make("UIStroke", { Color = Color3.fromRGB(70, 70, 86), Thickness = 1 }, frame)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
	}, frame)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, frame)

	local title = make("TextLabel", {
		LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left,
		Text = "ZenX Studio",
	}, frame)
	local close = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = BTN, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = DIM, Text = "X",
		AutoButtonColor = true,
	}, title)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, close)
	make("TextLabel", {
		LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1,
		Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left,
		Text = gameName .. "  -  pick a script",
	}, frame)

	local footer
	local chosen, finished, auto = nil, false, true

	local function stopAuto(text)
		auto = false
		footer.Text = text or "Pick a script."
	end

	for i, e in ipairs(list) do
		local ready = (not e.needs) or e.needs()
		local btn = make("TextButton", {
			LayoutOrder = 10 + i, Size = UDim2.new(1, 0, 0, e[2] and 44 or 32), BackgroundColor3 = BTN,
			AutoButtonColor = false, Text = "",
		}, frame)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, btn)
		make("TextLabel", {
			Position = UDim2.fromOffset(10, e[2] and 5 or 0), Size = UDim2.new(1, -20, 0, e[2] and 18 or 32),
			BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 15,
			TextColor3 = ready and TEXT or DIM, TextXAlignment = Enum.TextXAlignment.Left, Text = e[1],
		}, btn)
		if e[2] then
			make("TextLabel", {
				Position = UDim2.fromOffset(10, 23), Size = UDim2.new(1, -20, 0, 16), BackgroundTransparency = 1,
				Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd, Text = ready and e[2] or ("needs setup - " .. e[2]),
			}, btn)
		end
		btn.MouseEnter:Connect(function() btn.BackgroundColor3 = BTN_HOVER end)
		btn.MouseLeave:Connect(function() btn.BackgroundColor3 = BTN end)
		btn.MouseButton1Click:Connect(function()
			if finished then return end
			if not ((not e.needs) or e.needs()) then
				return stopAuto(e.hint or "This one needs setup first.")
			end
			chosen, finished = e, true
		end)
	end

	footer = make("TextLabel", {
		LayoutOrder = 100, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = DIM,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
	}, frame)

	close.MouseButton1Click:Connect(function() finished = true end)
	frame.MouseEnter:Connect(function() if auto then stopAuto() end end)

	local t0 = os.clock()
	while not finished do
		if auto then
			local left = AUTO_SECONDS - (os.clock() - t0)
			if left <= 0 then
				chosen, finished = list[1], true
			else
				footer.Text = ("Loading %s in %ds. Hover to pick something else."):format(list[1][1], math.ceil(left))
			end
		end
		if not frame.Parent then finished = true end
		task.wait(0.2)
	end

	pcall(function() frame:Destroy() end)
	if gui then pcall(function() gui:Destroy() end) end
	return chosen
end

-- ─── game picker (this game has no ZenX script) ──────────────────────────────
-- Every routed game with a START_PLACES entry, A-Z, each with a Teleport button.
-- Before the teleport it queues the official loadstring for the next server; that
-- queued script only runs in the picked game, so a teleport that fails here and a
-- later one by the game itself does not pop ZenX up somewhere else. No key goes in
-- the queue: the jnkie stub sets it there like a manual run (key gate unchanged).
local OFFICIAL_LINE = 'loadstring(game:HttpGet("' .. OFFICIAL_URL .. '"))()'

local function queueFn()
	local q = queue_on_teleport or queueonteleport
		or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
	if type(q) == "function" then return q end
	return nil
end

-- the Lua queued for after the teleport (only runs in that place / game, once)
-- V12: the game's main hub starts downloading while the game is still loading
-- (it used to start only after it, behind the jnkie line); the loader in there
-- takes it from G.__ZENX_PREFETCH instead of fetching it again. The script
-- picker is skipped once (G.__ZENX_TP_FAST): the game was picked here.
local function arrivalScript(row)
	local placeId, gameId = row.place, row.gid
	local body, hubUrl = G.ZenX_TeleportSource, nil
	local own = type(body) == "string" and body ~= ""
	if not own then
		-- jnkie stubs kick on a missing SCRIPT_KEY, and getgenv does not survive the teleport
		local k = G.SCRIPT_KEY
		if type(k) ~= "string" or k == "" or #k > 200 then k = "KEYLESS" end
		body = "getgenv().SCRIPT_KEY = getgenv().SCRIPT_KEY or " .. string.format("%q", k) .. "\n" .. OFFICIAL_LINE
		local info = GAMES[gameId]
		local first = info and info[2][1]
		if first and first.forall then hubUrl = sourceUrl(first) end
	end
	return table.concat({
		"-- ZenX game picker: load ZenX once the teleport lands",
		"local g = (getgenv and getgenv()) or _G",
		("local PLACE, GAME = %d, %d"):format(placeId, gameId),
		"local pre = {}",
		"local function fetch(key, url)",
		"\tpre[key] = \"wait\"",
		"\ttask.spawn(function()",
		"\t\tlocal ok, s = pcall(function() return game:HttpGet(url) end)",
		"\t\tpre[key] = (ok and type(s) == \"string\" and s ~= \"\") and s or false",
		"\tend)",
		"end",
		"local function ready(key, maxWait)",
		"\tlocal t0 = os.clock()",
		"\twhile pre[key] == \"wait\" and os.clock() - t0 < maxWait do task.wait(0.1) end",
		"\treturn type(pre[key]) == \"string\" and pre[key] or nil",
		"end",
		"-- the hub download starts while the game is still loading",
		hubUrl and ("if game.PlaceId == PLACE and not g.__ZENX_TP_LANDED then fetch(\"hub\", %q) end"):format(hubUrl) or "",
		"if not game:IsLoaded() then game.Loaded:Wait() end",
		"if game.PlaceId ~= PLACE and game.GameId ~= GAME then return end",
		"if g.__ZENX_TP_LANDED then return end",
		"g.__ZENX_TP_LANDED = true",
		"g.__ZENX_TP_FAST = true",
		hubUrl and ("g.__ZENX_PREFETCH = { url = %q, await = function() return ready(\"hub\", 20) end }"):format(hubUrl) or "",
		("task.spawn(pcall, function() game:GetService(\"StarterGui\"):SetCore(\"SendNotification\", "
			.. "{ Title = \"ZenX Studio\", Text = %q, Duration = 5 }) end)"):format("Loading ZenX for " .. tostring(row.name) .. "..."),
		"local ok = pcall(function()",
		body,
		"end)",
		"if not ok then pcall(function() game:GetService(\"StarterGui\"):SetCore(\"SendNotification\", "
			.. "{ Title = \"ZenX Studio\", Text = \"ZenX did not load after the teleport. Run it again.\", Duration = 8 }) end) end",
	}, "\n")
end

local function gamePicker()
	local rows = {}
	for gid, info in pairs(GAMES) do
		if START_PLACES[gid] then
			rows[#rows + 1] = { name = info[1], gid = gid, place = START_PLACES[gid] }
		end
	end
	if #rows == 0 and #UNIVERSAL == 0 then return false end
	table.sort(rows, function(a, b) return a.name:lower() < b.name:lower() end)

	local TeleportService, holder, gui, frame, conn
	local closed = false
	local function close()
		if closed then return end
		closed = true
		if conn then pcall(function() conn:Disconnect() end) end
		pcall(function() frame:Destroy() end)
		if gui then pcall(function() gui:Destroy() end) end
		done()
	end

	local okBuild, buildErr = pcall(function()
		TeleportService = game:GetService("TeleportService")
		holder, gui = openHolder()
		local TEXT, DIM, BTN, BTN_HOVER, ACCENT = Color3.fromRGB(235, 235, 240), Color3.fromRGB(150, 150, 160),
			Color3.fromRGB(38, 38, 46), Color3.fromRGB(52, 52, 64), Color3.fromRGB(88, 101, 242)

		local listH = 300
		pcall(function()
			listH = math.max(120, math.min(300, workspace.CurrentCamera.ViewportSize.Y - 210))
		end)

		frame = make("Frame", {
			Name = "ZenXGamePicker", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Color3.fromRGB(22, 22, 28), BorderSizePixel = 0, Active = true, Draggable = true,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
		make("UIStroke", { Color = Color3.fromRGB(70, 70, 86), Thickness = 1 }, frame)
		make("UIPadding", {
			PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12),
			PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
		}, frame)
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, frame)

		local title = make("TextLabel", {
			LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left,
			Text = "ZenX Studio",
		}, frame)
		local closeBtn = make("TextButton", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(22, 22),
			BackgroundColor3 = BTN, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = DIM, Text = "X",
			AutoButtonColor = true,
		}, title)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, closeBtn)
		make("TextLabel", {
			LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = DIM,
			TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
			Text = ("ZenX has no script for this game yet. Run a universal script, or pick one of the %d games: ZenX takes you there and loads it."):format(#rows),
		}, frame)

		local search = make("TextBox", {
			LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = BTN, BorderSizePixel = 0,
			Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = TEXT, PlaceholderText = "Search games",
			PlaceholderColor3 = DIM, Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
		}, frame)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, search)
		make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, search)

		local list = make("ScrollingFrame", {
			LayoutOrder = 4, Size = UDim2.new(1, 0, 0, listH), BackgroundTransparency = 1, BorderSizePixel = 0,
			ScrollBarThickness = 4, ScrollBarImageColor3 = DIM, CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		}, frame)
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)

		local footer = make("TextLabel", {
			Name = "Footer", LayoutOrder = 100, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = DIM,
			TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
		}, frame)

		local q = queueFn()
		local idle = q and "" or "Your executor can't run scripts after a teleport, so run ZenX again once you're in the game."
		footer.Text = idle

		local busy, pending, attempt = false, nil, 0
		local queued = {}       -- place -> true once its arrival script is queued (queue it once)
		local buttons = {}

		local function setBusy(b)
			busy = b
			for _, btn in ipairs(buttons) do
				btn.BackgroundColor3 = b and BTN or ACCENT
				btn.TextColor3 = b and DIM or TEXT
			end
		end

		local function linkText(row)
			local link = "https://www.roblox.com/games/" .. string.format("%d", row.place)
			local clip = setclipboard or toclipboard or (syn and syn.write_clipboard)
			if type(clip) == "function" and pcall(clip, link) then
				return "Link copied, open it in your browser: " .. link
			end
			return "Join it from Roblox: " .. link
		end

		-- the teleport did not happen: say why, hand over the link, unlock the buttons
		-- Roblox's own in-client join (what the app uses to open a game). It gets past a game
		-- that blocks teleports to other experiences. Needs identity 8 (errors elsewhere);
		-- worked on Volt 2026-10-09 (private server join). queue_on_teleport may not carry over.
		local function launchExperience(place)
			return pcall(function()
				game:GetService("ExperienceService"):LaunchExperience({ placeId = place })
			end)
		end

		local function failed(n, why)
			if closed or n ~= attempt or not pending then return end
			local row = pending
			if not row.launched then
				row.launched = true
				if launchExperience(row.place) then
					attempt = attempt + 1
					local m = attempt
					footer.Text = ("The teleport was blocked (%s), joining %s the Roblox app way... "
						.. "If ZenX does not load there by itself, run it again."):format(why, row.name)
					task.delay(30, function() failed(m, "timed out") end)
					return
				end
			end
			pending = nil
			setBusy(false)
			footer.Text = ("Could not teleport to %s (%s). %s"):format(row.name, why, linkText(row))
		end

		local function go(row)
			if busy or closed then return end
			attempt = attempt + 1
			local n = attempt
			pending = row
			row.launched = nil
			setBusy(true)
			footer.Text = "Teleporting to " .. row.name .. "..."
			if q and not queued[row.place] then
				queued[row.place] = pcall(q, arrivalScript(row)) or nil
			end
			task.spawn(function()
				local ok, err = pcall(function() TeleportService:Teleport(row.place, LP) end)
				if not ok then return failed(n, tostring(err)) end
			end)
			-- still in this server long after the call = it did not go through
			task.delay(30, function() failed(n, "timed out") end)
		end

		conn = TeleportService.TeleportInitFailed:Connect(function(plr, result, msg)
			if plr ~= LP or not pending then return end
			local why = (type(msg) == "string" and msg ~= "") and msg or tostring(result)
			if result == Enum.TeleportResult.Unauthorized then
				why = "this game blocks teleports to other games"
			end
			failed(attempt, why)
		end)

		local function header(order, text)
			return make("TextLabel", {
				Name = "Header", LayoutOrder = order, Size = UDim2.new(1, -6, 0, 18), BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left,
				Text = text,
			}, list)
		end
		local function addRow(order, row, label, onClick)
			local r = make("Frame", {
				Name = "Row", LayoutOrder = order, Size = UDim2.new(1, -6, 0, 34), BackgroundColor3 = BTN, BorderSizePixel = 0,
			}, list)
			make("UICorner", { CornerRadius = UDim.new(0, 8) }, r)
			make("TextLabel", {
				Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -112, 1, 0), BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd, Text = row.name,
			}, r)
			local btn = make("TextButton", {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -5, 0.5, 0), Size = UDim2.fromOffset(90, 24),
				BackgroundColor3 = ACCENT, AutoButtonColor = true, Font = Enum.Font.GothamBold, TextSize = 13,
				TextColor3 = TEXT, Text = label,
			}, r)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
			r.MouseEnter:Connect(function() r.BackgroundColor3 = BTN_HOVER end)
			r.MouseLeave:Connect(function() r.BackgroundColor3 = BTN end)
			btn.Activated:Connect(onClick)
			row.frame = r
			buttons[#buttons + 1] = btn
		end

		-- universal scripts on top: Run closes the picker and loads the script here
		local uni = {}
		local uniHeader = (#UNIVERSAL > 0) and header(1, "Universal scripts (any game)") or nil
		for i, e in ipairs(UNIVERSAL) do
			local row = { name = e[1] }
			uni[#uni + 1] = row
			addRow(1 + i, row, "Run", function()
				if busy or closed then return end
				close()
				run(e, "this game")
			end)
		end
		local gamesHeader = header(1000, "Teleport to a ZenX game")
		for i, row in ipairs(rows) do
			addRow(1000 + i, row, "Teleport", function() go(row) end)
		end

		search:GetPropertyChangedSignal("Text"):Connect(function()
			local s = search.Text:lower()
			local function filter(list_)
				local n = 0
				for _, row in ipairs(list_) do
					local hit = s == "" or row.name:lower():find(s, 1, true) ~= nil
					row.frame.Visible = hit
					if hit then n = n + 1 end
				end
				return n
			end
			local nUni, nGames = filter(uni), filter(rows)
			if uniHeader then uniHeader.Visible = nUni > 0 end
			gamesHeader.Visible = nGames > 0
			if not busy and not pending then
				footer.Text = (nUni + nGames == 0) and "Nothing in ZenX matches that." or idle
			end
		end)

		closeBtn.Activated:Connect(close)
	end)
	if not okBuild then
		close()
		if not quiet then warn("[ZenX] game picker failed: " .. tostring(buildErr)) end
		return false
	end
	return true
end

-- ─── support popup (V13) ─────────────────────────────────────────────────────
-- Asks for a donation (Ko-fi / Buy Me a Coffee) when a hub loads. The hub loads under it, it
-- opens SUPPORT_DELAY s later and closes by itself after SUPPORT_AUTOCLOSE s if
-- nobody touches it. At most once per SUPPORT_EVERY: the time it may show again is
-- written to SUPPORT_FILE BEFORE it opens and read back, so an executor that cannot
-- keep that file never gets it (it would pop up every time Roblox is reopened).
local function supportNext()
	local ok, v = pcall(function()
		if isfile(SUPPORT_FILE) then return tonumber(readfile(SUPPORT_FILE)) end
		return nil
	end)
	return ok and v or nil
end

local function supportSave(at)
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(SUPPORT_DIR) then
			makefolder(SUPPORT_DIR)
		end
		writefile(SUPPORT_FILE, string.format("%d", at))
	end)
	return supportNext() == at
end

-- true = it may open now (the next time is already saved)
local function supportDue()
	if not supportLinkOk(SUPPORT_URL) or G.__ZENX_SUPPORT_OPEN then return false end
	if type(isfile) ~= "function" or type(readfile) ~= "function" or type(writefile) ~= "function" then return false end
	local now = os.time()
	local nxt = supportNext()
	-- further ahead than the longest snooze = the PC clock was moved back: ignore it
	if nxt and nxt > now and nxt - now <= SUPPORT_SNOOZE then return false end
	return supportSave(now + SUPPORT_EVERY)
end

local function supportPopup()
	local holder, gui, frame
	local closed, touched = false, false
	local function close()
		if closed then return end
		closed = true
		G.__ZENX_SUPPORT_OPEN = nil
		pcall(function() frame:Destroy() end)
		if gui then pcall(function() gui:Destroy() end) end
	end
	G.__ZENX_SUPPORT_OPEN = true

	local okBuild = pcall(function()
		holder, gui = openHolder()
		local TEXT, DIM, BTN, ACCENT = Color3.fromRGB(235, 235, 240), Color3.fromRGB(150, 150, 160),
			Color3.fromRGB(38, 38, 46), Color3.fromRGB(88, 101, 242)
		local COFFEE, COFFEE_TEXT = Color3.fromRGB(255, 221, 0), Color3.fromRGB(20, 20, 24)

		frame = make("Frame", {
			Name = "ZenXSupport", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Color3.fromRGB(22, 22, 28), BorderSizePixel = 0, Active = true, Draggable = true,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
		make("UIStroke", { Color = COFFEE, Thickness = 1, Transparency = 0.5 }, frame)
		make("UIPadding", {
			PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 12),
			PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14),
		}, frame)
		make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
		-- phones in landscape: shrink the card so it fits the screen
		pcall(function()
			local h = workspace.CurrentCamera.ViewportSize.Y
			if h < 400 then make("UIScale", { Scale = math.max(0.6, (h - 30) / 370) }, frame) end
		end)

		local title = make("TextLabel", {
			LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left,
			Text = "Hey, thanks for using ZenX!",
		}, frame)
		local closeBtn = make("TextButton", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(22, 22),
			BackgroundColor3 = BTN, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = DIM, Text = "X",
			AutoButtonColor = true,
		}, title)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, closeBtn)
		make("TextLabel", {
			LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = TEXT,
			TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
			Text = "ZenX is free and we don't run any ads. Keeping the scripts updated and safe to use, "
				.. "and keeping our bots online, costs us money every month.\n\n"
				.. "If ZenX saves you time, buying us a coffee really helps and keeps the updates coming. Thank you!",
		}, frame)
		-- the link itself, selectable for executors that can't copy; snaps back if edited
		local linkBox = make("TextBox", {
			LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = BTN, BorderSizePixel = 0,
			Font = Enum.Font.Code, TextSize = 13, TextColor3 = DIM, Text = SUPPORT_URL,
			ClearTextOnFocus = false, TextEditable = false, TextXAlignment = Enum.TextXAlignment.Center,
		}, frame)
		linkBox:GetPropertyChangedSignal("Text"):Connect(function()
			if linkBox.Text ~= SUPPORT_URL then linkBox.Text = SUPPORT_URL end
		end)

		local hasDiscord = discordLinkOk(SUPPORT_DISCORD)
		local row = make("Frame", { LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1 }, frame)
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
		}, row)
		local function button(order, text, bg, fg, scale, offset)
			local b = make("TextButton", {
				LayoutOrder = order, Size = UDim2.new(scale, offset, 1, 0), BackgroundColor3 = bg,
				AutoButtonColor = true, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = fg, Text = text,
			}, row)
			make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
			return b
		end
		local coffeeBtn = button(1, "Copy donate link", COFFEE, COFFEE_TEXT, hasDiscord and 0.6 or 1, hasDiscord and -4 or 0)
		-- V17: the cup sits on a dark round badge left of the text (on its own it was yellow on yellow)
		make("UIPadding", { PaddingLeft = UDim.new(0, 30) }, coffeeBtn)
		local cup = make("Frame", {
			Name = "CupBadge", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -24, 0.5, 0),
			Size = UDim2.fromOffset(24, 24), BackgroundColor3 = Color3.fromRGB(22, 22, 28), BorderSizePixel = 0,
		}, coffeeBtn)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, cup)
		make("TextLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14,
			TextColor3 = TEXT, Text = "☕",
		}, cup)
		local discordBtn = hasDiscord and button(2, "Copy Discord", ACCENT, TEXT, 0.4, -4) or nil

		local footer = make("TextLabel", {
			Name = "Footer", LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = DIM,
			TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
			Text = "Roblox can't open websites, so copy the link and paste it in your browser.",
		}, frame)

		local low = make("Frame", { LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, frame)
		local later = make("TextButton", {
			Size = UDim2.new(0.5, -4, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Left, Text = "Maybe later",
		}, low)
		local week = make("TextButton", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.5, -4, 1, 0),
			BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = DIM,
			TextXAlignment = Enum.TextXAlignment.Right, Text = "Don't show for a week",
		}, low)

		local function copy(text, btn, okText)
			touched = true
			if CLIPBOARD and pcall(CLIPBOARD, text) then
				btn.Text = "Copied!"
				footer.Text = okText
			else
				footer.Text = "Your executor can't copy. Tap the link above, select it and copy it."
			end
		end
		coffeeBtn.Activated:Connect(function()
			copy(SUPPORT_URL, coffeeBtn, "Copied! Paste it in your browser. Thank you for the support!")
		end)
		if discordBtn then
			discordBtn.Activated:Connect(function()
				copy(SUPPORT_DISCORD, discordBtn, "Discord invite copied! Paste it in your browser or Discord.")
			end)
		end
		closeBtn.Activated:Connect(close)
		later.Activated:Connect(close)
		week.Activated:Connect(function()
			supportSave(os.time() + SUPPORT_SNOOZE)
			close()
		end)
		frame.MouseEnter:Connect(function() touched = true end)
		frame.InputBegan:Connect(function() touched = true end)
		task.delay(SUPPORT_AUTOCLOSE, function() if not touched then close() end end)
	end)
	if not okBuild then close() end
end

local function supportMaybe()
	pcall(function()
		task.wait(SUPPORT_DELAY)
		if supportDue() then supportPopup() end
	end)
end

-- ─── main ────────────────────────────────────────────────────────────────────
local gid = game.GameId
gid = ALIAS[gid] or gid
local info = GAMES[gid] or GAMES[PLACES[game.PlaceId] or -1]
if not info and game.GameId == 0 then
	-- GameId can still read 0 right after joining: give it a moment before calling the game unknown
	for _ = 1, 20 do
		task.wait(0.25)
		if game.GameId ~= 0 then break end
	end
	gid = ALIAS[game.GameId] or game.GameId
	info = GAMES[gid]
end
if not info then
	local msg = "No ZenX script for this game yet (PlaceId " .. tostring(game.PlaceId) .. ")."
	if G.ZenX_NoGamePicker ~= true then
		local ok, shown = pcall(gamePicker)
		if ok and shown then
			warn("[ZenX] " .. msg .. " Pick a game to teleport to.")
			return   -- the picker clears the run guard when it closes
		end
	end
	done()
	return notify(msg)
end

local gameName, list = info[1], info[2]
quiet = info.quiet == true
if not quiet then
	print(("[ZenX loader %s] %s | GameId %d | PlaceId %d"):format(LOADER_VERSION, gameName, game.GameId, game.PlaceId))
end

-- V14: the last load froze or crashed: say where, and give the toast a moment to show before
-- anything heavy starts (if it freezes again it stays on screen)
local stoppedAt, stoppedGame = progressStart(gameName)
if stoppedAt then
	notify(("Last time %s stopped at: %s. If Roblox froze or crashed, send us that text."):format(stoppedGame, stoppedAt))
	task.wait(2)
end

-- No For-All key = this file ran without the jnkie stub (e.g. a beta / test line). Hand
-- over to the official line once: the stub sets the key and the live loader routes as
-- usual, so a supported game loads its hub instead of a "use the official line" toast.
-- __ZENX_HANDOFF stops a loop if that run comes back here still without a key.
if G[KEY_NAME] == nil and _G[KEY_NAME] == nil and not G.__ZENX_HANDOFF then
	done()
	G.__ZENX_HANDOFF = true
	if type(G.SCRIPT_KEY) ~= "string" then G.SCRIPT_KEY = "KEYLESS" end   -- jnkie stubs kick without it
	step("official line started")
	local okH, errH = pcall(function() loadstring(game:HttpGet(OFFICIAL_URL))() end)
	G.__ZENX_HANDOFF = nil
	step(okH and "official line done" or "official line failed", true)   -- no-op once the real run took over the file
	if not okH then notify("Could not start the ZenX loader: " .. tostring(errH)) end
	return
end

local pick = G.ZenX_Pick
local entry
if pick ~= nil then
	for i, e in ipairs(list) do
		if i == pick or (type(pick) == "string" and e[1]:lower() == pick:lower()) then entry = e end
	end
	if not entry then notify("ZenX_Pick '" .. tostring(pick) .. "' is not a script for " .. gameName .. ".") end
end
if not entry and #list == 1 then entry = list[1] end
-- V12: landed from the game picker's Teleport: the game was picked there, so
-- its main hub loads straight away (no 15 s countdown), once
local fast = G.__ZENX_TP_FAST == true
G.__ZENX_TP_FAST = nil
if not entry and #list > 1 and fast and ((not list[1].needs) or list[1].needs()) then entry = list[1] end
if not entry and #list > 1 then
	step("waiting at the script picker", true)
	entry = picker(gameName, list)
end

if not entry then return done() end
if entry.needs and not entry.needs() then
	step("needs setup first", true)
	done()
	return notify(entry.hint or (entry[1] .. " needs setup first."))
end
task.spawn(supportMaybe)   -- V13: donation popup, opens on top of the hub a few s later (never blocks it)
run(entry, gameName)
