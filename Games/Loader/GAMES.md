# ZenX Tester Loader: Supported Games

One loader for every ZenX tester build. It detects the game you're in and loads the right script. Run the same line in every game:

```lua
Script__Key___ = "<your tester key>"
loadstring(game:HttpGet("https://raw.githubusercontent.com/NotMe2007/For-All/main/Games/Loader/ZenX%20Tester%20Loader.lua"))()
```

- **No key or a wrong key:** nothing happens. That's intended, and it isn't a bug.
- **Unsupported game:** you get a "This game is not supported" popup and a line in the F9 console.
- **Hops:** hubs that reload themselves after a teleport (Anime Nexus RNG, Blox Fruits, Break Your Bones, Gorilla Warfare, Hunt Giant Fish, Jujutsu: Zero raids, PS99, RoChess!, Route 06, Vox Seas, Wanted, Watch Number Go Up, World // Zero) check for your tester key when they load. If it's there, the reload after a hop comes back as the **tester** build. Attack on Titan Revolution, BedWars (Vape V4), Pet Simulator X and TrenchLine reload themselves too, through the public ZenX loader. Every other game needs a manual re-execute after a hop or rejoin.
- **Window after a hop (SeneX V3.7):** the menu comes back the way you left it: closed, minimised, and where it was on screen.
- **Silent mode (SeneX V3.7):** Settings (gear) > Loading > **Silent mode (next load)**. From the next load on there is no splash, no window and no notifications; the script runs in the background. Press **End** to show the window; after that, hops keep it the way you have it until your next execute. In hubs where End is the panic key, that first press only shows the window and does not panic. Needs a keyboard.
- **Error reports (SeneX V3.9):** when a hub feature breaks, the hub sends the error to ZenX so we can fix it: the message, which feature, and the script / SeneX / executor version. Usernames, display names, user ids, the server id, keys, webhooks, cookies, emails and IPs are removed on your PC before anything is sent. If you linked Discord in SeneX (Settings > Discord), your Discord id is attached so a support ticket can find your reports. Each error is sent once per PC. Turn it off in Settings (gear) > **Error reports**.
- **Language (SeneX V4.4):** Settings (gear) > **Language**: English, Français, Bahasa Indonesia, Русский, Español, Português (Brasil), Deutsch, Polski, Türkçe, العربية, 简体中文, ไทย, Filipino. It is saved for every hub, and your Roblox language is picked the first time. Settings and the Configuration tab are translated in every hub, Wanted, World // Zero, Farm a Fish, Pop & Collect, Adopt Me, Anime Card Clash, Anime Warriors III, Attack on Titan Revolution, Bee Swarm Simulator, Break Your Bones, Catch And Tame, Claw Fishing, Creatures of Sonaria, Final Swarm, Gorilla Warfare, Grow a Garden 2, Hatch 99 Chickens, Hunt Giant Fish, Jujutsu Zero, My Cafe, Pay Your Debts, Pet Simulator 99, Reeled, Route 06, Soul Eater: Resonance, Soul Hero, Steal An Egg, TrenchLine: Tower Defense, Ultra Unfair and Watch Number Go Up fully (more hubs coming). See English text? Settings > Language > **Save untranslated text**, then send us `SeneX/lang/missing_<code>.txt` from your executor's `workspace` folder.
- **"Script is outdated" popup:** when the game updated after the script was last updated, the hub asks before it loads (**Load anyway** / **Don't load**). Load anyway is remembered for that game until it updates again (`workspace/ZenX_Studio/VersionCheck`). If you load anyway, say so in your report: those are exactly the bugs we need.
- **Your report:** the loader prints `[ZenX tester V17] <game> | GameId ... | PlaceId ...` in the console. Copy that line into every bug report. **ERLC is the exception:** nothing is printed there (see its section).
- **Script version:** shown in the hub window title or on its Info/Settings tab.
- **Stronger protection (16 Dec):** 29 hubs were re-packed with the new ZenX Obfuscator and got a new version number (Anime Card Clash, BedWars, Blade Ball, Creatures of Sonaria, ERLC, Grow a Garden 2, My Cafe, TrenchLine and Watch Number Go Up are unchanged). Nothing in the features changed. The files are bigger, so the first load can take a few seconds longer. If a hub stopped working after this, report it with the version from its window title.
- **Clearer menu text (16 Dec):** 32 hubs got shorter, clearer menu text and a new version number. Nothing in how they work changed. Anime Card Clash, Blade Ball, Creatures of Sonaria, Grow a Garden 2, My Cafe and Watch Number Go Up also ship their latest updates, which still need testing.

## Before you report anything

1. **Is it really broken?** Rejoin and re-execute once. Many "bugs" are a stale copy or a half-loaded game.
2. **Is it your config?** Delete the game's config folder in your executor's `workspace` folder (listed per game below). Re-execute to get fresh defaults.
3. **Is it your cache?** Clear the executor's cache, or restart the executor. raw.githubusercontent can serve an old build for ~5 minutes after an update.
4. **Still broken?** Open the F9 console (or the executor console), reproduce it, and copy the **red/yellow lines**. Then report using the template in the tester doc.

## Game list

| # | Game | Script version | Status |
|---|------|----------------|--------|
| 1 | Adopt Me! | V5 | New, needs testing |
| 2 | Anime Card Clash | 2026.12.16 | **Needs testing** |
| 3 | Anime Nexus RNG | V8 | **New, needs testing** |
| 4 | Anime Warriors III | V0.4.7 | Stable |
| 5 | Attack on Titan Revolution | V0.1.0 | New: auto farm + auto play, **needs testing** on other executors |
| 6 | BedWars (Vape V4) | 4.22 revived | **New, needs testing** |
| 7 | Bee Swarm Simulator | V0.7.2 | **Needs testing** (2 Jan, big update: Walk Only, shopping and blending by itself, Automatic Planters, Mondo Chick, Coconut Crab, Sprout Party, Low Graphics) |
| 8 | Blade Ball | V1.1.0 | **Needs testing** (23 Dec V1.1.0: checked for the 21 Dec game update, nothing had to change, so the "script is outdated" question is gone; auto parry, auto ability and dodge are not tested in a match on this game version yet) |
| 9 | Blox Fruits | V0.6.6 | **New, needs testing** (2 Jan: V0.6.6 adds the way to the Second Sea and fixes private servers. Auto farm with quests and bosses, teleports, ESP, Christmas 2026, server tools) |
| 10 | Break Your Bones | V6 | Stable |
| 11 | Catch And Tame | V6 | **Needs testing** |
| 12 | Claw Fishing | V0.1.1 | **Needs testing** |
| 13 | Creatures of Sonaria | V0.7.9 | **Needs testing** |
| 14 | Driving Empire | V8 | **Needs testing** |
| 15 | Emergency Response: Liberty County (ERLC) | V1 | **New, needs testing** |
| 16 | Farm a Fish | V2.5.1.7 | Stable (public build) |
| 17 | Final Swarm | V7 | Stable |
| 18 | Fisch | V0.1.6 | **Needs testing** (1 Jan: no more kick after 20 minutes AFK, loads itself again after a server hop. 31 Dec: auto whirlpool, find my crab cages, saved cage spots, auto quest to the Living Garden. Also whale, orca, megalodon and shark events, fallen stars, crab cages and bait) |
| 19 | Gorilla Warfare (Survive a Million Monkeys) | V9 | **Needs testing** (11-27 game update) |
| 20 | Grow a Garden 2 | V0.1.7 | **Needs testing** |
| 21 | Hatch 99 Chickens (was Hatch 1 Million Chickens) | V4 | **Needs testing** (new hub 12-07) |
| 22 | HELLMET | V7 | **New, needs testing** (missions only) |
| 23 | Hunt Giant Fish | V8 | **Needs testing** |
| 24 | Illegal Soccer | V6 | **Needs testing** (new: sweeper keeper that reads the shooter's aim, wall-proof shots, jump shot / chip / flick, goal celebration, screens their keeper's throws) |
| 25 | Jujutsu: Zero | V8 | Stable |
| 26 | Loot Pixel Dungeons! | V0.1.4 | **New, needs testing** (auto farm, kill aura, dodge; only tested as Warrior on easy dungeons) |
| 27 | My Cafe | V4 | **Needs testing** |
| 28 | Pay Your Debts! | V5 | **Needs testing** |
| 29 | Pet Simulator 99 | V2.0 | **Needs testing** (new: Christmas RNG part 2: hidden gifts, decorate your tree, Santa's Workshop + sleigh, put pets in zone stations; fixed for the 20 Dec game update) |
| 30 | Pet Simulator X | V3 | **New, needs testing** |
| 31 | Pop & Collect (Pop Bubbles) | V7 | Public build (fix: auto attack really throws now) |
| 32 | Prison Prestige | V4 | **New, needs testing** (2 Jan: auto mine, sell, rank up, pickaxe, generators) |
| 33 | Reeled | V0.1.1 | **Needs testing** |
| 34 | RoChess! | V6 | **New, needs testing** |
| 35 | Route 06 | V6 | **Needs testing** |
| 36 | RoWorld | V7 | **Needs testing** (new: reloads itself after every hop, even back-to-back ones, and keeps your settings) |
| 37 | Soul Eater: Resonance | V8 | Stable (Q dash experimental) |
| 38 | Soul Hero | V8 | **Needs testing** |
| 39 | Steal An Egg | V9 | Stable |
| 40 | The Lost Land | V3 | Stable (no GUI) |
| 41 | TrenchLine: Tower Defense | V3 | **Needs testing** (24 Dec V3: winter map, record + replay) |
| 42 | Ultra Unfair | V5 | Stable |
| 43 | Vox Seas | V2 | **New, needs testing** |
| 44 | Wanted | V0.6.1 | Public build, **needs testing** (2 Jan V0.6.1: "Keep incognito on" buys it again within seconds after it runs out; before, one refused try made it wait for minutes. It still keeps the cash you set and the limit per hour. Not tested in game yet: if it stays off, send the text under "Incognito (Syndicate)" on AUTO FARM. V0.6.0: with "Keep robbing at max stars" on, the jewelry store, Bayview Jeweler and the jewelry vault now run at any star count too; before, they kept waiting for fewer stars and almost never ran. Police near the store still stops them. Not tested in game yet: please leave it on for an hour with that switch on and tell us if the jewelry runs keep coming back. 25 Dec V0.5.9: the presents are switched off, both "Pick up the presents round you" (HOLIDAY tab) and the Mode "Presents only (AFK)" - they got patched by the game. Elves, Santa and his airdrop are still there. The 25 Dec game update itself is not checked yet, so the "script is outdated" question can show; 23 Dec V0.5.6: checked for the 22 Dec game update, nothing broke, so the "script is outdated" question is gone; 22 Dec V0.5.5: checked for the 21 Dec game update (nothing broke, tested in game); Bunker 01: from over the bunker it now drops straight down in one go instead of a slow flight down that looked stuck high over the bunker (with Instant climbs / drops on; tested in game: in from spawn, loot, out, sell, back in) - a way down that does not work still takes the lift. 21 Dec V0.5.4: updated for the 21 Dec game update (Santa's airdrop: 15 loots, 4 min); Bunker 01 runs fly in and out - no more waiting at the lifts (EVENTS toggle, on; the lifts stay as a backup; tested in game: bag kept, sold at Chief); new farm Mode "Presents only (AFK)": picks up and opens presents, finds the elves, gives Santa his items and sells a full bag, no robbing - it keeps you under 3 stars (each item from a present counts as petty theft) and starts at the Criminal Hideout (tested in game); new phone app "ZenX TV": the TV's server stats anywhere (next vault / jet / bunker / tank, most wanted, top earners, arrests, server report; Settings toggle; tested in game). 20 Dec V0.5.3: fixed the hub closing while loading on some executors (Real). 20 Dec V0.5.2, all on your screen only: a stock-market style price board on the Bayview pawn shop computer - sell prices of gems + crypto, gold + silver, jewelry, shoes, tech, holiday and military loot at Ofy and Sir B (x2), per bag space, arrows when a game update changes a price, your bag's worth, Sir B's room and payout timer, the bank vault tier and gas price, a scrolling ticker (click the screen for the next page; tested in game); ATM screens show the cash inside before you rob them, then the game's own cooldown as before (tested in game); both can be turned off in Settings. 20 Dec V0.5.1: new CARS tab, all on your screen only - custom looks for your car from the game's customs shop (rims, spoiler, roof topper, decal, hood ornament, underglow, headlights, window tint, wrap), your own paint colours / finish / image wrap / plate text saved per car, get in / out animations, indicators on 1 / 3 (2 = hazards), rear-view + side mirrors, rebind the game's own keys (looks tested in game, the rest not yet); presents on the HOLIDAY tab - picks up the presents the game drops round you, opens them and takes what they spill (tested in game); ZenX app on the game phone (Settings > Control) opens / closes the hub (tested); a hidden ZenX easter egg somewhere on the map, only you see it - go find it. 19 Dec, Christmas update: new HOLIDAY tab - finds the lost elves by itself (all 16 spots known - the Tunnel one added 20 Dec, tested in game; the Cavern one on a Bunker 01 run; tested in game: 11 elves in 4 min), gives Santa the holiday items his missions ask for and accepts Lost Elves, loots Santa's airdrop (off by default, PvP risk; lies low until the stars drop first), Holiday loot group, code CHRISTMAS (tested). New WEBHOOK tab: paste your own Discord webhook once and pick what it posts - big robberies with what each got, sales, missions, elves, problems, a status report (tested). 19 Dec: falling through the map puts you back on the floor; the game skydive no longer fights the hub flight; empty safe spots lose value; Configuration can copy all settings to another device. 18 Dec: car trips by Sir B no longer get stuck in the customs / repair garage - it leaves the garage and gets out of the car by itself, tested in game; bank vault and laundromat work again (the 10 Dec game update broke both: the vault was skipped every round, the laundromat never found its washers) - tested in game; the laundromat also stops when the route passes close by. 17 Dec: French (Language in Settings); bank vault no longer skipped when it loads in slowly. 16 Dec: Bunker 01 turns the power on and opens the locked vaults - tested in game; rare items first (Bitcoin, Diamond, Amethyst ...) on any floor. 15 Dec: new KEYBINDS tab - a key for any toggle or button and for hide / show; Faceless Man gems tested in game - 2 gems in 2 servers, sold at Chief. 11 Dec: Bunker 01 mutant dodge + shooting, loot behind opened lab doors, auto rejoin) |
| 45 | Watch Number Go Up | V5 | **Needs testing** |
| 46 | Wingblade Arena | V5 | Stable |
| 47 | World // Zero | V6.7 | Public build (19 Dec: North Pole / Korrupted Klaus auto farm incl. the sky phase, event hub dailies, CHARACTER tab) |
| 48 | Zach's Service Station | V1 | **New, needs testing** |

**Status key:**
- **Needs testing:** new or changed builds that haven't been played in-game much yet. Your reports matter most here.
- **Stable:** in use. Still report anything off.

**Common keys** (most SeneX hubs): **RightShift** opens/closes the UI. **End** is PANIC and turns everything off. Most hubs also have a "Stop ALL / Unload" button in Settings. Use it before re-executing.

---

## 1. Adopt Me! (V5)
Farms pet and baby needs with the game's own timers. It also rotates Full Grown pets, can buy eggs with bucks, and claims paychecks, daily login, achievements and battle pass. It never trades, sells or releases.

**Features:**
- Auto pet care (Salon/School/petting tasks)
- Auto switch to the next pet when one is Full Grown
- Auto buy egg with a never-spend-below floor
- Auto Baby (play as a baby, clear your own needs)
- Optional eating, using only the food you pick
- Auto claims
- Anti-AFK and quick travel

**Notes:**
- Needs are timed by the server, so tasks take real time. "Slow" is normal.
- Items are only used up if you turn on Auto Buy Egg or Allow eating.
- When reporting, say which tab, toggle and ailment was active.

## 2. Anime Card Clash (2026.12.16)
Collects world pickups (elixirs, potions, boxes) with priority/exclude filters. It also runs crystal farm, exploration, story progress, Bizarre Dungeon runs, claims and potion crafting on timers.

**Notes:**
- The collector only runs after you press **Start** on the Home tab.
- Config: `workspace/ZenX/ACC_Config.json`. Delete it to reset.
- Leave **Auto Update / Update URL** blank.
- Auto Rejoin doesn't re-run the script. Put the loader in autoexec if you test it.

## 3. Anime Nexus RNG (V8)
Autopilot for the whole game. Tabs: HOME, UNITS, PLAY, minigames and more.
- **AUTOPILOT:** one switch for the free and safe things: claims, codes, the game's own Auto Roll, evolve, best team, feeding, explorations, story farm, trials, levels, gear and relics.
- **Goal team:** pick up to 6 units, the hub farms, levels, evolves and equips them one after the other, and does the questlines they need.
- **Auto Routine:** fills the game's own AFK playlist with what your units need.
- **Minigames:** Barrel Shuffle, Summon Memory, Lucky Dice, Token Rain, Pin Heist, Saw Factory.

**Notes:**
- Everything is OFF at boot. **PANIC = End**.
- Things that spend gems or rerolls, and selling units, have their own switches and are not part of AUTOPILOT. It never buys with Robux.
- If you play by hand it waits until you are done. SETTINGS has **Never auto pause** to keep it farming (it still waits while you play with a friend).
- If all your Routine playlists are in use, it makes one called "ZenX" and leaves yours alone.
- Say which switches were on, the stage and the wave when you report.

## 4. Anime Warriors III (V0.4.7)
Full hub covering:
- Auto farm, kill aura, priority queue
- Eggs, quests, shop, trait reroller
- Raids and events (Journey's End, Gauntlet, boss raids, Summer Invasion, Infiltration, Guild Boss, Stands)

**Notes:**
- Only loads in the main world place; anywhere else it prints a warning.
- "Auto Hatch - server" needs the game's auto-hatch unlock. Otherwise use "Auto Open - manual loop".
- Panic: "Stop ALL server auto". Use "Unload ZenX" before re-running.

## 5. Attack on Titan Revolution (V0.1.0)
Rebuilt from scratch. Lobby tabs: LOBBY, REWARDS, GEAR, MARKET, ESP, SETTINGS. In a mission: MATCH, ESP, SETTINGS.

- **Auto farm (MATCH tab):** flies with your real ODM gear, slashes napes from behind and refills at the gas tanks. It rests at the HQ tanks when HP is low, escapes titan grabs, and can use Hand Grinder from your hotbar.
- **Auto play (LOBBY tab):** hosts and starts a solo mission, votes Retry, and comes back to the lobby every few runs to upgrade. It can cycle through every map.
- **Lobby:** host missions (auto pick: boosted map, best difficulty you can do), modifiers, auto heal injuries.
- **Rewards:** quests, battle pass tiers, achievements and the daily login. It only claims what the game's own menus show as ready.
- **Gear:** weapon upgrades (Gold; raises your potential), skill tree, hotbar fill, perks and perk enhancing.
- **Market:** auto buy picked Perks/Progression rows with Gems or Shards, plus auto use of your own boost items.
- **ESP:** titan napes in matches; players' level and "flagged" accounts.

**Notes:**
- Everything is OFF at boot, except "reload the hub after teleports". **PANIC = End**, which turns everything off, that one included.
- Settings are saved (`ZenX_AOT_settings.json` in your executor workspace). Delete that file to reset.
- The hub follows you through teleports (lobby -> mission -> lobby), so you load it once. Turn the MATCH auto farm + grab escape on once in a match; they stay on through the loop.
- Needs an executor with actor support (`getactors` + `run_on_actor`). Without it you only get ESP. **Say which executor** in reports.
- Auto farm and auto play are **solo only**. Dying ends a solo mission.
- It never spends Robux and never opens purchase prompts. Gold, Gems and Shards are only spent by the options you turn on, each with a "keep at least" slider.
- Skill branch picks are permanent in the game (only the 999 Gem reset undoes them). The hub leaves them on "Don't choose" unless you change that.

## 6. BedWars (Vape V4 4.22 revived)
An unofficial BedWars revival of 7GrandDad's Vape V4: the classic Vape GUI and modules, fixed for today's game. Credit to 7GrandDad for Vape.

- **Combat / Blatant:** Killaura, Reach, AimAssist, AutoClicker, ProjectileAimbot, Velocity, Fly, Speed, LongJump, NoFall, AntiFall (catches you before the void), FastBreak.
- **Inventory:** AutoBuy (armor, upgrades, tools), AutoBank (auto ender chest: stores your emeralds in your personal chest when you walk past it and takes them out when you open the item shop or walk to an enchant table), AutoConsume, ArmorSwitch, AutoHotbar.
- **Utility / World:** Scaffold, AutoKit, AutoBalloon, AutoPearl, AutoPlay, StaffDetector, ChestSteal, BedProtector, Breaker, AutoTool.
- **Render / Legit:** ESP (beds, kits, storage), NameTags, Health, FPSBoost, Viewmodel, sound and effect changers.

**Notes:**
- Everything starts **off** (Vape's defaults). Your settings save per place in `workspace/vaperevived/profiles/`; delete that folder to reset.
- Vape downloads itself from the ZenX repo and caches it in `workspace/vaperevived/`. After a ZenX update it downloads again by itself.
- It follows you through teleports (lobby -> match -> lobby), so you load it once. **Self destruct** (or StaffDetector) stops that until you load it again.
- Open the menu with **Right Shift**.
- Combat modules (Killaura, Reach, aimbot) can be caught by BedWars' server checks, and BedWars bans. **Use an alt.**
- AutoBank needs you within ~20 studs of your personal chest: the game refuses chest moves from further away.
- New in the ZenX loader: report anything broken with the module name.

## 7. Bee Swarm Simulator (V0.7.2)
Macro V3 on SeneX. It covers:
- Field farming with auto convert
- Quests, planters, bosses/Vicious Bee
- Hive/royal jelly, blender, stickers, amulets
- Server hop and your own Discord webhook
- **New in V0.7.2:** Walk Only (Settings > Movement Method): the macro only walks, jumps, glides and uses the cannons, and goes into the real shops to buy. For accounts that should play it safe
- **New in V0.7.2:** Auto Progress buys the next gear by itself, makes what it needs in the blender, and has lists for blue, red and white hives
- **New in V0.7.2:** Blend For An Item and Blend In Between (Blender): pick an item and the blender works towards it
- **New in V0.7.2:** Automatic Planters for red, blue and white hives
- **New in V0.7.2:** Mondo Chick with mask swap, Coconut Crab, a new Vicious Bee fight, falling stars and Combo Coconuts. **Please test the fights on a normal hive**
- **New in V0.7.2:** Sprout Party: several accounts farm one field together and plant Magic Beans one after the other
- **New in V0.7.2:** Keep A Field Boosted, Puffshroom Blessing, better timing for the hive balloon, an own private server link (you get back in there after a disconnect)
- **New in V0.7.2:** Collect Drops Around Me, petal quests, fireflies and the Night Memory Match at night
- **New in V0.7.2:** Low Graphics (Misc > Performance) needs about half the CPU, a new webhook report, and it leaves when a game admin joins
- **New in V0.3.1:** Pathfinding (Settings > Safety Settings > Movement Method, off at the start): walks and jumps like a player, uses your glider and the cannons, goes around strong monsters. **Please test it with a low bee count and with other gliders**
- **New in V0.3.1:** Auto Ant Challenge dodges ants, fire and lawnmowers for the whole 5 minutes
- **New in V0.3.1:** Farm Flames keeps moving inside the flame boost, and farms linked Honey Marks next to a flame
- **New in V0.3.1:** Smart Scorching Star and Smart Triangles (off at the start) in the farm settings
- **New in V0.3.1:** Keep The Better Amulet compares a new amulet with your old one for your own hive
- **New in V0.3.1:** skips quests that take too long, and can buy blender Tickets with honey above an amount you keep
- **New in V0.2.8:** Beesmas 2026 (Bee Bear quests and shop, presents, gift boxes, Snowbear) and **Which Quests** at the top of the Auto Quest tab: Beesmas, normal or both
- **New in V0.2.8:** Hive Combos section in the Hive tab. Eggs and Royal Jelly leave the bees of an active combo alone
- **New in V0.2.8:** Runes & Field Events (Sunflower, Rose, Bamboo), still testing
- **New in V0.2.8:** King Beetle: dodges his jumps, and leaves to heal when you are low. **Please test a full kill and the loot**
- **New in V0.2.8:** blooms are farmed within 8 studs and puffshrooms within 6, instead of on one spot
- **New:** Progress tab (Auto Progress runs a fresh account's first hours: codes, bear quests, eggs, Jar/Clippers/Canister, badge fields)
- **New:** Configuration tab (named configs, autoload, Unload Script). Old saved settings are imported once
- **New:** mobs in your field are kited and killed before farming; Walk Speed switch in Settings (off by default)
- Home > Changelog lists every change since V0.1.9

**Notes:**
- Config: `workspace/macrov3/`. Delete the folder to reset.
- Server hop only resumes if the loader is in **autoexec**.
- Hidden stickers are per account, so hopping won't find new ones on the same account.
- Some travel is detectable and the game has server-side cheater flags. **Use an alt.**

## 8. Blade Ball (V1.0.9)
Auto parry with:
- 1v1 prediction, rhythm parry, close-range pre-parry and clash spam
- Two-ball split and keep distance (these two walk you)
- Target choice (mouse, farthest, closest, bounty...) and curve shots (experimental)
- Auto ability: uses your ability to save you (Forcefield, Swap, Infinity...) or to attack, Freeze to break a clash
- Lobby auto vote/claim

**Notes:**
- Execute **only in the lobby or while spectating**. Never mid-round.
- Set "Which Block key to press" (F or MouseButton1).
- LOBBY auto vote/claim has kick history. **Alt only.**
- Use the Training place to test parry timing.
- The DEBUG tab has logging/recording for reports.
- Everything starts OFF. "Parry the frozen ball" is untested.
- Works in every Blade Ball experience: the main game, March Battles (50 players), Blade Ball Event and Blade League. Before V1.0.4 the last three said "Wrong game". Auto parry stays idle in Soccer / Hovergoal rounds (goal targets are not supported yet), so in Blade League it may do nothing.
- If you get kicked, the hub saves `BladeBall_kick_<time>.json` in your executor's workspace folder. Send it with the report.

## 9. Blox Fruits (V0.6.6)
First test build. It was made and tested in the **First Sea** with the **Light** fruit on a PC, so everything else is where your reports help most.
- **Auto Farm:** takes the best quest for your level, flies to the enemies, fights them and takes the next one, bosses included. Or farm chosen enemies, the nearest enemy, a spot you saved, or only the bosses you tick. Only one of those farms runs at a time, the ticked bosses can go along with any of them.
- **Bosses:** the first time it goes and looks if a boss is up, then it remembers when he comes back.
- **Combat:** fights with your fruit, sword or fighting style, uses your moves (Z, X, C, V, each with its own switch), keeps some energy, steps back when your health is low, turns Aura on and moves out of the marked areas of boss attacks. Moves wait while another player is close by. It only fights enemies, never players.
- **Next Sea (new):** from level 700 it does the quest for the Second Sea: gets the key from the detective, opens the door, beats Ice Admiral, clicks the talks away. It is OFF until you switch it on. In a private server it never travels by itself, you press the button.
- **Fixed in V0.6.6:** "Stay in a private server" did nothing before, because the script could not see that it was in one. Update before you use it in a private server.
- **Christmas tab:** Santa's presents every hour, gift boxes, thieves and the houses behind the chimneys.
- **Teleports:** islands, sea and sky places, shops and quest givers. It flies there at a speed you pick (200 at most), it never jumps.
- **ESP:** players with health and items, fruits on the ground, bosses, chests and rare islands.
- **Server tab:** staff check, a server list, change server when it is full or slow, come back after a lost connection, webhook messages.
- **Misc:** black screen, no fog, hide damage numbers, fewer particles and more, all for your own screen.

**Notes:**
- Auto Farm is OFF at boot. **Stop everything = End** (you can change the key), menu = RightShift.
- It never uses Robux, never trades, and never drops, sells or eats a fruit.
- The game has separate servers for accounts it has flagged. If the Home tab says you are in one, put that in your report. We can't promise that any script is safe here, so don't test on an account you would be sad to lose. A private server is the best place.
- **Please test:** other fruits than Light (does it hit, do the moves work), a sword or fighting style as your weapon, a low level account, the Second and Third Sea, full public servers, coming back after a server hop, other executors. Phones are not tested at all.
- If it goes to the wrong place or stands still, send what the "Right now" line on the Home tab says, your level, your fruit and the island.


## 10. Break Your Bones (V6)
Farms bone breaks (slam or slide-push) with auto cash-out. Also automates:
- Spells, upgrades, rebirths
- Quests, pals, forge, free rewards

**Notes:**
- Forge/target modifiers need 1 rebirth.
- Daily Chest needs the game's group joined.
- If quest progress goes negative, press **Restart Quest**.
- After a teleport it reloads the tester build by itself.

## 11. Catch And Tame (V6)
Covers:
- Auto lasso/catch by rarity, minigames, fishing
- Submarine, farming, fruit/food buying
- Pet ESP and island teleports

**Notes:**
- Everything is OFF at start.
- Hold the paint gun/duster for those features. Enter the submarine yourself.
- Auto Fish: stand at the water, facing it, with the rod in your backpack.
- Settings warns you if the game updated. Report that warning.

## 12. Claw Fishing (V0.1.1)
Drives the boat and catches fish by rarity/value filters. It also:
- Docks to deposit and collect cash
- Buys gear, aquarium upgrades and rebirths
- Dodges tsunamis

**Notes:**
- Finish the game tutorial by hand first.
- EXPERIMENTAL options (insta catch, fast claw drop, Ocean Gate) are the risky ones. Report them separately.
- Panic and Unload are in Settings.

## 13. Creatures of Sonaria (V0.7.9)
Covers:
- Infinite stamina/oxygen
- Damage and debuff protection
- ESP
- AFK auto eat/drink with smart movement
- Auto collect and auto buy

**Notes:**
- Spawn in with a creature before turning on survival/farm features.
- Toggles with a warning sign are riskier. **Alt only.**
- Don't spam toggles.

## 14. Driving Empire (V8)
Job farm: it drives your own car to ATMs, deliveries and crime scenes (Criminal, Police and Delivery money). Also has vehicle mods, ESP and teleports.

**Notes:**
- Turning on an auto feature **switches your team** and spawns **your** car.
- Keep Drive Speed at or below **540 km/h**. Faster can tear your wheels off.
- "Instant Catch" and "Teleport-Flag Bypass" are less safe. Test them last and say which was on.

## 15. Emergency Response: Liberty County (ERLC) (V1)
New build, nothing has been played in-game yet. Tabs:
- **Silent Aim:** FOV circle, hit part (Head / UpperTorso / Mix), hit chance, range, skip staff, triggerbot
- **Gun Mods:** no recoil / spread / bloom / kick / bolt, force full auto, fast ADS, no walk bob. Risky: faster fire rate, faster reload
- **Robbery:** auto ATM hack, auto lockpick, auto safe dial, auto glass cut. Rob nearest ATM / cash register / store safe, Auto ATM farm
- **Movement:** WalkSpeed (max 23 = the game's cap), speed boost above 23 (risky), infinite stamina, walk through team doors. Teleport to building / landmark / nearest ATM / player
- **ESP:** civilians, cops, Fire/DOT/Jail, far players, wanted timer, bounty, held tool, cop cars (incl. unmarked), police helicopter, staff banner
- **Settings:** staff kill-switch, leave server when staff shows up, Unload

**Notes:**
- **Alt account only.** ERLC has active moderators, and the game uploads the console (F9) to its own servers. The loader prints nothing in ERLC and the hub silences the console while it runs, so there's **no loader line to copy**. Write `ERLC V1` + your executor in the report yourself.
- **Kill-switch:** when staff is in the server or a mod warning / alert arrives, every feature turns off. Settings → **Clear kill-switch** turns them back on. "Leave the server when staff shows up" hops and reloads the tester build.
- Robbing only works on the **Civilian** team and stops when a cop is within the "Abort if a cop is within" range. ATM robbing needs an **RFID Disruptor** in your inventory.
- Auto lockpick clicks your mouse: keep Roblox focused and the cursor over the pins.
- Risky toggles: Faster fire rate, Faster reload, Speed boost above 23, teleports. Test them last and say which were on.
- No End panic key: use Settings → **Unload ZenX** before re-executing.
- Config: `workspace/ZenX_Studio/ERLC`. Delete it to reset.
- Executor needs `getconnections`, `debug.getupvalue(s)` and `Drawing` (ESP + FOV circle).

## 16. Farm a Fish (V2.5.1.7, public build)
Autopilot that:
- Farms, buys, crafts
- Feeds and mutates pets
- Sells

Plus shop restock tools, event automation and your own Discord webhook. V2.5.1.0 (game update 11-28) adds:
- Mr Paper (Paper part 2): Auto Feed Mr Paper on the Event tab, off by default
- Auto Claim Playtime Gifts (works once the game switches the gifts on)
- Shop forecasts skip a new bait until its release time (Cthulhu)
- Auto Buy #1 Value/Sec Bait now buys the best bait you can afford

V2.5.1.1 fixes "The Paper event isn't live.": the book and Mr Paper count as live for as long as they stand in the world.

V2.5.1.3: the shop stock report is only sent when the stock changes (a restock, or a merchant arriving or leaving), not every minute.

V2.5.1.4 (Christmas update, 12-06), Event tab:
- Auto Feed Santa: gives him your Christmas-mutated fish (a gift every 100 points), off by default
- Auto Open Santa Gifts: opens the gifts under the tree (Santa stops at 10 unopened)
- Auto Claim Advent Gift: today's free advent gift after 10 min of play (Dec 5-25, missed days are never bought)
- Auto Feed Elf: ready for when the Elf shows up, off by default
- Fixed: "Lock Only Fish Worth At Least" crashed with "base out of range"
- Fallback prices match the game again (prices doubled back up)

**Notes:**
- Workspace folder `ZenX_Studio/Farm a Fish` holds the configs (an old `MentalHubFAF` folder is imported once). Delete it to get a fresh config.
- Don't put anything in `SCRIPT_KEY` for tester runs.

## 17. Final Swarm (V7)
Wave survival helper:
- Auto dodge boss attacks and units
- Lava avoid, no knockback/slow
- Heart pickups
- Lobby armor grading minigame

**Notes:**
- No Knockback and lava avoid are on by default. Turn on Auto Dodge yourself.
- Settings aren't saved. Set them again each execute.
- Report damage taken with Auto Dodge + Keep away **on**.

## 18. Fisch (V0.1.6)
Travel and fishing hub for the first sea.
- **Travel:** teleport to 32 islands and to caves and other special places, or go by boat like a normal player: it walks to the shipwright, gets your own boat and drives around islands, whirlpools and other boats. "Get my boat here", "Back to where I was" and "Stop moving" buttons.
- **Fishing:** auto cast, auto shake and auto reel (it steers the game's own bar, no made-up results). Auto best fishing spot looks for the most XP or C$ for your rod.
- **Auto quest to the Living Garden (new in V0.1.3, Fishing tab):** it does the whole quest. It catches 8 kinds of Lost Jungle fish, buys the Gas Mask and puts it on, talks to Olivia, fishes at the Toxic Boils that come up (not the ones by Olivia, that water kills right through the mask), brings her the fish for the Toxic-Proof Raft and takes you to the Living Garden. The box says which step it is on. You need 75,000 C$ for the mask, and 2,000 C$ for a rod if yours are too weak.
- **Sea events (new):** auto farm whales, orcas, megalodons, sharks and the other sea hunts. It drives your own boat to the event, moves along with it while it swims, fishes there and goes back to your spot after. The Fishing tab shows what is going on now and how far away it is.
- **Auto whirlpool (new in V0.1.5, Fishing tab):** finds the strange whirlpool anywhere on the map and drives there with your boat. Pick what it does there: fish until you have every kind, fish until it closes, or only go there (swim in and you land in Vertigo). The box shows which of its 14 kinds you still miss. You need a boat, the 400 C$ Rowboat is enough.
- **Fallen stars (new):** when there is a Starfall at night it goes round the islands and picks the stars up.
- **Crab cages and bait (new, Shop tab):** buy cages and bait crates with C$, open the crates, place cages in the water around you, empty them when they are full, buy new ones, and keep the bait you want on your rod and cages. **V0.1.1:** buy up to 1000 at once (was 50) and up to 500 cages in the water (was 60), type the amount in the box. **V0.1.2:** auto place stays where you are when it gets crowded and always says why it waits, and auto empty also finds cages from before you left the game.
- **Find my crab cages (new in V0.1.5, Shop tab):** a list and markers of all your own cages, and a button that takes you to the next ones. No boat needed. The game doesn't send other people's cages, so those can't be shown.
- **My own cage spots (new in V0.1.5, Shop tab):** put your cages down where you want them, press Save, and the hub keeps that spot filled. It remembers the exact places, also next time you play.
- **Fixed:** after selling it could end up in the water and stand still. Now it stands up on its spot again, and gets out of the water by itself.
- **Harpoon fishing:** auto harpoon shoots the best swimming fish in reach, also under water, and does the pull part for you. It can also go to fish that are too far away. Or let it only press the pull buttons.
- **Shop tab:** buy totems with C$, and auto appraise: hold a fish and it goes on until the fish has the mutation, Shiny, Sparkling or weight you picked, or the number of tries is used up.
- **Best spot:** it knows that Everturn Forest pays 3x XP at night, and it counts season and weather. The markers show the XP and C$ to expect.
- **Above the Clouds** is in the island list. The game lets you fish there only after its glider challenge at Castaway Cliffs.
- **Selling and rods:** auto sell at the nearest merchant and back to your spot, auto equip your best rod, auto buy the next better rod with C$.
- **Sea and air:** never run out of air, stand on the water where there is no land.
- **Markers:** fishing zones, shops, shipwrights, the travelling merchant, altars and inns, things for sale, other people.

**Notes:**
- Made for the **first sea**. In the second sea the islands, boat trips and best spots don't fit the map: don't use travel there.
- Fishing, selling and buying are OFF at boot. **PANIC = End**, menu = RightShift.
- It never uses Robux or gamepass features. The 400 C$ Rowboat is only bought when you press that button or turn that switch on.
- If the game starts recording how you play the reel minigame, the hub warns you and pauses auto fishing.
- You don't get kicked after 20 minutes of standing still any more, and the hub loads itself again after a server hop.
- Auto harpoon turns your camera and goes to first person to aim. It needs a harpoon gun: the button buys the first one (9,000 C$, in Roslit Bay). Auto cast and auto harpoon can't run together. Desolate Deep has no swimming fish.
- Auto appraise pays C$ for every try and can lower the weight, so set the number of tries first. It keeps the C$ you set in the Rods tab.
- Sea events need your own boat (a Rowboat is enough, 400 C$). Whales and orcas were tested in real events and it caught 2 Blue Whales. Most bites there are normal fish, and a better rod helps a lot.
- **Please test:** a megalodon or shark event and a real Starfall. None came by while testing, so tell me what happened and what the line on the Fishing tab said.
- The Living Garden quest takes time: the Venom Maw and the Mycotide Serpent only bite at a Toxic Boil, about 1 bite in 25, more often at night. A Reinforced Rod (20,000 C$) holds them much better than the Decayed Rod. Only want to be there? The Travel tab teleports you to the Living Garden without the quest. Tested in game from the 8th fish up to the raft and the Living Garden (31 Dec, with the Decayed Rod). If it gets stuck, tell me the step in the box.
- A crab cage is used up when you empty it. The 45 C$ one about earns its price back, the expensive ones don't. Auto place needs real ground close to the water. It only goes to a pier when there is no water in reach where you stand. It can't place from a boat or while swimming, and while you fish it waits for the catch.
- Not tested much: full servers, other people's boats driving across your route, buying a rod, the button that buys the harpoon gun, other harpoon guns, appraising until a mutation, Shiny or weight comes up.
- Report your rod, the island or place, and what the line on the Travel or Fishing tab said.

## 19. Gorilla Warfare (V9)
Auto-shoots monkeys and bosses through the game's aim system and dodges telegraphed blasts. It can also shift your hitbox **under** the map (the default). V6 (game update 11-27) adds:
- Medal Vault (Medals, replaces the Halloween Cauldron) and the CitySquare map with auto unlock
- Dodges Sniper shots and Spitter spit, and shoots Shamans and Snipers first
- Skip the Shotgun: saves on the Pistol, then buys the Shotgun and BurstRifle back to back
- Survivor: Auto Grenade and Auto Airstrike at the biggest monkey group (your hitbox hops Up for the throw, so it does not come out of the floor)
- No chests and no abilities until the gun is MAX, and no abilities below 50% HP
- Walks back after a chest trip, and "Until wave N" ends the run at that wave

**Notes:**
- Keep "Reload after teleport" on. With the tester loader, lobby to match reloads the tester build.
- Abilities: **Survivor** (Grenade / Airstrike) and **Bomber** (Satchel / Short Fuse / Blast Dash).
- Under hits ~80% over thin floors and almost nothing over thick rock. Turn on Smart depth.
- Keys:
  - **F6:** auto shoot
  - **F7:** dodge
  - **F9:** cycle hitbox
- Executor needs `debug.getupvalue(s)`.

## 20. Grow a Garden 2 (V0.1.7)
Covers:
- Collect fruit by your weight rules
- Sell at NPC Steven (including market boosts)
- Auto-buy seeds/gear in stock
- ESP

**Notes:**
- Config: `workspace/ZenX/GrowAGarden2`. Delete it to reset.
- Say whether "Only sell during market boost" / Double-or-Nothing were on when reporting coin issues.

## 21. Hatch 99 Chickens (V4)
New ZenX Studio hub (SeneX UI), rebuilt from scratch. Everything runs through one scheduler, so features never fight over your character: the obby (Suspicious Tiles) is never pulled away mid-run.
- Smart auto click (upgrades when the coops are full), click helper, auto buy buildings, main + sub upgrades
- Coop / duplicator crates, refine, giant eggs, mutate, ship, foxes
- Suspicious Tiles (Hard/Easy), robot chickens, falling stars + empower, Chicken Roller, Egg Rain, King Cluck, global event info
- Prestige, skill tree, ascend, Golden Ascend + Golden Tree
- Statues (buy / place / upgrade), bio lab, crafting, Play Time shop + cosmetics
- Playtime chest, daily, quests, weekly challenges, achievements, free Forever Pack items, group reward
- Walkspeed, jump, fly, noclip, teleports, performance mode

**Notes:**
- Config: SeneX Configuration tab (ZenX_Config). Everything starts OFF except Anti-AFK.
- Roblox now rejoins the same server 20 min after your last real input. No script can stop that (tested: VirtualUser, fake keys/mouse, Idled tricks all fail). With Anti-AFK on the hub reloads itself ~5 s after the rejoin with your toggles back on, and the obby / robot quest wait until after it instead of getting cut off. The Status box shows when it is due.
- A teleport button pauses the auto jobs for 60 s so you stay there (Plot button = back now).
- **Leave the gift toggles OFF** unless you mean it. They give your items away and are never saved.
- End key = PANIC (everything off).

## 22. HELLMET (V7)
Missions only. It loads inside a mission, never in the menu and never in Versus. **Start the mission first, then run the loader.**
- **Auto farm:** plays the whole mission by itself: finds its way through doors and stairs, fights, reloads, shouts, ties people up and does the story steps. It knows all 4 missions (Foundation, Decovenant, Dawnbreaker, Convergence).
- **Combat:** silent aim, aim lock, triggerbot, no recoil, no screen shake. Safe fire is on from the start: it won't shoot civilians, teammates or people who gave up.
- **Helpers:** auto reload, auto intimidate, auto zipties, auto defuse of door grenades, faster walking.
- **ESP:** hostiles, civilians, teammates, refill and heal stations, rigged doors.

**Notes:**
- **HELLMET bans cheaters for good, in waves. Use an account you can lose.** No kick today doesn't mean it's safe.
- Everything that acts by itself is OFF at boot. **PANIC = End**, menu = RightShift.
- Every new mission is a new server: run the loader again each time.
- Auto zipties needs zipties in your loadout (add them in the briefing, 2 points).
- Take over any time: the auto farm waits while you steer.
- Tested solo on difficulty 1. The Dawnbreaker boss can still kill it now and then.
- Not tested: other players in the mission, higher difficulties, saving and loading a config, weak devices.
- Report the mission, the difficulty, how many players, and what the "Auto farm" line in the menu said.

## 23. Hunt Giant Fish (V8)
Shoots fish (native or hub-aimed, incl. wallbang on private fish), fights bosses, sells/keeps catches, buys upgrades and claims every free reward.

**Notes:**
- Below tank level 3 it always uses Scripted aim.
- Executor needs `queue_on_teleport`, `readfile`/`writefile` and `debug.getupvalue`.
- If the hub draws over the game's start screen, report it.

## 24. Illegal Soccer (V6)
4v4 soccer autopilot + combat helpers. Tabs: AUTOPLAY, BALL, DEFENSE, ANTI, ITEMS, VISUALS, MATCH, SETTINGS.
- **AUTOPLAY:** plays the match for you: chases the ball, dribbles round blockers, shoots from a good angle, passes when pressured, calls for the ball, tackles, and keeps goal when the game makes you GK. Smart pathing walks round barricades and walls (and hops + sidesteps when stuck), and it volleys balls in the air. New in V4: after a goal it stops chasing, walks back to the centre and emotes when your team scored; when their keeper holds the ball it stops trying to hit him (he can't be hit) and hangs back in front of the player he'll throw to, then jumps to catch the throw.
- **BALL:** auto shoot (range, power, aim away from keeper / center / random corner), fake-out shots (looks at one corner, shoots the other), auto volley / jump kick (bicycle kick when it can jump first), auto pass (now checks the lane is clear), auto call for pass. New in V4: every shot is test-fired with the game's own ball physics first, so it shoots through gaps or over the walls placed on the goal instead of into them; jump shots, chips and rainbow flicks.
- **DEFENSE:** auto tackle (slides into the carrier), auto kick players (charged kick, carrier only option), auto dodge (dribble away from kicks / slides), auto goalkeeper. New in V4: a sweeper keeper. It reads where the ball goes with the game's physics, steps into shots, jumps for high ones, dives when it can't get there on foot, sweeps up loose balls, closes down a striker who is through, and reads the shooter's aim before he kicks. It stays inside the map's keeper area so you don't lose the role. Keeper range + reaction time sliders. When you hold the ball: throw to an open teammate, else clear up the emptier wing.
- **ANTI:** anti knockback with a "Knockback taken" slider (0% = kicks don't push you), anti oil trip and anti landmine (bends your movement around enemy oil / mines, also while you play yourself), walk around barricades, hazard ESP.
- **ITEMS / VISUALS / MATCH:** auto use items on the enemy carrier, auto collect boxes, ball + player ESP, lock camera on ball (the game's own snap-to-ball camera, your mouse still works), auto join (team pick), anti-AFK, infinite stamina.

**Notes:**
- Everything is OFF at boot. **PANIC = End**. Sliders and dropdowns are saved in the Configuration tab; toggles are not.
- Casual matches only. **Don't use it in Ranked** (separate anticheat + ban waves).
- Ragdoll, stun and freeze are timed by the server; the ANTI tab can't skip them (a tackle still ragdolls you). Anti knockback stops the push from kicks.
- A new account has to do its 3 free starter rolls by hand before Auto join can get it into a match (the game's rule).
- Infinite stamina is client side and marked risky.
- Say whether you were GK, which items you had, and what the hub did when you report.

## 25. Jujutsu: Zero (V8)
PvE grinder:
- NPC farm with your skills
- Level/story/board quests, auto grade up
- Crates, clan rolls, raids

It never targets players.

**Notes:**
- Start in the Main place.
- No anti-AFK: after ~18 min with no real input the game moves you to the AFK place.
- Clan auto-roll **replaces your clan** and spends rolls.
- Keep **Re-run hub after raid teleport** on: the raid teleport reloads the tester build. If your executor has no `queue_on_teleport`, re-run the loader inside the raid.
- If an old `GUI.lua` / `SeneX.lua` sits in your workspace folder, delete it.

## 26. Loot Pixel Dungeons! (V0.1.4)
Plays the dungeons for you. **Tested only as a Warrior on the easy dungeons (Desert, Crypt, Forge).**
- **Auto farm:** starts a private run, walks room by room, fights, picks up loot and boons, takes the exit and starts again. Picks the dungeon for your level, or you pick one.
- **Combat:** kill aura that aims to hit more enemies in one swing, skills, heal and shield skills when it gets dangerous, party finisher, auto dodge. They also work without Auto farm, then you walk yourself.
- **Gear:** equips your best gear, spends stat points, can scrap weak items.
- **Rewards:** daily, stay reward, bounties, one-time and weekly goals, campfire. It only claims, it never spends gems.

**Notes:**
- Everything is OFF at boot. **PANIC = End**, menu = RightShift.
- **Auto scrap can't be undone.** Press "Show what would be scrapped" first. It keeps worn, favourite, locked, unique, crafted, paid and better gear.
- Spent stat points only come back with a stat reset.
- After about 17 minutes without you the game moves you to a new server. The run you're in is lost, then the farm goes on by itself.
- **Please test:** Medium and Hard, Storm and Wyrm, Mage, Tank and Healer, and playing in a party.
- Report the dungeon, the difficulty, your class and level, and what the "Farm" line in the menu said.

## 27. My Cafe (V4)
Order bot (take, make, serve). It also:
- Restocks and optimizes the menu
- Buys upgrades and expansions
- Manages staff
- Claims rewards

**Notes:**
- Everything starts OFF.
- When reporting, turn on **Settings > Debug log** and copy the `[ZenX]` console lines.
- Say if the game updated.

## 28. Pay Your Debts! (V5)
The game swings for you. The hub steers your aim at the best piggy cluster and automates runs, bills, shopping, perks and rewards.

**Notes:**
- You only need Auto Aim + Auto Start Run.
- **Leave "Unlock destructive actions" OFF.** Rebirth, Bankruptcy and Next Cycle wipe cycle progress, and "All In" is a real gamble.

## 29. Pet Simulator 99 (V2.0)
Covers:
- Christmas RNG tab (event): auto enter, auto roll, hide rolls, upgrades, zones, weather boost zones, dice, Pet Merchant sell, potion craft + drink, luck chests, stations, daily elf, Season Pass, and part 2: hidden gifts, your tree, Santa's Workshop + sleigh, pets in zone stations
- Zone farm
- Enchants, potions, pets, items, keys
- Quests (incl. auto accept for the 1 Day / 3 Day / 1 Week quest machines), rewards, minigames
- Secret Rooms, Fishing, Digsite, Flower Garden, Chest Raid, Claw Machine tabs

V2.0 (20 Dec), **needs testing**:
- **Fixed for the 20 Dec game update** (Christmas RNG part 2): auto sell, station loot and the daily elf work again. The elf now counts the game's own event day.
- **New "Santa's Workshop (Part 2)" section** in the Christmas RNG tab, all off by default:
  - **Hidden gifts:** goes to every hidden gift you haven't found yet.
  - **Decorate my tree:** hangs only the ornaments your tree still needs, then claims its loot. **Rebirth my tree** (separate, off) restarts it for a better Huge chance once its luck boost ends.
  - **Santa's Workshop:** stays in the Workshop and helps break it so the Mega Present fills.
  - **Santa's Sleigh:** goes to the Workshop just before the sleigh flies and stays until it's gone.
  - **Zone stations:** puts your strongest spare pets in free station slots so they farm for you. Never huge, exclusive, locked or equipped pets. They stay there until you pick them up.

V1.6 (12 Dec):
- **Christmas RNG** (Update 106) replaces the Mystery Store tab, which ended with its event.
  - **Rolling:** auto roll and hide rolls. Once you own the Auto Roll upgrade it uses the game's own auto roll.
  - **Upgrades:** auto buy, rolling upgrades first or cheapest first, with a coins-to-keep amount.
  - **Zones:** auto unlock the next zone, and stand in the zone whose weather gives the boosts you pick (like roll faster or more coins), or in a zone you pick.
  - **Dice:** auto buy the dice you pick.
  - **Pet Merchant:** auto sell pets up to the rarity you set, keeping shiny and gold / rainbow pets if you want. Huge, titanic, gargantuan and exclusive pets are never sold.
  - **Potions:** auto craft (tier and perks you pick) and auto drink.
  - **Extras:** equip best pets, luck and mega chests, station loot, the daily elf, Season Pass buy.

V1.5 (11 Dec):
- **Pet protection:** the hub never puts a huge, titanic, gargantuan or exclusive pet in the Gold, Rainbow or Fuse machine and never sells one, whatever a config says. Huges in Exclusive Daycare still work.
- **Anti-Mailstealer:** switched off now really means off (mail goes through).
- **Safer configs:** a config that turns Anti-Mailstealer off or sets a webhook asks you first. Webhook URLs stay on your PC and are no longer saved inside config files, so sharing a config doesn't share your webhook. An old config that still has your webhook asks once.
- **Unload Hub** button in Settings. Executing the hub twice now gives you one hub, not two.
- Spin Wheel settings save in configs now.
- A feature no longer pulls you away from a machine another feature is using.
- The hub doesn't load in Trading Plaza or PSX Classic (that's intended).

**Notes:**
- Re-runs itself after hops, so **don't** re-execute by hand.
  - The hop reload brings back the tester build. Say so if a bug only shows after a hop.
- Turn on **Settings > Debug Logging** before reporting.
- If the HUD vanishes after a minigame, use **Minigames > Fix HUD**.
- Config folder: `workspace/ZenX`.

## 30. Pet Simulator X (V3)
Autoplay from the first zone to the last one.
- **Autoplay:** farms the best coins it can reach, buys the next gate, goes world to world, hatches eggs that beat your team, equips the best pets, claims gifts and rank rewards. When every area is owned it farms diamonds.
- **By hand:** auto farm coins, orbs, lootbags, hatching, boosts, Quest Shop, travel to any world or area.

**Notes:**
- Works in the main game and in Hardcore. Autoplay is OFF at boot.
- "Go to Hardcore" really switches your save to Hardcore mode once it's unlocked. Only turn it on if you want that.
- It never trades, deletes pets, uses machines or buys with Robux.
- Say which world and area when you report.

## 31. Pop & Collect / Pop Bubbles (V7, public build)
Covers:
- Auto attack: keeps the game's own Auto Attack on, 360 auto attack (hits bubbles all around you, not only where the camera looks) and fast auto attack (fire rate slider)
- Collect range for cash / gems / essence drops
- Progress: auto best island, auto unlock the next zone (breaks the seal once you are strong enough), auto upgrade, auto rebirth, auto perk points
- Pets: auto equip best bubblets / pets / weapon, auto level up bubblets, auto hatch (keeps a gem reserve you set)
- Rewards: daily, playtime, offline earnings, free spins, objectives, daily missions
- Boss: auto join, shockwave immunity, auto dodge (bombs, charge, implosion dome, inhale)

**Notes:**
- Everything is OFF when it loads. End = PANIC (everything off).
- New in V5: Auto Attack really throws now (before, it only switched the game's setting on and nothing threw until a rejoin). If it still does not throw, report it with your executor name.
- Fire rate above ~2x: the server throws the extra hits away. 1.5x is the sweet spot.
- Boss HP is server-side: there is no god mode, the dodge does the work.
- It never spends Robux and does not unlock gamepass features (Auto Target, Auto Collect).

## 32. Prison Prestige (V4)
Mines, sells and ranks up for you.
- **Mine:** auto mine in your own mine and in the Void Mine, walks around by itself, best ore first, goes back to your mine when you were somewhere else, picks the best mine you unlocked.
- **Money:** sells when the bag is nearly full, ranks up, takes the free pickaxe upgrades, can buy player upgrades with Prison Tokens (you choose how many to keep).
- **Generators:** keeps them filled and can buy and place new ones, never for more than the share of your coins you set.
- **Rewards:** daily reward, playtime rewards, free wheel spins.

**Notes:**
- Everything is OFF at boot. **PANIC = End**, menu = RightShift.
- New player? Stand outside your mine with Auto mine on and it tells you. Switch **Go back to my mine by itself** on and it walks in for you after 15 seconds.
- Generators cost coins and never pay them back, they only add mined blocks. Leave them off if you only want coins.
- It never prestiges, never uses Robux, never trades and never drops anything. Prestige is yours to press.
- The game updates several times a day. If something stops working after an update, tell us which switch it was.
- **Please test:** a fresh account, high ranks, the generators, and a few hours in a row.


## 33. Reeled (V0.1.1)
Covers:
- Auto-cast fishing (insta cast, cast lock, no camera shake)
- Silent headshot aim + auto fire, full-auto, zero recoil, fast reload
- Auto farm with the best gun/rod per zone
- Sell, ammo, upgrades, gear, claims
- World events (Leviathan, Pirates Brew)
- Halloween tab (Gravedigger, Reaper, candy crates). It only does something while that event is in the game.

**Notes:**
- Run it in the main game server, not the lobby.
- **Say your executor.** Some executors need a special mode, which the hub picks automatically.
- **Never press the death-screen Revive.** It costs Robux.
- Auto refill ammo only works at the Ammo Box.
- The menu shows up first. Buttons say "still loading" until the game has finished loading.

## 34. RoChess! (V6)
Chess helper with our own engine, it runs on your device and never runs out. Stockfish (online) is an option in the settings.
- **Best move:** an arrow and the score on the board, also for their best move if you want.
- **Auto play:** plays the move with real mouse clicks. Styles from casual (~1400) to full strength.
- **Thinking time:** set the least and the most, it spreads the time over your clock by itself.
- **REVIEW tab:** goes through a finished game like the game's own breakdown, with no daily limit. Accuracy, key moments and the better move as an arrow. Every move in the game's move list gets a dot: purple = best, blue = excellent, green = good, yellow = inaccuracy, red = mistake. Click a move to also see the other good moves.
- **Special modes:** all 14 (Duck, Crazyhouse, Fog of War, Atomic, ...).
- **Traps:** sound moves that a greedy answer loses to. Can switch to full strength when the other side plays like an engine.

**New in V6:** the review stops when you look for a new match, so it no longer uses your device in the background.

**New in V5:** coloured dots for every move after a review, other good moves when you click a move, and it now comes back after a server hop with your newest settings, also when only the automatic review is on.

**Notes:**
- Everything is OFF at boot. **PANIC = End**.
- The game's admins can check rated games with an engine: perfect moves every game get flagged. Use a human style and an alt.
- The engine downloads once at the start (about 100 KB), after that it needs no internet.
- **Please test:** the special modes in real matches (only Cavalry was tried so far), the dots on a phone and coming back after a server hop.

## 35. Route 06 (V6)
Zombie co-op:
- Silent aim, auto shoot, kill aura
- Objectives, loot/shop at checkpoints
- Full auto-farm loop with lobby requeue

**Notes:**
- The lobby shows only Auto Farm + Settings. The match shows all tabs.
- RISKY toggles (gun aura, fast fire, reach, speed > 1.15x, noclip, car autopilot) are likely kick sources. Test them last.
- **End** = kill switch.

## 36. RoWorld (V7)
Territory-conquest bot (Airfront maps):
- PLAY: auto spawn, expand, attack, boats, build, warships, alliances
- MATCH: auto play solo, or join live public matches (auto queue)
- UNLOCKS: buys star-priced unlocks only
- INFO: live plan and match log

**Notes:**
- Online matches and "outdated server" hops move you to another server. The hub reloads itself there (also when the game hops you twice in a row), so **don't** re-execute by hand. Your settings are kept, also when you do load it by hand.
- Never buy anything with Robux from the shop prompts.
- Say which map and mode (solo / online) when you report.

## 37. Soul Eater: Resonance (V8)
Covers:
- Attack aura with smart block, gun range slider (death sniper hits up to ~48 studs)
- Auto skills (or all skills 1-5) and silent aim
- Auto-quest loop with a speed preset: Walk (safe) / Fast (tp hops, default) / Max
- Auto farm mobs (FARM tab): mob types, radius, max time-to-kill, skips mobs other players are fighting
- Rescue quests clear the surrounding enemies by themselves
- ESP, stats, codes, souls, spins

**Notes:**
- Main place only. The PvP place does nothing.
- Fast quests pay ~540 yen each at lv 45-65 (~100k yen/h). The farm pauses while a quest runs.
- **Q dash is experimental: leave it off.** It only fires while Roblox is the focused window, and the first test was slower than walking.
- Re-execute after every teleport.
- **"Redeem resetmystats" really resets your stats.**

## 38. Soul Hero (V8)
Idle auto-battler:
- Progress levels, skill tree, rebirth
- Totems, summon/hatch/evolve heroes
- Claims

Robux-prompt killswitch is on by default.

**Notes:**
- It never attacks on purpose. Your heroes do the killing.
- Being in a party blocks rebirth.
- Re-execute after rejoin.

## 39. Steal An Egg (V9)
Covers:
- Place/hatch eggs, sell pets
- Auto-steal with safe-escape prediction
- Base/treadmill upgrades, speed training
- Fuse, mutate, events

**Notes:**
- If the UI fails, the console shows "could not load the SeneX UI library". Wait a minute and re-run.
- Guards can still catch you.
- "Auto trade up + craft essence" is irreversible.

## 40. The Lost Land (V3, no GUI)
Survival auto-farm: chop, mine, hunt weak animals, pick up drops, auto eat/drink/heal. It never touches player buildings.

**Notes:**
- Starts the moment you execute. Your current spot becomes home (350 stud radius).
- Stop it with `_G.TLL_FARM = false`.
- Status prints in F9 as `[TLL]` lines.

## 41. TrenchLine: Tower Defense (V3)
Tower defense autopilot. Tabs: MATCH, LOBBY, SETTINGS.
- **MATCH:** auto place troops on the spots that cover the most road, auto upgrade (Balanced = always the cheapest next move), auto repair / revive, auto call-in, and IFVs pointed at the strongest zombie.
- **Smart skip:** calls the next wave only when the field is almost clear. It turns off the game's own Auto-skip, which stacks waves and breaks the line around wave 22-24.
- **Match end:** Start over (replay), back to base camp, or do nothing. In **Infinite** it can also leave at a set wave, or when the HQ is about to fall (Infinite keeps what you earned when you leave).
- **Record + replay (new):** records a match you play yourself and builds the same thing again next time, as soon as the cash is there. Works on the winter map too.
- **LOBBY:** auto claim the daily login, quests, daily missions, match rewards, playtime and event rewards. Auto deploy steps onto the map pad you pick (solo).

**Notes:**
- Everything is OFF at boot, except "reload the hub after teleports". **PANIC = End**, which turns everything off, that one included.
- The hub follows you lobby <-> match, so you load it once. For a farm loop: MATCH auto place + upgrade + smart skip, "When the match ends" = Start over or base camp, and LOBBY auto deploy.
- Leaving Easy / Medium / Hard mid-match pays nothing, so the leave options only work in Infinite.
- It plays with your match loadout. It never buys troops, perks or slots, and never opens Robux prompts. In a match it only spends the match cash (place, upgrade, repair).
- Settings are saved in `ZenX_TrenchLine_settings.json` (executor workspace). Delete it to reset.
- Say which map, mode and wave when you report.

## 42. Ultra Unfair (V5)
Covers:
- Auto attack with the game's own input
- Kill aura, float, clone summons
- Auto quests
- Anti-AFK that stops the idle crash

**Notes:**
- Keep Anti-AFK ON. The game crashes you after ~21 min idle.
- Aura range above ~23 or Float can get you kicked. **Alt only.**
- The TEST buttons are measurement tools, not features.

## 43. Vox Seas (V2)
Level farm and travel hub.
- **Level farm:** takes the best quest for your level, flies to the mobs and fights them. World bosses, auto stats, Vox Armor and Vox Sense.
- **Fruits:** ESP, a ping when one spawns, and it can fly there and grab it.
- **Travel:** fly to any island, mirror travel (costs gold). Codes.

**Notes:**
- Everything is OFF at boot, except Anti-AFK. **PANIC = End**.
- The hub was made before the Christmas update of 23 December, so you get the "script is outdated" question. New islands and quests are not in it yet.
- Use an alt. Say your level, sea and island when you report.

## 44. Wanted (V0.4.3)
Criminal-route auto farm:
- ATMs, safes, stores, jewelry and bank vaults
- Airdrops, cargo jet
- Sell bag, quests, dailies

Plus police-side silent aim/ESP and crate opening.

V0.2.7 adds:
- **Quests first** (QUESTS tab, on by default): your picked missions go before every event.
- The car is used more often on long trips, and it no longer parks up in the sky.
- After a death it goes back for your dropped bag sooner, and sells first if the bag won't fit. A bag from before a crash or rejoin stays in the old server.

V0.2.8 adds (all on the AUTO FARM tab):
- **Missions only** (under Mode): it only does the stops your picked Sir B missions need, nothing else.
- **Incognito from anywhere**: a "Buy incognito now" button and a "Keep incognito on" toggle that re-buys it when it runs out, farm on or off. If the game wants you at a Syndicate NPC, it flies there by itself. **Needs testing.**
- **Car fix**: car trips no longer ride or park hundreds of studs up in the sky.
- **Stuck in a car**: if the game's exit key is gone, the farm gets you out by itself, or press "Get out of the car".

V0.3.0 adds (both on the AUTO FARM tab, both **need testing**):
- **Auto reset after a Sir B sale** (under Selling, off by default): once Sir B buys your bag, it resets you so you respawn at Bayview next to Ofy instead of flying all the way back. Not for the Syndicate (your spawn is already next to Sir B). It skips the reset, and says why, if anything is left in the bag, if you would lose carried tools, at 3+ stars, or when a Sir B mission is next. A second switch resets even if you lose carried tools (they are gone for good, Restore Items costs Robux).
- **Auto arrest** (right under Mode): with Mode on Police payroll and Auto farm on, it hunts wanted criminals and takes out a loaded gun by itself. Its settings stay in the SILENT AIM tab.

V0.3.1 (7 Dec game update):
- The server now puts you back when you fly faster than about 77 studs/s (90 and 120 were fine before the update). **Travel speed** and **Long-trip speed** are 70 now and both sliders stop at 75. A speed you saved before the update loads as 70.
- In testing 70 had no pull-backs. 75 gets pulled back now and then, and the hub slows down by itself for 20 s when that happens.
- **Car trips** are not affected. Re-tested on 7 Dec from 60 up to 220 studs/s (a Camaro at its own top speed, 4,900-stud drives and a farm run with 8 car trips): no pull-backs. Cars faster than 220 were not tested. If a faster car gets pulled back, report it.

V0.3.2 (car trips, AUTO FARM tab):
- **Fix**: the hub did not know which of your cars was parked next to you. Now it does, so on a long trip it swaps to your faster car when that saves time.
- **Faster car trips**: "Car trip speed" goes up to 400 now (it was 200). Turn **"Car trips: drive at the car's top speed"** off and set the slider: the car is driven at that speed, up to 1.5x its own top speed (Camaro 330, Charger 312). With the toggle on (the default) nothing changes: the car drives at its own top speed.
- Tested on 7 Dec with a Camaro and a Charger on 4,900-stud drives: no pull-backs at 1.5x. At about 2x the game sets the car back to where it was a second before (no flag, no stars), so 1.5x is the limit. Cars with a top speed over 220 were not tested. If your car gets set back, report it with the car's name and the speed.
- A wrecked car is left where it is and a fresh one is spawned.

V0.3.3 + V0.3.4 (10 Dec game update: Bunker 01 + the Military career), **need testing**:
- **Military loot sells at Chief** (AUTO FARM > Selling, on): Sir B and Ofy don't buy it, so it used to sit in your bag. The farm takes it to Chief in Fort Emberreach once it's worth $10,000 (slider) or the bag is full. There is also a "Sell military loot at Chief now" button.
- **Codes**: MILITARY, HELIX and HALLOWEEN added. New codes are read from the game's patch notes and redeemed too.
- **Auto farm Bunker 01** (EVENTS tab, beta, off by default): rides the lift down while the bunker is open (9+ minutes left), opens locked doors with the codes it finds inside, loots, and rides the exit lift out with 5.5 minutes left (or at half health / a full bag), then sells at Chief. While the exit lift comes it grabs loot near it. Dying in the bunker, or being inside when it seals, loses everything: try it on an alt first. Floors 2 and 3 are a separate toggle (off).
- **Car trips to and from the fort**: the car now drives to the edge of Fort Emberreach and the last bit is flown (before, every trip to Chief was flown all the way). Needs "Car trips on long legs" on.
- Military shipping crates broke but gave nothing in our test. If they give you loot, report it.

V0.3.5 (11 Dec, game v40187), **needs testing**:
- **Bunker 01 keeps away from the mutants** (EVENTS, on): loot with a mutant close by waits, a mutant coming close sends you straight up out of reach, and under 70% health it waits up there until it heals.
- **Bunker 01 shoots the mutants in the way** (EVENTS, on): needs a gun with ammo in your bag. It never shoots a Bloater. The M9 is weak for this (10 damage a body shot), a bigger gun works much better.
- **Loot behind opened doors**: the run opened the far lab doors but never took the loot inside. Fixed.
- **Faceless Man gems** (EVENTS, beta, off): in an opening with the Faceless Man Lab code it opens his door, talks to him, takes the Void Gem or Anti-Matter Gem, rides out and sells at Chief, then (option) hops servers. Not tested in game yet.
- **Bunker with 3+ stars**: when the bunker is open and only your stars stop the run, the farm lies low until they drop instead of robbing on.
- **Keypads**: a mutant at a keypad no longer holds the run up for minutes.
- **Car back to the bunker**: the trip from Sir B to the bunker lift drives now (about 30 s instead of 2 minutes of flying).
- **Auto rejoin** (Settings, on): on the game's own "error loading your game, please rejoin" screen it rejoins and the hub comes back with your settings (3 times in 10 minutes at most). Automatic server hops now wait until the game has loaded.

V0.3.6 (15 Dec, game v40195; checked on the 13 Dec and 15 Dec game updates):
- **Faceless Man gems tested in game** (EVENTS, beta, off): on 15 Dec it opened his door, talked to him, took the Anti-Matter Gem in the Faceless Dimension and sold it at Chief ($12,666), twice, in 2 servers of the same opening. A new server in the same opening has its own gem, so "hop after a gem" gets more than one per opening (the hop itself was not tested).
- **The game brings you back by itself** a few seconds after you take the gem (to a spawn point, the gem stays in your bag). The hub waits for that now instead of looking for a way out.
- **Room for the gem**: while the gem run is still to come, the bunker loot leaves 15 kg free in the bag for it (before, the bag was full within a minute and the gem never fit). If the room is short it sells first.
- **The gem goes to Chief first**: a gem in your bag is sold before the next bunker run, so a death in there can't take it.
- **Fixes**: a walk that never reached the Faceless Man no longer counts as one of the 3 tries, a gem counts only once it is in your bag, no server hop while the gem is still unsold, and his lab floor is searched until his door is found.
- The bunker lift only answers a call from close to its button (about 18 studs worked, 40 did not), so the hub still walks up to it.

V0.3.7 (15 Dec, game v40195), **needs testing** (not run in game yet):
- **New KEYBINDS tab** (between CRATES and Settings): every toggle and button of the other tabs has a key box, plus **Hide / show the hub** (K by default). Click a box, press a key. Backspace = no key, Esc = keep the old key.
- **Your keys** at the top of the tab lists every key in use.
- **A key that is already used asks first**: OK runs both actions on that key, Cancel puts the old key back.
- Keys work while the hub is hidden, not while you type in chat. A toggle flips (a small note says on / off), a button runs.
- Keys are saved (ZenX/Wanted/keybinds.json) and come back every server and every execute. Loading a config does not change them. **Clear every keybind** resets them.
- If you move hide / show off K, the new key works at once and K keeps working too until you execute the hub again.

V0.4.1 (16 Dec, game v40195):
- **Bunker vaults open now** (EVENTS, part of "open locked doors"): when a door it has the code for has no power, it turns on the power panels on that floor first, then opens it. Tested in game: the Reserve Vault and the Armory opened and the fruit inside came along.
- **Loot in a locked vault** is left until the vault opens (before, it kept trying to grab it and got nothing).
- **Rare items first** (EVENTS): pick Bitcoin, Diamond, Amethyst, Emerald, Ruby, Sapphire or Rollie. They are grabbed first, on any floor, past the item filter, with a toast when one shows up. **Rare items only** takes nothing else in there. Not seen in game yet (no rare item spawned while testing, only a Sapphire was spotted).
- **Item filter note**: when the bunker run leaves with nothing because of your loot filter, the log and a toast say so.
- Shorter menu text.

V0.4.2 + V0.4.3 (17 Dec, game v40195), **needs testing**:
- **French:** Settings (gear) > **Language** > Français. Menus, info text, toasts and status lines show in French; a French Roblox account starts in French. Silent aim, ESP and the logs stay English for now. Report any English left or odd French.
- **Bank vault** (Discord: it only robbed ATMs): when the vault had not loaded in yet (slow PC or phone) the run took it as already robbed and skipped it for 20 minutes. Now it moves closer, waits for it to load, and tries again.
- The VAULTS status says when it waits because another player is near the bank.

**Notes:**
- Server hop reloads the tester build automatically.
- Cargo jet, gas station safes and office PCs are beta. Report them separately.
- When reporting, use **"Save incident snapshot now"**. Files go in `workspace/ZenX/Wanted`.

## 45. Watch Number Go Up (V5)
Incremental farmer:
- Runes and every upgrade tier
- Prestige layers on timers
- Gems, challenges, achievements, time tokens, research

**Notes:**
- Rejoin/Server Hop reload the tester build by themselves.
- Use **Unload ZenX** (System tab) before re-executing.

## 46. Wingblade Arena (V5)
PvP spear arena:
- Silent spear aim, aim assist, auto-block
- Movement boosts, anti-knockback
- ESP and threat radar
- Auto-queue and daily claim

**Notes:**
- Keys:
  - **V:** silent aim
  - **B:** auto-block
  - **End:** panic
- Risky features arm a staff guard that panics when the developer joins.
- Re-run the loader in each new server.

## 47. World // Zero (V6.7, public build)
Covers:
- Kill aura with the game's own attacks and skills, and dodging of boss attacks
- Auto Dungeon: start, clear, chests, then Replay / Auto-level / Max exp / Hub (the next run starts straight from inside)
- Towers, including the Infinite Tower (endless: a run ends at the death and the next one starts)
- Quests, codes, battle pass and Collection Book claims
- Gear: auto equip, gold-only upgrades, bank storing, auto sell by your rules: every rarity under the one you keep sells, then the wrong level, and bad rolls wait (in the bank with auto bank on) until space runs low, then the worst go first
- Pets: hatching, auto equip, auto sell below a kept rarity
- PARTY tab: a leader waits for 2-6 friends before it starts; members join or follow the leader by themselves
- Game-menu buttons (Settings): Hub, Bank, Upgrade / Transmog and Pet Fuse (plus Sell, Storage, Charms) in the game's own menu, handy on mobile
- Your switches stay as you left them after a server hop
- Nightmare dungeons (the 3 rotating slots); Treasure Hunt is skipped
- World quests: travels world to world for kill quests, finds the mobs by itself and skips a quest that stops moving; can switch to Auto Dungeon when they're all done
- Daily quests in your slots and world event quests (goes to the right world and waits for the event)
- Auto world events: joins, fights and opens the 2 free chests
- Waystones: a button unlocks the ones you don't have yet in that world; the waystone menu closes by itself while farming
- Fast travel: long trips in a town use an unlocked waystone or a running world event when that is faster
- Advent calendar: claims today's free day
- Auto prestige (off by default): levels up, does and claims every main quest, then prestiges, and starts again
- SUBCLASS tab: pick one or more subclasses and it farms until you own them all (levels up, switches to the class each one needs, does the tower floors, bosses or kills it takes), then switches you back
- Smart skill combos for every class; skills that cost your own HP only fire above the HP you set (never at or under 65%)
- Starbreaker / Leviathan kills are farmed in the Infinite Tower (or the best dungeon). For Starbreaker it gathers the floor's mobs, waits above them while the skill cools down and fights only while its buff is up. It can start a new tower run after a set number of floors
- Never attacks players, also not in PvP arenas or duels
- North Pole (Christmas event, Korrupted Klaus): Auto Dungeon runs it over and over. It rides your reindeer in the sky phase and hits every throw and counter on the game's own ring. It also grabs Klaus's green presents (the event quest) and the damage / ult charge orbs (heal and shield orbs have their own switches, off by default)
- Event hub dailies: claims the daily reward, the daily obby prize and the 3 hidden presents in the Holiday Event Hub, once a day
- CHARACTER tab: walk speed, jump power, infinite jump, noclip and fly (F6)
- Dodging also gets you out of one-hit stomps, and the Infinite Tower picks up the chests of back-to-back boss floors

**Notes:**
- Start in a world hub (e.g. Crescent Cove) or inside a supported dungeon.
- A dungeon the script has no plan for yet: Auto Dungeon switches itself off and tells you. Play that one by hand.
- With "Re-run after a dungeon teleport" on, dungeon teleports reload the hub by themselves.
- Auto sell and pet selling remove items for gold. Locked, favourited, worn and upgraded items are always kept, but check your rules before you turn them on.
- Auto sell writes every sale to `ZenX/wz_sold.log` in your executor's workspace.
- It never spends crystals or Robux (upgrades are gold only). World events never open the 3rd chest (it needs a Robux pass) and the advent calendar never buys a missed day.
- Daily and weekly quests with a chest reward are claimed only at max level, so the gear in them is max level. Dailies you leave unclaimed can be lost at the daily reset.
- Auto prestige resets your level. It only prestiges once every main quest is done and claimed; quests it can't do itself (house quests) it lists for you.
- "Send the attack myself" (direct wire) is off by default.
- Subclass farm: prestiging for the legendary subclasses is off by default (it resets your level). Some subclasses take many hours (Starbreaker needs 7500 kills).
- The Guild Hub's baby boarwolves are skipped (they can't be killed).
- North Pole: pick "17 • North Pole" in DUNGEONS, Normal, "When the run clears" = Replay, then Auto Dungeon. Auto-level / Max exp never pick it. It never spends crystals on a revive.
- Party: friends only by default. The leader only starts with the whole party there; members never start or hop on their own and follow the leader's choice after a run. Party play is new: report anything odd.

## 48. Zach's Service Station (V1)
Worker hub for the station.
- **Auto crank:** cranks the power generator with perfect taps and rests on a couch when your energy is low (or drinks a BloxBull, that costs money).
- **Cleaning:** dirty solar panels and windows.
- **Perfect taps:** only helps with the timing when you crank yourself.

**Notes:**
- Everything is OFF at boot. **PANIC = End**. It walks everywhere, no teleports.
- Load it inside the station, not in the start place.
- The game was updated on 23 December, so you get the "script is outdated" question until it's checked.

