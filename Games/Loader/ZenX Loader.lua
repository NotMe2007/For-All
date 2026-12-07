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

local LOADER_VERSION = "V10"
local JNKIE = "https://api.jnkie.com/api/v1/luascripts/public/%s/download"
local FORALL = "https://raw.githubusercontent.com/NotMe2007/For-All/main/"
local AUTO_SECONDS = 15
local KEY_NAME = "Script__Key___"   -- the For-All gate reads getgenv()[KEY_NAME], then _G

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
	[10673920146] = { "Gorilla Warfare (Survive a Million Monkeys)", {
		{ "Main hub", forall = "Games/Misc/Gorilla Warfare.lua" },
	} },
	[10200395747] = { "Grow a Garden 2", {
		{ "Main hub", forall = "Games/Misc/Grow a Garden 2.lua" },
	} },
	[8108508529] = { "Hatch 99 Chickens", {
		{ "Main hub", forall = "Games/Misc/Hatch 1 Million Chicken.lua" },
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
	[10503838245] = { "Pop & Collect (Pop Bubbles)", {
		{ "Main hub", forall = "Games/Misc/Pop Bubbles.lua" },
	} },
	[9511524806] = { "Reeled", {
		{ "Main hub", forall = "Games/Misc/Reeled.lua" },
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
	-- Gorilla Warfare (Survive a Million Monkeys)
	[99409088950210] = 10673920146,
	-- Grow a Garden 2
	[77085202503540] = 10200395747, [97598239454123] = 10200395747,
	-- Hatch 99 Chickens (was Hatch 1 Million Chickens)
	[112781992170158] = 8108508529,
	-- Hunt Giant Fish
	[115511501544785] = 9195537400,
	-- Illegal Soccer
	[126987974021910] = 10155360168,
	-- Jujutsu: Zero
	[70619325627859] = 6760085372, [79798556893707] = 6760085372, [95895371078599] = 6760085372,
	[106439364164364] = 6760085372, [122227472089439] = 6760085372, [128451689942376] = 6760085372,
	[136466184104099] = 6760085372,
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
}

local function sourceUrl(e)
	if e.jnkie then return JNKIE:format(e.jnkie) end
	if e.forall then return FORALL .. e.forall:gsub(" ", "%%20") end
	return e.url
end

local function done()
	G.__ZENX_PUBLIC_LOADER = nil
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
			done()
			return notify("Load ZenX with the official loadstring from the ZenX Studio Discord.")
		end
		G[KEY_NAME] = key   -- hubs read it from getgenv to requeue themselves on hops
	end
	local url = sourceUrl(e)
	local ok, body = pcall(game.HttpGet, game, url)
	if not ok or type(body) ~= "string" or #body == 0 then
		done()
		if e.jnkie then
			return notify(e[1] .. " is hosted on jnkie and jnkie did not send it. Try again later.")
		end
		return notify("Could not download " .. e[1] .. " for " .. gameName .. ". Try again in a bit.")
	end
	local fn, err = loadstring(body)
	if not fn then
		done()
		return notify(e[1] .. " failed to start: " .. tostring(err))
	end
	done()   -- before running, so a script that re-runs the loader is not blocked
	local okRun, runErr = pcall(fn)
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

local function picker(gameName, list)
	local root = guiRoot()
	local gui, holder
	if root and root:IsA("LayerCollector") then
		holder = root                     -- some executors hand back a ScreenGui
	else
		gui = make("ScreenGui", {
			Name = "ZenXLoader", ResetOnSpawn = false, IgnoreGuiInset = true,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1000,
		}, nil)
		pcall(function() gui.Parent = root end)
		if not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end
		holder = gui
	end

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

-- ─── main ────────────────────────────────────────────────────────────────────
local gid = game.GameId
gid = ALIAS[gid] or gid
local info = GAMES[gid] or GAMES[PLACES[game.PlaceId] or -1]
if not info then
	done()
	return notify("No ZenX script for this game yet (PlaceId " .. tostring(game.PlaceId) .. ").")
end

local gameName, list = info[1], info[2]
quiet = info.quiet == true
if not quiet then
	print(("[ZenX loader %s] %s | GameId %d | PlaceId %d"):format(LOADER_VERSION, gameName, game.GameId, game.PlaceId))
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
if not entry and #list > 1 then entry = picker(gameName, list) end

if not entry then return done() end
if entry.needs and not entry.needs() then
	done()
	return notify(entry.hint or (entry[1] .. " needs setup first."))
end
run(entry, gameName)
