# Pilot Bots for R1Delta

Script-driven pilot bots for [R1Delta](https://github.com/r1delta/r1delta) (Titanfall 1) private matches.
The bots run, jump, wallrun, call in and pilot titans and fight using real player movement physics.

*Versão em português abaixo.*

## Installation

Requires **R1Delta 5.1.3**.

1. Download `PilotBots_R1Delta_Setup_<version>.exe` from [Releases](../../releases).
2. Close the game and the R1Delta launcher.
3. Run the installer. It finds R1Delta in `%LOCALAPPDATA%\R1Delta\current` (or use "Add folder..." to point to another client).
4. Host a private match: bot count and lethality are in the match settings menu.

When the launcher updates R1Delta, run the installer again: the update replaces the client folder and removes the mod.
Also run it again after turning Frontier Overhaul or R1.5Delta AllStar on or off in the addon menu.
To remove it, use Windows "Apps" (**Pilot Bots para R1Delta**). Everything the installer changed is restored.

The installer is available in English, Portuguese, Russian and Chinese.

## How it works

- **`pilotbots.dll`**: the bots' native code (usercmd input for bots, pathfinding over the map's AI node graph,
  bot creation, the `pm_bot_count`/`pm_bot_lethality` convars). It hooks the game binaries directly
  (`launcher.dll`, `server_local.dll`, `engine.dll`; R1Delta 5 uses the Titanfall Online builds of the launcher and
  engine).
- **No game DLL is replaced.** The installer backs up `r1delta\bin_delta\r1delta.dll` and `PilotBotsSetupHelper.exe` only
  adds one import entry (`pilotbots.dll!PilotBots_Init`) so Windows loads `pilotbots.dll` along with it.
- **Scripts**: the bot brain (`mp/_pilotbots_ai.nut`, `mp/_pilotbots_botmanager.nut`), loaded by R1Delta autorun scripts
  (`autorun/sv_pilotbots*.nut`) that hook into the match without editing the game's own scripts.
- **Learning**: what bots learn about each map and each player (`mp/_pilotbots_learning.nut`, used by captains through
  `mp/_pilotbots_strategist.nut`) and which tactics work in each mode (`mp/_pilotbots_tactics.nut`) is kept in `%LOCALAPPDATA%\PilotBots\learning`. Uninstalling leaves it there; delete
  the folder to reset it.
- **Frontier Overhaul and R1.5Delta AllStar**: both addons replace whole game script files. AllStar's copies predate
  R1Delta 5.1.3, and the two addons replace 25 of the same files, so neither runs as released next to the other. When
  they are installed, the installer adds `PilotBots.Compat_AllStar` (AllStar's changes carried over to R1Delta 5.1.3)
  and `PilotBots.Compat_FO_AllStar` (the files both replace, merged) at the top of `r1\addonlist.txt`, where they take
  priority. They are only added for the exact FO and AllStar files they were built from (checked by SHA-1); with
  other versions the installer says so and installs Pilot Bots alone.

Before installing each hook the DLL checks the target bytes. If anything doesn't match it leaves that part alone
and logs the reason to `r1delta\bin_delta\pilotbots.log`.

### Limitations

- Works when hosting from the game client (listen server). It has no effect on the dedicated server (`R1Delta_DS.exe`).
- A few official files are still replaced (`_death_package.nut`, `_simulation.nut`, `mp_switchback.nut`,
  `mp_wargames.nut`, `menu_mode_select.nut`, `menu_loadout_titan.nut`, `match_settings.menu`), based on R1Delta 5.1.3. If a new R1Delta
  version changes those same files, its changes are overwritten until the mod is updated. The installer warns
  when installing into a version other than 5.1.3, and leaves the Frontier Overhaul / AllStar compatibility out.

## Changelog

### 3.1.3

Requires R1Delta 5.1.3. Run the new installer over the old version. What the bots have learned is kept.

- **Fixed the `ED_Alloc: no free edicts` crash in Titan Free For All** (and Turbo): with a full match, the game closed a few
  seconds after the map loaded. Every titan that dropped in made the game create all the "who is whose enemy" entities
  again, thousands at once, over its limit. Now each one is created once.
- **Fixed the screen flashing before a respawn as a titan** in crowded matches: with every drop point in sight of an enemy,
  the drop started and was called off every 2 seconds. Now the titan drops at the first try.
- **Executions look right in kill replays:** during the animation the bot's camera pointed the wrong way, often away
  from the victim. Now it looks at its victim until the execution ends.
- **Titan loadouts open normally in the lobby after a Titan only match** (Titan Free For All and others): clicking one closed every menu and left the Burn Card screen open.
- **Titan paint (optional):** `PilotBots_R1Delta_Setup_3.1.3_TitanPaint.exe` also installs 35 paints for the three Titans, picked in the lobby for each custom Titan loadout. Bots use them too.
- **The entity list in `pilotbots.log` works:** 3.1.2 announced it, but on R1Delta 5.1.3 it never turned on.

### 3.1.2

Requires R1Delta 5.1.3. Run the new installer over the old version. What the bots have learned is kept.

- **Fixed the endless loading screen after a match** in Free For All, Burn Card Escalation, Titan Free For All (and Turbo),
  Wingman FFA, Pilot Skirmish and any other mode with more than 12 players: the game now goes back to the lobby.
- **Latest Frontier Overhaul and R1.5Delta AllStar:** the compatibility now targets Frontier Overhaul 1.0 and AllStar
  1.2.13 (December 29), with FO's new minigun mods and AllStar's new titan executions working together. Older builds of
  either are no longer covered: update both.
- **Bots use the Kraber and the Valkyrie properly:** they took both for smart pistols and never aimed down their sights, so
  they hardly ever fired the Kraber and shot the Valkyrie from the hip. Kraber shots are now led by the round's real speed
  too (and Bocek arrows by theirs, with Frontier Overhaul).
- **Bots keep their aim on moving targets:** on foot their aim trailed behind a pilot running across. It now moves along
  with the target, more so for bots that lead well and at high lethality; a change of direction still throws it off.
- **Bots board the evac ship:** they know where the ramp will be from the start of the evac, so they wait next to it, each
  at their own spot, fighting whoever shows up, and only jump once they're fast enough to reach it. If the ship can't be
  reached from the ground, they look for a ledge or a roof to jump from (see the known issues).
- **No more bots standing still at the foot of a slope:** the check that keeps them from walking off the map took steep
  slopes for a pit.
- **Bots learn how far to lead, by distance:** every shot at a moving target, hit or miss, shows them how far ahead they
  should have aimed. They keep it per weapon and distance, from match to match, and get better at long range with practice.
- **Bots no longer lose their sights for a whole match:** on some maps they failed to find the aim button and fired
  everything from the hip.
- **Bots keep going instead of getting stuck on the way:** when roaming they often picked rooftops with no way up on foot,
  and ran straight at them into a slope or a wall (seen at a Fracture spawn, but it affected most maps). They now pick
  places they can walk to, go as near as they can when someone is on such a roof, no longer mistake high ground for a
  rooftop, and give up on a blocked way sooner. They also keep their head steady while running.
- **More in `pilotbots.log`:** when a match has far more entities than normal, it lists what they are, to track down the
  crash in the known issues.

#### Known issues

- The game can crash with `ED_Alloc: no free edicts` in Titan Free For All. Fixed in 3.1.3.
- Bots still miss the evac on some maps, mostly where the ship waits over a roof (seen on Airbase).

### 3.1.1

Requires R1Delta 5.1.3, like 3.1.0. Run the new installer over the old version. What the bots have learned is kept.

#### New

- **Bots in 11 more modes:** Pilot Skirmish, Live Fire, Titan Brawl Turbo, Titan Brawl Auto, Attrition Fireteam, Free For
  All, Gun Game, Burn Card Escalation, Titan Free For All, Titan Free For All Turbo and Wingman FFA. In Free For All and
  its variants every bot fights for itself. In Fireteam bots spread over the four teams, and in Wingman FFA a player
  gets a bot as wingman. In Titan Brawl Auto bots take the places of the mode's NPC titans. In Live Fire a missing bot
  comes in at the start of the next round.
- **Bots learn when to attack and when to fall back:** hurt or outnumbered, a bot now decides whether to press on or back
  off, and stays away until it has recovered (less often and for less time in team modes such as Attrition). Titans also pull out of a
  duel they are losing to get their shield back. Each decision is followed for a few seconds and its outcome (a kill,
  survival, death) is remembered, so the bots lean towards what has been working in that mode, and avoid retreating to
  places where they keep dying. They keep trying every option, remember what works against
  each player, and change their answer right after that player kills them with it or sees it several times in a row. Low lethality bots go by it much less.
- **Bots respect dangerous NPCs:** a lone grunt is still an easy kill, but against a group of grunts or spectres, a grunt
  captain with company, an NPC pilot, a combat drone or a gunship, bots on foot fight from weapon range and cover, throw
  grenades at NPC pilots and back off when they are losing. The higher the AI lethality, the fewer NPCs it takes. They
  still push in sometimes, and learn which works better. Shot by a drone or gunship, they now turn on it instead of on
  its hidden gun.
- **Better retreats:** a bot backing off on foot goes for the nearest spot the enemy can't see, instead of running far away
  across the open, shoots back when that spot is a way off, and waits there reloading. It picks the
  cover that can be reached mostly out of the enemy's sight, and avoids spots where bots keep dying. Cloak is kept for the retreat, and
  the Hologram covers it more often; a bot that sends one in a fight keeps fighting.
- **Bots finish the fights they can win:** a hurt bot no longer drops a duel just for being hurt. It weighs both healths,
  who is aiming at whom, who is reloading and who else is there, and only backs off when it is losing and has cover close
  by. If the fight turns while it backs off, it goes back in.
- **Titans mind the pits:** bot titans (captains too) look along their dashes, under the sides of the hull and where they
  are sliding, and go round a pit such as the one in the middle of War Games.
- **Kill replays in first person:** when a bot kills you, the replay now shows it through the bot's eyes, following its aim,
  with the cockpit when it is in a titan. Before, a first-person replay of a bot showed it live, after the kill. **F4**
  changes the camera: first person, first person with the shots drawn by the mod (host only), or third person, now at the
  right height for titans. The replays of human killers work as before.
- **Smarter Cloak, Hologram and snipers:** bots can cloak to sneak up on a pilot who hasn't seen them, holding fire until
  close, and send Frontier Overhaul's Hologram ahead or behind them while they take another way. With a Kraber or
  Longbow they keep their distance, prefer high spots and can move after shooting. When to do each, and from how far to
  snipe, is learned the same way.
- **Bots know how to play Gun Game:** with nothing left to shoot (the knife level) a bot runs in for the kick and throws
  its knife more often. With the Archer or the Grenade Launcher it kicks a pilot who is too close, instead of
  firing at its own feet.
- **More in `pilotbots.log`:** what killed the bots in each match (deaths with no killer get their cause), which tactics
  have been working, blocked shots at bots in Free For All, and how the kicks go in Gun Game.

#### Hotfixes

- **Gun Game with Frontier Overhaul, knife level:** FO's Throwing Knife is thrown from the ordnance slot, so the mode
  couldn't put it in the player's hands and left them empty on every spawn. The knife now goes in the ordnance slot, with
  an unloaded pistol in hand to allow the melee. A kill with the knife, a kick or an execution wins the match.
- **Gun Game with Frontier Overhaul, Archer:** the mode gave the launcher a guided missile mod that FO has renamed, so it
  needed a lock and couldn't fire at pilots. It now gets FO's own mod.
- **Bots' kicks connect:** most of a bot's kicks at a moving pilot hit nothing, because bots don't have the melee aim
  assist that players get. A kick now lands on its target up to about 3 meters away, and only counts as a hit if
  it kills.
- **Fewer bots blown up by their own Grenade Launcher:** in every mode, a bot no longer fires it with a wall or the ground
  within reach of the blast.
- **Enemies that looked friendly in Free For All:** the Hologram of an enemy bot, or the titan it had got out of, could
  show in the friendly blue, and the Hologram couldn't be hurt. Holograms now belong to their pilot, and the bots'
  Holograms and empty titans hide their team colors, as the mode does for players.

#### Known issues

- Of the 11 new modes, Free For All and Gun Game are the most tested. If something goes wrong in another one, please
  report it with `r1delta\bin_delta\pilotbots.log`.

### 3.1.0

**Requires R1Delta 5.1.3.** The R1Delta update removes the mod (it replaces the client folder): run the installer again.

#### New

- **Bots react to what they see:** a bot only goes after an enemy it has noticed. An enemy in its field of view is
  noticed after a short moment, sooner when it is close, moving fast or in a titan. An enemy close behind the bot is
  heard, and one that shoots it is known at once. An enemy that goes out of sight fades from its mind after about two
  seconds. Lethality sets how wide bots see and how fast they notice: from 75° and slow at the lowest level to 135° and
  almost at once at the highest, so high lethality bots are as hard as before. Captains see wider still (150°).
- **Bots learn from every match:** a second "brain" watches each match. It records where players are seen, die and get
  kills on each map, and how each player plays: how often they stand still or wallrun and fly, at what range they win and
  lose fights, which weapons kill them, and how their matches end. It is saved every 2 minutes and at the end of the match
  to `%LOCALAPPDATA%\PilotBots\learning`, outside the game and install folders, so it is kept through Pilot Bots
  updates, reinstalls and R1Delta updates. Older matches count a little less after each new one. Delete that folder to
  start over.
- **Captains use what was learned:** a captain that comes in against a player it knows adapts to that player. A player
  who stays still gets flanked, a very mobile player faces a more careful captain, and anyone else gets pushed. The
  captain keeps to the range where that player wins the fewest fights, and hunts where that player was seen during this
  match and earlier ones. What it learned is written to `pilotbots.log`, not shown in game.
- **Captains call in a new titan:** a captain that survives 15 seconds after losing its titan calls in a new one right
  away. It also drops its first titan as soon as it is ready.
- **Captains stay in their titan when rodeoed:** a rider no longer makes a captain hop out. It answers with electric
  smoke and keeps fighting.
- **Captain announcements:** a captain's entrance now uses the game's own announcement banner: **ENEMY CAPTAIN** in red
  or **ALLIED CAPTAIN** in gold, "<name> has entered the battle" under it, a sound, and a red flash when it is an enemy.
  The same banner says when an enemy captain calls in a new titan, and when a captain goes down (**ENEMY CAPTAIN DOWN**
  in gold, **ALLIED CAPTAIN DOWN** in red). It is translated into all 11 menu languages. The banner shows in the host's
  game. Players who joined see the same message as plain text.
- **Bots fight Frontier Overhaul's air units:** pilot bots now shoot FO's combat drones and gunships.
- **Fewer dropped weapons lying around:** every 25 seconds, when more than 12 dropped weapons are on the map, the ones
  farthest from the players are removed, never one within about 15 meters of a player. A match full of bots leaves
  dozens of weapons on the ground, and fewer of them means a smoother game. Adapted from the PerformanceOptimizer of
  [JeanCristianbr's r1delta-offline-pilot-bots](https://github.com/JeanCristianbr/r1delta-offline-pilot-bots).
- **More in `pilotbots.log`:** the learning (loaded and saved), each captain's plan, the weapon cleanup and the captains'
  kills, for bug reports.

#### Compatibility

- **R1Delta 5.1.3:** checked against the new client (the game binaries Pilot Bots hooks did not change); the Frontier
  Overhaul / AllStar compatibility now carries 5.1.3's change to `_pdef.nut`.
- **Latest R1.5Delta AllStar:** the compatibility addons now target AllStar's update of December 19, 2026 (campaign
  pilot skins, which replace `_utility.nut` and `mp/class_wallrun.nut`, merged with Frontier Overhaul's version of the
  latter). Older AllStar builds are no longer covered: update AllStar.
- **Latest Frontier Overhaul:** the FO + AllStar compatibility now targets Frontier Overhaul's "1.0 pre-release" of
  December 19, 2026, which moved its item descriptions into `_consts.nut` and no longer replaces `_settings.nut` or
  `delta_english.txt`. Older FO builds are no longer covered: update FO. FO is recognized whether its files have
  Windows or Unix line endings (two FO files end without a line break, and the Windows copy didn't match before).

#### Hotfixes

- **Bots not joining the match:** in some game sessions, depending on where Windows loaded the game's server code,
  `pilotbots.dll` found no free memory close enough to install the hook that puts bots on a team, and no bot joined
  (`hook ChangeTeam: FAILED (9)` in the log). It now looks for that memory much farther away.
- **Crash with an Ion carrying Frontier Overhaul's shoulder turret:** AllStar's Ion kit swaps the ordnance, and for an
  ordnance it doesn't know (FO's shoulder turret) it picked the Vortex Shield, which the Ion already had as its tactical.
  The game refused the same weapon twice, so the titan was only half made. A bot hopping out of such a titan to shoot a
  rider got a broken titan each time and tried again and again, until the map filled with titans and the game crashed.
  The ordnance now never repeats the tactical (another rocket weapon takes its place), and a bot hops out of its titan
  at most once every 8 seconds.
- **Northstar's hover:** AllStar's hover restarted itself every 0.05 seconds instead of looping, so it piled up for as
  long as it was held, and threw "Attempted to call GetWeaponOwner on invalid entity" once the titan was gone. It now
  loops, stops cleanly and starts again on the next hover.
- **Dead bots dissolve again on War Games and the training map:** they were left out of the hologram dissolve because
  it killed them again right after they respawned. Their respawn now waits for the dissolve to finish.
- **No more stuck bots on an allied titan's hull:** a bot running away could climb onto its own titan while also
  trying to get into it; the two animations clashed ("Already in the middle of a context action") and the bot stayed
  stuck until it died. Bots no longer ride their own titan, and never start getting in during another animation.
- **Bots being executed stay still:** a pilot pulled out of its titan by a Stryder execution kept fighting during the
  animation and used Stim (Hologram with Frontier Overhaul). Bots now do nothing while executed, and clear what R1Delta
  leaves behind when that execution's script error ("Not currently in melee execution target mode") cuts its cleanup
  short, which also left the pilot invulnerable.
- **Titan punches reach up and down:** bots aim the punch straight at the target, as the game's melee aim assist does
  for players. Before, titans only hit what stood level with them.
- **Multi-Target Missiles and Slaved Warheads only at titans:** titans no longer spend their lock-on ordnance on pilots
  and infantry.
- **Charged Arc Cannon and Railgun shots against titans:** at an enemy titan, bots charge the Arc Cannon (hold) and
  the Railgun (in the sights) to at least half, elite titans fully, before firing. Against pilots and infantry, and
  against a titan up close, they still fire quickly.
- **Russian menu:** the bot difficulty label is shorter, so it no longer covers the selected level.

#### Known issues

- Frontier Overhaul's Bocek bow sometimes throws a script error when a bot fires it (`Called FireWeaponBolt() with
  clientPredicted = true when not in predictable code`). The error is in FO's bow script, and the match goes on.

### 3.0.1

- **Bots and players respawn again with older Frontier Overhaul builds:** those builds replace R1Delta 5.1.2's
  `mp/_mapspawn_mp.nut` with a copy that does not load the Survival ring script, so every respawn failed with
  "the index 'SurvivalRing_FilterSpawnpoints' does not exist". Pilot Bots now fills in that function outside Survival.
- **Compatibility addons installed in any order:** the installer always puts the Frontier Overhaul / AllStar
  compatibility addons in `r1\addons`, also when FO or AllStar are not installed yet. Each time the game starts,
  Pilot Bots turns them on or off in `r1\addonlist.txt` depending on which of those addons are there, enabled and in
  the supported version. Installing FO or AllStar after Pilot Bots, or turning them on or off in the addon menu, no
  longer needs the installer to be run again.
- **Latest R1.5Delta AllStar:** the compatibility addons now target AllStar's "R1.5 Alpha" update (December 17,
  2026), including its new R1.5 Campaign mode and playlist. Older AllStar builds are no longer covered: update
  AllStar. AllStar is recognized whether it was downloaded as a GitHub ZIP or cloned with git (line endings are
  ignored when checking its version).
- **AllStar fixes in the compatibility addon:** the lobby no longer fails with "Failed to CreateScriptInstance" (an
  AllStar playlist icon missing from its release); titans get their core again (a titan loadout error stopped the
  weapon setup first); cores that swap a weapon give the right one back per titan, also after a melee execution
  during the core or with the Charge Cannon in both slots of an Ion; Northstar's hover no longer throws a damage
  error on every hit.
- **Bots fire Legion's Predator Cannon:** it only fires with the sights up, so bots now aim down sights with it.
- **Bots no longer spawn outside the map on small maps:** with every spawn point in enemy sight (Box), a bot came
  back where it died. Bots now take the best free spawn point at once.

### 3.0.0

**Requires R1Delta 5.1.2.** Older R1Delta versions (2.14.x) are no longer supported.

- **R1Delta 5 support:** R1Delta 5 runs the Titanfall Online builds of the launcher and engine, so the bots' native
  code was moved to the new addresses. The bot convars are now created through R1Delta's own ConVar class, since
  that engine build has no separate ConVar constructor.
- **No game DLL is replaced:** R1Delta 5's `tier0.dll` is digitally signed, so the installer now adds Pilot Bots to
  `r1delta.dll`, keeping a backup of every file it changes.
- **R1Delta 5.1.2 modes kept:** the private match modes added in R1Delta 5.1.2 stay in the mode list, with the bot
  options added on top.
- **Deadlier bots:** aim on the four standard lethality levels is about 15% sharper, as requested by the community.
  Captains are unchanged.
- **Latest Frontier Overhaul:** bots use its new weapons and gear (Flatline, Volt, PDW, SM12, Valkyrie, Bocek bow,
  Twin-B, Wingman Elite, Throwing Knife, Smoke Grenade, Deployable Cover, Hologram, AG-8 Thunderbolt). FO renamed
  the Throwing Knife, Deployable Cover, Hologram and Thunderbolt, and bots know how to use them again. Older FO
  versions keep working.
- **R1.5Delta AllStar on R1Delta 5.1.2:** the released AllStar crashes the menu on R1Delta 5.1.2 ("invalid constant
  eRankedContributionType.BombPlanted"), with or without bots. The installer adds a fix that carries AllStar's changes
  over to R1Delta 5.1.2. Bots pick AllStar's titans (Ion, Legion, Scorch, Tone, Northstar, Ronin), and the bot
  options and AllStar's Titan Brawl Auto mode both stay in the private match menu.
- **Frontier Overhaul + AllStar together:** the two replace 25 of the same game files and could not run at the same
  time. The installer now adds a compatibility addon that merges them, so Pilot Bots, Frontier Overhaul and AllStar
  all run together. Where both changed the same balance value, Frontier Overhaul's is kept.
- **Installer:** finds R1Delta 5 in `%LOCALAPPDATA%\R1Delta\current` and the addons folder from R1Delta's game path.
  Backups are kept per R1Delta version: uninstalling restores the original files, and never puts an old file over an
  updated R1Delta.

### 2.1.7

- **Installer flagged by Windows Defender** (`Program:Win32/Contebrew.A!ml`, a false positive from Defender's
  machine-learning check): the installer's helper tool is now called `PilotBotsSetupHelper.exe` (it was
  `pbinject.exe`). The installer and both binaries now carry file details (publisher, product, description,
  version), and the installer uses standard compression. Nothing in the mod's behavior changed. The old
  `pbinject.exe` is removed on update.

#### Hotfixes

- **Pilot bot settings cut off at lower resolutions:** the PILOT BOTS column in the match settings is narrower now
  and sits closer to the Minions section, so it fits on screen at 16:10 and 4:3.
- **Multi-Target Missiles locking onto pilots:** bot titans no longer lock their Multi-Target Missiles or Slaved
  Warheads onto pilots on foot. Both only lock onto titans, and onto grunts and spectres only where the weapon itself
  allows it.

### 2.1.6

- **Captains (Frontier Overhaul, Attrition and Hardpoint):** like the captains piloting titans in the campaign
  intros, a captain bot ("Maj. Kane", "Capt. Voss") now takes the place of a dead bot. There's at most one in the
  match, and none for 60 seconds after one dies. An on-screen message says when a captain arrives and when it falls.
  - **Against you:** only when you play alone against bots. The bots' team gets one after losing 8 bots (6 on high
    lethality, 5 on very high).
  - **For you:** when your team falls behind by a sixth of the score limit, one joins your team: 50 points of
    Attrition's 300, 67 of Hardpoint's 400. Not once the leading team is near the limit (90%).
  - **Titan:** it always arrives in a titan, by titanfall. The first captain of a match waits until a titan has
    been called in. Its titan has 1.5x the health and twice the shield, and amped primary, ordnance and tactical
    where the game has an amped version. It only leaves the titan when doomed or to deal with a rider.
  - **Elite AI:** sharper aim, faster reactions, more dashes and more aggressive pushes, and it goes after human
    players first. With a long-range gun (40mm, railgun, charge cannon) its aim is steadier still and every shot is
    led. It only punches an enemy titan below 25% health.
  - **Damage:** captains do 1.5x damage to bot titans, AI titans included. Titans of human players and of other
    captains take the usual damage.
  - On foot it wears the captain model from the campaign.
- **Titan cores:** bot titans now use their core (Damage, Shield or Dash). They set it off in a titan fight, or when
  badly hurt with an enemy in sight. How quickly they use it once it's ready depends on the lethality. During the
  core they dash more often.
- **Full matches with Frontier Overhaul:** the match fills every slot with bots (6 vs 6 with one player) when the bot
  count in the match settings is at its maximum or was never changed. A lower count is respected. With every slot
  taken, another player can't join mid-match.

### 2.1.5

- **Kraber Pilots!:** bots with the Kraber always aim through the scope, hold a steadier aim and only fire once the
  crosshair has settled on the target, one shot per bolt. A pilot or grunt up close gets the sidearm instead.
- **Default lethality with Frontier Overhaul:** with Frontier Overhaul installed the bots start at very high
  lethality, like its soldiers. Without it they stay at normal. It can still be changed in the match settings.

#### Bug fixes

- **Frontier Overhaul conflict:** Frontier Overhaul ships an older copy of the bot manager under the same file
  name (`mp/_pilotbots_manager.nut`), and addon files take priority, so that copy ran instead of ours. With
  Frontier Overhaul installed, the newer bot manager changes never took effect: no bots in Frontier Defense and
  Titan Brawl, and none of the 2.1.3 and 2.1.4 team balance and bot creation fixes. Ours is now `mp/_pilotbots_botmanager.nut`
  and is always the one loaded. Bots still get Frontier Overhaul's pilot names.
- **Bots standing still:** fixed bots that joined mid-match (for example to fill a slot) standing in one spot for
  the whole match, killed over and over at the same spawn. Frontier Overhaul's name list repeats names, and a
  repeated name came in as "(1)Pilot Eta", which the bot manager didn't recognise, so the bot never got its AI.
  Names are now checked before use, and a bot that still ends up without AI is taken over within a few seconds.
- **Frontier Defense on Dig Site:** fixed the match never starting (a 15 minute timer, "Internal Server script
  error", then an instant victory with no waves). The bot manager registered a game state callback, which changed
  the order the game runs its own ones in, and Frontier Defense started before its intro was set up. The bot
  manager no longer adds game state callbacks.
- **Titans on capture points (Hardpoint Domination):** bot titans no longer park on a point they already hold. They
  keep their distance and keep fighting instead of blocking the way in.
- **Capture points on Box (and MIA, Nest2):** these maps have capture triggers with no shape, so bots never counted
  as standing on a point. Bots now count within a radius of the point.
- **Respawn on small maps:** fixed players stuck on the death screen on Box, as pilot or as titan, when every spawn
  point was in sight of a bot. After a couple of seconds without a safe spawn point the player spawns at one in
  enemy sight, and titans drop at pilot spawns on maps without titan spawn points.

### 2.1.4

- **Frontier Defense:** bots now play it. They join the players' squad and ride the wave dropships back in.
  - Mortar and nuke titans get bot squads sent after them. Nuke titans are fought from range, never punched or
    ridden, and bots run when one is doomed.
  - Bots go out to meet the waves and patrol the enemy routes between them. From wave 4 on, bots also defend the
    harvester when enemies reach it or it takes damage.
  - Sentry turrets are set up in the open, overlooking the enemy routes, instead of wherever the bot stood.
- **Titan Brawl:** bots now play it. They spawn in titans like everyone else, and never eject or hop out (the mode
  doesn't allow it). Fixed titan bots being "crushed" the moment they landed after a respawn.
- **Suicide spectres** (Frontier Overhaul and Frontier Defense): bots no longer kick or punch them. They shoot them
  first and back off when one runs at them.
- **Electric smoke** now blocks the bots' sight, from foot and from titans. On high and very high lethality a bot
  keeps shooting at a target that just went into the smoke for a moment, with poor aim.
- Tested with R1Delta 2.14.14.

#### Bug fixes

- **Team balance:** fixed teams ending up 6 vs 4 when several players were on the same side (for example 4 players
  plus 2 bots against only 4 bots). The bot count and the teams are checked again every few seconds: missing bots
  come back, and a dead bot on the bigger team moves to the smaller one, so it settles at 6 vs 5 (one slot stays
  open so another player can join).
- **Rodeo:** fixed players still being thrown off the map while rodeoing a bot's titan, at the source. While a rider
  is on (or just got off), a bot titan's dash and punch are blocked, and the punch push and the eject throw are
  capped. Any launch that still happens is clamped and logged.
- **Slaved Warheads / Multi-Target Missiles:** bot titans now fire them. The lock-on warning code cleared the lock
  right before the shot, so players saw the warning and nothing came. Multi-Target locks are now built by the bot
  while it holds the button.
- **Frontier Defense respawn:** fixed a script error when a player was killed by another player (for example a bot's
  grenade or rocket). It stopped the kill callbacks, and neither the bots nor the players could respawn.
- **Sentry turrets (Frontier Defense):** fixed pilots in titans never getting out to place the turrets handed out
  after a wave, which left the harvester poorly defended. The titan bot now gets out, sets the turret up and climbs
  back in.
- **Capture the Point:** fixed pilots in titans trying to capture points, which doesn't work from inside a titan.
  The bot now gets out near the point, captures it on foot and climbs back into its titan once the point is ours.

### 2.1.3

- Titan bots no longer eject early: they used to eject at 15% of their normal health, before the titan was even
  doomed. Now they only eject once doomed, after a short moment or when the doomed health runs low.
- A bot no longer hops out of its titan to deal with a rider in the middle of a fight with another titan. When it's
  winning (or the enemy titan is doomed) it finishes the fight first; when it's losing it backs off out of the
  enemy titan's sight, and only then hops out to shoot the rider. Electric smoke is still the first answer.
- Fixed players still being thrown far while rodeoing a bot's titan: the titan's punch pushes a pilot even when it
  can't damage a rider. Bot titans no longer punch while an enemy rides them or has just jumped off.
- Cloaked pilots leaping for a rodeo are no longer seen and punched by bot titans: from a cockpit a cloaked pilot
  is only spotted up close, and moving fast no longer gives it away.
- Bots that fail to be created (no free slot, e.g. while a player is still loading the map) are tried again a few
  seconds later instead of being left out. Players still loading count as taking a slot.

### 2.1.2

- Players now get the lock-on warning (the "LOCKING ON" / "LOCKED" box and alarm) when a bot locks onto them
  with the Archer, Multi-Target Missiles or Slaved Warheads.
- Bots now fire the Archer: the game's lock-on never completes for bots, so it is set from script after the
  bot has held its sights on the titan for a moment. If the Archer keeps failing to fire, bots stop using it
  for the rest of the map.
- Titan bots now use Slaved Warheads. Before, they waited for a lock that never came and never fired them.
- Cloak now works against bots: they only spot a cloaked pilot up close (closer still from a titan), a bit farther
  when it's sprinting or wallrunning or has just shot them. Before, bots, and titans above all, saw cloaked
  pilots at any range.
- Fixed bots that never spawned on some maps (Airbase): they could get a pilot class the map doesn't accept
  (`pilot_male_dm`), or a body without the dropship intro animations, and the spawn errored out.
- Bot loadouts now change from match to match. The game's random roll was never seeded, so every match
  gave the bots the same weapons.
- Frontier Overhaul: fixed the script error when executing a piloted titan outside Attrition.
- Fixed players being thrown high into the air when jumping off a bot's titan after a rodeo: the titan dashed
  while the pilot was still against its hull. Bot titans no longer dash while an enemy rides them or for a moment
  after it lets go, and no longer swat at a pilot that just jumped off.
- Bots now use the Smart Pistol MK5 properly: the game's lock-on never builds for bots, so the locks are built from
  script at the weapon's own targeting time (3 on pilots, 2 on spectres, 1 on grunts) and the bot fires once
  locked. The victim sees the locks build like from a player.
- Bots now use the Charge Rifle against titans. R1Delta's weapon file doesn't mark it as anti-titan, so bots
  never took it out.
- Bots and titans now die in death pits (e.g. the shaft on Outpost 207): the map's death triggers never touch
  bots, and their damage barely scratches a titan.
- Bot names: the meme names are gone, replaced by Titanfall-style names (Elena Castro, Pilot Hudson, Marauder 2-1,
  Santiago [MCOR]...), with more surnames such as Castro, Hudson, Marques, Santiago and Alphonse.

### 2.1.1

- Fixed the recurring "Internal Server script error" with Frontier Overhaul's Hologram: the decoy no longer
  gets an anti-titan weapon handed to it when it spots a titan (also for holograms used by human players).
- Bots no longer use the Hologram while holding an anti-titan weapon.
- Bots no longer stand still waiting for a Deployable Cover dome that didn't come up (pressed while recharging).

### 2.1.0

**Compatibility**
- Works alongside Aphelion's Frontier Overhaul mod and other script mods (Big thanks to Aphelion!):
  the bot hooks moved out of the game's scripts (`_base_gametype`, `_mapspawn_mp`, `class_titan`,
  `class_wallrun`, `_titan_health`) into R1Delta autorun scripts.
- Older copies of the bot scripts shipped by other mods are detected and replaced at match start.
- Bot scripts renamed to `_pilotbots_ai.nut` / `_pilotbots_manager.nut` so they no longer clash with same-named files.
- Menu text moved to its own localization files (`resource/pilotbots_<language>.txt`), loaded by `pilotbots.dll`.
- The private match settings are sent through a dedicated command instead of a modified `_lobby.nut`.

**Aphelion's Frontier Overhaul gear** (only used when a bot carries it)
- Throwing Knife: thrown straight at pilots and infantry up close, never at titans.
- Deployable Cover: dropped when taking fire; the bot fights from inside the dome.
- Hologram: sent at the enemy to open a fight, when losing one, or when shot from out of sight.
- AG-8 Thunderbolt: the trigger is held through the spin-up and released before the gun overheats.

**Fixes**
- Lobby menus with Frontier Overhaul: sliders showing 500, raw `#PM_...` text, stuck on the burn card tutorial.
- "Internal Server script error" when entering a private match lobby (bot scripts no longer load in the lobby).
- Bot kill replays back in third person, and bots no longer die right after spawning (team spawn fix).
- Script error when an NPC spectre rodeoed a bot's titan.
- Script errors are now written to `r1delta\bin_delta\pilotbots.log` with their callstack.

### 2.0.0

- The bots' native code moved from a modified `tier0.dll` into `pilotbots.dll`: the official `tier0.dll` is kept
  and the mod survives R1Delta updates (run the installer again after each one).
- New installer with backup and full restore on uninstall, in English, Portuguese, Russian and Chinese.

## Repository layout

| Folder | Contents |
|---|---|
| `native/src/pilotbots.cpp` | `pilotbots.dll` |
| `native/tools/setup_helper.cpp` | `PilotBotsSetupHelper.exe`, the installer's tool that adds the import entry to `r1delta.dll` |
| `native/src/version.h` | version and file details for both binaries (`*.rc` version resources) |
| `native/thirdparty/minhook` | [MinHook](https://github.com/TsudaKageyu/minhook) (own copy, separate from R1Delta's) |
| `installer/PilotBots.iss` | installer (Inno Setup 6) |
| `installer/payload/POScriptsIABots` | scripts → `r1delta\scripts\vscripts` |
| `installer/payload/POMenuETextos` | menus and localization → `r1delta\resource` |
| `installer/payload/POMotorNativoBots` | `pilotbots.dll` → `r1delta\bin_delta` (produced by the build) |
| `installer/payload/POCompat` | Frontier Overhaul / AllStar compatibility addons and the fingerprints the installer checks → `r1\addons` |
| `installer/compat` | `build_compat.py` and the merge tools that make `POCompat`; rerun them when FO or AllStar update |

## Building

Requirements: Visual Studio 2022 or newer (Desktop development with C++) and [Inno Setup 6](https://jrsoftware.org/isinfo.php).

```
build.bat
```

Produces `release\PilotBots_R1Delta_Setup_<version>.exe`, the same with the Titan paint addon (`..._TitanPaint.exe`) and `release\pilotbots.dll`.
The version lives in `installer/PilotBots.iss` (`AppVer`) and `native/src/version.h` (`PILOTBOTS_VERSION`, `PILOTBOTS_VERSION_NUM`).

---

## Português

Bots pilotos controlados por script para partidas privadas no [R1Delta](https://github.com/r1delta/r1delta) (Titanfall 1).
Os bots correm, pulam, fazem wallrun, chamam e pilotam titãs e lutam usando a física real de jogador.

**Instalação:** requer o **R1Delta 5.1.3**. Baixe `PilotBots_R1Delta_Setup_<versão>.exe` em [Releases](../../releases),
feche o jogo e o launcher e rode o instalador. Ele encontra o R1Delta em `%LOCALAPPDATA%\R1Delta\current` (ou use
"Adicionar pasta..." para indicar outro cliente). A quantidade e a letalidade dos bots ficam no menu de configurações
da partida privada. Quando o launcher atualizar o R1Delta, rode o instalador de novo: a atualização troca a pasta do
cliente e tira a mod. Rode de novo também depois de ligar ou desligar o Frontier Overhaul ou o R1.5Delta AllStar no
menu de addons. Para remover, use "Aplicativos" do Windows; tudo volta ao original.

**Como funciona:** o código nativo dos bots fica na `pilotbots.dll`, que se liga direto aos binários do jogo (no
R1Delta 5, as versões do Titanfall Online do launcher e do engine). Nenhuma DLL do jogo é substituída: o instalador
faz backup da `r1delta\bin_delta\r1delta.dll` e o `PilotBotsSetupHelper.exe` só acrescenta uma entrada de importação
para o Windows carregar a `pilotbots.dll` junto. Cada hook confere os bytes antes de ser instalado; problemas ficam em
`r1delta\bin_delta\pilotbots.log`.

**Frontier Overhaul e R1.5Delta AllStar:** os dois addons substituem arquivos inteiros de script do jogo. As cópias do
AllStar são anteriores ao R1Delta 5.1.3, e os dois substituem 25 dos mesmos arquivos, então nenhum dos dois roda como foi
lançado ao lado do outro. Quando eles estão instalados, o instalador acrescenta `PilotBots.Compat_AllStar` (as mudanças
do AllStar levadas para o R1Delta 5.1.3) e `PilotBots.Compat_FO_AllStar` (os arquivos que os dois substituem, mesclados)
no topo do `r1\addonlist.txt`, onde têm prioridade. Eles são instalados sempre, mesmo sem o FO ou o AllStar na
pasta, e a cada vez que o jogo abre o Pilot Bots os liga ou desliga: só ficam ligados para as versões exatas do FO e do
AllStar de que foram feitos (conferidas por SHA-1) e quando esses addons estão ligados. Pode instalar o FO e o AllStar
antes ou depois do Pilot Bots.

**Limitações:** só funciona ao hospedar pelo cliente (sem efeito no `R1Delta_DS.exe`). Alguns arquivos oficiais
ainda são substituídos (feitos sobre o R1Delta 5.1.3); o resto entra por scripts autorun, sem alterar o jogo.

**Memória dos bots:** o que os bots aprendem sobre cada mapa, cada jogador e cada modo fica em `%LOCALAPPDATA%\PilotBots\learning`.
A desinstalação não apaga essa pasta; apague-a para zerar a memória.

**Novidades da 3.1.3:** requer o R1Delta 5.1.3. Rode o instalador novo por cima da versão antiga. O que os bots
aprenderam continua lá.
- **Corrigido o crash `ED_Alloc: no free edicts` no Titan Free For All** (e Turbo): com a partida cheia, o jogo fechava
  poucos segundos depois de carregar o mapa. Cada Titã que caía fazia o jogo criar de novo todas as entidades de "quem é
  inimigo de quem", milhares de uma vez, acima do limite. Agora cada uma é criada uma vez só.
- **Corrigida a tela piscando antes de renascer de Titã** em partidas cheias: com todos os pontos de queda à vista de um
  inimigo, a queda começava e era cancelada a cada 2 segundos. Agora o Titã cai na primeira tentativa.
- **Finalizações certas no replay da morte:** durante a animação, a câmera do bot apontava para o lado errado, muitas vezes
  de costas para a vítima. Agora ele olha para a vítima até a finalização acabar.
- **Os loadouts de Titã abrem normalmente no lobby depois de uma partida só de Titãs** (Titan Free For All e outros): clicar em um fechava todos os menus e deixava a tela de Burn Cards aberta.
- **Pintura de Titã (opcional):** o `PilotBots_R1Delta_Setup_3.1.3_TitanPaint.exe` também instala 35 pinturas para os três Titãs, escolhidas no lobby em cada loadout personalizado de Titã. Os bots também usam.
- **A lista de entidades no `pilotbots.log` funciona:** a 3.1.2 anunciou, mas no R1Delta 5.1.3 ela nunca ligava.

**Novidades da 3.1.2:** requer o R1Delta 5.1.3. Rode o instalador novo por cima da versão antiga. O que os bots
aprenderam continua lá.
- **Corrigido o carregamento infinito no fim da partida** em Free For All, Burn Card Escalation, Titan Free For All (e
  Turbo), Wingman FFA, Pilot Skirmish e qualquer outro modo com mais de 12 jogadores: o jogo volta para o lobby.
- **Frontier Overhaul e R1.5Delta AllStar mais recentes:** a compatibilidade agora é para o Frontier Overhaul 1.0 e o
  AllStar 1.2.13 (29 de dezembro), com os mods novos da minigun do FO e as execuções novas de Titã do AllStar funcionando
  juntos. Versões mais antigas dos dois não são mais cobertas: atualize os dois.
- **Os bots usam a Kraber e a Valkyrie direito:** eles confundiam as duas com a Smart Pistol e nunca abriam a mira, então
  quase não atiravam de Kraber e usavam a Valkyrie sem mirar. Os tiros de Kraber agora também compensam a velocidade real
  da bala (e os do Bocek a da flecha, com o Frontier Overhaul).
- **Os bots mantêm a mira em alvos em movimento:** a pé, a mira ficava atrás de um piloto correndo de lado. Agora ela
  acompanha o alvo, mais nos bots que antecipam bem e em letalidade alta; mudar de direção ainda engana a mira.
- **Os bots embarcam na nave de evacuação:** eles sabem onde a rampa vai ficar desde o começo do evac, então esperam ao
  lado dela, cada um no seu ponto, lutando com quem aparecer, e só pulam quando têm velocidade para alcançar. Se não dá
  para alcançar a nave do chão, eles procuram uma beirada ou um telhado de onde pular (veja os problemas conhecidos).
- **Bots não ficam mais parados no pé das ladeiras:** a checagem que evita que eles caiam do mapa confundia subida íngreme
  com buraco.
- **Os bots aprendem quanto antecipar, pela distância:** cada tiro num alvo em movimento, acertando ou não, mostra o quanto
  eles deviam ter mirado à frente. Isso fica guardado por arma e distância, de uma partida para a outra, e eles melhoram
  de longe com a prática.
- **Os bots não perdem mais a mira pela partida inteira:** em alguns mapas eles não achavam o botão de mirar e atiravam
  tudo sem mirar.
- **Os bots seguem em frente em vez de travar no caminho:** ao circular pelo mapa, eles muitas vezes escolhiam telhados sem
  subida a pé e corriam em linha reta contra um morro ou uma parede (visto num spawn do Fracture, mas afetava a maioria dos
  mapas). Agora escolhem lugares aonde dá para ir andando, chegam o mais perto possível quando há alguém num telhado
  desses, não confundem mais terreno alto com telhado e desistem mais cedo de um caminho bloqueado. Eles também mantêm a
  cabeça firme enquanto correm.
- **Mais informação no `pilotbots.log`:** quando uma partida tem muito mais entidades do que o normal, ele lista quais são,
  para achar a causa do crash dos problemas conhecidos.

*Problemas conhecidos:*
- O jogo pode fechar com `ED_Alloc: no free edicts` no Titan Free For All. Corrigido na 3.1.3.
- Os bots ainda perdem o evac em alguns mapas, principalmente quando a nave espera em cima de um telhado (visto no
  Airbase).

**Novidades da 3.1.1:** requer o R1Delta 5.1.3, como a 3.1.0. Rode o instalador novo por cima da versão antiga. O que os
bots aprenderam continua lá.

*Novo:*
- **Bots em mais 11 modos:** Pilot Skirmish, Live Fire, Titan Brawl Turbo, Titan Brawl Auto, Attrition Fireteam, Free For
  All, Gun Game, Burn Card Escalation, Titan Free For All, Titan Free For All Turbo e Wingman FFA. No Free For All e nas
  variantes, cada bot luta por si. No Fireteam os bots se dividem entre os quatro times, e no Wingman FFA o jogador ganha
  um bot como parceiro. No Titan Brawl Auto os bots ocupam o lugar dos Titãs NPC do modo. No Live Fire, um bot que falta
  entra no começo da rodada seguinte.
- **Os bots aprendem quando atacar e quando recuar:** ferido ou em desvantagem numérica, o bot agora decide se insiste ou
  recua, e fica longe até se recuperar (menos vezes e por menos tempo nos modos de time, como o Attrition). Os Titãs também saem de um duelo
  que estão perdendo para recuperar o escudo. Cada decisão é acompanhada por alguns segundos e o resultado (abate,
  sobrevivência, morte) fica na memória, então os bots pendem para o que vem dando certo naquele modo e evitam recuar
  para lugares onde vivem morrendo. Eles nunca param de testar todas as opções, lembram o que funciona contra cada jogador
  e mudam de resposta logo depois que esse jogador os mata com ela ou a vê várias vezes seguidas. Bots de letalidade baixa seguem isso bem menos.
- **Bots respeitam NPCs perigosos:** um grunt sozinho continua sendo alvo fácil, mas contra um grupo de grunts ou spectres,
  um capitão de grunts acompanhado, um piloto NPC, um drone de combate ou uma gunship, os bots a pé lutam na distância da
  arma e com cobertura, jogam granada em pilotos NPC e recuam quando estão perdendo. Quanto maior a letalidade da IA, menos
  NPCs são necessários. Às vezes eles ainda avançam, e aprendem o que funciona melhor. Quando um drone ou uma gunship atira,
  eles agora miram nele, e não na arma escondida dele.
- **Recuo melhor:** o bot que recua a pé vai para o ponto mais próximo que o inimigo não vê, em vez de correr para longe em
  campo aberto, atira de volta quando esse ponto está longe e espera lá, recarregando. Ele escolhe a cobertura
  a que dá para chegar quase toda fora da vista do inimigo e evita lugares onde os bots vivem morrendo. O Cloak fica guardado para o recuo e
  o Holograma o cobre com mais frequência; quem usa o Holograma no meio da luta continua lutando.
- **Os bots terminam as lutas que podem vencer:** um bot ferido não larga mais um duelo só por estar ferido. Ele compara as
  duas vidas, quem está mirando em quem, quem está recarregando e quem mais está na luta, e só recua quando está perdendo e
  tem cobertura por perto. Se a luta vira enquanto ele recua, ele volta para ela.
- **Titãs evitam os buracos:** os Titãs dos bots (capitães também) olham o caminho do dash, os lados do casco e para onde
  estão deslizando, e contornam buracos como o do meio do War Games.
- **Replay da morte em 1ª pessoa:** quando um bot te mata, o replay agora mostra a cena pelos olhos dele, seguindo a mira, e
  com o cockpit quando ele está de Titã. Antes, o replay de um bot em 1ª pessoa mostrava o bot ao vivo, depois da morte.
  **F4** troca a câmera: 1ª pessoa, 1ª pessoa com os tiros desenhados pelo mod (só para o host) ou 3ª pessoa, agora na
  altura certa para Titãs. O replay de quem foi morto por outro jogador funciona como antes.
- **Cloak, Holograma e snipers mais espertos:** os bots podem usar o Cloak para se aproximar de um piloto que não os viu,
  sem atirar até chegar perto, e mandar o Holograma do Frontier Overhaul na frente ou atrás enquanto vão por outro lado.
  Com a Kraber ou a Longbow eles mantêm distância, preferem lugares altos e podem mudar de lugar depois de atirar. Quando
  fazer cada coisa, e de que distância atirar, é aprendido do mesmo jeito.
- **Os bots sabem jogar Gun Game:** sem nada para atirar (o nível da faca), o bot corre para o chute e arremessa a faca com
  mais frequência. Com a Archer ou o Grenade Launcher, ele chuta o piloto que está perto demais, em vez de atirar no
  próprio pé.
- **Mais no `pilotbots.log`:** o que matou os bots em cada partida (as mortes sem autor mostram a causa), que táticas vêm
  dando certo, os tiros bloqueados em bots no Free For All e como vão os chutes no Gun Game.

*Hotfixes:*
- **Gun Game com o Frontier Overhaul, nível da faca:** a Throwing Knife do FO é arremessada pelo slot de ordnance, então o
  modo não conseguia colocá-la na mão do jogador e o deixava de mãos vazias a cada renascimento. Agora a faca vai para o
  slot de ordnance, com uma pistola descarregada na mão para permitir o corpo a corpo. Um abate com a faca, um chute ou
  uma execução vence a partida.
- **Gun Game com o Frontier Overhaul, Archer:** o modo dava à arma um mod de míssil guiado que o FO renomeou, então ela
  precisava de trava e não atirava em pilotos. Agora ela recebe o mod do próprio FO.
- **Os chutes dos bots acertam:** a maioria dos chutes de um bot num piloto em movimento não acertava nada, porque os bots
  não têm a assistência de mira corpo a corpo que os jogadores têm. Agora o chute acerta o alvo até uns 3 metros, e só
  conta como acerto se matar.
- **Menos bots explodidos pelo próprio Grenade Launcher:** em todos os modos, o bot não atira mais com ele quando há uma
  parede ou o chão ao alcance da explosão.
- **Inimigos que pareciam aliados no Free For All:** o Holograma de um bot inimigo, ou o Titã de onde ele tinha saído, podia
  aparecer no azul de aliado, e o Holograma não levava dano. Agora o Holograma pertence ao piloto dele, e os Hologramas e
  Titãs vazios dos bots escondem a cor do time, como o modo faz com os jogadores.

*Problemas conhecidos:*
- Dos 11 modos novos, o Free For All e o Gun Game são os mais testados. Se algo der errado em outro, mande um relato com o
  `r1delta\bin_delta\pilotbots.log`.

**Novidades da 3.1.0:** requer o **R1Delta 5.1.3**. A atualização do R1Delta tira a mod (troca a pasta do cliente):
rode o instalador de novo.

*Novo:*
- **Os bots reagem ao que veem:** um bot só vai atrás de um inimigo que ele percebeu. Um inimigo no campo de visão é
  percebido depois de um instante, mais rápido quando está perto, se movendo rápido ou num Titã. Um inimigo bem atrás
  do bot é ouvido, e quem atira nele é percebido na hora. Um inimigo que sai de vista vai sumindo da cabeça do bot em
  uns dois segundos. A letalidade define o quanto os bots enxergam e a rapidez com que percebem: de 75° e devagar no
  nível mais baixo a 135° e quase na hora no mais alto, então os bots de letalidade alta continuam difíceis como
  antes. Os Capitães enxergam ainda mais (150°).
- **Os bots aprendem a cada partida:** um segundo "cérebro" observa cada partida. Ele registra onde os jogadores são
  vistos, morrem e matam em cada mapa, e como cada jogador joga: quanto fica parado ou faz wallrun e voa, a que
  distância ganha e perde as trocas de tiro, que armas o matam e como terminam as partidas dele. Tudo é salvo a cada
  2 minutos e no fim da partida em `%LOCALAPPDATA%\PilotBots\learning`, fora das pastas do jogo e da instalação, então
  continua lá depois de atualizar o Pilot Bots, reinstalar ou atualizar o R1Delta. As partidas antigas pesam um pouco
  menos a cada partida nova. Apague a pasta para começar do zero.
- **Os Capitães usam o que foi aprendido:** um Capitão que entra contra um jogador que ele conhece se adapta a esse
  jogador. Quem fica parado é flanqueado, um jogador muito móvel enfrenta um Capitão mais cauteloso, e os outros são
  pressionados. O Capitão luta na distância em que esse jogador menos ganha e caça onde ele foi visto nesta partida e
  nas anteriores. O que ele aprendeu vai para o `pilotbots.log`, não aparece no jogo.
- **Os Capitães chamam um Titã novo:** um Capitão que sobrevive 15 segundos depois de perder o Titã chama outro na
  hora. Ele também chama o primeiro Titã assim que fica pronto.
- **Os Capitães não saem do Titã em rodeio:** um rodeador não faz mais o Capitão sair. Ele responde com a fumaça
  elétrica e continua lutando.
- **Avisos dos Capitães:** a entrada de um Capitão agora usa o próprio aviso de anúncio do jogo: **CAPITÃO INIMIGO** em
  vermelho ou **CAPITÃO ALIADO** em dourado, "<nome> entrou na batalha" embaixo, um som, e um flash vermelho quando é
  inimigo. O mesmo aviso mostra quando um Capitão inimigo chama um Titã novo e quando um Capitão cai (**CAPITÃO
  INIMIGO ABATIDO** em dourado, **CAPITÃO ALIADO ABATIDO** em vermelho). Traduzido nos 11 idiomas do menu. O aviso
  aparece no jogo de quem hospeda; os jogadores que entraram veem a mesma mensagem em texto simples.
- **Os bots enfrentam as unidades aéreas do Frontier Overhaul:** os bots pilotos agora atiram nos drones de combate e
  nas gunships do FO.
- **Menos armas largadas pelo mapa:** a cada 25 segundos, quando há mais de 12 armas no chão, as mais longe dos
  jogadores são removidas, nunca uma a menos de uns 15 metros de um jogador. Uma partida cheia de bots deixa dezenas de
  armas no chão, e com menos delas o jogo fica mais leve. Adaptado do PerformanceOptimizer do
  [r1delta-offline-pilot-bots do JeanCristianbr](https://github.com/JeanCristianbr/r1delta-offline-pilot-bots).
- **Mais no `pilotbots.log`:** a memória (carregada e salva), o plano de cada Capitão, a limpeza de armas e as mortes
  causadas pelos Capitães, para relatos de bugs.

*Compatibilidade:*
- **R1Delta 5.1.3:** conferido no cliente novo (os binários do jogo em que o Pilot Bots se liga não mudaram); a
  compatibilidade com Frontier Overhaul / AllStar agora leva a mudança do 5.1.3 no `_pdef.nut`.
- **R1.5Delta AllStar mais recente:** a compatibilidade agora é para a atualização do AllStar de 19 de dezembro de 2026
  (skins de piloto da campanha, que substituem `_utility.nut` e `mp/class_wallrun.nut`, este mesclado com o do Frontier
  Overhaul). Versões antigas do AllStar não são mais cobertas: atualize o AllStar.
- **Frontier Overhaul mais recente:** a compatibilidade FO + AllStar agora é para o "1.0 pre-release" do Frontier
  Overhaul de 19 de dezembro de 2026, que passou as descrições dos itens para o `_consts.nut` e não substitui mais o
  `_settings.nut` nem o `delta_english.txt`. Versões antigas do FO não são mais cobertas: atualize o FO. O FO é
  reconhecido com finais de linha do Windows ou do Unix (dois arquivos do FO terminam sem quebra de linha, e a cópia
  do Windows não batia antes).

*Hotfixes:*
- **Bots que não entravam na partida:** em algumas aberturas do jogo, dependendo de onde o Windows carregava o código
  do servidor, a `pilotbots.dll` não achava memória livre perto o bastante para instalar o hook que coloca os bots num
  time, e nenhum bot entrava (`hook ChangeTeam: FAILED (9)` no log). Agora ela procura essa memória bem mais longe.
- **Crash com um Ion usando a torreta de ombro do Frontier Overhaul:** o kit do Ion do AllStar troca a ordnance e, para
  uma ordnance que ele não conhece (a torreta de ombro do FO), escolhia o Vortex Shield, que o Ion já tinha como tática.
  O jogo recusava a mesma arma duas vezes, e o Titã ficava pela metade. Um bot saindo de um Titã assim para atirar num
  rodeador gerava um Titã quebrado a cada vez e tentava de novo sem parar, até o mapa encher de Titãs e o jogo crashar.
  Agora a ordnance nunca repete a tática (outra arma de foguetes entra no lugar), e um bot sai do Titã no máximo uma
  vez a cada 8 segundos.
- **Hover do Northstar:** o hover do AllStar se reiniciava a cada 0,05 segundo em vez de repetir num laço, então ia se
  acumulando enquanto era segurado, e dava "Attempted to call GetWeaponOwner on invalid entity" quando o Titã não
  existia mais. Agora ele repete num laço, para direito e volta a funcionar no hover seguinte.
- **Bots mortos voltam a se dissolver no War Games e no mapa de treino:** ficavam fora da dissolução de holograma
  porque ela os matava de novo logo depois de reaparecerem. Agora o renascimento espera a dissolução acabar.
- **Bots não ficam mais presos no casco de um Titã aliado:** um bot fugindo podia subir no próprio Titã ao mesmo tempo
  em que tentava entrar nele; as duas animações se chocavam ("Already in the middle of a context action") e o bot
  ficava preso até morrer. Os bots não montam mais no próprio Titã e nunca começam a entrar durante outra animação.
- **Bots sendo executados ficam parados:** um piloto arrancado do Titã por uma execução do Stryder continuava lutando
  durante a animação e usava o Stim (o Holograma com o Frontier Overhaul). Agora os bots não fazem nada enquanto são
  executados, e limpam o que o R1Delta deixa para trás quando o erro de script dessa execução ("Not currently in melee
  execution target mode") interrompe a limpeza, o que também deixava o piloto invulnerável.
- **Socos de Titã alcançam para cima e para baixo:** os bots apontam o soco direto no alvo, como a assistência de mira
  corpo a corpo do jogo faz para jogadores. Antes, os Titãs só acertavam o que estava na mesma altura.
- **Multi-Target Missiles e Slaved Warheads só em Titãs:** os Titãs não gastam mais a ordnance com trava em pilotos e
  infantaria.
- **Tiros carregados de Arc Cannon e Railgun contra Titãs:** contra um Titã inimigo, os bots carregam o Arc Cannon
  (segurando) e o Railgun (na mira) até pelo menos a metade, Titãs de elite até o fim, antes de atirar. Contra pilotos e
  infantaria, e contra um Titã de perto, continuam atirando rápido.
- **Menu em russo:** o nome da dificuldade dos bots ficou mais curto e não cobre mais o nível escolhido.

*Problemas conhecidos:*
- O arco Bocek do Frontier Overhaul às vezes dá um erro de script quando um bot atira com ele (`Called FireWeaponBolt()
  with clientPredicted = true when not in predictable code`). O erro é do script do arco do FO, e a partida continua.

**Novidades da 3.0.1:**
- **Bots e jogadores voltam a reaparecer com versões antigas do Frontier Overhaul:** elas trocam o
  `mp/_mapspawn_mp.nut` do R1Delta 5.1.2 por uma cópia que não carrega o script do anel do Survival, e todo
  renascimento falhava com "the index 'SurvivalRing_FilterSpawnpoints' does not exist".
- **Compatibilidade instalada em qualquer ordem:** os addons de compatibilidade com Frontier Overhaul / AllStar são
  instalados sempre e ligados ou desligados sozinhos cada vez que o jogo abre. Instalar o FO ou o AllStar depois do
  Pilot Bots, ou ligá-los e desligá-los no menu de addons, não exige mais rodar o instalador de novo.
- **R1.5Delta AllStar mais recente:** a compatibilidade agora é para a atualização "R1.5 Alpha" do AllStar (17 de
  dezembro de 2026), com o novo modo e playlist R1.5 Campaign. Versões antigas do AllStar não são mais cobertas:
  atualize o AllStar. Ele é reconhecido tanto baixado como ZIP do GitHub quanto clonado com git.
- **Correções do AllStar no addon de compatibilidade:** o lobby não falha mais com "Failed to CreateScriptInstance"
  (um ícone de playlist que falta no release do AllStar); os Titãs voltam a ter o core (um erro na montagem das armas
  parava antes); os cores que trocam a arma devolvem a arma certa a cada Titã, também depois de uma execução corpo a
  corpo durante o core ou com o Charge Cannon nos dois slots do Ion; o hover do Northstar não dá mais erro de dano a
  cada acerto.
- **Bots atiram com o Predator Cannon do Legion:** ele só atira com a mira levantada, então os bots agora miram com ele.
- **Bots não nascem mais fora do mapa em mapas pequenos:** com todos os pontos de spawn à vista do inimigo (Box), o
  bot voltava onde tinha morrido. Agora o bot pega na hora o melhor ponto livre.

**Novidades da 3.0.0:** requer o **R1Delta 5.1.2**; as versões antigas do R1Delta (2.14.x) não são mais suportadas.
- **Suporte ao R1Delta 5:** o R1Delta 5 usa as versões do Titanfall Online do launcher e do engine, então o código
  nativo dos bots foi levado para os endereços novos. As convars dos bots agora são criadas pela classe de ConVar do
  próprio R1Delta, já que esse engine não tem um construtor de ConVar separado.
- **Nenhuma DLL do jogo é substituída:** a `tier0.dll` do R1Delta 5 é assinada digitalmente, então o instalador agora
  acrescenta o Pilot Bots à `r1delta.dll`, com backup de todo arquivo que altera.
- **Modos do R1Delta 5.1.2 mantidos:** os modos de partida privada novos do R1Delta 5.1.2 continuam na lista, com as
  opções dos bots por cima.
- **Bots mais letais:** a pontaria dos quatro níveis comuns de letalidade ficou cerca de 15% mais precisa, a pedido da
  comunidade. Os capitães não mudaram.
- **Frontier Overhaul atualizado:** os bots usam as armas e equipamentos novos (Flatline, Volt, PDW, SM12, Valkyrie, arco
  Bocek, Twin-B, Wingman Elite, faca de arremesso, granada de fumaça, cobertura, holograma, AG-8 Thunderbolt). O FO
  renomeou a faca, a cobertura, o holograma e a Thunderbolt, e os bots voltaram a saber usá-los. Versões antigas do FO
  continuam funcionando.
- **R1.5Delta AllStar no R1Delta 5.1.2:** o AllStar lançado trava o menu no R1Delta 5.1.2 ("invalid constant
  eRankedContributionType.BombPlanted"), com ou sem bots. O instalador acrescenta uma correção que leva as mudanças do
  AllStar para o R1Delta 5.1.2. Os bots usam os titãs do AllStar (Ion, Legion, Scorch, Tone, Northstar, Ronin), e as
  opções dos bots e o modo Titan Brawl Auto do AllStar ficam os dois no menu da partida privada.
- **Frontier Overhaul + AllStar juntos:** os dois substituem 25 dos mesmos arquivos do jogo e não rodavam ao mesmo tempo.
  O instalador agora acrescenta um addon de compatibilidade que os mescla, então Pilot Bots, Frontier Overhaul e AllStar
  rodam todos juntos. Onde os dois mudaram o mesmo valor de balanceamento, vale o do Frontier Overhaul.
- **Instalador:** encontra o R1Delta 5 em `%LOCALAPPDATA%\R1Delta\current` e a pasta de addons pelo caminho do jogo do
  R1Delta. Os backups ficam separados por versão do R1Delta: a desinstalação restaura os originais e nunca põe um
  arquivo antigo por cima de um R1Delta atualizado.

**Novidades da 2.1.7:**
- **Instalador marcado pelo Windows Defender** (`Program:Win32/Contebrew.A!ml`, um falso positivo da verificação por
  machine learning do Defender): o utilitário do instalador agora se chama `PilotBotsSetupHelper.exe` (era
  `pbinject.exe`). O instalador e os dois binários agora têm informações do arquivo (autor, produto, descrição,
  versão), e o instalador usa a compressão padrão. Nada mudou no funcionamento da mod. O `pbinject.exe` antigo é
  apagado na atualização.

**Novidades da 2.1.6:**
- **Capitães (Frontier Overhaul, Attrition e Hardpoint):** como os capitães que pilotam titãs nas introduções da
  campanha, um bot capitão ("Maj. Kane", "Capt. Voss") agora entra no lugar de um bot morto. Existe no máximo um
  na partida, e nenhum outro entra nos 60 segundos depois que um morre. Uma mensagem na tela avisa quando um
  capitão chega e quando cai.
  - **Contra você:** só quando você joga sozinho contra bots. O time dos bots ganha um capitão depois de perder 8
    bots (6 na letalidade alta, 5 na muito alta).
  - **A seu favor:** quando o seu time fica atrás por um sexto do limite de pontos, um capitão entra no seu time:
    50 pontos dos 300 do Attrition, 67 dos 400 do Hardpoint. Ele não entra se o time da frente já estiver perto do
    limite (90%).
  - **Titã:** ele sempre chega de titã, caindo do céu. O primeiro capitão da partida espera algum titã ser chamado.
    O titã dele tem 1,5x a vida e o dobro do escudo, e a arma principal, o ordnance e a tática amplificados, quando
    o jogo tem a versão amplificada. Ele só sai do titã quando ele fica condenado ou para lidar com um rodeio.
  - **IA de elite:** mira mais precisa, reação mais rápida, mais dashes e avanços mais agressivos, e ele vai atrás
    dos jogadores humanos primeiro. Com arma de longa distância (40mm, railgun, canhão de carga), a mira fica mais
    firme ainda e todo tiro é antecipado. Ele só soca um titã inimigo abaixo de 25% de vida.
  - **Dano:** os capitães dão 1,5x de dano em titãs de bots, incluindo os titãs de IA. Titãs de jogadores humanos e
    de outros capitães levam o dano normal.
  - A pé, ele usa o modelo de capitão da campanha.
- **Core dos titãs:** os titãs bots agora usam o core (Damage, Shield ou Dash). Eles ativam numa luta contra outro
  titã, ou quando estão muito feridos com um inimigo à vista. A rapidez com que usam o core depois de pronto depende
  da letalidade. Durante o core, dão dash com mais frequência.
- **Partidas cheias com o Frontier Overhaul:** a partida preenche todas as vagas com bots (6 contra 6 com um
  jogador) quando a quantidade de bots na configuração da partida está no máximo ou nunca foi mudada. Uma quantidade
  menor é respeitada. Com todas as vagas ocupadas, outro jogador não consegue entrar no meio da partida.

**Novidades da 2.1.5:**
- **Kraber:** os bots com a Kraber sempre miram pela luneta, têm a mira mais firme e só atiram quando a mira assenta
  no alvo, um tiro por ferrolho. Contra um piloto ou soldado colado, sacam a arma secundária.
- **Letalidade padrão com o Frontier Overhaul:** com o Frontier Overhaul instalado, os bots começam com letalidade
  muito alta, como os soldados dele. Sem ele, continuam em normal. Dá para mudar na configuração da partida.

**Correções de bugs da 2.1.5:**
- **Conflito com o Frontier Overhaul:** o Frontier Overhaul traz uma cópia antiga do gerenciador de bots com o mesmo
  nome de arquivo (`mp/_pilotbots_manager.nut`), e os arquivos de addon têm prioridade, então era essa cópia que
  rodava no lugar da nossa. Com o Frontier Overhaul instalado, as mudanças mais novas no gerenciador nunca
  funcionaram: sem bots no Frontier Defense e na Disputa de Titãs, e sem as correções de equilíbrio dos times e de
  criação de bots da 2.1.3 e da 2.1.4. O nosso agora é `mp/_pilotbots_botmanager.nut` e é sempre o carregado. Os bots continuam com os
  nomes de piloto do Frontier Overhaul.
- **Bots parados:** corrigidos os bots que entravam no meio da partida (por exemplo, para preencher uma vaga) e
  ficavam parados no mesmo lugar a partida inteira, morrendo várias vezes no mesmo spawn. A lista de nomes do
  Frontier Overhaul repete nomes, e um nome repetido entrava como "(1)Pilot Eta", que o gerenciador não
  reconhecia, então o bot ficava sem IA. Agora os nomes são conferidos antes, e um bot que ainda assim fique sem
  IA é assumido em poucos segundos.
- **Frontier Defense no Dig Site:** corrigida a partida que nunca começava (relógio de 15 minutos, "Internal Server
  script error" e depois vitória direta, sem ondas). O gerenciador registrava um callback de estado da partida, o
  que mudava a ordem em que o jogo roda os seus, e o Frontier Defense começava antes de a introdução estar pronta.
  O gerenciador não registra mais callbacks de estado da partida.
- **Titãs nos pontos (Hardpoint Domination):** os titãs bots não estacionam mais em cima de um ponto que já é do
  time. Eles ficam a uma distância e continuam lutando, em vez de bloquear a passagem.
- **Pontos de captura no Box (e MIA, Nest2):** esses mapas têm gatilhos de captura sem forma, então os bots nunca
  contavam como dentro do ponto. Agora os bots contam dentro de um raio em volta do ponto.
- **Respawn em mapas pequenos:** corrigido o jogador preso na tela de morte no Box, como piloto ou como titã, quando
  todos os pontos de spawn estavam à vista de algum bot. Depois de alguns segundos sem ponto seguro, o jogador
  nasce num ponto à vista do inimigo, e os titãs caem em pontos de piloto nos mapas sem pontos de titã.

**Novidades da 2.1.4:**
- **Frontier Defense:** os bots agora jogam o modo. Eles entram no esquadrão dos jogadores e voltam nos dropships
  das ondas.
  - Titãs morteiro e nucleares recebem esquadrões de bots. Os nucleares são combatidos de longe, sem soco nem
    rodeio, e os bots fogem quando um fica condenado.
  - Os bots saem para interceptar as ondas e patrulham as rotas inimigas entre elas. A partir da onda 4, também
    defendem a colhedora quando os inimigos chegam nela ou ela toma dano.
  - As torretas sentinela são montadas em lugares abertos, com vista para as rotas inimigas, em vez de onde o bot
    estivesse.
- **Disputa de Titãs:** os bots agora jogam o modo. Eles nascem dentro do titã como todo mundo e nunca ejetam nem
  saem dele (o modo não permite). Corrigido o titã bot "esmagado" no instante em que caía após o respawn.
- **Suicide spectres** (Frontier Overhaul e Frontier Defense): os bots não chutam nem socam mais esses espectros.
  Eles atiram neles primeiro e recuam quando um vem correndo.
- **Fumaça elétrica:** agora bloqueia a visão dos bots, a pé e em titãs. Nas letalidades alta e muito alta, o bot
  continua atirando por um instante num alvo que acabou de entrar na fumaça, com mira ruim.
- Testado com o R1Delta 2.14.14.

**Correções de bugs da 2.1.4:**
- **Equilíbrio dos times:** corrigidos os times ficando 6 contra 4 quando vários jogadores estavam do mesmo lado
  (por exemplo, 4 jogadores mais 2 bots contra só 4 bots). A quantidade de bots e os times são conferidos de novo a
  cada poucos segundos: os bots que faltam voltam, e um bot morto do time maior passa para o menor, até ficar 6
  contra 5 (uma vaga fica livre para outro jogador entrar).
- **Rodeio:** corrigido na origem o jogador ainda sendo arremessado para fora do mapa durante um rodeio no titã de
  um bot. Com alguém montado (ou que acabou de sair), o dash e o soco do titã bot ficam bloqueados, e o empurrão do
  soco e o arremesso da ejeção são limitados. Qualquer lançamento que ainda aconteça é contido e registrado no log.
- **Slaved Warheads / Multi-Target Missiles:** os titãs bots agora disparam essas armas. O código do aviso de lock
  apagava a trava logo antes do disparo, então o jogador via o aviso e nada vinha. As travas do Multi-Target agora
  são feitas pelo bot enquanto ele segura o botão.
- **Respawn no Frontier Defense:** corrigido um erro de script quando um jogador era morto por outro jogador (por
  exemplo, granada ou foguete de um bot). Ele interrompia os callbacks de morte, e nem os bots nem os jogadores
  conseguiam renascer.
- **Torretas no Frontier Defense:** corrigido o piloto dentro do titã não saindo para montar a torreta entregue
  no fim da onda, deixando a colhedora desprotegida. Agora o titã bot desembarca, monta a torreta e embarca de
  volta.
- **Capture the Point:** corrigido o piloto no titã tentando capturar pontos, o que não funciona dentro do titã.
  Agora o bot desembarca perto do ponto, captura a pé e volta para o titã quando o ponto é dele.

**Novidades da 2.1.3:**
- Os titãs bots não ejetam mais antes da hora: eles ejetavam com 15% da vida normal, antes de o titã entrar em
  estado crítico. Agora só ejetam com o titã em estado crítico, depois de um instante ou quando a vida crítica
  está acabando.
- O bot não sai mais do titã para lidar com um rodeio no meio de uma luta contra outro titã. Se estiver ganhando
  (ou se o titã inimigo estiver em estado crítico), ele termina a luta primeiro; se estiver perdendo, ele se afasta
  até sair da vista do titã inimigo, e só então sai para atirar no piloto montado. A fumaça elétrica continua
  sendo a primeira resposta.
- Corrigido o jogador ainda sendo arremessado longe durante um rodeio no titã de um bot: o soco do titã empurra o
  piloto mesmo quando não causa dano a quem está montado. Os titãs bots não dão mais soco enquanto um inimigo está
  montado neles nem logo depois que ele salta.
- Pilotos camuflados saltando para um rodeio não são mais vistos e socados pelos titãs bots: de dentro do cockpit,
  um piloto camuflado só é visto de perto, e se mover rápido não o denuncia mais.
- Bots que falham ao ser criados (sem vaga livre, por exemplo enquanto um jogador ainda carrega o mapa) são
  tentados de novo alguns segundos depois, em vez de ficarem de fora. Jogadores ainda carregando contam como uma
  vaga ocupada.

**Novidades da 2.1.2:**
- Os jogadores agora recebem o aviso de lock (o balão "TRAVANDO" / "TRAVADO" e o alarme) quando um bot trava
  neles com o Archer, os Multi-Target Missiles ou as Slaved Warheads.
- Os bots agora disparam o Archer: o lock do jogo nunca completa para bots, então ele é feito por script depois
  que o bot mantém a mira no titã por um instante. Se o Archer continuar sem disparar, os bots deixam de usá-lo
  até o fim do mapa.
- Os titãs bots agora usam as Slaved Warheads. Antes, eles esperavam um lock que nunca vinha e nunca disparavam.
- O cloak agora funciona contra os bots: eles só enxergam um piloto camuflado de perto (mais perto ainda de dentro
  de um titã), um pouco mais longe se ele estiver correndo, fazendo wallrun ou se acabou de atirar neles. Antes,
  os bots, e principalmente os titãs, viam pilotos camuflados a qualquer distância.
- Corrigidos bots que nunca nasciam em alguns mapas (Airbase): eles podiam receber uma classe de piloto que o mapa
  não aceita (`pilot_male_dm`), ou um corpo sem as animações de saída do dropship, e o spawn dava erro.
- Os loadouts dos bots agora mudam a cada partida. O sorteio do jogo nunca era inicializado, então os bots
  recebiam as mesmas armas em todas as partidas.
- Frontier Overhaul: corrigido o erro de script ao executar um titã pilotado fora do modo Attrition.
- Corrigido o jogador sendo arremessado para o alto ao saltar do titã de um bot depois de um rodeo: o titã dava
  dash enquanto o piloto ainda estava encostado no casco. Os titãs bots não dão mais dash enquanto um inimigo está
  montado neles nem logo depois que ele solta, e não tentam mais acertar um piloto que acabou de saltar.
- Os bots agora usam a Smart Pistol MK5 direito: o lock do jogo nunca se forma para bots, então os locks são feitos
  por script no tempo da própria arma (3 em pilotos, 2 em spectres, 1 em soldados) e o bot dispara com o lock
  completo. A vítima vê os locks se formando como contra um jogador.
- Os bots agora usam o Charge Rifle contra titãs. O arquivo da arma no R1Delta não a marca como antititã, então
  os bots nunca a sacavam.
- Bots e titãs agora morrem nos fossos letais (por exemplo, o poço do Outpost 207): os triggers de morte do mapa
  nunca tocam bots, e o dano deles mal arranha um titã.
- Nomes dos bots: os nomes de meme saíram e deram lugar a nomes no estilo Titanfall (Elena Castro, Pilot Hudson,
  Marauder 2-1, Santiago [MCOR]...), com mais sobrenomes, como Castro, Hudson, Marques, Santiago e Alphonse.

**Novidades da 2.1.1:** corrigido o "Internal Server script error" recorrente com o holograma do Frontier Overhaul
(também quando usado por jogadores); os bots não lançam holograma segurando arma antitanque e não ficam mais
parados esperando um domo de cobertura que não subiu.

**Novidades da 2.1.0:**
- **Compatibilidade:** compatível com o Frontier Overhaul e outras mods de script. Os ganchos dos bots saíram dos
  scripts do jogo, cópias antigas dos scripts de bots vindas de outras mods são substituídas, e os textos e
  configurações do menu ficaram independentes.
- **Itens do FO:** os bots usam a faca, a cobertura, o holograma e a minigun do Frontier Overhaul quando os carregam.
- **Correções:**
  - menu com o FO (sliders em 500, textos `#PM_`, travado no tutorial de burn cards);
  - "Internal Server script error" no lobby;
  - replay em terceira pessoa;
  - bots morrendo logo ao nascer;
  - erro com spectres fazendo rodeo.
- **Log:** erros de script agora vão para o `pilotbots.log`.

**Compilar:** Visual Studio 2022+ (C++ para desktop) e Inno Setup 6, depois rode `build.bat`.

## License / Licença

GPL-3.0 (see [LICENSE.md](LICENSE.md)), as this project is derived from R1Delta.
MinHook is BSD-2-Clause ([native/thirdparty/minhook/LICENSE.txt](native/thirdparty/minhook/LICENSE.txt)).
