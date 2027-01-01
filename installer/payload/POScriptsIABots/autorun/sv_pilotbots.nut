//=========================================================
// Pilot Bots: server entry point (R1Delta autorun, runs after the map's scripts are loaded)
//
// Loads the bot manager and brain (mp/_pilotbots_botmanager.nut, mp/_pilotbots_ai.nut) and adapts the
// stock game scripts to managed bots from the outside: wrapping global functions, adding callbacks
// and answering two convars. The mod used to ship changed copies of _mapspawn_mp.nut,
// _base_gametype.nut, class_titan.nut, class_wallrun.nut and _titan_health.nut; other mods that ship
// their own copy of those files (e.g. Frontier Overhaul) replaced ours and broke the bots, or ours
// replaced theirs. Now those files stay whatever the game or the other mod has.
//
// _base_gametype.nut is loaded with IncludeScript into the root table, so its functions are looked
// up by name on every call and a wrapper assigned there takes their place. Functions of files loaded
// with IncludeFile are only reachable through Globalize, so only those are wrapped.
// Everything here lives in the root table (::) because the wrappers run from other scripts' scopes.
//=========================================================

//---------------------------------------------------------
// Older copies of the bot scripts
//---------------------------------------------------------
// Another mod may bundle an older copy of the bot scripts as mp/_bot_manager.nut and mp/_bot_ai.nut
// and include them from its own _mapspawn_mp.nut. Their callbacks have the same names as ours; they
// are removed before ours load so only one bot manager runs.
::PilotBots_CallbackNames <- {
	BotManager_OnClientConnected = true,
	BotManager_OnClientDisconnected = true,
	BotManager_OnMatchStateEnter = true,
	BotAI_OnPlayerRespawned = true,
	BotAI_OnPlayerDamaged = true,
	BotAI_OnTitanEject = true,
	BotAI_OnRodeoStarted = true,
	BotAI_DebugSpawnDeath = true,
}

::PilotBots_RemoveNamedCallbacks <- function( callbacks )
{
	local remove = []
	foreach ( name, _ in callbacks )
	{
		if ( name in PilotBots_CallbackNames )
			remove.append( name )
	}
	foreach ( name in remove )
		delete callbacks[name]
}

::PilotBots_RemoveOlderBotScripts <- function()
{
	local found = "BotManagerEnabledForMode" in getroottable()
	if ( "onClientConnectedCallbacks" in level && "BotManager_OnClientConnected" in level.onClientConnectedCallbacks )
		found = true
	if ( "onPlayerRespawnedCallbacks" in level && "BotAI_OnPlayerRespawned" in level.onPlayerRespawnedCallbacks )
		found = true
	if ( !found )
	{
		PilotBots_Log( "no older copy of the bot scripts loaded" )
		return
	}

	PilotBots_Log( "an older copy of the bot scripts was loaded; replacing it" )
	local named = [ "onClientConnectedCallbacks", "onClientDisconnectingCallbacks", "onPlayerRespawnedCallbacks",
		"onTitanEjectCallbacks", "onRodeoStartedCallbacks", "onPlayerKilledCallbacks" ]
	foreach ( field in named )
	{
		if ( field in level )
			PilotBots_RemoveNamedCallbacks( level[field] )
	}
	if ( "gameStateFunctions" in level )
	{
		foreach ( callbacks in level.gameStateFunctions )
			PilotBots_RemoveNamedCallbacks( callbacks )
	}
	if ( "damageCallbacks" in level && "player" in level.damageCallbacks )
	{
		local callbacks = level.damageCallbacks["player"]
		for ( local i = callbacks.len() - 1; i >= 0; i-- )
		{
			if ( FunctionToString( callbacks[i].func ) in PilotBots_CallbackNames )
				callbacks.remove( i )
		}
	}
	foreach ( name in [ "IsManagedBot", "BotManagerEnabledForMode", "GetBotFillTarget", "BotRandomizeLoadouts" ] )
	{
		if ( name in getroottable() )
			delete getroottable()[name]
	}
}

// The game writes no console log; pilotbots.dll's PilotBotsLog appends to r1delta\bin_delta\pilotbots.log.
// A script error stops this file where it happens, so each step logs when it is done.
::PilotBots_Log <- function( text )
{
	printt( "PilotBots: " + text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( text )
}

PilotBots_Log( "autorun start, map " + GetMapName() )
// The lobby never had the bot scripts (its _mapspawn doesn't load the match scripts they rely on).
if ( IsLobby() )
{
	PilotBots_Log( "lobby: bot scripts not loaded" )
	return
}

// Frontier Overhaul's Hologram decoy is an npc_soldier that copies its owner's anti-titan weapon and is set
// up for rockets. When it spots a titan, EnemyChanged_Rocket (mp/_ai_soldiers.nut) tries to hand it that
// weapon, which fails on the decoy: an "Internal Server script error" each time. Decoys are skipped (they
// never shoot anyway). Only applies where that function exists, i.e. with Frontier Overhaul installed.
if ( "EnemyChanged_Rocket" in getroottable() && !( "PilotBots_Orig_EnemyChanged_Rocket" in getroottable() ) )
{
	::PilotBots_Orig_EnemyChanged_Rocket <- EnemyChanged_Rocket
	::EnemyChanged_Rocket <- function( soldier )
	{
		if ( IsValid( soldier ) && "isHologram" in soldier.s )
			return
		return PilotBots_Orig_EnemyChanged_Rocket( soldier )
	}
	PilotBots_Log( "Frontier Overhaul hologram rocket fix installed" )
}

// Frontier Overhaul ships an older _riff_settings.nut without R1Delta's soul check. In modes with eject
// disabled (Titan Brawl), a player with Nuclear Eject or Auto Eject hot-drops, the change-loadout callback
// runs before the player has a titan soul, TakePassive( null ) throws, the hot drop thread dies and the
// player falls in the drop camera forever. Skip that call like R1Delta's own copy does; the
// pilot-becomes-titan callback swaps the passives once the soul exists.
if ( "onChangeLoadoutCallbacks" in level && "RiffSettings_ChangeLoadout" in level.onChangeLoadoutCallbacks )
{
	local callbackInfo = level.onChangeLoadoutCallbacks.RiffSettings_ChangeLoadout
	if ( !( "pilotBotsSoulGuard" in callbackInfo ) )
	{
		local orig = callbackInfo.func
		callbackInfo.func = function( player, loadoutTable, isTitan ) : ( orig )
		{
			if ( isTitan && !IsValid( player.GetTitanSoul() ) )
				return
			return orig.call( this, player, loadoutTable, isTitan )
		}
		callbackInfo.pilotBotsSoulGuard <- true
		PilotBots_Log( "riff settings soul guard installed" )
	}
}

// In Frontier Defense, HandleKillStats (mp/_stats.nut) calls IsSniperSpectre( victim ) for every kill made by a
// player, including a player killed by another player (bot grenades, rockets). Players have no GetSubclass, the
// kill callbacks stop there and nobody respawns. The subclass checks now answer false for anything that is not
// an NPC.
if ( !( "PilotBots_SubclassGuard" in getroottable() ) )
{
	::PilotBots_SubclassGuard <- true
	foreach ( name in [ "IsEMPTitan", "IsNukeTitan", "IsMortarTitan", "IsSuicideSpectre", "IsSniperSpectre", "IsBubbleShieldMinion" ] )
	{
		if ( !( name in getroottable() ) )
			continue
		local orig = getroottable()[name]
		getroottable()[name] <- function( npc ) : ( orig )
		{
			if ( !IsValid( npc ) || !npc.IsNPC() )
				return false
			return orig( npc )
		}
	}
	PilotBots_Log( "subclass kill stats guard installed" )
}

// R1Delta 5.x's FindSpawnPoint (mp/spawn.nut) ends with SurvivalRing_FilterSpawnpoints, which comes from
// mp/_survival_ring.nut, included by R1Delta's own mp/_mapspawn_mp.nut. Older Frontier Overhaul builds ship
// their own _mapspawn_mp.nut without that include: every respawn then throws "the index
// 'SurvivalRing_FilterSpawnpoints' does not exist" and neither bots nor players come back after dying.
// Outside Survival there is no ring and the real function returns the spawn points as they are, so do the same.
if ( !( "SurvivalRing_FilterSpawnpoints" in getroottable() ) )
{
	::SurvivalRing_FilterSpawnpoints <- function( spawnpoints )
	{
		return spawnpoints
	}
	PilotBots_Log( "survival ring spawn filter missing (old mp/_mapspawn_mp.nut, probably an older Frontier Overhaul): pass-through installed" )
}

// Modes without two teams. In Free For All and the modes built on it (Gun Game, Burn Card Escalation, Titan
// Free For All) the players stay on the IMC and the Militia but all of them are enemies; Fireteam and Wingman
// FFA have four and eight teams. Told by the mode's name, once: the game's IsFFABased reads a network variable
// that the mode sets while it starts.
::PilotBots_FFAMode <- false
switch ( GameRules.GetGameMode() )
{
	case "ffa":
	case "gg":
	case "bce":
	case "tffa":
	case "tffa_turbo":
		::PilotBots_FFAMode = true
		break
}
::PilotBots_MultiTeamMode <- ( GameRules.GetGameMode() == "fireteam" || GameRules.GetGameMode() == "wffa" )
	&& ( "GetMultiTeams" in getroottable() ) && ( "PickMultiTeam" in getroottable() )

::PilotBots_IsFFA <- function()
{
	return PilotBots_FFAMode
}

::PilotBots_IsMultiTeam <- function()
{
	return PilotBots_MultiTeamMode
}

// Can these two hurt each other? Used by every bot script instead of comparing teams.
::PilotBots_AreEnemies <- function( entA, entB )
{
	if ( !IsValid( entA ) || !IsValid( entB ) || entA == entB )
		return false
	if ( !PilotBots_IsFFA() )
		return entA.GetTeam() != entB.GetTeam()
	if ( entA.IsPlayer() && entB.IsPlayer() )
		return true
	// Titans, grenades and the like belong to a player.
	if ( "GetEntityOwningPlayer" in getroottable() )
	{
		local ownerA = null
		local ownerB = null
		try
		{
			ownerA = GetEntityOwningPlayer( entA )
			ownerB = GetEntityOwningPlayer( entB )
		}
		catch ( e ) {}
		if ( IsValid( ownerA ) && IsValid( ownerB ) )
			return ownerA != ownerB
	}
	return entA.GetTeam() != entB.GetTeam()
}

try
{
	PilotBots_RemoveOlderBotScripts()
	// (Not "mp/_pilotbots_manager": Frontier Overhaul ships an older copy under that name in its addon
	// folder, and addon files win, so that copy ran instead of ours.)
	IncludeFile( "mp/_pilotbots_botmanager" )
	IncludeFile( "mp/_pilotbots_ai" )
	PilotBots_Log( "bot scripts loaded; BotManagerEnabledForMode global: " + ( "BotManagerEnabledForMode" in getroottable() ) + ", IsManagedBot global: " + ( "IsManagedBot" in getroottable() ) )
	if ( !BotManagerEnabledForMode() )
	{
		PilotBots_Log( "bot manager disabled for this mode" )
		return
	}
	// A map without _base_gametype.nut has none of the functions wrapped below.
	if ( !( "RespawnTitanPilot" in getroottable() ) )
	{
		PilotBots_Log( "no match scripts on this map; wrappers skipped" )
		return
	}
}
catch ( e )
{
	PilotBots_Log( "ERROR loading the bot scripts: " + e )
	return
}

// Learning data (mp/_pilotbots_learning.nut) and the strategist that reads it (mp/_pilotbots_strategist.nut,
// used by captains) or turns it into odds (mp/_pilotbots_tactics.nut, every bot). Their own try, so a problem in them never stops the bots.
try
{
	IncludeFile( "mp/_pilotbots_learning" )
	IncludeFile( "mp/_pilotbots_tactics" )
	IncludeFile( "mp/_pilotbots_strategist" )
}
catch ( e )
{
	PilotBots_Log( "ERROR loading the learning script (bots unaffected): " + e )
}

//---------------------------------------------------------
// Convars the stock scripts check for bots
//---------------------------------------------------------
// bot_kick_on_death (PostDeathThread): managed bots stay in the match and respawn like players.
// bot_randomize_loadout (class_titan/class_wallrun): managed bots roll their loadout once on connect
// (BotRandomizeLoadouts) and keep it. Both are cheat convars, so they are answered here instead of set.
::PilotBots_Orig_GetConVarBool <- GetConVarBool
::PilotBots_Orig_GetConVarInt <- GetConVarInt

::GetConVarBool <- function( name )
{
	if ( name == "bot_kick_on_death" )
		return false
	return PilotBots_Orig_GetConVarBool( name )
}

::GetConVarInt <- function( name )
{
	if ( name == "bot_randomize_loadout" || name == "bot_kick_on_death" )
		return 0
	return PilotBots_Orig_GetConVarInt( name )
}

//---------------------------------------------------------
// Leaving the map
//---------------------------------------------------------
// The engine sizes the server from the next map's playlist before it loads that map. When the server shrinks (Free For
// All 18 players, Pilot Skirmish 16, the private match lobby 12), CGameServer::SetMaxClients calls Host_Disconnect once
// for every client still connected in a slot that goes away. Only bots ever sit up there, but it is the host that gets
// disconnected: the lobby loads without a player and the screen stays on "Initializing world" forever.
// So every bot leaves before the level changes. All of them, whatever their slot: the next map can be smaller than 12.
// (The kicks and the changelevel go through the same command buffer, in this order.)
const PILOTBOTS_LEAVING_TIME = 5.0	// no new bots this long after that (the level normally changes at once)

::PilotBots_LeavingMapUntil <- 0.0

::PilotBots_KickBotsBeforeMapChange <- function( why )
{
	if ( Time() < PilotBots_LeavingMapUntil )
		return
	::PilotBots_LeavingMapUntil = Time() + PILOTBOTS_LEAVING_TIME

	local count = 0
	foreach ( player in GetConnectingAndConnectedPlayerArray() )
	{
		if ( !IsValid( player ) || !player.IsBot() )
			continue
		ServerCommand( "kickid " + player.GetUserId() )
		count++
	}
	PilotBots_Log( "leaving the map (" + why + "): " + count + " bots kicked first" )
}

if ( "GameRules_EndMatch" in getroottable() )
{
	::PilotBots_Orig_GameRules_EndMatch <- GameRules_EndMatch
	::GameRules_EndMatch <- function()
	{
		try { PilotBots_KickBotsBeforeMapChange( "match end" ) }
		catch ( e ) { PilotBots_Log( "ERROR kicking the bots before the map change: " + e ) }
		return PilotBots_Orig_GameRules_EndMatch()
	}
}
else
{
	PilotBots_Log( "GameRules_EndMatch not found: bots stay in through the map change" )
}

if ( "GameRules_ChangeMap" in getroottable() )
{
	::PilotBots_Orig_GameRules_ChangeMap <- GameRules_ChangeMap
	::GameRules_ChangeMap <- function( mapName, mode )
	{
		try { PilotBots_KickBotsBeforeMapChange( "map change" ) }
		catch ( e ) { PilotBots_Log( "ERROR kicking the bots before the map change: " + e ) }
		return PilotBots_Orig_GameRules_ChangeMap( mapName, mode )
	}
}

if ( "GameRules_ChangeCampaignMap" in getroottable() )
{
	::PilotBots_Orig_GameRules_ChangeCampaignMap <- GameRules_ChangeCampaignMap
	::GameRules_ChangeCampaignMap <- function( mapName, playlistName )
	{
		try { PilotBots_KickBotsBeforeMapChange( "campaign map change" ) }
		catch ( e ) { PilotBots_Log( "ERROR kicking the bots before the map change: " + e ) }
		return PilotBots_Orig_GameRules_ChangeCampaignMap( mapName, playlistName )
	}
}
PilotBots_Log( "map change wrappers installed" )

//---------------------------------------------------------
// Spawning
//---------------------------------------------------------
// Bots skip the spawn point search in RespawnTitanPilot, and without a spawn point RespawnPlayer uses
// the map's default spawn, the same for both teams. Pick the spawn a human would get (a bot's first
// spawn, including bots added mid-match, at its team's base; later ones dynamic) and move the bot
// there as it respawns (PilotBots_OnPlayerRespawned).
::PilotBots_Orig_RespawnTitanPilot <- RespawnTitanPilot

::RespawnTitanPilot <- function( player, rematchOrigin = null, retryToken = null, spawnDataIndex = null, request = null )
{
	if ( IsManagedBot( player ) && rematchOrigin == null )
	{
		local spawnPoint = null
		if ( ShouldStartSpawn( player ) || !player.s.respawnCount )
			spawnPoint = FindStartSpawnPoint( player, false )
		if ( !spawnPoint )
			spawnPoint = FindSpawnPoint( player, false )
		// A bot searches once per respawn, so it never waits out the relaxed rules below: with no safe
		// spawn it came back where it died (Box: flung out of the map, killed, back out there, again).
		if ( !spawnPoint )
			spawnPoint = PilotBots_RelaxedSpawnPoint( player, false, spawnDataIndex, true )
		player.s.pilotBotsSpawnPoint <- spawnPoint
		player.s.pilotBotsSpawnTime <- Time()
	}
	return PilotBots_Orig_RespawnTitanPilot( player, rematchOrigin, retryToken, spawnDataIndex, request )
}

// Captains (mp/_pilotbots_botmanager.nut) arrive in a titan, by titanfall like a human spawning as one;
// every other bot spawns as a pilot and calls its titan in (the PilotBot flag).
::PilotBots_Orig_ShouldSpawnAsTitan <- ShouldSpawnAsTitan

::ShouldSpawnAsTitan <- function( player )
{
	if ( IsBotCaptain( player ) )
		return true
	return PilotBots_Orig_ShouldSpawnAsTitan( player )
}

// Spawn points the strict search can't place anyone at. FindSpawnPoint only takes fully safe ones
// (none in sight of an enemy) and RespawnTitanPilot / the titan hot drop retry every 0.1 s until
// one turns up. On a small map full of bots (Box: 14 pilot spawns, all in sight of somebody) none
// ever does, and a human sat on the death screen for the rest of the match, as pilot or as titan.
// (Bots skip the search and never noticed.) After a while of finding nothing the rules loosen:
// first a spawn in sight of enemies, then any free one. A map with no titan spawns at all (Box's
// titan spawns don't carry the mode's gamemode key) drops titans at pilot spawns.
const PILOTBOTS_SPAWN_RELAX_VISIBLE = 2.0	// seconds of failed searches before spawns in enemy sight are fine...
const PILOTBOTS_SPAWN_RELAX_ANY = 5.0		// ...and before any free spawn point is
const PILOTBOTS_SPAWN_RETRY_GAP = 1.0		// a search this long after the last failed one is a new wait

::PilotBots_Orig_FindSpawnPoint <- FindSpawnPoint
::PilotBots_Orig_FindStartSpawnPoint <- FindStartSpawnPoint

// noWait: no waiting, the loosest rule at once (a bot, which does not retry).
::PilotBots_RelaxedSpawnPoint <- function( player, isTitan, spawnDataIndex, noWait = false )
{
	if ( !IsValid( player ) )
		return null
	local spawnpoints = isTitan ? SpawnPoints_GetTitan() : []
	if ( spawnpoints.len() == 0 )
	{
		if ( isTitan )
		{
			if ( !( "pilotBotsNoTitanSpawnLogged" in getroottable() ) )
			{
				::pilotBotsNoTitanSpawnLogged <- true
				PilotBots_Log( "no titan spawn points on " + GetMapName() + ": titans drop at pilot spawns" )
			}
			local pilotSpawn = PilotBots_Orig_FindSpawnPoint( player, false, spawnDataIndex )
			if ( pilotSpawn != null )
				return pilotSpawn
		}
		spawnpoints = SpawnPoints_GetPilot()	// (sorted best first by the search that just failed)
	}

	local now = Time()
	local waited = PILOTBOTS_SPAWN_RELAX_ANY
	if ( !noWait )
	{
		if ( !( "pilotBotsSpawnFailSince" in player.s ) || now - player.s.pilotBotsSpawnFailLast > PILOTBOTS_SPAWN_RETRY_GAP )
			player.s.pilotBotsSpawnFailSince <- now
		player.s.pilotBotsSpawnFailLast <- now
		waited = now - player.s.pilotBotsSpawnFailSince
		if ( waited < PILOTBOTS_SPAWN_RELAX_VISIBLE )
			return null
	}

	local team = player.GetTeam()
	local best = null
	foreach ( spawnpoint in spawnpoints )
	{
		if ( IsSpawnpointValid( spawnpoint, team, true, player ) )
		{
			best = spawnpoint
			break
		}
	}
	if ( best == null && waited >= PILOTBOTS_SPAWN_RELAX_ANY )
	{
		foreach ( spawnpoint in spawnpoints )
		{
			if ( IsValid( spawnpoint ) && !spawnpoint.s.inUse && !spawnpoint.IsOccupied() )
			{
				best = spawnpoint
				break
			}
		}
	}
	if ( best == null )
		return null

	PilotBots_Log( "no safe spawn for " + player.GetPlayerName() + ( noWait ? " (bot)" : format( " after %.1f s", waited ) ) + ( isTitan ? " (titan)" : "" ) + ": using " + best.GetClassname() + " anyway" )
	if ( "pilotBotsSpawnFailSince" in player.s )
		delete player.s.pilotBotsSpawnFailSince
	best.s.lastUsedTime = now
	player.SetLastSpawnPoint( best )
	player.s.pilotBotsRelaxedSpawn <- { point = best, time = now }	// (see IsReservedSpawnpointValid)
	return best
}

// A titan drop checks its spawn point again 0.1 s after opening the drop camera, by the strict rules: a point the
// relaxed ones had just picked was turned down for being in sight of enemies, the camera closed, and the search began
// again, a flash of the screen every 2 s (Titan Free For All with 18 players). Such a point only has to be still free.
const PILOTBOTS_SPAWN_RELAX_KEEP = 1.0		// seconds the pick stands for that check

if ( !( "PilotBots_Orig_IsReservedSpawnpointValid" in getroottable() ) )
	::PilotBots_Orig_IsReservedSpawnpointValid <- IsReservedSpawnpointValid

::IsReservedSpawnpointValid <- function( spawnpoint, team, player = null )
{
	if ( PilotBots_Orig_IsReservedSpawnpointValid( spawnpoint, team, player ) )
		return true
	if ( !IsValid( player ) || !IsValid( spawnpoint ) || !( "pilotBotsRelaxedSpawn" in player.s ) )
		return false
	local pick = player.s.pilotBotsRelaxedSpawn
	return pick.point == spawnpoint && Time() - pick.time < PILOTBOTS_SPAWN_RELAX_KEEP && !spawnpoint.IsOccupied()
}

::FindSpawnPoint <- function( player, isTitan = false, spawnDataIndex = null )
{
	local spawnPoint = PilotBots_Orig_FindSpawnPoint( player, isTitan, spawnDataIndex )
	if ( spawnPoint == null )
		spawnPoint = PilotBots_RelaxedSpawnPoint( player, isTitan, spawnDataIndex )
	return spawnPoint
}

::FindStartSpawnPoint <- function( player, isTitan = false, spawnDataIndex = null )
{
	local spawnPoint = PilotBots_Orig_FindStartSpawnPoint( player, isTitan, spawnDataIndex )
	if ( spawnPoint == null )
		spawnPoint = FindSpawnPoint( player, isTitan, spawnDataIndex )
	return spawnPoint
}

// The connection callback spawns a connecting bot (DecideRespawnPlayer) and then moves it next to
// the first player, which is meant for debug bots. Managed bots are spawned a frame later instead,
// and not at all before Prematch: GameStartSpawnPlayers spawns everyone together then.
// A campaign intro (CinematicIntro, up to Prematch) never spawns a connecting player through here:
// the first call is the intro's own (SpawnPlayerOnGround on Angel City), which reads the spawn
// position right after, so it must spawn now. A frame late, the bot looked like it had walked away
// and lost its intro at once.
::PilotBots_Orig_DecideRespawnPlayer <- DecideRespawnPlayer

::DecideRespawnPlayer <- function( player, rematchOrigin = null )
{
	if ( IsManagedBot( player ) && !( "pilotBotsConnected" in player.s ) && Flag( "CinematicIntro" ) && GetGameState() <= eGameState.Prematch )
		player.s.pilotBotsConnected <- true
	if ( IsManagedBot( player ) && !( "pilotBotsConnected" in player.s ) )
	{
		player.s.pilotBotsConnected <- true
		thread PilotBots_SpawnAfterConnect( player )
		return false
	}
	// Still dissolving (War Games, training: mp/_simulation.nut): a bot respawned before the dissolve ends is
	// killed by it, so it waits.
	if ( IsManagedBot( player ) && "pilotBotsDissolveEnd" in player.s && Time() < player.s.pilotBotsDissolveEnd )
	{
		thread PilotBots_RespawnAfterDissolve( player, rematchOrigin )
		return false
	}
	return PilotBots_Orig_DecideRespawnPlayer( player, rematchOrigin )
}

::PilotBots_RespawnAfterDissolve <- function( player, rematchOrigin )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "Disconnected" )
	local delay = player.s.pilotBotsDissolveEnd - Time()
	if ( "BotTestLog" in getroottable() )
		BotTestLog( player.GetPlayerName() + format( " respawn waits %.1f s for the dissolve", delay ) )
	if ( delay > 0.0 )
		wait delay
	// (A round restart or a wave spawn may have brought it back meanwhile.)
	if ( IsAlive( player ) || player.isSpawning )
		return
	PilotBots_Orig_DecideRespawnPlayer( player, rematchOrigin )
	if ( "BotTestLog" in getroottable() )
		BotTestLog( player.GetPlayerName() + " respawned after the dissolve, alive " + IsAlive( player ) )
}

::PilotBots_SpawnAfterConnect <- function( player )
{
	player.EndSignal( "OnDestroy" )
	wait 0
	if ( GetGameState() < eGameState.Prematch || IsAlive( player ) )
		return
	PilotBots_Orig_DecideRespawnPlayer( player )
}

// Titan hot drops end by moving bots next to the first player (debug bots again). Put managed bots
// back where they landed.
::PilotBots_Orig_PostDropSpawnData <- PostDropSpawnData

::PostDropSpawnData <- function( player, index )
{
	local result = PilotBots_Orig_PostDropSpawnData( player, index )
	if ( IsValid( player ) && IsManagedBot( player ) && IsAlive( player ) )
		thread PilotBots_KeepHotDropSpot( player, player.GetOrigin(), player.GetAngles() )
	return result
}

::PilotBots_KeepHotDropSpot <- function( player, origin, angles )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "OnDeath" )
	wait 0
	player.SetOrigin( origin )
	player.SetAngles( angles )
}

::PilotBots_OnPlayerRespawned <- function( player )
{
	if ( !player.IsBot() )
		return
	player.s.pilotBotsRespawnTime <- Time()	// (see PilotBots_LogSpawnDeath)

	PilotBots_EnsureReplayProxy( player )

	if ( !IsManagedBot( player ) || !( "pilotBotsSpawnTime" in player.s ) || player.s.pilotBotsSpawnTime != Time() )
		return
	local spawnPoint = player.s.pilotBotsSpawnPoint
	if ( !IsValid( spawnPoint ) || player.IsTitan() )
		return
	player.SetOrigin( spawnPoint.GetOrigin() )
	player.SetAngles( spawnPoint.GetAngles() )
}
// Callbacks are keyed by function name (FunctionToString), so they need a named function.
function PilotBots_OnPlayerRespawnedCallback( player )
{
	PilotBots_OnPlayerRespawned( player )
}
AddCallback_OnPlayerRespawned( PilotBots_OnPlayerRespawnedCallback )
PilotBots_Log( "convars and spawn wrappers installed" )

//---------------------------------------------------------
// Frontier Defense (coop)
//---------------------------------------------------------
// Dead players there wait for the next wave dropship, and only board it once they've picked how to
// respawn on the death screen (ClientCommand_RespawnPlayer sets respawnSelectionDone). A bot has no
// screen: it picks "Pilot" for itself (it calls its titan in later), retried until the death cam
// time the game insists on has passed.
::PilotBots_CoopRespawnSelect <- function( player )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "Disconnected" )
	player.EndSignal( "OnRespawned" )
	wait 1.0
	while ( !IsAlive( player ) )
	{
		if ( "respawnSelectionDone" in player.s && player.s.respawnSelectionDone )
			return
		ClientCommand_RespawnPlayer( player, "Pilot" )
		wait 0.5
	}
}

function PilotBots_OnPlayerKilledCoop( player, damageInfo )
{
	if ( IsValid( player ) && IsManagedBot( player ) )
		thread PilotBots_CoopRespawnSelect( player )
}

// Sentry turrets handed out between waves are placed through a client command (the HUD's placement
// hologram). ClientCallback_PlaceSentryTurret is private to _gamemode_coop.nut: found in its file scope.
::PilotBots_CoopScope <- null

::PilotBots_PlaceSentryTurret <- function( player, origin, angles )
{
	local scope = PilotBots_CoopScope
	if ( scope == null )
		return false
	local result = scope.ClientCallback_PlaceSentryTurret.call( scope, player, origin.x, origin.y, origin.z, angles.x, angles.y, angles.z )
	return result == true
}

if ( GameRules.GetGameMode() == COOPERATIVE )
{
	if ( "ClientCommand_RespawnPlayer" in getroottable() )
	{
		AddCallback_OnPlayerKilled( PilotBots_OnPlayerKilledCoop )
		PilotBots_Log( "Frontier Defense: bots pick their respawn for the wave dropships" )
	}
	else
		PilotBots_Log( "Frontier Defense: ClientCommand_RespawnPlayer not found, bots respawn after each wave dropship" )

	if ( "__fileScopes" in getroottable() )
	{
		foreach ( name, scope in __fileScopes )
		{
			if ( scope.rawin( "ClientCallback_PlaceSentryTurret" ) )
			{
				::PilotBots_CoopScope <- scope
				break
			}
		}
	}
	PilotBots_Log( "Frontier Defense: sentry turret placement " + ( PilotBots_CoopScope != null ? "found" : "not found" ) )
}

//---------------------------------------------------------
// Kill replays
//---------------------------------------------------------
// Only for bot killers; the replay of a human killer is the game's own. Each human picks the camera with F4
// (autorun/cl_pilotbots_replay.nut) or in the chat (!cam 1 / 2 / 3; the chat callback doesn't fire on every server):
//   1 = first person through the bot's eyes. See PilotBots_SetReplayClock.
//   2 = the same, with the shots the client can see drawn by autorun/cl_pilotbots_replay.nut (host's own game only).
//   3 = third person: the engine only uses that camera (as for grunts, spectres and auto-titans) when the view
//       entity is not a player, so the bot replays through an invisible proxy riding along with it.
::PilotBots_ReplayCamDefault <- 1

// Through a player's eyes, the engine finds each recorded frame by that player's own clock (saved with every
// frame, so that the replay shows what the killer saw with their ping): killReplay_lagCompensate. A bot has no
// client and its clock stays 0, so the search always ended on the newest frame and the "replay" showed the bot
// live, after the kill. Off, frames are found by the server's clock, which is what a bot plays by. Only switched
// off for a bot's replay; a human killer's replay switches it back on.
::PilotBots_SetReplayClock <- function( killerIsBot )
{
	ServerCommand( "killReplay_lagCompensate " + ( killerIsBot ? 0 : 1 ) )
}

const PB_REPLAY_TRACK_STEP	= 0.2		// seconds between two recorded aims
const PB_REPLAY_TRACK_KEEP	= 80		// recorded aims per bot (16 seconds)


// [ time, pitch, yaw, clip, origin ]
::PilotBots_ReplayTrackThink <- function()
{
	while ( true )
	{
		wait PB_REPLAY_TRACK_STEP
		foreach ( bot in GetPlayerArray() )
		{
			if ( !IsValid( bot ) || !bot.IsBot() || !IsAlive( bot ) )
				continue
			try
			{
				if ( !( "pilotBotsTrack" in bot.s ) )
					bot.s.pilotBotsTrack <- []
				local weapon = bot.GetActiveWeapon()
				local clip = IsValid( weapon ) ? weapon.GetWeaponPrimaryClipCount() : -1
				local angles = bot.EyeAngles()
				bot.s.pilotBotsTrack.append( [ Time(), angles.x, angles.y, clip, bot.GetOrigin() ] )
				if ( bot.s.pilotBotsTrack.len() > PB_REPLAY_TRACK_KEEP )
					bot.s.pilotBotsTrack.remove( 0 )
			}
			catch ( e ) {}
		}
	}
}

thread PilotBots_ReplayTrackThink()

// Logs where the bot really aimed during the replayed seconds. "to victim" is the yaw towards the place the
// victim died.
::PilotBots_LogReplayTrack <- function( bot, victimOrigin, timeOfDeath, beforeTime )
{
	bot.EndSignal( "OnDestroy" )
	wait 3.0
	if ( !( "pilotBotsTrack" in bot.s ) )
		return
	PilotBots_Log( format( "kill replay, server: killer %s, death at %.1f, replay from %.1f", bot.GetPlayerName(), timeOfDeath.tofloat(), ( timeOfDeath - beforeTime ).tofloat() )
		+ ", killReplay_lagCompensate " + PilotBots_Orig_GetConVarInt( "killReplay_lagCompensate" ) )
	local line = ""
	local count = 0
	foreach ( rec in bot.s.pilotBotsTrack )
	{
		if ( rec[0] < timeOfDeath - beforeTime || rec[0] > timeOfDeath + 1.0 )
			continue
		local to = victimOrigin - rec[4]
		line += format( " [%.1f p%.0f y%.0f clip %d at %.0f %.0f %.0f, to victim y%.0f]", rec[0].tofloat(), rec[1].tofloat(), rec[2].tofloat(),
			rec[3].tointeger(), rec[4].x.tofloat(), rec[4].y.tofloat(), rec[4].z.tofloat(), to.GetAngles().y.tofloat() )
		count++
		if ( count % 6 == 0 )
		{
			PilotBots_Log( "kill replay, server:" + line )
			line = ""
		}
	}
	if ( line != "" )
		PilotBots_Log( "kill replay, server:" + line )
}

::PilotBots_ReplayCam <- function( player )
{
	return ( "pilotBotsReplayCam" in player.s ) ? player.s.pilotBotsReplayCam : PilotBots_ReplayCamDefault
}

::PilotBots_Orig_PlayerWatchesKillReplay <- PlayerWatchesKillReplay

::PlayerWatchesKillReplay <- function( player, attacker, attackerViewIndex, timeSinceAttackerSpawned, timeOfDeath, beforeTime, replayTracker, checkMinTime )
{
	local mode = 0
	if ( IsValid( attacker ) && attacker.IsPlayer() && attacker.IsBot() )
	{
		mode = PilotBots_ReplayCam( player )
		if ( mode == 3 )
		{
			local proxy = PilotBots_GetReplayProxy( attacker )
			attackerViewIndex = proxy ? proxy.GetIndexForEntity() : player.GetIndexForEntity()
		}
		else if ( !player.IsBot() )
		{
			PilotBots_SetReplayClock( true )
			thread PilotBots_LogReplayTrack( attacker, player.GetOrigin(), timeOfDeath, beforeTime )
		}
	}
	else if ( !player.IsBot() && IsValid( attacker ) && attacker.IsPlayer() )
		PilotBots_SetReplayClock( false )
	if ( !player.IsBot() && "PilotBotsBannerPost" in getroottable() )
		PilotBotsBannerPost( "replay|" + mode + "|" + player.GetPlayerName() )
	return PilotBots_Orig_PlayerWatchesKillReplay( player, attacker, attackerViewIndex, timeSinceAttackerSpawned, timeOfDeath, beforeTime, replayTracker, checkMinTime )
}

::PilotBots_SetReplayCam <- function( player, mode )
{
	player.s.pilotBotsReplayCam <- mode
	local names = [ "", "1st person", "1st person, drawn shots", "3rd person" ]
	SendHudMessage( player, "Kill replay camera: " + names[ mode ], -1, 0.3, 255, 200, 80, 255, 0.2, 3.0, 0.5 )
	PilotBots_Log( "kill replay camera of " + player.GetPlayerName() + ": " + mode )
}

// F4: third person, first person, first person with drawn shots, and around again.
function PilotBots_ClientCommand_ReplayCam( player, ... )
{
	if ( IsValid( player ) && !player.IsBot() )
		PilotBots_SetReplayCam( player, ( PilotBots_ReplayCam( player ) % 3 ) + 1 )
	return true
}
AddClientCommandCallback( "PilotBotsReplayCam", PilotBots_ClientCommand_ReplayCam )

function PilotBots_OnReplayCamChat( playerIndex, msg, isTeamChat )
{
	local at = msg.find( "!cam" )
	if ( at == null )
		return msg

	local mode = 0
	foreach ( digit in [ 1, 2, 3 ] )
	{
		if ( msg.find( "" + digit, at ) != null )
			mode = digit
	}

	// Entity index, or the client slot (one less).
	local player = null
	foreach ( index in [ playerIndex, playerIndex + 1 ] )
	{
		local ent = GetEntByIndex( index )
		if ( player == null && IsValid( ent ) && ent.IsPlayer() && !ent.IsBot() )
			player = ent
	}
	if ( player == null )
	{
		PilotBots_Log( "kill replay camera: no human at chat index " + playerIndex )
		return msg
	}

	PilotBots_SetReplayCam( player, mode != 0 ? mode : PilotBots_ReplayCam( player ) )
	return ""
}
AddCallback_OnClientChatMsg( PilotBots_OnReplayCamChat )

// Diagnostics from autorun/cl_pilotbots_replay.nut.
function PilotBots_ClientCommand_ReplayReport( player, ... )
{
	if ( !IsValid( player ) || vargc < 1 )
		return true
	// A replay sends about ten lines, one every 0.1 seconds.
	if ( !( "pilotBotsReplayReports" in player.s ) )
		player.s.pilotBotsReplayReports <- 0
	if ( player.s.pilotBotsReplayReports >= 400 )
		return true
	player.s.pilotBotsReplayReports++
	local text = "" + vargv[0]
	PilotBots_Log( "kill replay of " + player.GetPlayerName() + ": " + text.slice( 0, min( text.len(), 400 ).tointeger() ) )
	return true
}
AddClientCommandCallback( "PilotBotsReplayReport", PilotBots_ClientCommand_ReplayReport )

// Kept for the bot's whole connection so the replay history always has it.
::PilotBots_EnsureReplayProxy <- function( bot )
{
	if ( PilotBots_GetReplayProxy( bot ) )
		return

	local proxy = CreateScriptMover( null, bot.GetOrigin(), Vector( 0, bot.GetAngles().y, 0 ) )
	proxy.Hide()
	bot.s.replayProxy <- proxy
	PilotBots_PlaceReplayProxy( bot, proxy )

	thread PilotBots_DestroyReplayProxyOnDisconnect( bot, proxy )
	thread PilotBots_ReplayProxyThink( bot, proxy )
}

// Offset to the bot's right so the replay camera frames the bot on the left of the screen, and forward
// because the camera trails the proxy at a fixed distance, which brings it closer to the bot. A titan is
// about three times as tall.
::PilotBots_PlaceReplayProxy <- function( bot, proxy )
{
	local yaw = bot.GetAngles().y * PI / 180.0
	local right = Vector( sin( yaw ), -cos( yaw ), 0 )
	local forward = Vector( cos( yaw ), sin( yaw ), 0 )
	local offset = bot.IsTitan() ? right * 110 + Vector( 0, 0, 170 ) : right * 60 + forward * 25 + Vector( 0, 0, 48 )
	proxy.ClearParent()
	proxy.SetOrigin( bot.GetOrigin() + offset )
	proxy.SetAngles( Vector( 0, bot.GetAngles().y, 0 ) )
	proxy.SetParent( bot )
}

// A replay shows the past, so the proxy has to be right all the time, not only when somebody dies.
::PilotBots_ReplayProxyThink <- function( bot, proxy )
{
	proxy.EndSignal( "OnDestroy" )
	bot.EndSignal( "OnDestroy" )
	bot.EndSignal( "Disconnected" )

	local wasTitan = bot.IsTitan()
	while ( true )
	{
		wait 0.5
		if ( !IsAlive( bot ) || bot.IsTitan() == wasTitan )
			continue
		wasTitan = bot.IsTitan()
		PilotBots_PlaceReplayProxy( bot, proxy )
	}
}

::PilotBots_GetReplayProxy <- function( bot )
{
	if ( !( "replayProxy" in bot.s ) || !IsValid( bot.s.replayProxy ) )
		return null
	return bot.s.replayProxy
}

::PilotBots_DestroyReplayProxyOnDisconnect <- function( bot, proxy )
{
	proxy.EndSignal( "OnDestroy" )
	bot.EndSignal( "OnDestroy" )

	OnThreadEnd(
		function () : ( proxy )
		{
			if ( IsValid( proxy ) )
				proxy.Destroy()
		}
	)

	bot.WaitSignal( "Disconnected" )
}
PilotBots_Log( "kill replay wrapper installed" )

//---------------------------------------------------------
// Team auto-balance
//---------------------------------------------------------
// With bots on the team, a bot takes the switch instead when it respawns. The bot manager adds and
// kicks bots a moment after a human joins or leaves, so the counts are briefly uneven every time,
// and humans who respawned in that window were thrown back and forth.
::PilotBots_Orig_ShouldAutoBalancePlayer <- ShouldAutoBalancePlayer

::ShouldAutoBalancePlayer <- function( player, manualSwitch, forceSwitch = false )
{
	local result = PilotBots_Orig_ShouldAutoBalancePlayer( player, manualSwitch, forceSwitch )
	if ( result && !manualSwitch && !forceSwitch && !player.IsBot() && PilotBots_TeamHasBot( player.GetTeam() ) )
		return false
	return result
}

::PilotBots_TeamHasBot <- function( team )
{
	foreach ( player in GetPlayerArrayOfTeam( team ) )
	{
		if ( player.IsBot() )
			return true
	}
	return false
}
PilotBots_Log( "auto-balance wrapper installed" )

//---------------------------------------------------------
// Rodeo
//---------------------------------------------------------
// Bot pilots riding a titan hurt it like spectres do: they can't aim at the exact hatch hitbox the way
// a person looks down into it, and every other hit is soaked by the shield / armor. The stock check
// (HitRodeoBrain, internal to _titan_health.nut) compares the hit box with soul.rodeoHitBoxNumber,
// so while the rider bot's own shot is processed that number is set to the shot's hit box.
::PilotBots_RiderBotSoul <- function( titan, damageInfo )
{
	local soul = IsValid( titan ) ? titan.GetTitanSoul() : null
	local attacker = damageInfo.GetAttacker()
	if ( !IsValid( soul ) || !IsValid( attacker ) || !attacker.IsPlayer() || !attacker.IsBot() || soul.GetRiderEnt() != attacker )
		return null
	return soul
}

::PilotBots_Orig_Titan_NPCTookDamage <- Titan_NPCTookDamage
::PilotBots_Orig_Titan_PlayerTookDamage <- Titan_PlayerTookDamage

::Titan_NPCTookDamage <- function( titan, damageInfo )
{
	local soul = PilotBots_RiderBotSoul( titan, damageInfo )
	if ( !soul )
		return PilotBots_Orig_Titan_NPCTookDamage( titan, damageInfo )

	local saved = soul.rodeoHitBoxNumber
	soul.rodeoHitBoxNumber = damageInfo.GetHitBox()
	local result
	try
	{
		result = PilotBots_Orig_Titan_NPCTookDamage( titan, damageInfo )
	}
	catch ( e )
	{
		soul.rodeoHitBoxNumber = saved
		throw e
	}
	soul.rodeoHitBoxNumber = saved
	return result
}

::Titan_PlayerTookDamage <- function( player, damageInfo, attacker, critHit )
{
	local soul = PilotBots_RiderBotSoul( player, damageInfo )
	if ( !soul )
		return PilotBots_Orig_Titan_PlayerTookDamage( player, damageInfo, attacker, critHit )

	local saved = soul.rodeoHitBoxNumber
	soul.rodeoHitBoxNumber = damageInfo.GetHitBox()
	local result
	try
	{
		result = PilotBots_Orig_Titan_PlayerTookDamage( player, damageInfo, attacker, critHit )
	}
	catch ( e )
	{
		soul.rodeoHitBoxNumber = saved
		throw e
	}
	soul.rodeoHitBoxNumber = saved
	return result
}

PilotBots_Log( "rodeo wrappers installed" )

//---------------------------------------------------------
// Riders of bot-driven titans
//---------------------------------------------------------
// A pilot riding a bot's titan (or just off it) got thrown far: the titan dash hull push (native),
// the titan punch's +800 push (TitanAttackHumanSized), the eject throw (ThrowRiderIntoAir, +400 nuclear,
// +1000 deep water). Fixed where the velocity comes from: the bot's dash/melee input is stripped while
// a rider is on or just off, the pushes are undone, and a last per-frame watch clamps what's left.
// Stock titans (humans', NPCs') are untouched.
::PilotBots_DashBits         <- 0x20000000 | 0x20000	// +dodge (titan dash) and IN_SPEED (older _bot_ai's "dodge")
::PilotBots_RiderLockTime    <- 2.0		// after a rider got off: no dash / punch, velocity watched
::PilotBots_RiderLockDist    <- 450.0	// ...while still this close to the titan
::PilotBots_RiderMaxSpeedXY  <- 900.0	// stock jump-off is 350 (630 zapped); stim wallrun hops stay under this
::PilotBots_RiderMaxSpeedZ   <- 700.0	// stock jump-off is 490 up; double jump stays under this
::PilotBots_ClampEjectThrow  <- true	// eject throw off a bot titan: stock 1425..1615 (+380 nuke, +950 water)
::PilotBots_EjectThrowSpeed  <- 900.0	// ~540 units high: clear of the titan's death blast, not off the map
if ( !( "PilotBots_RiderRecs" in getroottable() ) )
	::PilotBots_RiderRecs <- {}		// rider -> { soul, botDriven, offTime, ejectThrow }
::PilotBots_RiderRecs.clear()

::PilotBots_IsBotDrivenTitan <- function( titan )
{
	if ( !IsValid( titan ) || !titan.IsTitan() )
		return false
	if ( titan.IsPlayer() )
		return titan.IsBot()
	// The auto-titan a bot hopped out of / ejected from.
	local soul = titan.GetTitanSoul()
	local boss = IsValid( soul ) ? soul.GetBossPlayer() : null
	return IsValid( boss ) && boss.IsPlayer() && boss.IsBot()
}

// player is this titan's rider, or got off it less than PilotBots_RiderLockTime ago.
::PilotBots_IsRiderOrJustOff <- function( titan, player )
{
	local soul = IsValid( titan ) ? titan.GetTitanSoul() : null
	if ( !IsValid( soul ) || !IsValid( player ) )
		return false
	if ( soul.GetRiderEnt() == player )
		return true
	if ( !( player in PilotBots_RiderRecs ) )
		return false
	local rec = PilotBots_RiderRecs[ player ]
	return rec.soul == soul && rec.offTime != null && Time() - rec.offTime < PilotBots_RiderLockTime
}

// No dash / punch for this titan: a rider on (enemy, or any human), or one just off and still close.
::PilotBots_TitanRiderLocked <- function( titan )
{
	local soul = titan.GetTitanSoul()
	if ( !IsValid( soul ) )
		return false
	local rider = soul.GetRiderEnt()
	if ( IsValid( rider ) && ( PilotBots_AreEnemies( rider, titan ) || ( rider.IsPlayer() && !rider.IsBot() ) ) )
		return true
	local origin = titan.GetOrigin()
	foreach ( player, rec in PilotBots_RiderRecs )
	{
		if ( IsAlive( player ) && PilotBots_IsRiderOrJustOff( titan, player )
			&& Distance( player.GetOrigin(), origin ) < PilotBots_RiderLockDist )
			return true
	}
	return false
}

// Input chokepoint: every BotSetInput / BotPressButtons of every bot script goes through here.
if ( !( "PilotBots_Native_BotSetInput" in getroottable() ) )
{
	::PilotBots_Native_BotSetInput <- BotSetInput
	::PilotBots_Native_BotPressButtons <- BotPressButtons
}

::PilotBots_FilterTitanButtons <- function( bot, buttons )
{
	if ( ( buttons & PilotBots_DashBits ) == 0 || !IsAlive( bot ) || !bot.IsTitan() || !PilotBots_TitanRiderLocked( bot ) )
		return buttons
	return buttons & ~PilotBots_DashBits
}

::BotSetInput <- function( bot, forward, side, pitch, yaw, buttons )
{
	return PilotBots_Native_BotSetInput( bot, forward, side, pitch, yaw, PilotBots_FilterTitanButtons( bot, buttons ) )
}

::BotPressButtons <- function( bot, buttons )
{
	local filtered = PilotBots_FilterTitanButtons( bot, buttons )
	if ( filtered != buttons )
		PilotBots_Log( "rider guard: dash stripped from " + bot.GetPlayerName() )
	if ( filtered != 0 )
		return PilotBots_Native_BotPressButtons( bot, filtered )
}

// Melee: bots melee through this callback from script (UpdateMelee).
if ( !( "PilotBots_Orig_CodeCallback_OnMeleePressed" in getroottable() ) )
	::PilotBots_Orig_CodeCallback_OnMeleePressed <- CodeCallback_OnMeleePressed
::CodeCallback_OnMeleePressed <- function( player )
{
	if ( player.IsBot() && player.IsTitan() && PilotBots_TitanRiderLocked( player ) )
		return
	return PilotBots_Orig_CodeCallback_OnMeleePressed( player )
}

// Private functions, called unqualified inside their own file: patched in the file scope.
::PilotBots_PatchScopes <- function( fnName, required, makeWrapper )
{
	local count = 0
	if ( !( "__fileScopes" in getroottable() ) )
		return 0
	foreach ( scopeName, scope in __fileScopes )
	{
		if ( !scope.rawin( fnName ) )
			continue
		local ok = true
		foreach ( other in required )
		{
			if ( !scope.rawin( other ) )
				ok = false
		}
		if ( !ok )
			continue
		scope[ fnName ] = makeWrapper( scope[ fnName ], scope )
		count++
	}
	return count
}

// Titan Brawl Auto (R1Delta) fills every free slot of both teams with NPC titans and doesn't count bots as
// players: with ours in, each team had its six NPC titans on top of them. Ours take those places instead.
::PilotBots_MakeAutoTitanWrapper <- function( orig, scope )
{
	::PilotBots_AutoTitanScope <- scope
	return function( team, maxPerTeam ) : ( orig, scope )
	{
		local bots = 0
		foreach ( player in GetPlayerArrayOfTeam( team ) )
		{
			if ( IsValid( player ) && player.IsBot() && IsManagedBot( player ) )
				bots++
		}
		return orig.call( scope, team, max( 0, maxPerTeam - bots ) )
	}
}

// Asked for by the bot manager once its bots are in (or out).
::PilotBots_RefreshAutoTitans <- function()
{
	if ( !( "PilotBots_AutoTitanScope" in getroottable() ) || !( "autoTitanData" in level ) )
		return
	local scope = PilotBots_AutoTitanScope
	scope.TitanBrawlAuto_RefreshRoster.call( scope )
}

if ( GameRules.GetGameMode() == "ttdm_auto" )
{
	local patched = PilotBots_PatchScopes( "TitanBrawlAuto_RebalanceTeam", [ "TitanBrawlAuto_RefreshRoster" ], PilotBots_MakeAutoTitanWrapper )
	PilotBots_Log( "Titan Brawl Auto: bots take the NPC titans' places: " + ( patched > 0 ? "installed" : "TitanBrawlAuto_RebalanceTeam not found, bots play next to them" ) )
}

// Free For All modes: the game tells every owned NPC (titans above all) who its enemies are with one ai_relationship entity
// per target, and made all of them again each time a titan got an owner. With 18 players dropping in as titans at once
// (Titan Free For All) that was thousands of entities, and the game closed with "ED_Alloc: no free edicts": the engine
// has 4096 at most and only reuses the place of a removed one a second later. Same relationships here, but each is made once and
// stays until its NPC or its target is gone or changes owner.
::PilotBots_FFARelations <- {}		// npc -> { owner, targets = { target -> { ent, owner } } }

::PilotBots_RemoveFFARelation <- function( relationship )
{
	if ( !IsValid_ThisFrame( relationship ) )
		return
	relationship.Fire( "RevertToDefaultRelationship" )
	relationship.Kill()
}

::PilotBots_UpdateFFARelations <- function()
{
	if ( !IsFFABased() )
		return

	local targets = {}		// everyone an owned NPC can have as a target -> the player it belongs to
	foreach ( player in GetPlayerArray() )
	{
		if ( IsValid( player ) && !player.IsDisconnected() )
			targets[ player ] <- player
	}
	local owners = {}
	foreach ( npc in GetNPCArray() )
	{
		if ( !IsAlive( npc ) )
			continue
		local owner = GetEntityOwningPlayer( npc )
		if ( !IsValid( owner ) || !owner.IsPlayer() || owner.IsDisconnected() )
			continue
		owners[ npc ] <- owner
		targets[ npc ] <- owner
	}

	// What no longer holds
	local goneNpcs = []
	foreach ( npc, rec in PilotBots_FFARelations )
	{
		local npcGone = !( npc in owners ) || owners[ npc ] != rec.owner
		local goneTargets = []
		foreach ( target, relation in rec.targets )
		{
			if ( npcGone || !( target in targets ) || targets[ target ] != relation.owner )
				goneTargets.append( target )
		}
		foreach ( target in goneTargets )
		{
			PilotBots_RemoveFFARelation( rec.targets[ target ].ent )
			delete rec.targets[ target ]
		}
		if ( npcGone )
			goneNpcs.append( npc )
	}
	foreach ( npc in goneNpcs )
		delete PilotBots_FFARelations[ npc ]

	// What is missing
	foreach ( npc, owner in owners )
	{
		if ( !( npc in PilotBots_FFARelations ) )
			PilotBots_FFARelations[ npc ] <- { owner = owner, targets = {} }
		local known = PilotBots_FFARelations[ npc ].targets
		foreach ( target, targetOwner in targets )
		{
			if ( target == npc || ( target in known ) )
				continue
			local relationship = createAiRelationship( npc, target, targetOwner == owner ? "D_LI" : "D_HT", 0, 0 )
			known[ target ] <- { ent = relationship, owner = targetOwner }
		}
	}
}

::PilotBots_MakeFFARelationsWrapper <- function( orig, scope )
{
	return PilotBots_UpdateFFARelations
}

{
	local patched = PilotBots_PatchScopes( "UpdateFFAOwnedNPCRelationships", [ "UpdateFFAAutoTitanRelationships" ], PilotBots_MakeFFARelationsWrapper )
	if ( patched > 0 && ( "UpdateFFAOwnedNPCRelationships" in getroottable() ) )
		::UpdateFFAOwnedNPCRelationships <- PilotBots_UpdateFFARelations
	PilotBots_Log( "FFA relationships made once: " + ( patched > 0 ? "installed" : "UpdateFFAOwnedNPCRelationships not found" ) )
}

::PilotBots_MakeMeleePushWrapper <- function( orig, scope )
{
	return function( titan, traceResult ) : ( orig, scope )
	{
		local hitEnt = traceResult.entity
		local guard = IsServer() && IsValid( hitEnt ) && hitEnt.IsPlayer()
			&& PilotBots_IsBotDrivenTitan( titan ) && PilotBots_IsRiderOrJustOff( titan, hitEnt )
		local vel = guard ? hitEnt.GetVelocity() : null
		local result = orig.call( scope, titan, traceResult )
		if ( guard && IsAlive( hitEnt ) )
		{
			hitEnt.SetVelocity( vel )
			PilotBots_Log( "rider guard: punch push undone on " + hitEnt.GetPlayerName() )
		}
		return result
	}
}

::PilotBots_MakeRiderThrowWrapper <- function( orig, scope )
{
	return function( rider, titanOrigin, titan, ejectAnglesSource, speed, lookDown ) : ( orig, scope )
	{
		local botDriven = PilotBots_IsBotDrivenTitan( titan )
			|| ( rider in PilotBots_RiderRecs && PilotBots_RiderRecs[ rider ].botDriven )
		if ( botDriven && IsValid( rider ) && rider.IsPlayer() )
		{
			if ( rider in PilotBots_RiderRecs )
				PilotBots_RiderRecs[ rider ].ejectThrow = Time()
			if ( PilotBots_ClampEjectThrow && speed > PilotBots_EjectThrowSpeed )
			{
				PilotBots_Log( "rider guard: eject throw of " + rider.GetPlayerName() + " cut from " + speed + " to " + PilotBots_EjectThrowSpeed )
				speed = PilotBots_EjectThrowSpeed
			}
		}
		return orig.call( scope, rider, titanOrigin, titan, ejectAnglesSource, speed, lookDown )
	}
}

if ( !( "PilotBots_RiderScopesPatched" in getroottable() ) )
{
	::PilotBots_RiderScopesPatched <- true
	PilotBots_Log( "rider guard: melee push patched in " + PilotBots_PatchScopes( "TitanAttackHumanSized", [ "TitanAttack" ], PilotBots_MakeMeleePushWrapper ) + " scope(s)" )
	PilotBots_Log( "rider guard: eject throw patched in " + PilotBots_PatchScopes( "ThrowRiderIntoAir", [ "TitanEjectPlayer" ], PilotBots_MakeRiderThrowWrapper ) + " scope(s)" )
}

// Last line of defence (the dash hull push is native, nothing to wrap): whoever got off a bot-driven
// titan in the last PilotBots_RiderLockTime can't go faster than a stock jump-off.
::PilotBots_RiderWatchThink <- function()
{
	local frames = 0
	for ( ;; )
	{
		wait 0
		local now = Time()
		if ( ++frames % 60 == 0 )
		{
			foreach ( player in TableKeysToArray( PilotBots_RiderRecs ) )
			{
				if ( !IsValid( player ) )
					delete PilotBots_RiderRecs[ player ]
			}
		}
		foreach ( player in GetPlayerArray() )
		{
			if ( !IsAlive( player ) || player.IsTitan() )
			{
				if ( player in PilotBots_RiderRecs )
					delete PilotBots_RiderRecs[ player ]
				continue
			}
			local soul = player.GetTitanSoulBeingRodeoed()
			if ( IsValid( soul ) )
			{
				local botDriven = PilotBots_IsBotDrivenTitan( soul.GetTitan() )
				if ( !( player in PilotBots_RiderRecs ) || PilotBots_RiderRecs[ player ].offTime != null )
					PilotBots_RiderRecs[ player ] <- { soul = soul, botDriven = botDriven, offTime = null, ejectThrow = -100.0 }
				else
				{
					PilotBots_RiderRecs[ player ].soul = soul
					PilotBots_RiderRecs[ player ].botDriven = botDriven
				}
				continue
			}
			if ( !( player in PilotBots_RiderRecs ) )
				continue
			local rec = PilotBots_RiderRecs[ player ]
			if ( rec.offTime == null )
				rec.offTime = now
			if ( now - rec.offTime > PilotBots_RiderLockTime )
			{
				delete PilotBots_RiderRecs[ player ]
				continue
			}
			// (The eject throw has its own cap above.)
			if ( !rec.botDriven || IsValid( player.GetParent() ) || now - rec.ejectThrow < PilotBots_RiderLockTime )
				continue
			local vel = player.GetVelocity()
			local xy = sqrt( vel.x * vel.x + vel.y * vel.y )
			if ( xy <= PilotBots_RiderMaxSpeedXY && vel.z <= PilotBots_RiderMaxSpeedZ )
				continue
			local scale = xy > PilotBots_RiderMaxSpeedXY ? PilotBots_RiderMaxSpeedXY / xy : 1.0
			player.SetVelocity( Vector( vel.x * scale, vel.y * scale, min( vel.z, PilotBots_RiderMaxSpeedZ ) ) )
			PilotBots_Log( "rider guard: launch clamped on " + player.GetPlayerName()
				+ format( " vel %.0f %.0f %.0f at t+%.2f", vel.x, vel.y, vel.z, now - rec.offTime ) )
		}
	}
}
thread PilotBots_RiderWatchThink()
PilotBots_Log( "rider guard installed" )

//---------------------------------------------------------
// Capture Point
//---------------------------------------------------------
// The engine never puts a bot (fake client) in a trigger's touch list, so the hardpoint triggers'
// OnStartTouch / OnEndTouch never fire for bots and their counts leave them out: a bot standing on a
// point didn't capture it. (Export's submerged trigger_hurt was the same, see mp_switchback.nut.)
// Bots are checked against each trigger's box here and go through _hardpoints.nut's own enter / leave,
// and its count adds the bots it listed. Those functions are internal to _hardpoints.nut (IncludeFile),
// reached through its file scope.
::PilotBots_HardpointScope <- null

::PilotBots_FindHardpointScope <- function()
{
	if ( !( "__fileScopes" in getroottable() ) )
		return null
	foreach ( name, scope in __fileScopes )
	{
		if ( scope.rawin( "HardpointOnStartTouch" ) && scope.rawin( "HardpointOnEndTouch" ) && scope.rawin( "UpdateHardpointCount" ) )
			return scope
	}
	return null
}

::PilotBots_UpdateHardpointCount <- function( point )
{
	local scope = PilotBots_HardpointScope
	PilotBots_Orig_UpdateHardpointCount.call( scope, point )
	if ( !IsValid( point ) || !( "teamPlayersTouching" in point.s ) )
		return

	local touchingEnts = point.s.trigger.GetTouchingEntities()
	foreach ( team in [ TEAM_IMC, TEAM_MILITIA ] )
	{
		local players = point.GetHardpointPlayerCount( team )
		local titans = point.GetHardpointPlayerTitanCount( team )
		foreach ( player, time in point.s.teamPlayersTouching[ team ] )
		{
			if ( !IsValid( player ) || !IsAlive( player ) || ArrayContains( touchingEnts, player ) )
				continue
			if ( !player.IsBot() )
				continue
			players++
			if ( player.IsTitan() )
				titans++
		}
		point.SetHardpointPlayerCount( team, players )
		point.SetHardpointPlayerTitanCount( team, titans )
	}
}

// Box, MIA and Nest2 make their capture triggers in the map's .ent file with no brush: the trigger has
// no shape and the box test above never saw a bot inside. For bots those count as a cylinder around
// the trigger instead.
const PILOTBOTS_CP_BRUSHLESS_RADIUS = 256.0
const PILOTBOTS_CP_BRUSHLESS_BELOW = 64.0
const PILOTBOTS_CP_BRUSHLESS_ABOVE = 256.0

::PilotBots_IsBrushlessTrigger <- function( trigger )
{
	if ( !( "pilotBotsBrushless" in trigger.s ) )
	{
		local size = trigger.GetBoundingMaxs() - trigger.GetBoundingMins()
		trigger.s.pilotBotsBrushless <- size.x < 2.0 || size.y < 2.0 || size.z < 2.0
		PilotBots_Log( "capture point: " + trigger.GetName() + format( " size %.0f x %.0f x %.0f", size.x, size.y, size.z )
			+ ( trigger.s.pilotBotsBrushless ? ", no brush: a " + PILOTBOTS_CP_BRUSHLESS_RADIUS + " u radius for bots" : "" ) )
	}
	return trigger.s.pilotBotsBrushless
}

::PilotBots_IsInsideHardpointTrigger <- function( trigger, player )
{
	if ( PilotBots_IsBrushlessTrigger( trigger ) )
	{
		local offset = player.GetOrigin() - trigger.GetOrigin()
		return offset.x * offset.x + offset.y * offset.y < PILOTBOTS_CP_BRUSHLESS_RADIUS * PILOTBOTS_CP_BRUSHLESS_RADIUS
			&& offset.z > -PILOTBOTS_CP_BRUSHLESS_BELOW && offset.z < PILOTBOTS_CP_BRUSHLESS_ABOVE
	}
	local triggerOrg = trigger.GetOrigin()
	local mins = triggerOrg + trigger.GetBoundingMins()
	local maxs = triggerOrg + trigger.GetBoundingMaxs()
	local org = player.GetOrigin() + Vector( 0, 0, 16 )
	return org.x >= mins.x && org.x <= maxs.x && org.y >= mins.y && org.y <= maxs.y && org.z >= mins.z && org.z <= maxs.z
}

::PilotBots_HardpointBotTouchThink <- function()
{
	local scope = PilotBots_HardpointScope
	for ( ;; )
	{
		wait 0.2

		if ( !( "hardpoints" in level ) )
			continue
		foreach ( hardpoint in level.hardpoints )
		{
			if ( !IsValid( hardpoint ) || !( "trigger" in hardpoint.s ) || !IsValid( hardpoint.s.trigger ) || !( "teamPlayersTouching" in hardpoint.s ) )
				continue
			local trigger = hardpoint.s.trigger

			// A bot that left the server never gets its leave.
			local gone = false
			foreach ( team in [ TEAM_IMC, TEAM_MILITIA ] )
			{
				local touching = hardpoint.s.teamPlayersTouching[ team ]
				foreach ( player in TableKeysToArray( touching ) )
				{
					if ( !IsValid( player ) )
					{
						delete touching[ player ]
						gone = true
					}
				}
			}
			if ( gone )
				PilotBots_UpdateHardpointCount.call( scope, hardpoint )

			foreach ( player in GetPlayerArray() )
			{
				if ( !player.IsBot() )
					continue
				local team = player.GetTeam()
				if ( team != TEAM_IMC && team != TEAM_MILITIA )
					continue

				local inside = IsAlive( player ) && PilotBots_IsInsideHardpointTrigger( trigger, player )
				local listed = player in hardpoint.s.teamPlayersTouching[ team ]
				try
				{
					if ( inside && !listed )
						scope.HardpointOnStartTouch( trigger, player, null, null )
					else if ( !inside && listed )
						scope.HardpointOnEndTouch( trigger, player, null, null )
				}
				catch ( e )
				{
					PilotBots_Log( "ERROR hardpoint touch for " + player.GetPlayerName() + ": " + e )
				}
			}
		}
	}
}

PilotBots_HardpointScope = PilotBots_FindHardpointScope()
if ( PilotBots_HardpointScope == null )
{
	PilotBots_Log( "capture point: _hardpoints.nut scope not found; bots can't capture" )
}
else
{
	::PilotBots_Orig_UpdateHardpointCount <- PilotBots_HardpointScope.UpdateHardpointCount
	PilotBots_HardpointScope.UpdateHardpointCount = PilotBots_UpdateHardpointCount
	if ( "UpdateHardpointCount" in getroottable() )
		::UpdateHardpointCount <- function( point ) { PilotBots_UpdateHardpointCount.call( PilotBots_HardpointScope, point ) }
	thread PilotBots_HardpointBotTouchThink()
	PilotBots_Log( "capture point: bot touch installed" )
}

//---------------------------------------------------------
// Death pits
//---------------------------------------------------------
// The pits' trigger_hurt never touches a bot (see Capture Point above), and its damage per hit
// barely scratches a titan, so bots and titans that fell in (Outpost 207's shaft) lived on down
// there. Titans touching a lethal trigger, and bots inside one's box for a moment while below the
// lowest node of the AI graph, die the way a pilot would. (The box alone isn't enough: on Outpost
// 207 it takes in the ground around the shaft, and bots died all over the map. The graph has no
// nodes down a pit, the same rule IsVoidAt in _pilotbots_ai.nut goes by.) (War Games has the same for titans in mp_wargames.nut; the dead are skipped, so
// nothing is killed twice.)
::PilotBots_PitLethalDamage <- 100		// a trigger_hurt doing at least this per hit (or a fall / splat one) is a death pit
::PilotBots_PitCheckInterval <- 0.25
::PilotBots_PitBotDelay <- 0.5			// a bot is killed after this long in the box (not for cutting through a corner of it)...
::PilotBots_PitBelowGraph <- 128.0		// ...and only this far below the lowest graph node (BOT_VOID_MARGIN)

::PilotBots_PitDamageSource <- function( source )
{
	switch ( source )
	{
		case "splat":
			return eDamageSourceId.splat
		case "burn":
			return eDamageSourceId.burn
		case "submerged":
			return eDamageSourceId.submerged
	}
	return eDamageSourceId.fall
}

::PilotBots_PitThink <- function()
{
	wait 1.0	// every entity of the map has spawned

	local pits = []
	foreach ( trigger in GetEntArrayByClass_Expensive( "trigger_hurt" ) )
	{
		local damage = 0.0
		local source = ""
		try
		{
			if ( trigger.HasKey( "damage" ) )
				damage = trigger.GetValueForKey( "damage" ).tofloat()
			if ( trigger.HasKey( "damageSourceName" ) )
				source = trigger.GetValueForKey( "damageSourceName" )
		}
		catch ( e ) {}
		if ( damage >= PilotBots_PitLethalDamage || source == "fall" || source == "splat" )
		{
			pits.append( { trigger = trigger, damageSourceId = PilotBots_PitDamageSource( source ) } )
			local org = trigger.GetOrigin()
			local mins = org + trigger.GetBoundingMins()
			local maxs = org + trigger.GetBoundingMaxs()
			PilotBots_Log( "death pit: trigger_hurt damage " + damage + " source " + source
				+ format( ", box %.0f %.0f %.0f to %.0f %.0f %.0f", mins.x, mins.y, mins.z, maxs.x, maxs.y, maxs.z ) )
		}
	}
	if ( pits.len() == 0 )
		return

	// Lowest node of the AI graph; no graph, no bot check (titans still are).
	local floorZ = null
	if ( "NavGetNodeCount" in getroottable() )
	{
		local count = NavGetNodeCount()
		for ( local i = 0; i < count; i++ )
		{
			local z = NavGetNodePosition( i )[2]
			if ( floorZ == null || z < floorZ )
				floorZ = z
		}
	}
	local botMaxZ = floorZ != null ? floorZ - PilotBots_PitBelowGraph : null
	PilotBots_Log( "death pit: bots die below z " + ( botMaxZ != null ? format( "%.0f", botMaxZ ) : "(no graph, bots not checked)" ) )

	local botInsideSince = {}
	for ( ;; )
	{
		wait PilotBots_PitCheckInterval

		local victims = GetNPCArrayEx( "npc_titan", -1, Vector( 0, 0, 0 ), -1 )	// (every team)
		foreach ( player in GetPlayerArray() )
		{
			if ( player.IsBot() || player.IsTitan() )
				victims.append( player )
		}

		local now = Time()
		foreach ( ent in victims )
		{
			local hit = null
			local isBot = ent.IsPlayer() && ent.IsBot()
			if ( isBot && ( botMaxZ == null || ent.GetOrigin().z > botMaxZ ) )
			{
				if ( ent in botInsideSince )
					delete botInsideSince[ ent ]
				continue
			}
			if ( IsAlive( ent ) )
			{
				foreach ( pit in pits )
				{
					if ( !IsValid( pit.trigger ) )
						continue
					if ( isBot ? PilotBots_IsInsideHardpointTrigger( pit.trigger, ent ) : pit.trigger.IsTouching( ent ) )
					{
						hit = pit
						break
					}
				}
			}
			if ( hit == null )
			{
				if ( ent in botInsideSince )
					delete botInsideSince[ ent ]
				continue
			}
			if ( isBot )
			{
				if ( !( ent in botInsideSince ) )
					botInsideSince[ ent ] <- now
				if ( now - botInsideSince[ ent ] < PilotBots_PitBotDelay )
					continue
				delete botInsideSince[ ent ]
			}
			local org = ent.GetOrigin()
			PilotBots_Log( "death pit: " + ( ent.IsPlayer() ? ent.GetPlayerName() : ent.GetClassname() )
				+ ( ent.IsTitan() ? " (titan)" : "" ) + " fell in at " + format( "%.0f %.0f %.0f", org.x, org.y, org.z ) )
			ent.TakeDamage( ent.GetMaxHealth() + 10000, hit.trigger, hit.trigger, { forceKill = true, damageSourceId = hit.damageSourceId } )
		}

		foreach ( ent in TableKeysToArray( botInsideSince ) )
		{
			if ( !IsValid( ent ) )
				delete botInsideSince[ ent ]
		}
	}
}
thread PilotBots_PitThink()
PilotBots_Log( "death pit watch installed" )

//---------------------------------------------------------
// Campaign intro deaths
//---------------------------------------------------------
// Bots died in Demeter's intro drop pods; the cause is logged so it can be found.
::PilotBots_LogIntroDeath <- function( player, damageInfo )
{
	if ( !player.IsBot() || !GetCinematicMode() )
		return
	local flagged = ( player.GetCinematicEventFlags() & CE_FLAG_INTRO ) != 0
	local slot = "cinematicSlot" in player.s && player.s.cinematicSlot != null
	local early = GetGameState() <= eGameState.Prematch || ( level.nv.gameStartTime != null && Time() - level.nv.gameStartTime < 60.0 )
	if ( !flagged && !slot && !early )
		return
	local attacker = damageInfo.GetAttacker()
	local inflictor = damageInfo.GetInflictor()
	local org = player.GetOrigin()
	PilotBots_Log( "intro death: " + player.GetPlayerName() + " state " + GetGameState()
		+ " source " + damageInfo.GetDamageSourceIdentifier()
		+ " attacker " + ( IsValid( attacker ) ? attacker.GetClassname() : "none" )
		+ " inflictor " + ( IsValid( inflictor ) ? inflictor.GetClassname() : "none" )
		+ " flag " + flagged + " slot " + slot + " parent " + IsValid( player.GetParent() )
		+ " at " + format( "%.0f %.0f %.0f", org.x, org.y, org.z ) )
}
function PilotBots_IntroDeathCallback( player, damageInfo )
{
	PilotBots_LogIntroDeath( player, damageInfo )
}
AddCallback_OnPlayerKilled( PilotBots_IntroDeathCallback )

// Bots dying right after a respawn (Titan Brawl titans "crushed" as they landed): what killed them.
::PilotBots_LogSpawnDeath <- function( player, damageInfo )
{
	if ( !player.IsBot() || !( "pilotBotsRespawnTime" in player.s ) )
		return
	local alive = Time() - player.s.pilotBotsRespawnTime
	local source = damageInfo.GetDamageSourceIdentifier()
	local crushed = source == eDamageSourceId.crushed || source == eDamageSourceId.titan_fall
	if ( alive > 8.0 && !crushed )
		return
	local attacker = damageInfo.GetAttacker()
	local inflictor = damageInfo.GetInflictor()
	local org = player.GetOrigin()
	PilotBots_Log( "spawn death: " + player.GetPlayerName() + format( " %.1f s after respawn", alive )
		+ " titan " + player.IsTitan() + " source " + source
		+ ( source == eDamageSourceId.crushed ? " (crushed)" : ( source == eDamageSourceId.titan_fall ? " (titan_fall)" : "" ) )
		+ " damage " + damageInfo.GetDamage()
		+ " attacker " + ( IsValid( attacker ) ? attacker.GetClassname() + ( attacker.IsPlayer() ? " " + attacker.GetPlayerName() : "" ) : "none" )
		+ " inflictor " + ( IsValid( inflictor ) ? inflictor.GetClassname() : "none" )
		+ " parent " + ( IsValid( player.GetParent() ) ? player.GetParent().GetClassname() : "none" )
		+ " state " + GetGameState()
		+ " at " + format( "%.0f %.0f %.0f", org.x, org.y, org.z ) )
}
function PilotBots_SpawnDeathCallback( player, damageInfo )
{
	PilotBots_LogSpawnDeath( player, damageInfo )
}
AddCallback_OnPlayerKilled( PilotBots_SpawnDeathCallback )

PilotBots_Log( "campaign intro death log installed" )

//---------------------------------------------------------
// Frontier Overhaul: titan executions outside Attrition
//---------------------------------------------------------
// FO's _score.nut (AwardPilotTermination) calls Attrition_AwardPilotTermination in every mode, but
// only Attrition loads mp/attrition.nut, which defines it: a script error on each piloted titan
// executed. Outside Attrition there are no attrition points to give, so an empty stand-in.
if ( !( "Attrition_AwardPilotTermination" in getroottable() ) )
{
	::Attrition_AwardPilotTermination <- function( attacker, titan, isCaptain = false ) {}
	PilotBots_Log( "attrition award stand-in installed" )
}

//---------------------------------------------------------
// Free For All: holograms and blocked damage
//---------------------------------------------------------
// Frontier Overhaul's Hologram is an invulnerable npc_soldier with its pilot's name and team, but no owner. In
// Free For All the players are still on the IMC or the Militia, and something without an owner goes by its
// team: the hologram of an enemy who happened to be on the human's team showed up as a friendly pilot (blue name)
// that couldn't be hurt. It now belongs to its pilot, and is on the team the humans aren't on when there is one.
::PilotBots_OnHologramSpawned <- function( npc )
{
	if ( !IsValid( npc ) || !( "isHologram" in npc.s ) )
		return
	// (Its squad is "hologram_<entity index of the pilot>"; an NPC pilot's has no player to find.)
	local squad = npc.kv.squadname
	local owner = null
	foreach ( player in GetPlayerArray() )
	{
		if ( squad == "hologram_" + player.GetEntIndex() )
			owner = player
	}
	if ( owner == null )
		return
	npc.SetBossPlayer( owner )

	if ( !owner.IsBot() )
		return
	local team = npc.GetTeam()
	local other = GetOtherTeam( team )
	local humansHere = 0
	local humansThere = 0
	foreach ( player in GetPlayerArray() )
	{
		if ( player.IsBot() )
			continue
		if ( player.GetTeam() == team )
			humansHere++
		else if ( player.GetTeam() == other )
			humansThere++
	}
	if ( humansHere > 0 && humansThere == 0 )
		npc.SetTeam( other )
	if ( !( "pilotBotsHologramLogged" in level ) )
	{
		level.pilotBotsHologramLogged <- true
		PilotBots_Log( "FFA hologram: first one, " + owner.GetPlayerName() + "'s, team " + team + " -> " + npc.GetTeam()
			+ ", owner found " + ( GetEntityOwningPlayer( npc ) == owner ) )
	}
}

function PilotBots_HologramSpawnCallback( npc )
{
	try { PilotBots_OnHologramSpawned( npc ) }
	catch ( e ) { PilotBots_Log( "FFA hologram failed: " + e ) }
}

// A human's shots at a bot doing nothing: why, at most once every few seconds.
::PilotBots_LogBlockedDamage <- function( ent, damageInfo )
{
	local attacker = damageInfo.GetAttacker()
	if ( !IsValid( attacker ) || !attacker.IsPlayer() || attacker.IsBot() || !IsValid( ent ) || !ent.IsPlayer() || !ent.IsBot() || !IsAlive( ent ) )
		return
	if ( ( "pilotBotsBlockedLog" in ent.s ) && Time() - ent.s.pilotBotsBlockedLog < 3.0 )
		return
	ent.s.pilotBotsBlockedLog <- Time()
	local parentEnt = ent.GetParent()
	PilotBots_Log( "blocked damage: " + attacker.GetPlayerName() + " -> " + ent.GetPlayerName() + ( ent.IsTitan() ? " (titan)" : " (pilot)" )
		+ ", invulnerable " + ent.IsInvulnerable() + ", friendly " + ShouldPreventFriendlyFire( ent, attacker )
		+ ", ffa " + IsFFABased() + ", teams " + attacker.GetTeam() + "/" + ent.GetTeam()
		+ ", busy " + ent.ContextAction_IsActive() + ", parent " + ( IsValid( parentEnt ) ? parentEnt.GetClassname() : "none" )
		+ ", state " + GetGameState() )
}

// The game hides names and the friend / foe crosshair color of the players in Free For All (mp/_free_for_all.nut),
// but not of what they own. A titan its bot got out of (after a rodeo, say) is an NPC titan: with the bot on the
// human's team it turned blue. Same treatment for the bots' titans and holograms. (A human's own stay as they are.)
::PilotBots_HideFFATeamColors <- function()
{
	local npcs = GetNPCArrayEx( "npc_titan", -1, Vector( 0, 0, 0 ), -1 )
	foreach ( player in GetPlayerArray() )
	{
		if ( player.IsBot() && ( "hologram" in player.s ) && IsValid( player.s.hologram ) )
			npcs.append( player.s.hologram )
	}
	foreach ( npc in npcs )
	{
		if ( !IsValid( npc ) || ( "pilotBotsColorsHidden" in npc.s ) )
			continue
		local owner = GetEntityOwningPlayer( npc )
		if ( !IsValid( owner ) || !owner.IsBot() )
			continue
		npc.s.pilotBotsColorsHidden <- true
		npc.SetNameVisibleToFriendly( false )
		npc.SetNameVisibleToEnemy( false )
		SetCrosshairTeamColoringDisabled( npc, true )
	}
}

::PilotBots_FFAColorsThink <- function()
{
	local failed = false
	while ( !failed )
	{
		wait 0.25
		try { PilotBots_HideFFATeamColors() }
		catch ( e )
		{
			failed = true
			PilotBots_Log( "FFA team colors failed: " + e )
		}
	}
}

// A human getting off a titan: whose it is and on which team, then and a few seconds later.
::PilotBots_DescribeRiddenTitan <- function( player, soul, bot, when )
{
	local titan = IsValid( soul ) ? soul.GetTitan() : null
	local text = "FFA rodeo by " + player.GetPlayerName() + " (team " + player.GetTeam() + "), " + when + ": titan "
	if ( IsValid( titan ) )
		text += ( titan.IsPlayer() ? titan.GetPlayerName() : titan.GetClassname() ) + " team " + titan.GetTeam()
			+ ", friendly " + ShouldPreventFriendlyFire( titan, player )
	else
		text += "gone"
	if ( IsValid( bot ) )
		text += "; its pilot " + bot.GetPlayerName() + " team " + bot.GetTeam() + ", on foot " + ( !bot.IsTitan() )
			+ ", friendly " + ShouldPreventFriendlyFire( bot, player ) + ", invulnerable " + bot.IsInvulnerable()
			+ ", hologram " + ( ( "hologram" in bot.s ) && IsValid( bot.s.hologram ) )
	PilotBots_Log( text )
}

::PilotBots_LogRodeoEnd <- function( player, soul, bot )
{
	player.EndSignal( "OnDestroy" )
	try { PilotBots_DescribeRiddenTitan( player, soul, bot, "getting off" ) }
	catch ( e ) { PilotBots_Log( "FFA rodeo log failed: " + e ) }
	wait 4.0
	try { PilotBots_DescribeRiddenTitan( player, soul, bot, "4 s later" ) }
	catch ( e2 ) {}
}

function PilotBots_RodeoEndedCallback( player )
{
	if ( !IsValid( player ) || player.IsBot() )
		return
	local soul = player.GetTitanSoulBeingRodeoed()
	if ( !IsValid( soul ) )
		return
	local titan = soul.GetTitan()
	thread PilotBots_LogRodeoEnd( player, soul, IsValid( titan ) ? GetEntityOwningPlayer( titan ) : null )
}

if ( PilotBots_IsFFA() )
{
	AddSpawnCallback( "npc_soldier", PilotBots_HologramSpawnCallback )
	thread PilotBots_FFAColorsThink()
	if ( "AddCallback_OnRodeoEnded" in getroottable() )
		AddCallback_OnRodeoEnded( PilotBots_RodeoEndedCallback )

	if ( "ScriptCallback_ShouldEntTakeDamage" in getroottable() )
	{
		::PilotBots_Orig_ShouldEntTakeDamage <- ScriptCallback_ShouldEntTakeDamage
		::ScriptCallback_ShouldEntTakeDamage <- function( ent, damageInfo )
		{
			local result = PilotBots_Orig_ShouldEntTakeDamage( ent, damageInfo )
			if ( !result )
			{
				try { PilotBots_LogBlockedDamage( ent, damageInfo ) }
				catch ( e ) {}
			}
			return result
		}
	}
	PilotBots_Log( "FFA holograms, team colors and blocked damage log installed" )
}

//---------------------------------------------------------
// Gun Game next to Frontier Overhaul
//---------------------------------------------------------
// R1Delta's Gun Game (mp/_gamemode_gun_game.nut) hands out two weapons that FO changed:
//   Throwing Knife (always the last level): an offhand weapon in FO. GiveWeapon refuses it after everything was
//     taken away, so the player was left with empty hands (no melee either) on every spawn from then on. It goes
//     in the ordnance slot instead, with an unloaded pistol in hand: the melee needs a weapon out. The mode only
//     scores kills made with the level's weapon in hand, so the winning kill is counted here.
//   Archer: given with the mod "guided_missile", which FO's script no longer knows (its own is
//     "guided_missile_0"): the launcher went back to needing a lock and didn't fire at pilots.
// Nothing changes without FO.
const PILOTBOTS_GG_KNIFE = "mp_weapon_throwing_knife"
const PILOTBOTS_GG_HAND_WEAPON = "mp_weapon_semipistol"

::PilotBots_GuidedMod <- null

// The name of the Archer's guided missile mod in the weapon files being used.
::PilotBots_GuidedMissileMod <- function()
{
	if ( PilotBots_GuidedMod == null )
	{
		::PilotBots_GuidedMod = "guided_missile"
		try
		{
			if ( SubitemDefined( "mp_weapon_rocket_launcher", "guided_missile_0" ) )
				::PilotBots_GuidedMod = "guided_missile_0"
		}
		catch ( e ) {}
	}
	return PilotBots_GuidedMod
}

::PilotBots_GunGameKnifeIsOffhand <- false

// At the knife level, with a knife that can't be held?
::PilotBots_GunGameAtOffhandKnife <- function( player )
{
	if ( !PilotBots_GunGameKnifeIsOffhand || !( "gunGameWeapons" in level ) )
		return false
	local score = player.GetAssaultScore()
	return score >= 0 && score < level.gunGameWeapons.len() && level.gunGameWeapons[ score ] == PILOTBOTS_GG_KNIFE
}

::PilotBots_GunGameGiveKnife <- function( player )
{
	local amped = "ampedGunGame" in level && level.ampedGunGame
	TakeAllWeapons( player )
	// The hand weapon first: whatever fails after it, the hands aren't empty.
	player.GiveWeapon( PILOTBOTS_GG_HAND_WEAPON )
	foreach ( weapon in player.GetMainWeapons() )
	{
		weapon.SetWeaponPrimaryClipCount( 0 )
		weapon.SetWeaponPrimaryAmmoCount( 0 )
	}
	if ( amped )
	{
		player.Signal( "SonarDeactivate" )
		player.GiveOffhandWeapon( "mp_ability_heal", 1, [ "bc_super_stim" ] )
		player.GiveOffhandWeapon( PILOTBOTS_GG_KNIFE, 0, [ "burn_mod_throwing_knife" ] )
	}
	else
	{
		player.GiveOffhandWeapon( "mp_ability_heal", 1 )
		player.GiveOffhandWeapon( PILOTBOTS_GG_KNIFE, 0 )
	}
}

// (orig waits, so it is called directly: a wait can't go through .call.)
::PilotBots_MakeGunGameGiveWrapper <- function( orig, scope )
{
	return function( player ) : ( orig )
	{
		if ( !PilotBots_GunGameAtOffhandKnife( player ) )
			return orig( player )
		wait 0.1
		if ( !IsValid( player ) || !IsAlive( player ) )
			return
		if ( !PilotBots_GunGameAtOffhandKnife( player ) )
			return orig( player )
		try
		{
			PilotBots_GunGameGiveKnife( player )
			PilotBots_Log( "Gun Game: knife level, " + player.GetPlayerName() + " has the knife in the ordnance slot" )
		}
		catch ( e )
		{
			PilotBots_Log( "Gun Game: giving " + player.GetPlayerName() + " the knife failed: " + e )
		}
	}
}

::PilotBots_MakeGunGameAttachmentWrapper <- function( orig, scope )
{
	return function( weapon ) : ( orig )
	{
		local attachment = orig( weapon )
		if ( weapon != "mp_weapon_rocket_launcher" )
			return attachment
		if ( type( attachment ) != "array" )
			return attachment == "guided_missile" ? PilotBots_GuidedMissileMod() : attachment
		local mods = []
		foreach ( mod in attachment )
			mods.append( mod == "guided_missile" ? PilotBots_GuidedMissileMod() : mod )
		return mods
	}
}

// A kill with the knife (or by melee, as with any level's weapon in hand) at the knife level wins the match.
function PilotBots_GunGameKnifeKill( victim, attacker, damageInfo )
{
	if ( GetGameState() >= eGameState.WinnerDetermined )
		return
	if ( !IsValid( victim ) || !victim.IsPlayer() || !IsValid( attacker ) || !attacker.IsPlayer() || victim == attacker )
		return
	if ( !PilotBots_GunGameAtOffhandKnife( attacker ) )
		return
	local source = damageInfo.GetDamageSourceIdentifier()
	if ( source != eDamageSourceId.mp_weapon_throwing_knife && source != eDamageSourceId.human_melee && source != eDamageSourceId.human_execution )
		return
	PilotBots_Log( "Gun Game: " + attacker.GetPlayerName() + " wins with the knife level's kill (source " + source + ")" )
	attacker.SetAssaultScore( GetScoreLimit_FromPlaylist() )
}

// Where the mode's functions live: the scope it registered its callback from, the root table or a file scope.
::PilotBots_FindGunGameScope <- function()
{
	local scopes = []
	if ( "onPlayerOrNPCKilledCallbacks" in level )
	{
		foreach ( info in level.onPlayerOrNPCKilledCallbacks )
			scopes.append( info.scope )
	}
	scopes.append( getroottable() )
	if ( "__fileScopes" in getroottable() )
	{
		foreach ( name, scope in __fileScopes )
			scopes.append( scope )
	}
	foreach ( scope in scopes )
	{
		if ( type( scope ) == "table" && scope.rawin( "GiveNextGunGameWeapon" ) && scope.rawin( "GetGunGameAttachment" ) )
			return scope
	}
	return null
}

if ( GameRules.GetGameMode() == "gg" && !( "PilotBots_GunGamePatched" in getroottable() ) )
{
	::PilotBots_GunGamePatched <- true
	local scope = PilotBots_FindGunGameScope()
	if ( scope == null )
	{
		PilotBots_Log( "Gun Game: its weapon functions were not found, knife and Archer left as they are" )
	}
	else
	{
		try { ::PilotBots_GunGameKnifeIsOffhand = GetWeaponInfoFileKeyField_Global( PILOTBOTS_GG_KNIFE, "fire_mode" ) == "offhand" }
		catch ( e ) { PilotBots_Log( "Gun Game: couldn't read the knife's fire mode: " + e ) }

		scope.GiveNextGunGameWeapon = PilotBots_MakeGunGameGiveWrapper( scope.GiveNextGunGameWeapon, scope )
		foreach ( name in [ "GetGunGameAttachment", "GetAmpedGunGameAttachment" ] )
		{
			if ( scope.rawin( name ) )
				scope[ name ] = PilotBots_MakeGunGameAttachmentWrapper( scope[ name ], scope )
		}
		AddCallback_PlayerOrNPCKilled( PilotBots_GunGameKnifeKill )
		PilotBots_Log( "Gun Game: installed, knife " + ( PilotBots_GunGameKnifeIsOffhand ? "offhand" : "held" ) + ", Archer mod " + PilotBots_GuidedMissileMod() )
	}
}

PilotBots_Log( "all done" )
