//=========================================================
// Pilot Bots: dropped weapon cleanup (R1Delta autorun, server side only)
//
// Bot matches fill the map with the weapons the dead drop. Every one is a networked entity the server
// keeps sending and the client keeps drawing, so long 6v6 matches slowly lose frame rate on weak machines.
// Every PILOTBOTS_CLEANUP_INTERVAL seconds, when more than PILOTBOTS_CLEANUP_MAX unowned weapons lie around,
// the ones farthest from every human player are removed. Weapons close to a player are never touched.
// Based on the idea of JeanCristianbr's PerformanceOptimizer60FPS (MIT).
//=========================================================

const PILOTBOTS_CLEANUP_INTERVAL = 25.0
const PILOTBOTS_CLEANUP_MAX = 12			// unowned weapons allowed on the map
const PILOTBOTS_CLEANUP_SAFE_DIST = 600.0	// a weapon this close to a human is left alone

// The weapon classes looked for. A weapon's class name is its own name (mp_weapon_dmr...), and the class search
// takes exact names only (no wildcard): the pilot weapons of the game, Frontier Overhaul and AllStar, plus any
// class a player is seen holding (other mods' weapons). Grenades and titan weapons never lie around.
::PilotBots_Cleanup <- { running = false, classes = {} }
foreach ( name in [ "autopistol", "bow", "car", "defender", "dmr", "flatline", "g2", "hemlok", "lmg", "mega", "mega5", "mega6",
	"mgl", "pdw", "pss", "r97", "rocket_launcher", "rspn101", "semipistol", "shotgun", "sm12", "smart_pistol", "smr", "sniper",
	"sr_valkyrie", "survival_defender", "survival_mgl", "survival_smr", "twinb_shotgun", "volt", "wingman", "wingman_elite" ] )
	::PilotBots_Cleanup.classes[ "mp_weapon_" + name ] <- true

function PilotBots_CleanupEnabled()
{
	local mapName = ""
	try { mapName = GetMapName() }
	catch ( e ) { return false }

	if ( mapName == "" || mapName == "mp_lobby" || mapName == "mp_prelobby" || mapName == "mp_npe" )
		return false
	if ( ( "IsLobby" in getroottable() ) && IsLobby() )
		return false
	return true
}

function PilotBots_CleanupLog( text )
{
	printl( "[PilotBots] " + text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( "weapon cleanup: " + text )
}

// Removes the unowned weapons farthest from the humans until PILOTBOTS_CLEANUP_MAX are left.
// Returns { total, unowned, far, removed }: weapon entities found, without an owner, away from the humans, destroyed.
function PilotBots_CleanupWeapons()
{
	local humans = []
	foreach ( player in GetPlayerArray() )
	{
		if ( IsValid( player ) && !player.IsBot() && IsAlive( player ) )
			humans.append( player.GetOrigin() )
	}

	local result = { total = 0, unowned = 0, far = 0, removed = 0 }
	local dropped = []
	// Classes the players hold now join the list (see ::PilotBots_Cleanup).
	foreach ( player in GetPlayerArray() )
	{
		if ( !IsValid( player ) || player.IsTitan() )
			continue
		foreach ( held in player.GetMainWeapons() )
		{
			local name = held.GetClassname()
			if ( name.find( "mp_weapon_" ) == 0 && !( name in ::PilotBots_Cleanup.classes ) )
				::PilotBots_Cleanup.classes[ name ] <- true
		}
	}
	local weapons = []
	foreach ( name, _ in ::PilotBots_Cleanup.classes )
		weapons.extend( GetEntArrayByClass_Expensive( name ) )

	foreach ( weapon in weapons )
	{
		if ( !IsValid( weapon ) )
			continue
		result.total++
		local owner = weapon.GetWeaponOwner()
		if ( IsValid( owner ) )
			continue
		result.unowned++

		local nearest = 99999.0
		local origin = weapon.GetOrigin()
		foreach ( pos in humans )
			nearest = min( nearest, Distance( origin, pos ) )
		if ( nearest < PILOTBOTS_CLEANUP_SAFE_DIST )
			continue
		result.far++
		dropped.append( { weapon = weapon, dist = nearest } )
	}

	local excess = dropped.len() - PILOTBOTS_CLEANUP_MAX
	if ( excess <= 0 )
		return result

	dropped.sort( PilotBots_CleanupFarthestFirst )
	for ( local i = 0; i < excess; i++ )
	{
		if ( !IsValid( dropped[i].weapon ) )
			continue
		dropped[i].weapon.Destroy()
		result.removed++
	}
	return result
}

function PilotBots_CleanupFarthestFirst( a, b )
{
	if ( a.dist > b.dist )
		return -1
	return a.dist < b.dist ? 1 : 0
}

function PilotBots_CleanupThread()
{
	if ( ::PilotBots_Cleanup.running )
		return
	::PilotBots_Cleanup.running = true

	PilotBots_CleanupLog( "started on " + GetMapName() + " (max " + PILOTBOTS_CLEANUP_MAX + " unowned weapons, every " + PILOTBOTS_CLEANUP_INTERVAL + "s)" )

	local passes = 0
	local totalRemoved = 0
	while ( PilotBots_CleanupEnabled() )
	{
		wait PILOTBOTS_CLEANUP_INTERVAL

		if ( GetGameState() != eGameState.Playing )
			continue

		local r = null
		try { r = PilotBots_CleanupWeapons() }
		catch ( e )
		{
			// the weapon class or an entity function is not what we expect: say so and stop
			PilotBots_CleanupLog( "ERROR, stopped: " + e )
			break
		}

		passes++
		totalRemoved += r.removed
		// the first 3 passes always (shows whether the class search finds anything: held weapons count too), then every 10th, and every removal
		if ( passes <= 3 || passes % 10 == 0 || r.removed > 0 )
			PilotBots_CleanupLog( "pass " + passes + ": weapons found " + r.total + ", unowned " + r.unowned + ", far from humans " + r.far + ", removed " + r.removed + " (total removed " + totalRemoved + ")" )
	}

	PilotBots_CleanupLog( "ended after " + passes + " passes, " + totalRemoved + " weapons removed" )
	::PilotBots_Cleanup.running = false
}

if ( PilotBots_CleanupEnabled() )
	thread PilotBots_CleanupThread()
