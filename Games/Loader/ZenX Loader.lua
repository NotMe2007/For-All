--[[
	ZenX Studio public loader
	-------------------------------------------------------------------------------
	One loadstring for every ZenX game. Finds the game's scripts by GameId:
	  - one script  -> loads it straight away
	  - more        -> a small picker; the first entry (the main hub) loads by
	                   itself after AUTO_SECONDS unless the user hovers / clicks
	Served as plain source from For-All: Games/Loader/ZenX Loader.lua
	The jnkie stub script is just: loadstring(game:HttpGet(<that raw url>))()
	so adding a game or an extra = edit this table + push. No jnkie dashboard.

	Skip the picker: getgenv().ZenX_Pick = "Booth Sniper" (entry name or number)
	before the loadstring.

	Entry sources:
	  jnkie  = "<hash>"   -> api.jnkie.com/.../luascripts/public/<hash>/download
	  forall = "Games/..." -> raw For-All file (path as in the repo, spaces ok)
	  url    = "https://..."
	ownKey = true: the script has its own key window, leave SCRIPT_KEY alone.
	needs  = function -> false shows `hint` instead of loading.
]]

if not game:IsLoaded() then game.Loaded:Wait() end

local G = (getgenv and getgenv()) or _G
if G.__ZENX_PUBLIC_LOADER then return end
G.__ZENX_PUBLIC_LOADER = true

local LOADER_VERSION = "V1"
local JNKIE = "https://api.jnkie.com/api/v1/luascripts/public/%s/download"
local FORALL = "https://raw.githubusercontent.com/NotMe2007/For-All/main/"
local AUTO_SECONDS = 15

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local function notify(text)
	warn("[ZenX] " .. text)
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

-- GameId (universe) -> { name, { entries } }
local GAMES = {
	[1202096104] = { "Driving Empire", {
		{ "Main hub", jnkie = "c40fe1cd7698bc6bc8b1f96169a26d734c0ea64501fbafff675804f85d48d7cc" },
	} },
	[3317771874] = { "Pet Simulator 99", {
		{ "Main hub", "farming, eggs, events, quests",
			jnkie = "e3794d591ea2381618c0b576fad63d790dec2b7c2595f1a75982ce9c5ac945ab" },
		{ "Booth Sniper", "trading plaza sniper, hops servers (free key)",
			jnkie = "9de577cc4b8c88f3311b1383c0a9b60a3f4277c0cf12f1e4e4d6c1b73aa4376b",
			ownKey = true, needs = sniperConfigured, hint = SNIPER_HINT },
		{ "Booth Sniper VIP", "same sniper, no limits (VIP key)",
			jnkie = "136f660b3ad4794bdc53aca0a395d188806b81dabd8b6a31594044a7f01c3b84",
			ownKey = true, needs = sniperConfigured, hint = SNIPER_HINT },
	} },
	[4987856151] = { "Wanted", {
		{ "Main hub", jnkie = "1428bef9d22c054dc9f7c2d63d9360e8f228fc2cba1dbe0fe4c648fa7e455aad" },
	} },
	[4777817887] = { "Blade Ball", {
		{ "Main hub", jnkie = "fedf295a2f84abafb65418aa0a71f1f4ee597a8bb43a93e7c8b586dded08b986" },
	} },
	[6409513651] = { "Anime Warriors III", {
		{ "Main hub", jnkie = "49ed2b30735c5526699617d373a80e49f34504b13606b3d7a92b5746b0844f4c" },
	} },
	[9582636207] = { "Watch Number Go Up", {
		{ "Main hub", jnkie = "f9426ecf52a3e3418af4b0e6c8f632d372cc1bba09b25781c428c0a50d7613d7" },
	} },
	[8243724761] = { "Farm a Fish", {
		{ "Main hub", jnkie = "4b11a094ed5bdc4603772910eb707219dddea13fb1206c69ba29fee3356aed94" },
	} },
	[10200395747] = { "Grow a Garden 2", {
		{ "Main hub", jnkie = "2d7044aa2160636f187a0fc3a14634598d613b62843cdf4648d083c43e092883" },
	} },
	[10563114921] = { "Steal An Egg", {
		{ "Main hub", jnkie = "791d780fbc9ccd5a82d96ece343e46507044d32f034d2a593e727302aa193e3c" },
	} },
	[9195537400] = { "Hunt Giant Fish", {
		{ "Main hub", jnkie = "f44981fb113b01734ec8ba04030a6fac2f740decab01e41407a1e0d3e1814661" },
	} },
	[7848646653] = { "Break Your Bones", {
		{ "Main hub", jnkie = "56126cdb4bf8780cccc1accce25cc8ce193ef9d8ec9aaa1a999582da5ca748fb" },
	} },
	[9511524806] = { "Reeled", {
		{ "Main hub", jnkie = "e710ed5bddb18dfaa0942569e38c6b05433d02ab87b62d13cf15237533274aea" },
	} },
	[10008606756] = { "Claw Fishing", {
		{ "Main hub", jnkie = "5844c7e42cc423cdb45af7a7b41bee367ca0728b17f11dabdb2bb7d45b35fbcb" },
	} },
}

-- other universes that use a game's scripts
local ALIAS = {
	[9753559254] = 4777817887,   -- Blade Ball place 101792363513541
}

-- PlaceId -> GameId, for when GameId reads 0 (same places as the old jnkie loader)
local PLACES = {
	[3351674303] = 1202096104, [5918142776] = 1202096104, [12633809000] = 1202096104,
	[71775212858107] = 1202096104,
	[8737899170] = 3317771874, [13764885284] = 3317771874, [15502339080] = 3317771874,
	[15588442388] = 3317771874, [16498369169] = 3317771874, [17503543197] = 3317771874,
	[90139951126997] = 3317771874, [95635359880599] = 3317771874, [99703032952567] = 3317771874,
	[119454325063278] = 3317771874, [131952481663528] = 3317771874, [140403681187145] = 3317771874,
	[14438406081] = 4987856151,
	[15144787112] = 4777817887, [15234596844] = 4777817887, [16281300371] = 4777817887,
	[97204747083036] = 4777817887, [101792363513541] = 4777817887,
	[18923620224] = 6409513651,
	[78491332555415] = 9582636207,
	[91296119701853] = 8243724761, [103967585774012] = 8243724761,
	[97598239454123] = 10200395747,
	[107778070777162] = 10563114921,
	[115511501544785] = 9195537400,
	[123821081589134] = 7848646653,
	[137783946150684] = 9511524806,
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
	local url = sourceUrl(e)
	local ok, body = pcall(game.HttpGet, game, url)
	if not ok or type(body) ~= "string" or #body == 0 then
		done()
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
print(("[ZenX loader %s] %s | GameId %d | PlaceId %d"):format(LOADER_VERSION, gameName, game.GameId, game.PlaceId))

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
