--[[
=====================================================================================
	ZenX Studio - Config System (reusable)
	-------------------------------------------------------------------------------
	Drop-in named-config manager for any ZenX/SeneX (Rayfield-API) script.

	Saves under:
	  ZenX_Studio/<GameName>/Accounts/<UserId>/<configName>.json   this account (default)
	  ZenX_Studio/<GameName>/<configName>.json                      global (all accounts)
	Autoload pointers:
	  ZenX_Studio/<GameName>/Accounts/<UserId>/autoload.txt   this account (wins)
	  ZenX_Studio/<GameName>/autoload.txt                      all accounts (fallback)

	The "Save as Global (all accounts)" toggle picks where Create/Overwrite and Set
	Autoload write. Global configs show in the list as "[Global] name"; picking one
	flips the toggle to match (flip it back after picking to copy a config across).
	Configs + autoload.txt from before per-account saving sit in the game folder, so
	they simply count as global and keep working on every account.
	Accounts are keyed on the Roblox UserId read at runtime - never a hardcoded name.
	If the UserId can't be read, everything falls back to global (the old behaviour).

	After a server hop or a rejoin it loads the hub again with the switches as they were
	(see "Reload after a server hop" below). reload.txt is that note, not a config.

	It builds a whole "Configuration" tab (config list + name input, Create/Load/
	Delete/Refresh, Global toggle, Autoload set/clear + status, and optional Unload +
	Discord buttons), and auto-loads the saved autoload config on launch.

	-------------------------------------------------------------------------------
	PER-GAME SETUP - this is the ONLY thing you change per script:
	-------------------------------------------------------------------------------
	You give it two functions:
	  GetData()        -> returns a plain table of everything you want saved.
	  ApplyData(data)  -> receives that table back and applies it to your state.

	Keep the SAME keys in both. Only put JSON-safe values (booleans, numbers,
	strings, and tables/arrays of those) - NOT Instances, Color3, functions, etc.
	(For a Color3, save {r,g,b}; rebuild it in ApplyData.)

	USAGE:
	-------------------------------------------------------------------------------
	local SeneX = loadstring(game:HttpGet(".../SeneX.lua"))()
	local Window = SeneX:CreateWindow({ Name = "ZenX | Fisch" })
	-- ... build your tabs/toggles/sliders, keeping their state in your own tables ...

	local ZenXConfig = loadstring(game:HttpGet(
	    "https://raw.githubusercontent.com/NotMe2007/For-All/main/My%20own%20rayfield/ZenX_Config.lua"
	))()

	ZenXConfig.Setup({
	    Window   = Window,
	    Library  = SeneX,          -- optional: enables notifications + the Unload button
	    GameName = "Fisch",        -- becomes the subfolder under ZenX_Studio
	    Discord  = "https://discord.gg/yourinvite",   -- optional

	    GetData = function()
	        return {
	            Settings   = Settings,        -- your own tables
	            Toggles    = Toggles,
	            WalkSpeed  = Character.WalkSpeed,
	            Fly_Speed  = Character.Fly_Speed,
	            -- ...whatever this game needs...
	        }
	    end,

	    -- ApplyData receives (data, apply). Wrap each field in apply("Label", fn):
	    -- every apply() runs in isolation, so if the script CHANGED and a setting/UI
	    -- element no longer exists, only THAT line is skipped - the rest still load,
	    -- and the user gets a "Script Updated" popup instead of a broken config.
	    ApplyData = function(data, apply)
	        apply("Settings",  function() if data.Settings  then Settings  = data.Settings  end end)
	        apply("Toggles",   function() if data.Toggles   then Toggles   = data.Toggles   end end)
	        apply("WalkSpeed", function()
	            if data.WalkSpeed then
	                Character.WalkSpeed = data.WalkSpeed
	                if D.WalkSpeedSlider then D.WalkSpeedSlider:Set(data.WalkSpeed) end -- keep UI in sync
	            end
	        end)
	        apply("Fly Speed", function() if data.Fly_Speed then Character.Fly_Speed = data.Fly_Speed end end)
	        -- (A plain monolithic ApplyData without `apply` still works - it just loads
	        --  up to the first error instead of skipping only the dead field.)
	    end,

	    OnUnload = function()   -- optional: your own cleanup for the Unload button
	        -- for _, t in ipairs(getgenv().MyLoops or {}) do task.cancel(t) end
	        -- for _, c in ipairs(getgenv().MyConns or {}) do c:Disconnect() end
	    end,

	    OnPartialLoad = function(skipped)  -- optional: fires when a load skipped removed
	        -- settings (skipped = list of labels). e.g. trigger your ZenX_Gate update here.
	    end,
	})

	Returns a handle if you want to drive it from code too:
	  Save(name, global)   global = true/false, nil = the toggle (or a "[Global] " prefix)
	  Load(name, scope)    scope  = "account" / "global", nil = this account first, then global
	  Delete(name, scope)  scope nil = the "[Global] " prefix, else the toggle (never falls back)
	  List()               the dropdown list ("name" = this account, "[Global] name" = global)
	  Refresh()            re-read the list + autoload status
	  Autoload()           -> name, "account"/"global" (where the config lives), or nil
	  Tab                  the Configuration tab
	  Export()             -> the settings as one line of text ("ZenXConfig1:<game>:<json>"), or nil
	  Import(text)         load such a line (refused when it is another game's) -> true / false
	  Folder               the GLOBAL game folder (ZenX_Studio/<GameName>) - unchanged
	  AccountFolder        this account's folder, or nil when the UserId couldn't be read
=====================================================================================
]]

local HttpService = game:GetService("HttpService")

local ZenXConfig = {}
local ROOT = "ZenX_Studio"
local GLOBAL_TAG = "[Global] "   -- list prefix for configs shared by every account
-- Account autoload pointer values. sanitize() strips < > and :, so no saved config can
-- be named "<off>" or start with "global:" - the markers can't collide with a name.
local AUTOLOAD_OFF = "<off>"     -- this account skips the global autoload
local GLOBAL_PTR = "global:"     -- "global:farm" = this account autoloads [Global] farm

-- Are the executor filesystem functions present? (weak UNC executors may lack them)
local function fsReady()
	return type(isfolder) == "function" and type(makefolder) == "function"
		and type(isfile) == "function" and type(readfile) == "function"
		and type(writefile) == "function" and type(listfiles) == "function"
end

-- Strip characters that aren't valid in a folder/file name.
local function sanitize(name)
	name = tostring(name or "Unknown")
	name = name:gsub('[<>:"/\\|%?%*%c]', "_")
	name = name:gsub("%s+$", "")
	if name == "" then name = "Unknown" end
	return name
end

local function trim(s)
	s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	return s
end

-- This account's folder name = its Roblox UserId, or nil (then everything is global).
-- Keyed on the id, never the name: names change, and hubs run on every account.
local function accountId()
	local ok, id = pcall(function() return game:GetService("Players").LocalPlayer.UserId end)
	id = ok and tonumber(id) or nil
	if id and id > 0 then return tostring(math.floor(id)) end
	return nil
end

-- ── Reload after a server hop ───────────────────────────────────────────────────────
-- A hop or a rejoin starts Roblox's scripts from zero, so the hub is gone in the new
-- server. This brings it back: the official line is queued for the next teleport, and
-- reload.txt (this account) says whether it should run and how the switches stood.
--   on by default, "Reload After A Server Hop" in the Configuration tab turns it off
--   same game only, and only while the hub is running (unload = it stays away)
--   opts.Reload = false : the hub does this itself
--   opts.NoResume = { FlagName = true } : a switch that must be off again after a hop
local OFFICIAL_LINE = 'loadstring(game:HttpGet("https://jnkie.com/loaders/zenx-studios"))()'
local RELOAD_FRESH = 180      -- s: an older reload.txt is from a session that ended
local RELOAD_EVERY = 20       -- s between two saves
local QUICK_STAY = 45         -- s: a shorter stay in a server counts as a quick hop
local QUICK_MAX = 8           -- this many quick hops in a row = the switches stay off once
-- These hubs had their own reload before this one; two at once would load the hub twice.
-- true = theirs always runs, this one stays out. "late" = theirs only runs in some cases
-- (a raid, the farm switch, a staff hop), so this one waits and loads only if nothing did.
local OWN_RELOAD = {
	[4658598196] = true,  -- Attack on Titan Revolution
	[5844593548] = true,  -- Anime Reborn
	[10774333764] = true, -- Anime Nexus RNG
	[7848646653] = true,  -- Break Your Bones
	[10774783691] = true, -- Beyond the Hive
	[903807016] = "late",   -- ERLC
	[8108508529] = true,  -- Hatch 99 Chickens
	[10673920146] = true, -- Gorilla Warfare
	[9195537400] = "late",  -- Hunt Giant Fish
	[6760085372] = "late",  -- Jujutsu: Zero
	[10779087032] = "late", -- Loot Pixel Dungeons
	[2316994223] = true,  -- Pet Simulator X
	[10773907070] = "late", -- RoChess
	[10768172922] = true, -- RoWorld
	[7599404611] = "late", [8942664819] = "late", -- Route 06
	[10768934591] = true, -- TrenchLine
	[10775377114] = true, -- Tumble Dash
	[7174773198] = true,  -- Vox Seas
	[985731078] = true,   -- World // Zero
	[4987856151] = true,  -- Wanted
	[3317771874] = true,  -- Pet Simulator 99 (the Classic event hub)
}
local LATE_WAIT = 20          -- s the "late" ones get for their own reload
-- switches their hub never saves (one-time things, or the game's own settings)
local NO_RESUME = {
	[10779029179] = { BAC_Code = true, BAC_Steady = true },  -- Be a Cheater
	[10771732431] = { FC_Code = true, FC_Tp = true, FC_Climb = true, FC_Surprise = true },  -- Fight Chickens
}

-- ── Anti-AFK: the game's own idle timer ─────────────────────────────────────────────
-- Roblox's idle kick is one thing (each hub's own Anti-AFK), but these games also count by
-- themselves and move an idle player to a new server after 15 to 20 minutes. Each has one
-- InputBegan listener that only notes the time; running that one every few minutes keeps
-- the player in the server. Script name = where that listener lives (read in the game's code).
--   opts.StayInServer = false : the hub does this itself
local IDLE_TIMER = {
	[1831550657] = "AntiAFKClientHelper",            -- Creatures of Sonaria, 1080 s
	[1202096104] = "PlayerIdleDetectionController",  -- Driving Empire
	[8108508529] = "AutoRejoin",                     -- Hatch 99 Chickens, 1190 s
	[6760085372] = "PlayerDataController",           -- Jujutsu: Zero, 1080 s
	[2316994223] = "Idle Tracking",                  -- Pet Simulator X, 1185 s
	[10503838245] = "IdleRefreshController",         -- Pop & Collect, 1080 s
	[10771732431] = "AutoRejoinClient",              -- Fight Chickens, 1140 s
	[10779087032] = "QoLClient",                     -- Loot Pixel Dungeons, 1110 s
}
local IDLE_EVERY = 240        -- s between two resets

-- -> true when the listener was found and ran
local function resetIdleTimer(scriptName)
	local ok, hit = pcall(function()
		local input = { UserInputType = Enum.UserInputType.MouseButton3, UserInputState = Enum.UserInputState.Begin,
			KeyCode = Enum.KeyCode.Unknown }
		local found = false
		for _, c in ipairs(getconnections(game:GetService("UserInputService").InputBegan)) do
			local fn = c.Function
			if type(fn) == "function" then
				local from = tostring(debug.info(fn, "s")):match("([^%.]+)$")
				if from == scriptName and pcall(fn, input, false) then found = true end
			end
		end
		return found
	end)
	return ok and hit == true
end

-- Roblox's own idle kick (20 minutes without input). It hangs on one listener of its own on
-- LocalPlayer.Idled, the only one without a readable function; switched off = no kick. The
-- game's own listeners and the hub's are left alone.
-- -> true only when it is there and really off (some executors don't show it, or can't)
local function holdRobloxIdle(held)
	local off = false
	local ok, list = pcall(function()
		return getconnections(game:GetService("Players").LocalPlayer.Idled)
	end)
	for _, c in ipairs(ok and type(list) == "table" and list or {}) do
		local good, isOff = pcall(function()
			if type(c.Function) == "function" or c.LuaConnection == true then return nil end
			if c.Enabled == true or (c.Enabled == nil and next(held) == nil) then
				c:Disable()
				held[c] = true
			end
			return c.Enabled == false
		end)
		if not good then return false end
		if isOff == false then return false end
		off = off or isOff == true
	end
	return off
end

-- The way without getconnections: a right click through VirtualUser when Roblox says idle.
-- Asking for VirtualUser creates it, and some anticheats kick for that. So it is only created
-- when the listener can't be switched off, and never in the games below.
local NO_VIRTUAL_USER = {
	[9929870476] = true,   -- My Cafe
	[10774333764] = true,  -- Anime Nexus RNG
	[10773907070] = true,  -- RoChess
	[3498637623] = true,   -- Zach's Service Station
	[10771718882] = true,  -- Corporate Business Empire
	[10673920146] = true,  -- Gorilla Warfare
	[903807016] = true,    -- ERLC
	[4791585001] = true,   -- HELLMET
	[10779029179] = true,  -- Be a Cheater
	[10779087032] = true,  -- Loot Pixel Dungeons
	[4777817887] = true,    -- Blade Ball
	[9753559254] = true,    -- Blade Ball
	[6706783149] = true,    -- Blade Ball
	[6894451805] = true,    -- Blade Ball
	[10563114921] = true,   -- Steal An Egg
}
local function clickRobloxIdle(create)
	pcall(function()
		local vu = game:FindService("VirtualUser")
		if not vu and create and not NO_VIRTUAL_USER[game.GameId] then vu = game:GetService("VirtualUser") end
		if not vu then return end
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end)
end

local function env()
	local ok, g = pcall(function() return getgenv() end)
	return ok and type(g) == "table" and g or _G
end

-- What runs in the next server. Returns nil when this copy was not started by the
-- official loader (a test copy), unless getgenv().ZenX_ReloadSource says what to run.
local function reloadSource()
	local g = env()
	local own = g.ZenX_ReloadSource
	if type(own) == "string" and own ~= "" then
		return "g.ZenX_ReloadSource = " .. string.format("%q", own) .. "\n" .. own
	end
	if g.__ZENX_PROGRESS == nil then return nil end   -- set by the public loader in this client
	local k = g.SCRIPT_KEY
	if type(k) ~= "string" or k == "" or #k > 200 then k = "KEYLESS" end
	return "g.SCRIPT_KEY = g.SCRIPT_KEY or " .. string.format("%q", k) .. "\n" .. OFFICIAL_LINE
end

local function reloadScript(path, source, late)
	return table.concat({
		"-- ZenX: load the hub again after a server hop",
		"local g = (getgenv and getgenv()) or _G",
		"if g.__ZENX_BACK_RAN then return end",
		"g.__ZENX_BACK_RAN = true",
		late and "" or "g.__ZENX_BACK = true",   -- Setup puts the switches back (also when the player's autoexec loads the hub)
		"if not game:IsLoaded() then game.Loaded:Wait() end",
		"local t0 = os.clock()",
		"while game.GameId == 0 and os.clock() - t0 < 10 do task.wait(0.1) end",
		("if game.GameId ~= %d then return end"):format(game.GameId),
		("local ok, d = pcall(function() return game:GetService(\"HttpService\"):JSONDecode(readfile(%q)) end)"):format(path),
		("if not (ok and type(d) == \"table\" and d.on == true and math.abs(os.time() - (tonumber(d.t) or 0)) < %d) then return end"):format(RELOAD_FRESH),
		"-- something else loads it already (the player's autoexec, the hub's own reload)",
		"t0 = os.clock()",
		("while os.clock() - t0 < %d do"):format(late and LATE_WAIT or 4),
		"\tif g.__ZENX_PUBLIC_LOADER or g.__ZENX_PROGRESS or g.__ZENX_SETUP then return end",
		"\ttask.wait(0.25)",
		"end",
		"g.__ZENX_BACK = true",
		source,
	}, "\n")
end

function ZenXConfig.Setup(opts)
	assert(type(opts) == "table", "ZenXConfig.Setup expects an options table")
	local Window = assert(opts.Window, "ZenXConfig: Window is required")
	local Library = opts.Library
	local GameName = sanitize(opts.GameName or "Unknown")
	local GetData = opts.GetData or function() return {} end
	local ApplyData = opts.ApplyData or function() end
	local ext = ".json"
	local autoloadFile = "autoload.txt"
	local gameFolder = ROOT .. "/" .. GameName
	local uid = accountId()
	local accountFolder = uid and (gameFolder .. "/Accounts/" .. uid) or nil
	local globalAutoload = gameFolder .. "/" .. autoloadFile
	local accountAutoload = accountFolder and (accountFolder .. "/" .. autoloadFile) or nil
	local saveGlobal = false -- the "Save as Global (all accounts)" toggle

	local function notify(title, content)
		if opts.Notify then
			pcall(opts.Notify, title, content)
		elseif Library and Library.Notify then
			pcall(function() Library:Notify({ Title = title, Content = content, Duration = 4 }) end)
		end
	end

	-- Create the folders a scope writes into (nested - make each level).
	local function ensureFolders(scope)
		pcall(function()
			if not isfolder(ROOT) then makefolder(ROOT) end
			if not isfolder(gameFolder) then makefolder(gameFolder) end
			if scope == "account" and accountFolder then
				if not isfolder(gameFolder .. "/Accounts") then makefolder(gameFolder .. "/Accounts") end
				if not isfolder(accountFolder) then makefolder(accountFolder) end
			end
		end)
	end

	local fs = fsReady()
	if fs then
		-- the global game folder up front; an account folder only once it's written to
		ensureFolders("global")
	else
		notify("Config", "This executor is missing filesystem functions - configs can't be saved here.")
	end

	local function folderOf(scope)
		if scope == "account" and accountFolder then return accountFolder end
		return gameFolder
	end
	local function pathOf(name, scope)
		return folderOf(scope) .. "/" .. name .. ext
	end
	local function exists(path)
		local ok, has = pcall(isfile, path)
		return ok and has == true
	end
	-- What new saves default to: the toggle, or global when there is no account folder.
	local function defaultScope()
		if saveGlobal or not accountFolder then return "global" end
		return "account"
	end
	-- How a config shows in the list / notifications.
	local function shown(name, scope)
		if scope == "global" and accountFolder then return GLOBAL_TAG .. name end
		return name
	end

	-- Saved config names in one folder (without extension, skipping autoload.txt).
	local function namesIn(folder)
		local names = {}
		if not fs then return names end
		local ok, files = pcall(listfiles, folder)
		if ok and type(files) == "table" then
			for _, file in ipairs(files) do
				file = tostring(file)
				if not file:find(autoloadFile, 1, true) then
					local name = file:match("([^\\/]+)%" .. ext .. "$")
					if name then table.insert(names, name) end
				end
			end
		end
		table.sort(names)
		return names
	end

	-- The dropdown list: this account's configs by plain name, then "[Global] name".
	local function listConfigs()
		local list = {}
		if accountFolder then
			for _, name in ipairs(namesIn(accountFolder)) do list[#list + 1] = name end
		end
		for _, name in ipairs(namesIn(gameFolder)) do list[#list + 1] = shown(name, "global") end
		return list
	end

	-- "[Global] farm" -> "farm", "global"   |   "farm" -> "farm", nil (scope not chosen)
	-- No trimming: list entries are exact file names, and an old config saved as
	-- "farm .json" must still be found. Typed names are trimmed by the input box.
	local function parseEntry(entry)
		entry = tostring(entry or "")
		if entry:sub(1, #GLOBAL_TAG) == GLOBAL_TAG then
			return entry:sub(#GLOBAL_TAG + 1), "global"
		end
		return entry, nil
	end
	local function blank(name) return not name:find("%S") end

	-- The file name a config sits under in one scope: the exact name if that file
	-- exists (older saves kept odd names), else the sanitized name Save writes, so a
	-- typed "pvp: fast" finds "pvp_ fast". -> name, found
	local function locate(name, scope)
		if exists(pathOf(name, scope)) then return name, true end
		local clean = sanitize(name)
		if clean ~= name and exists(pathOf(clean, scope)) then return clean, true end
		return name, false
	end

	-- Find an existing config -> name, scope, found. An explicit scope is the only
	-- place looked; nil = this account first, then global (a legacy/global config of
	-- the same name is still found).
	local function find(name, scope)
		if not accountFolder then scope = "global" end
		if scope then
			local located, found = locate(name, scope)
			return located, scope, found
		end
		local located, found = locate(name, "account")
		if found then return located, "account", true end
		located, found = locate(name, "global")
		return located, "global", found
	end

	-- "not found" + where a copy of that name DOES exist (picking it from the list
	-- flips the toggle to match).
	local function notFound(name, scope, text)
		local msg = text or ("Config '" .. shown(name, scope) .. "' not found.")
		if accountFolder then
			local other = scope == "global" and "account" or "global"
			local located, found = locate(name, other)
			if found then msg = msg .. " There is a '" .. shown(located, other) .. "' - pick it from the list." end
		end
		notify("Config", msg)
	end

	-- global: true / false, or nil = a "[Global] " prefix on the name, else the toggle.
	-- -> true, scope, saved name   |   false
	local function saveConfig(entry, global)
		if not fs then notify("Config", "Saving unavailable on this executor."); return false end
		local name, tagScope = parseEntry(entry)
		if blank(name) then notify("Config", "Enter a config name first."); return false end
		name = sanitize(name)
		local scope
		if global == nil then
			scope = tagScope or defaultScope()
		else
			scope = global and "global" or "account"
		end
		if not accountFolder then scope = "global" end
		local ok, encoded = pcall(function() return HttpService:JSONEncode(GetData()) end)
		if not ok then notify("Config", "Couldn't encode config (non-JSON value in GetData?)."); return false end
		ensureFolders(scope)
		local wok = pcall(writefile, pathOf(name, scope), encoded)
		if wok then
			local where = (scope == "global" and accountFolder) and " for all accounts" or ""
			notify("Config", "Saved '" .. shown(name, scope) .. "'" .. where .. ".")
			return true, scope, name
		end
		notify("Config", "Failed to write config file.")
		return false
	end

	local applyLoaded   -- below loadConfig (it uses it)

	local function loadConfig(entry, scope)
		if not fs then return false end
		local name, tagScope = parseEntry(entry)
		if blank(name) then notify("Config", "Pick or name a config first."); return false end
		local found
		name, scope, found = find(name, scope or tagScope)
		if not found then notFound(name, scope); return false end
		local label = shown(name, scope)
		local path = pathOf(name, scope)
		local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
		if not ok or type(data) ~= "table" then notify("Config", "Config '" .. label .. "' is corrupt."); return false end
		return applyLoaded(data, "'" .. label .. "'")
	end

	-- Apply a decoded config table (a saved file or pasted settings). label = how the
	-- notifications name it.
	function applyLoaded(data, label)
		-- Graceful / partial load: if the script updated and a saved setting no longer
		-- exists, we skip just that field instead of dropping the whole config. Each
		-- apply() call is isolated so one dead field can't abort the rest.
		local skipped = {}
		local function apply(labelOrFn, maybeFn)
			local fieldLabel, fn
			if type(labelOrFn) == "function" then
				fn, fieldLabel = labelOrFn, "a setting"
			else
				fieldLabel, fn = tostring(labelOrFn), maybeFn
			end
			if type(fn) ~= "function" then return end
			local aok = pcall(fn)
			if not aok then table.insert(skipped, fieldLabel) end
		end

		local runOk = pcall(ApplyData, data, apply)
		if not runOk then
			-- Monolithic ApplyData (no `apply` wrapping) that errored partway: it loaded
			-- whatever ran before the error. Treat as a graceful partial, not a failure.
			table.insert(skipped, "one or more removed settings")
		end

		if #skipped > 0 then
			local list = table.concat(skipped, ", ")
			notify("Script Updated", "Loaded " .. label .. ", but " .. #skipped ..
				" saved setting(s) no longer exist and were skipped (" .. list ..
				"). Please update to the latest version.")
			if opts.OnPartialLoad then pcall(opts.OnPartialLoad, skipped) end
			return true
		end

		notify("Config", "Loaded " .. label .. ".")
		return true
	end

	-- Remove a file; without delfile, empty it (an empty pointer reads as unset).
	local function removeFile(path)
		if not (fs and path and exists(path)) then return false end
		if type(delfile) == "function" and pcall(delfile, path) then return true end
		return (pcall(writefile, path, ""))
	end

	-- Deletes ONLY in the scope asked for (else the "[Global] " prefix, else the toggle),
	-- never falling back: pressing Delete twice on "farm" must not then take the
	-- "[Global] farm" every account uses.
	local function deleteConfig(entry, scope)
		if not fs then return false end
		local name, tagScope = parseEntry(entry)
		if blank(name) then notify("Config", "Pick or name a config first."); return false end
		local found
		name, scope, found = find(name, scope or tagScope or defaultScope())
		if not found then notFound(name, scope); return false end
		if type(delfile) ~= "function" then notify("Config", "Deleting unavailable on this executor."); return false end
		if not pcall(delfile, pathOf(name, scope)) then notify("Config", "Failed to delete '" .. shown(name, scope) .. "'."); return false end
		notify("Config", "Deleted '" .. shown(name, scope) .. "'.")
		return true
	end

	-- ── Autoload pointers ───────────────────────────────────────────────────────
	local function readPointer(path)
		if not (fs and path) then return nil end
		local ok, text = pcall(function() if isfile(path) then return readfile(path) end end)
		if not ok or type(text) ~= "string" then return nil end
		-- trailing whitespace only (the newline), like the old autoload reader: a
		-- config name can start with a space
		text = text:gsub("%s+$", "")
		if text == "" then return nil end
		return text
	end

	-- What loads on launch here -> name, configScope, pointerScope. The account pointer
	-- wins; then the global one. (nil, nil, "account") = this account opted out.
	local function currentAutoload()
		local p = readPointer(accountAutoload)
		if p == AUTOLOAD_OFF then return nil, nil, "account" end
		if p then
			if p:sub(1, #GLOBAL_PTR) == GLOBAL_PTR then return p:sub(#GLOBAL_PTR + 1), "global", "account" end
			return p, "account", "account"
		end
		-- legacy autoload.txt (plain name) = a config in the game folder = global
		p = readPointer(globalAutoload)
		if p then return p, "global", "global" end
		return nil
	end

	local function autoloadStatus()
		if not fs then return "Autoload: unavailable on this executor" end
		local name, scope, from = currentAutoload()
		if not name then
			if from == "account" then return "Autoload: off for this account" end
			return "Autoload: none"
		end
		if not accountFolder then return "Autoload: " .. name end
		return "Autoload: " .. shown(name, scope) .. (from == "global" and "  (all accounts)" or "  (this account)")
	end

	local reloadStop, idleStop   -- below (the Unload button uses them)

	-- ── Build the Configuration tab ─────────────────────────────────────────────
	local Tab = Window:CreateTab(opts.TabName or "Configuration", opts.TabIcon or "user-cog")
	local ConfigName = ""
	local scopeToggle, statusLabel

	Tab:CreateSection("Configs (" .. GameName .. ")")

	local dropdown = Tab:CreateDropdown({
		Name = "Config List",
		Options = listConfigs(),
		CurrentOption = {},
		MultipleOptions = false,
		Search = true,
		Callback = function(v)
			ConfigName = (type(v) == "table" and v[1]) or v or ""
			-- the toggle follows the picked config, so Overwrite / Set Autoload hit THAT one
			if scopeToggle then
				local _, tagScope = parseEntry(ConfigName)
				local wantGlobal = tagScope == "global"
				if wantGlobal ~= saveGlobal then scopeToggle:Set(wantGlobal) end
			end
		end,
	})

	Tab:CreateInput({
		Name = "Config Name",
		PlaceholderText = "Enter a name...",
		RemoveTextAfterFocusLost = false,
		Callback = function(t)
			t = trim(t)
			if t ~= "" then ConfigName = t end
		end,
	})

	if accountFolder then
		scopeToggle = Tab:CreateToggle({
			Name = "Save as Global (all accounts)",
			CurrentValue = false,
			Ext = true,
			Callback = function(v) saveGlobal = v and true or false end,
		})
	end

	local function refresh()
		pcall(function() dropdown:Refresh(listConfigs()) end)
		if statusLabel then pcall(function() statusLabel:Set(autoloadStatus()) end) end
	end

	Tab:CreateButton({ Name = "Create / Overwrite Config", Callback = function()
		local ok, scope, name = saveConfig(ConfigName, saveGlobal)
		if ok then
			-- point at what was written (sanitized name + scope) for Load / Set Autoload
			ConfigName = shown(name, scope)
			refresh()
		end
	end })
	Tab:CreateButton({ Name = "Load Config", Callback = function()
		-- the "[Global] " tag, else the toggle; with the toggle off a name that only
		-- exists globally (e.g. a config from before per-account saving) still loads
		local _, tagScope = parseEntry(ConfigName)
		loadConfig(ConfigName, tagScope or (saveGlobal and "global") or nil)
	end })
	Tab:CreateButton({ Name = "Delete Config", Callback = function()
		if deleteConfig(ConfigName) then refresh() end
	end })
	Tab:CreateButton({ Name = "Refresh List", Callback = refresh })

	Tab:CreateSection("Autoload")
	statusLabel = Tab:CreateLabel(autoloadStatus())
	Tab:CreateButton({ Name = "Set Current as Autoload", Callback = function()
		if not fs then return end
		local name, tagScope = parseEntry(ConfigName)
		if blank(name) then notify("Config", "Pick or name a config first."); return end
		-- the "[Global] " tag, else the toggle - no fallback, so the pointer always
		-- names the config the user meant
		local scope, found
		name, scope, found = find(name, tagScope or defaultScope())
		if not found then
			notFound(name, scope, "Save '" .. shown(name, scope) .. "' first, then set it as autoload.")
			return
		end
		if scope == "global" and (saveGlobal or not accountFolder) then
			-- every account; this account follows it too, so drop its own pointer
			ensureFolders("global")
			if not pcall(writefile, globalAutoload, name) then notify("Config", "Failed to write autoload."); return end
			removeFile(accountAutoload)
			notify("Config", "'" .. shown(name, scope) .. "' will auto-load on every account (unless one sets its own).")
		else
			ensureFolders("account")
			local pointer = scope == "global" and (GLOBAL_PTR .. name) or name
			if not pcall(writefile, accountAutoload, pointer) then notify("Config", "Failed to write autoload."); return end
			notify("Config", "'" .. shown(name, scope) .. "' will auto-load on this account.")
		end
		refresh()
	end })
	Tab:CreateButton({ Name = "Clear Autoload", Callback = function()
		if not fs then return end
		if saveGlobal or not accountFolder then
			local had = removeFile(globalAutoload)
			-- an opt-out marker means nothing once the global pointer is gone
			if readPointer(accountAutoload) == AUTOLOAD_OFF then removeFile(accountAutoload) end
			notify("Config", had and "Global autoload cleared (accounts with their own keep theirs)." or "No global autoload set.")
		else
			-- this account only. With a global autoload around, leave an opt-out marker,
			-- otherwise the global one would just kick in here instead.
			if readPointer(globalAutoload) then
				ensureFolders("account")
				pcall(writefile, accountAutoload, AUTOLOAD_OFF)
			else
				removeFile(accountAutoload)
			end
			notify("Config", "Autoload off for this account.")
		end
		refresh()
	end })

	-- ── Share (12-19, Discord ask) ───────────────────────────────────────────────
	-- Settings as one line of text: copy on this device, paste on another (new phone,
	-- new PC, another executor) and they load like a config. "ZenXConfig1:<game>:<json>",
	-- so a line from another game's hub is refused instead of half-applied.
	local SHARE_TAG = "ZenXConfig1"
	-- Copied settings get posted and handed to friends: a webhook link (whoever has it can post
	-- in the channel) or a private server link (whoever has it can join) stays out, as "".
	local function isPrivate(value)
		if type(value) ~= "string" then return false end
		local text = value:lower()
		return (text:find("webhook", 1, true) and text:find("://", 1, true)
			or text:find("linkcode=", 1, true) or text:find("roblox%.com/share")) ~= nil
	end
	local function withoutPrivate(value, depth)
		if isPrivate(value) then return "" end
		if type(value) ~= "table" or depth > 30 then return value end
		local copy = {}
		for key, entry in pairs(value) do copy[key] = withoutPrivate(entry, depth + 1) end
		return copy
	end
	-- Pasting must not wipe the links that are set here: where the text has "", mine stays.
	local function keepMine(pasted, mine, depth)
		if type(pasted) ~= "table" or type(mine) ~= "table" or depth > 30 then return end
		for key, entry in pairs(mine) do
			if isPrivate(entry) then
				if pasted[key] == "" then pasted[key] = entry end
			else
				keepMine(pasted[key], entry, depth + 1)
			end
		end
	end
	local function exportText()
		local ok, encoded = pcall(function() return HttpService:JSONEncode(withoutPrivate(GetData(), 0)) end)
		if not ok or type(encoded) ~= "string" then return nil end
		return SHARE_TAG .. ":" .. GameName .. ":" .. encoded
	end
	local function importText(text)
		text = trim(text)
		if text == "" then return false end
		local tag, game, body = text:match("^(ZenXConfig%d+):([^:]*):(.+)$")
		if not tag then
			notify("Config", "That is not copied ZenX settings. Use 'Copy Settings to Clipboard' on the other device first.")
			return false
		end
		if tag ~= SHARE_TAG then
			notify("Config", "Those settings come from a newer script version. Update the script and paste them again.")
			return false
		end
		if game ~= GameName then
			notify("Config", "Those settings are for " .. game .. ", not " .. GameName .. ".")
			return false
		end
		local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
		if not ok or type(data) ~= "table" then
			notify("Config", "The pasted settings are cut off or broken. Copy them again.")
			return false
		end
		pcall(function() keepMine(data, GetData(), 0) end)
		return applyLoaded(data, "the pasted settings")
	end
	local function copyText(text)
		local set = setclipboard or toclipboard or (syn and syn.write_clipboard)
		if type(set) ~= "function" then return false end
		return (pcall(set, text))
	end

	Tab:CreateSection("Share (another device)")
	Tab:CreateButton({ Name = "Copy Settings to Clipboard", Callback = function()
		local text = exportText()
		if not text then notify("Config", "Couldn't read the settings to copy."); return end
		if copyText(text) then
			notify("Config", "Settings copied, without webhook links. On the other device paste them into 'Paste Settings' below.")
		else
			notify("Config", "This executor can't copy to the clipboard.")
		end
	end })
	Tab:CreateInput({
		Name = "Paste Settings",
		PlaceholderText = "Paste copied settings here...",
		RemoveTextAfterFocusLost = true,
		Callback = function(t)
			if trim(t) ~= "" then importText(t) end
		end,
	})

	if opts.OnUnload or Library or opts.Discord then
		Tab:CreateSection("System")
		if opts.OnUnload or Library then
			Tab:CreateButton({ Name = "Unload Script", Callback = function()
				pcall(reloadStop)   -- unloaded by hand = it stays away after a hop
				pcall(idleStop)
				if opts.OnUnload then pcall(opts.OnUnload) end
				if Library and Library.Destroy then pcall(function() Library:Destroy() end) end
			end })
		end
		if opts.Discord then
			Tab:CreateButton({ Name = "Copy Discord Link", Callback = function()
				if setclipboard then pcall(setclipboard, opts.Discord) end
				notify("Discord", "Invite copied to clipboard.")
			end })
		end
	end

	-- ── Reload after a server hop (see the top) ─────────────────────────────
	local reloadPath = accountFolder and (accountFolder .. "/reload.txt") or nil
	local reloadOffPath = accountFolder and (accountFolder .. "/reload_off.txt") or nil
	local reloadOn = false        -- the switch
	local reloadReady = false     -- the settings are in, so they may be saved
	local reloadData              -- what came along from the last server
	local reloadToken = {}        -- a newer load of the hub takes over
	local reloadQueue = queue_on_teleport or queueonteleport
		or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
	local reloadLate = OWN_RELOAD[game.GameId] == "late"
	local reloadBack = opts.Reload ~= false and fs and reloadPath ~= nil and OWN_RELOAD[game.GameId] ~= true
	local reloadWhat = reloadBack and type(reloadQueue) == "function" and reloadSource() or nil
	local reloadHere = reloadWhat ~= nil   -- nothing to run in the next server = no switch that promises it
	local reloadGood              -- the last settings that could be read
	local reloadQuick = 0         -- quick hops in a row before this server
	local reloadSince = os.clock()
	local noResume = {}
	for _, list in ipairs({ NO_RESUME[game.GameId] or {}, type(opts.NoResume) == "table" and opts.NoResume or {} }) do
		for name, v in pairs(list) do noResume[name] = v end
	end
	env().__ZENX_SETUP = true

	local function flagsNow()
		local out = {}
		local flags = type(Library) == "table" and Library.Flags
		if type(flags) ~= "table" then return out end
		for name, item in pairs(flags) do
			if type(name) == "string" and type(item) == "table" and type(item.CurrentValue) == "boolean" and not noResume[name] then
				out[name] = item.CurrentValue
			end
		end
		return out
	end
	local function reloadSave(on)
		if not reloadHere or env().__ZENX_RELOAD ~= reloadToken then return end
		pcall(function()
			local out = { on = on and reloadOn, t = os.time(), game = game.GameId }
			out.quick = os.clock() - reloadSince < QUICK_STAY and reloadQuick + 1 or 0
			if out.on and reloadReady then
				local okD, data = pcall(GetData)
				local okF, flags = pcall(flagsNow)
				local okE = okD and pcall(function() return HttpService:JSONEncode(data) end)
				if okE then reloadGood = { data = data, flags = okF and flags or nil } end
			end
			-- hopped on before they were in, or GetData failed just now: the last good ones
			local good = reloadGood or reloadData
			if out.on and good then out.data, out.flags = good.data, good.flags end
			local text = HttpService:JSONEncode(out)
			ensureFolders("account")
			writefile(reloadPath, text)
		end)
	end
	function reloadStop()
		if env().__ZENX_RELOAD ~= reloadToken then return end
		reloadSave(false)
		env().__ZENX_RELOAD = nil
	end
	local function reloadRestore()
		local d = reloadData
		if type(d.data) == "table" then applyLoaded(d.data, "your settings from the last server") end
		-- switches a config leaves out on purpose: here they were on a moment ago
		local flags = type(Library) == "table" and Library.Flags
		if type(d.flags) == "table" and type(flags) == "table" then
			for name, value in pairs(d.flags) do
				local item = flags[name]
				if type(value) == "boolean" and not noResume[name] and type(item) == "table"
					and type(item.CurrentValue) == "boolean" and item.CurrentValue ~= value and type(item.Set) == "function" then
					pcall(function() item:Set(value) end)
				end
			end
		end
	end

	-- ── Anti-AFK: Roblox's idle kick + the game's own idle timer (see the top) ─────────────────────
	local idleGuard = opts.StayInServer ~= false
	local idleScript = idleGuard and type(getconnections) == "function" and IDLE_TIMER[game.GameId] or nil
	local idleOffPath = accountFolder and (accountFolder .. "/stay_off.txt") or nil
	local idleToken, idleHeld, idleClick = {}, {}, nil
	function idleStop()
		if env().__ZENX_IDLE == idleToken then env().__ZENX_IDLE = nil end
		if idleClick then idleClick:Disconnect(); idleClick = nil end
		for c in pairs(idleHeld) do pcall(function() c:Enable() end) end
		idleHeld = {}
	end
	if reloadHere or idleGuard then Tab:CreateSection("Server Hops") end
	if idleGuard then
		local idleOn = not (fs and idleOffPath and exists(idleOffPath))
		local last = os.clock() - IDLE_EVERY + 30   -- first one half a minute after the load
		-- the hub was run again in this client: the older copy lets go first
		if type(env().__ZENX_IDLE_STOP) == "function" then pcall(env().__ZENX_IDLE_STOP) end
		env().__ZENX_IDLE, env().__ZENX_IDLE_STOP = idleToken, idleStop
		Tab:CreateToggle({
			Name = "Stay In This Server When AFK",
			CurrentValue = idleOn,
			Ext = true,
			Callback = function(v)
				v = v and true or false
				if v == idleOn then return end
				idleOn = v
				if not v then
					for c in pairs(idleHeld) do pcall(function() c:Enable() end) end
					idleHeld = {}
				end
				if not (fs and idleOffPath) then return end
				if v then
					removeFile(idleOffPath)
				else
					ensureFolders("account")
					pcall(writefile, idleOffPath, "off")
				end
			end,
		})
		local held = false         -- Roblox's own listener is off: no click needed
		local function idleListen()
			pcall(function()
				idleClick = game:GetService("Players").LocalPlayer.Idled:Connect(function(seconds)
					if not idleOn then return end
					if not held then
						clickRobloxIdle(true)
					elseif (tonumber(seconds) or 0) >= 900 then
						clickRobloxIdle(false)   -- second layer, 5 minutes before the kick
					end
				end)
			end)
		end
		idleListen()
		task.spawn(function()
			while env().__ZENX_IDLE == idleToken do
				if idleOn then
					if type(getconnections) == "function" then held = holdRobloxIdle(idleHeld) end
					if not idleClick then idleListen() end
					if idleScript and os.clock() - last >= IDLE_EVERY and resetIdleTimer(idleScript) then last = os.clock() end
				end
				task.wait(5)
			end
		end)
	end

	-- the menu closed (unload, panic key) = both stop, and the hub stays away after the next hop
	if (reloadHere or idleGuard) and type(Library) == "table" and type(Library.Destroy) == "function" then
		local destroy = Library.Destroy
		pcall(function()
			Library.Destroy = function(...)
				pcall(reloadStop)
				pcall(idleStop)
				return destroy(...)
			end
		end)
	end

	local reloadHeld = false      -- too many quick hops: a clean start this once
	local function takeNote()
		if not reloadBack or env().__ZENX_BACK ~= true or env().__ZENX_BACK_USED == true then return end
		env().__ZENX_BACK_USED = true   -- once: running the hub again by hand starts normally
		local ok, d = pcall(function() return HttpService:JSONDecode(readfile(reloadPath)) end)
		if not (ok and type(d) == "table" and d.on == true and d.game == game.GameId
			and math.abs(os.time() - (tonumber(d.t) or 0)) < RELOAD_FRESH + 120) then return end
		reloadQuick = tonumber(d.quick) or 0
		if reloadQuick >= QUICK_MAX then
			reloadHeld, reloadQuick = true, 0
			notify("Server Hops", "You hopped " .. QUICK_MAX .. " times in a row within seconds, so your switches are off this time. Turn on what you need.")
		elseif type(d.data) == "table" then
			reloadData = d
		end
	end
	takeNote()
	if reloadBack then
		task.spawn(function()
			task.wait(1)
			takeNote()   -- again: an autoexec can be here before the queued script
			if reloadData then pcall(reloadRestore) end
		end)
	end
	if reloadHere then
		reloadOn = not exists(reloadOffPath)
		env().__ZENX_RELOAD = reloadToken
		Tab:CreateToggle({
			Name = "Reload After A Server Hop",
			CurrentValue = reloadOn,
			Ext = true,
			Callback = function(v)
				v = v and true or false
				if v == reloadOn then return end
				reloadOn = v
				if v then
					removeFile(reloadOffPath)
				else
					ensureFolders("account")
					pcall(writefile, reloadOffPath, "off")
				end
				reloadSave(true)
			end,
		})
		if not env().__ZENX_RELOAD_QUEUED then
			if pcall(reloadQueue, reloadScript(reloadPath, reloadWhat, reloadLate)) then
				env().__ZENX_RELOAD_QUEUED = true   -- once per server, some executors run every queued copy
			end
		end
		pcall(function()
			game:GetService("Players").LocalPlayer.OnTeleport:Connect(function(state)
				if state ~= Enum.TeleportState.Failed then reloadSave(true) end
			end)
		end)
		task.spawn(function()
			task.wait(5)   -- what came along, or a saved config, is in by now
			reloadReady = true
			while env().__ZENX_RELOAD == reloadToken do
				reloadSave(true)
				task.wait(RELOAD_EVERY)
			end
		end)
	end

	-- ── Autoload on launch ──────────────────────────────────────────────────────
	if opts.AutoLoad ~= false and fs and not reloadData and not reloadHeld then   -- after a hop the running settings count
		local autoName, autoScope = currentAutoload()
		if autoName then
			task.spawn(function()
				task.wait(0.5) -- let the UI finish building first
				loadConfig(autoName, autoScope)
			end)
		end
	end

	return {
		Save = saveConfig,
		Load = loadConfig,
		Delete = deleteConfig,
		List = listConfigs,
		Refresh = refresh,
		Autoload = function()
			local name, scope = currentAutoload()
			return name, scope
		end,
		Tab = Tab,
		Export = exportText,   -- 12-19: settings as one line of text
		Import = importText,
		Folder = gameFolder,
		AccountFolder = accountFolder,
	}
end

return ZenXConfig
