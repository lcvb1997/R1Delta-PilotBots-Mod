//=========================================================
// Pilot Bots: learning data (the second brain's memory)
//
// Measures how the matches go and how each human plays, and keeps it between matches in
// %LOCALAPPDATA%\PilotBots\learning (PilotBotsDataLoad / PilotBotsDataSave in pilotbots.dll), outside the
// R1Delta client folder and the mod's files, so R1Delta and Pilot Bots updates keep it. This file only
// collects: nothing here changes what the bots do. The strategist that reads it comes later.
//
// Files (text, one "key value value ..." line each, first line "pilotbots_learning <version>"):
//   map_<map>.txt     what happens where on a map, on a grid of LEARN_CELL x LEARN_CELL x LEARN_CELL_Z cells:
//                     c <x>_<y>_<z> <humanSeen> <botDeaths> <botKills> <humanDeaths> <humanKills> [<x> <y> <z>]
//                     (the last three: a spot in the cell where a human stood on the ground, for going there)
//   player_<name>.txt how a human plays: s <state> <samples>, e <range> <fights>, w <damageSourceId> <kills>,
//                     r <wins> <losses> <draws>, t_<topic>_<option> <good> <bad> (bot tactics against them)
//   tactics_<mode>.txt what works for the bots in a game mode, on any map: <topic>_<option> <good> <bad>
//                     (see mp/_pilotbots_tactics.nut, which fills and reads it)
//   aim.txt           how far ahead of moving targets to aim, any map and mode: lead_<weapon>_<distance band>
//                     <weighted seconds to add to the computed lead> <weight> <shots> (see UpdateLeadLearning
//                     in mp/_pilotbots_ai.nut)
// Every count fades by LEARN_DECAY per match, so the data follows the player's current style and map updates.
// A file with another version number is ignored (started over), never read wrong.
//
// This match alone is also kept in memory (not saved), for adapting mid-match (mp/_pilotbots_strategist.nut):
//   ::PilotBotsLearning.live[ name ]     the same player entries, counted from zero this match
//   ::PilotBotsLearning.liveHeat[ name ] cell -> { count, pos }: where the human has been this match. A sample
//                                        only counts LEARN_HEAT_DELAY seconds after it was taken: the bots learn
//                                        where the player likes to be, not where the player is right now.
//=========================================================

const LEARN_VERSION			= 1
const LEARN_CELL			= 512.0		// grid cell size (x, y)...
const LEARN_CELL_Z			= 256.0		// ...and height
const LEARN_SAMPLE_INTERVAL	= 1.0		// seconds between samples of each human
const LEARN_SAVE_INTERVAL	= 120.0		// also saved this often mid-match (quitting early keeps most of it)
const LEARN_DECAY			= 0.97		// every count is multiplied by this once per match
const LEARN_MIN_COUNT		= 0.05		// cells and entries that faded below this are dropped
const LEARN_STILL_SPEED		= 40.0		// sample states: below this on the ground = still...
const LEARN_SPRINT_SPEED	= 300.0		// ...above this = sprinting
const LEARN_RANGE_NEAR		= 500.0		// fight ranges: near / mid / far
const LEARN_RANGE_MID		= 1500.0
const LEARN_HEAT_DELAY		= 30.0		// see liveHeat above
const LEARN_LEAD_BODY		= 24.0		// see LearnLeadShot
const LEARN_LEAD_TURNED		= 0.1

// Map cell slots
const LEARN_C_HUMAN_SEEN	= 0
const LEARN_C_BOT_DEATHS	= 1
const LEARN_C_BOT_KILLS		= 2
const LEARN_C_HUMAN_DEATHS	= 3
const LEARN_C_HUMAN_KILLS	= 4
const LEARN_C_SLOTS			= 5

// What the strategist will read: { map = data, players = { name -> data } }, each data a table of
// key -> array of floats (see LearnParse). Root table, so other scripts reach it without Globalize.
::PilotBotsLearning <- { map = null, players = {}, live = {}, liveHeat = {}, active = false,
	tactics = null, tacticsLive = null, aim = null }

function main()
{
	file.mapName <- GetMapName()
	file.mapFile <- "map_" + LearnSanitize( file.mapName )
	file.playerFiles <- {}		// human -> file name (names can change mid-match; the first one is kept)
	file.started <- false		// match started (Playing): this match counts
	file.finished <- false		// result recorded
	file.sawBots <- false		// at least one managed bot played: a match without bots isn't saved
	file.dirty <- false
	file.botKillers <- {}		// what killed the bots this match: kind -> count (see Learn_KillerKind)
	file.worldDeaths <- {}		// the "world or self" ones by damage source: name -> count (see Learn_LogWorldDeath)
	file.sourceNames <- null	// damage source id -> name
	file.heatQueue <- []		// { time, name, cell, pos }: samples waiting for LEARN_HEAT_DELAY (see liveHeat)

	if ( !( "PilotBotsDataLoad" in getroottable() ) || !( "PilotBotsDataSave" in getroottable() ) )
	{
		LearnLog( "pilotbots.dll has no data functions (older DLL): learning off" )
		return
	}
	if ( file.mapName == "" || file.mapName == "mp_lobby" || file.mapName == "mp_npe" )
		return

	::PilotBotsLearning.map = LearnLoad( file.mapFile, "map" )
	file.tacticsFile <- "tactics_" + LearnSanitize( GameRules.GetGameMode() )
	::PilotBotsLearning.tactics = LearnLoad( file.tacticsFile, "tactics" )
	::PilotBotsLearning.tacticsLive = { kind = "live", values = {} }
	::PilotBotsLearning.aim = LearnLoad( "aim", "aim" )
	Globalize( LearnLeadShot )		// for mp/_pilotbots_ai.nut
	Globalize( LearnPlayerName )	// human -> data name, for the strategist
	Globalize( LearnTactic )		// for mp/_pilotbots_tactics.nut...
	Globalize( LearnCellKey )		// ...and this too
	::PilotBotsLearning.active = true

	AddCallback_OnPlayerKilled( Learn_OnPlayerKilled )
	thread Learn_StateThread()
	thread Learn_SampleThread()
}

//---------------------------------------------------------
// Logging, names
//---------------------------------------------------------
function LearnLog( text )
{
	printt( "PilotBots learning:", text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( "learning: " + text )
}

// Lower case a-z, 0-9, _ and -, at most 40 characters (the DLL refuses anything else in a file name).
function LearnSanitize( text )
{
	local out = ""
	local lower = text.tolower()
	for ( local i = 0; i < lower.len() && out.len() < 40; i++ )
	{
		local c = lower[i]
		if ( ( c >= 'a' && c <= 'z' ) || ( c >= '0' && c <= '9' ) || c == '_' || c == '-' )
			out += c.tochar()
	}
	return out == "" ? "unnamed" : out
}

//---------------------------------------------------------
// Files: parse, format, load (with the per-match fade), save
//---------------------------------------------------------
// Splits on spaces (no sqstdlib split in the game's Squirrel).
function LearnSplit( line )
{
	local parts = []
	local start = 0
	while ( start < line.len() )
	{
		local next = line.find( " ", start )
		if ( next == null )
			next = line.len()
		if ( next > start )
			parts.append( line.slice( start, next ) )
		start = next + 1
	}
	return parts
}

// Text -> { kind, values = { key -> [ floats ] } }, or null for another version or a damaged file.
// A key is the first one or two words: "c <cell>", "s <state>", "e <range>", "w <id>" are two, the rest one.
function LearnParse( text, kind )
{
	local lines = []
	local start = 0
	while ( start < text.len() )
	{
		local next = text.find( "\n", start )
		if ( next == null )
			next = text.len()
		local line = text.slice( start, next )
		if ( line.len() > 0 && line[ line.len() - 1 ] == '\r' )
			line = line.slice( 0, line.len() - 1 )
		lines.append( line )
		start = next + 1
	}
	if ( lines.len() == 0 )
		return null
	local header = LearnSplit( lines[0] )
	if ( header.len() != 2 || header[0] != "pilotbots_learning" || header[1].tointeger() != LEARN_VERSION )
		return null

	local data = { kind = kind, values = {} }
	for ( local i = 1; i < lines.len(); i++ )
	{
		local parts = LearnSplit( lines[i] )
		if ( parts.len() < 2 )
			continue
		local keyWords = ( parts[0] == "c" || parts[0] == "s" || parts[0] == "e" || parts[0] == "w" ) ? 2 : 1
		if ( parts.len() <= keyWords )
			continue
		local key = keyWords == 2 ? parts[0] + " " + parts[1] : parts[0]
		local nums = []
		for ( local j = keyWords; j < parts.len(); j++ )
			nums.append( parts[j].tofloat() )
		data.values[ key ] <- nums
	}
	return data
}

function LearnFormat( data )
{
	local text = "pilotbots_learning " + LEARN_VERSION + "\n"
	foreach ( key, nums in data.values )
	{
		local line = key
		foreach ( n in nums )
		{
			// Two decimals is plenty and keeps the files small. (Whole numbers without the ".00".)
			local rounded = floor( n * 100.0 + 0.5 ) / 100.0
			line += " " + ( rounded == floor( rounded ) ? rounded.tointeger() : rounded )
		}
		text += line + "\n"
	}
	return text
}

// Loads a file and fades its counts once for this match (see LEARN_DECAY). A missing, damaged or
// other-version file starts empty. "matches" counts up when the match starts (Learn_OnMatchStarted).
function LearnLoad( name, kind )
{
	local data = null
	local text = ""
	try { text = PilotBotsDataLoad( name ) }
	catch ( e ) { LearnLog( "load " + name + " failed: " + e ) }
	if ( text != "" )
	{
		data = LearnParse( text, kind )
		if ( data == null )
			LearnLog( name + ": other version or damaged, starting over" )
	}
	if ( data == null )
		data = { kind = kind, values = {} }

	local drop = []
	foreach ( key, nums in data.values )
	{
		// (Totals that only count up: matches. Everything else fades.)
		if ( key == "matches" )
			continue
		// (A cell's spot, after its counts, is a position: not faded.)
		local counted = key.find( "c " ) == 0 ? min( nums.len(), LEARN_C_SLOTS ) : nums.len()
		local keep = false
		for ( local i = 0; i < counted; i++ )
		{
			nums[i] *= LEARN_DECAY
			if ( nums[i] >= LEARN_MIN_COUNT )
				keep = true
		}
		if ( !keep )
			drop.append( key )
	}
	foreach ( key in drop )
		delete data.values[ key ]

	local matches = ( "matches" in data.values ) ? data.values.matches[0].tointeger() : 0
	if ( text == "" )
		LearnLog( name + ": no saved memory yet, starting fresh" )
	else
		LearnLog( "loaded " + name + " (" + data.values.len() + " entries, " + matches + " matches before)" )
	return data
}

function LearnSave( reason )
{
	if ( !file.started || !file.sawBots || !file.dirty )
		return
	file.dirty = false
	Learn_LogBotKillers()
	local saved = []
	local failed = []
	try
	{
		if ( PilotBotsDataSave( file.mapFile, LearnFormat( ::PilotBotsLearning.map ) ) )
			saved.append( file.mapFile )
		else
			failed.append( file.mapFile )
		if ( PilotBotsDataSave( file.tacticsFile, LearnFormat( ::PilotBotsLearning.tactics ) ) )
			saved.append( file.tacticsFile )
		else
			failed.append( file.tacticsFile )
		if ( PilotBotsDataSave( "aim", LearnFormat( ::PilotBotsLearning.aim ) ) )
			saved.append( "aim" )
		else
			failed.append( "aim" )
		local done = {}
		foreach ( player, name in file.playerFiles )
		{
			if ( name in done )
				continue
			done[ name ] <- true
			if ( ( name in ::PilotBotsLearning.players ) && PilotBotsDataSave( name, LearnFormat( ::PilotBotsLearning.players[ name ] ) ) )
				saved.append( name )
			else
				failed.append( name )
		}
	}
	catch ( e )
	{
		LearnLog( "save failed (" + reason + "): " + e )
		return
	}
	local text = "saved (" + reason + "):"
	foreach ( name in saved )
		text += " " + name
	foreach ( name in failed )
		text += " " + name + "=FAILED"
	LearnLog( text + " (" + ::PilotBotsLearning.map.values.len() + " map entries)" )
}

// Adds amount to values[key][index] (making the entry, of size slots, when missing).
function LearnAdd( data, key, index, slots, amount = 1.0 )
{
	if ( !( key in data.values ) )
	{
		local nums = []
		nums.resize( slots, 0.0 )
		data.values[ key ] <- nums
	}
	local nums = data.values[ key ]
	if ( nums.len() < slots )
		nums.resize( slots, 0.0 )
	nums[ index ] += amount
	file.dirty = true
}

//---------------------------------------------------------
// The humans
//---------------------------------------------------------
function LearnIsHuman( player )
{
	return IsValid( player ) && player.IsPlayer() && !player.IsBot()
}

// The human's data, loaded (and faded) the first time we see them this match.
function LearnPlayerData( player )
{
	if ( !( player in file.playerFiles ) )
	{
		local name = "player_" + LearnSanitize( player.GetPlayerName() )
		file.playerFiles[ player ] <- name
		if ( !( name in ::PilotBotsLearning.players ) )
		{
			::PilotBotsLearning.players[ name ] <- LearnLoad( name, "player" )
			::PilotBotsLearning.live[ name ] <- { kind = "live", values = {} }
			::PilotBotsLearning.liveHeat[ name ] <- {}
			if ( file.started )
				LearnAdd( ::PilotBotsLearning.players[ name ], "matches", 0, 1 )
		}
	}
	return ::PilotBotsLearning.players[ file.playerFiles[ player ] ]
}

// The name the human's data is kept under (see LearnPlayerData), for the strategist.
function LearnPlayerName( player )
{
	LearnPlayerData( player )
	return file.playerFiles[ player ]
}

// Adds to the human's saved data and to this match's (live) data alike.
function LearnAddPlayer( player, key, index, slots, amount = 1.0 )
{
	LearnAdd( LearnPlayerData( player ), key, index, slots, amount )
	LearnAdd( ::PilotBotsLearning.live[ file.playerFiles[ player ] ], key, index, slots, amount )
}

// How a choice of a bot's turned out: adds to the mode's saved record and to this match's, and, when it was
// against a human, to what works against that one (t_<topic>_<option> in the player's file).
function LearnTactic( key, good, bad, human = null )
{
	if ( !file.started || file.finished )
		return
	foreach ( data in [ ::PilotBotsLearning.tactics, ::PilotBotsLearning.tacticsLive ] )
	{
		LearnAdd( data, key, 0, 2, good )
		LearnAdd( data, key, 1, 2, bad )
	}
	if ( LearnIsHuman( human ) )
	{
		LearnAddPlayer( human, "t_" + key, 0, 2, good )
		LearnAddPlayer( human, "t_" + key, 1, 2, bad )
	}
}

// One shot at a moving target: need = seconds that should have been added to the computed lead, speed = the
// target's across the view (the faster, the more it tells). A shot off by more than a body from what we make of
// the lead so far mostly means the target turned: it only nudges it. (A plain average of those ended up
// behind the targets that kept going, and missed more at long range than no learning.)
function LearnLeadShot( key, need, speed )
{
	if ( !file.started || file.finished )
		return
	local data = ::PilotBotsLearning.aim
	local weight = ( speed / 100.0 ) * ( speed / 100.0 )
	local known = 0.0
	if ( ( key in data.values ) && data.values[ key ].len() >= 2 && data.values[ key ][ 1 ] > 0.0 )
		known = data.values[ key ][ 0 ] / data.values[ key ][ 1 ]
	local body = LEARN_LEAD_BODY / speed
	if ( fabs( need - known ) > body )
	{
		need = known + ( need > known ? body : -body )
		weight *= LEARN_LEAD_TURNED
	}
	LearnAdd( data, key, 0, 3, need * weight )
	LearnAdd( data, key, 1, 3, weight )
	LearnAdd( data, key, 2, 3 )
}

// What the bots make of the lead by now, for the log.
function Learn_LogLeads()
{
	foreach ( key, nums in ::PilotBotsLearning.aim.values )
	{
		if ( key.find( "lead_" ) == 0 && nums.len() >= 3 && nums[ 1 ] > 0.0 )
			LearnLog( key + format( ": %+.3f s, weight %.1f, %.0f shots", nums[ 0 ] / nums[ 1 ], nums[ 1 ], nums[ 2 ] ) )
	}
}

function LearnCellKey( pos )
{
	return "c " + floor( pos.x / LEARN_CELL ).tointeger() + "_" + floor( pos.y / LEARN_CELL ).tointeger()
		+ "_" + floor( pos.z / LEARN_CELL_Z ).tointeger()
}

function LearnRangeKey( dist )
{
	if ( dist < LEARN_RANGE_NEAR )
		return "e near"
	if ( dist < LEARN_RANGE_MID )
		return "e mid"
	return "e far"
}

//---------------------------------------------------------
// Match state: start, periodic saves, result
//---------------------------------------------------------
function Learn_StateThread()
{
	wait 0
	local nextSave = 0.0
	while ( true )
	{
		local state = GetGameState()
		if ( state == eGameState.Playing && !file.started )
			Learn_OnMatchStarted()
		if ( file.started && !file.finished && state >= eGameState.WinnerDetermined )
			Learn_OnMatchFinished()
		// Round based (Live Fire): that was one round, the next one counts too.
		else if ( file.finished && state == eGameState.Playing )
			file.finished = false
		if ( file.started && Time() > nextSave )
		{
			if ( nextSave > 0.0 )
				LearnSave( "periodic" )
			nextSave = Time() + LEARN_SAVE_INTERVAL
		}
		wait 1.0
	}
}

function Learn_OnMatchStarted()
{
	file.started = true
	file.botKillers = {}
	file.worldDeaths = {}
	LearnAdd( ::PilotBotsLearning.map, "matches", 0, 1 )
	LearnAdd( ::PilotBotsLearning.tactics, "matches", 0, 1 )
	LearnAdd( ::PilotBotsLearning.aim, "matches", 0, 1 )
	foreach ( name, data in ::PilotBotsLearning.players )
		LearnAdd( data, "matches", 0, 1 )
	LearnLog( "match started on " + file.mapName + " (" + GameRules.GetGameMode() + ")" )
}

function Learn_OnMatchFinished()
{
	file.finished = true
	local winner = TEAM_UNASSIGNED
	try { winner = GetWinningTeam() }
	catch ( e ) {}
	// (No team result to note with everyone for themselves, nor for a single round.)
	local teamResult = !PilotBots_IsFFA() && !IsRoundBased()
	foreach ( player in GetPlayerArray() )
	{
		if ( !teamResult || !LearnIsHuman( player ) )
			continue
		// r <wins> <losses> <draws> (the humans' team against the bots')
		local slot = winner == TEAM_UNASSIGNED ? 2 : ( player.GetTeam() == winner ? 0 : 1 )
		LearnAddPlayer( player, "r", slot, 3 )
	}
	LearnLog( "match finished, winner team " + winner )
	LearnSave( "match end" )
	Learn_LogLeads()
}

//---------------------------------------------------------
// Samples: where the humans are and what they're doing, once a second
//---------------------------------------------------------
function Learn_SampleThread()
{
	wait 0
	while ( true )
	{
		wait LEARN_SAMPLE_INTERVAL
		if ( !file.started || file.finished || GetGameState() != eGameState.Playing )
			continue
		Learn_FlushHeat()
		foreach ( player in GetPlayerArray() )
		{
			if ( !IsValid( player ) )
				continue
			if ( player.IsBot() )
			{
				if ( !file.sawBots && IsManagedBot( player ) )
					file.sawBots = true
				continue
			}
			if ( !IsAlive( player ) )
				continue
			try { Learn_SampleHuman( player ) }
			catch ( e ) { LearnLog( "sample failed: " + e ) }
		}
	}
}

function Learn_SampleHuman( player )
{
	local name = LearnPlayerName( player )
	local pos = player.GetOrigin()
	local cell = LearnCellKey( pos )
	local map = ::PilotBotsLearning.map
	LearnAdd( map, cell, LEARN_C_HUMAN_SEEN, LEARN_C_SLOTS )
	// On the ground: a spot in this cell the bots can walk to (see the file format above).
	local grounded = player.IsOnGround() && !player.IsWallRunning()
	if ( grounded )
	{
		local nums = map.values[ cell ]
		nums.resize( LEARN_C_SLOTS + 3, 0.0 )
		nums[ LEARN_C_SLOTS ] = floor( pos.x )
		nums[ LEARN_C_SLOTS + 1 ] = floor( pos.y )
		nums[ LEARN_C_SLOTS + 2 ] = floor( pos.z )
	}
	file.heatQueue.append( { time = Time(), name = name, cell = cell, pos = grounded ? pos : null } )

	// One state per sample: titan, wallrun, air, still, sprint, move. (Crouch/ADS left for later.)
	local state
	if ( player.IsTitan() )
		state = "titan"
	else if ( player.IsWallRunning() )
		state = "wallrun"
	else if ( !player.IsOnGround() )
		state = "air"
	else
	{
		// (Not Length2D: that one is _pilotbots_ai.nut's own, not reachable from here.)
		local velocity = player.GetVelocity()
		local speed = sqrt( velocity.x * velocity.x + velocity.y * velocity.y )
		state = speed < LEARN_STILL_SPEED ? "still" : ( speed > LEARN_SPRINT_SPEED ? "sprint" : "move" )
	}
	LearnAddPlayer( player, "s " + state, 0, 1 )
}

// Samples older than LEARN_HEAT_DELAY go into this match's heat (see liveHeat above).
function Learn_FlushHeat()
{
	local cutoff = Time() - LEARN_HEAT_DELAY
	local count = 0
	while ( count < file.heatQueue.len() && file.heatQueue[ count ].time < cutoff )
	{
		local sample = file.heatQueue[ count ]
		local heat = ::PilotBotsLearning.liveHeat[ sample.name ]
		if ( !( sample.cell in heat ) )
			heat[ sample.cell ] <- { count = 0.0, pos = null }
		heat[ sample.cell ].count += 1.0
		if ( sample.pos != null )
			heat[ sample.cell ].pos = sample.pos
		count++
	}
	if ( count > 0 )
		file.heatQueue = file.heatQueue.slice( count )
}

//---------------------------------------------------------
// Kills: where bots and humans die and kill, and at what range the humans fight
//---------------------------------------------------------
function Learn_OnPlayerKilled( victim, damageInfo )
{
	if ( !file.started || file.finished )
		return
	try { Learn_RecordKill( victim, damageInfo ) }
	catch ( e ) { LearnLog( "kill record failed: " + e ) }
}

// What killed a bot, for the log.
function Learn_KillerKind( attacker, victim )
{
	if ( !IsValid( attacker ) || attacker == victim )
		return "world or self"
	if ( attacker.IsPlayer() )
		return ( attacker.IsBot() ? "bot" : "human" ) + ( attacker.IsTitan() ? " titan" : " pilot" )
	local className = attacker.GetClassname()
	switch ( className )
	{
		case "npc_soldier":
			if ( ( ( "isPilot" in attacker.s ) && attacker.s.isPilot ) || ( ( "isGhostPilot" in attacker.s ) && attacker.s.isGhostPilot ) )
				return "NPC pilot"
			return ( ( "isCaptain" in attacker.s ) && attacker.s.isCaptain ) ? "grunt captain" : "grunt"
		case "npc_spectre":
			return "spectre"
		case "npc_turret_sentry":
			// (Frontier Overhaul's drones and gunships shoot with a hidden turret.)
			if ( "isCombatDroneGun" in attacker.s )
				return "combat drone"
			return ( "isGunshipTurret" in attacker.s ) ? "gunship" : "turret"
	}
	return className
}

// One line with every save: "bot deaths this match: 12 by grunt, 9 by bot pilot, ...".
function Learn_LogBotKillers()
{
	local line = ""
	foreach ( kind, count in file.botKillers )
		line += ( line == "" ? "" : ", " ) + count + " by " + kind
	if ( line != "" )
		LearnLog( "bot deaths this match: " + line )

	line = ""
	foreach ( cause, count in file.worldDeaths )
		line += ( line == "" ? "" : ", " ) + count + " by " + cause
	if ( line != "" )
		LearnLog( "world or self deaths this match: " + line )
}

function Learn_SourceName( id )
{
	if ( file.sourceNames == null )
	{
		file.sourceNames = {}
		foreach ( name, value in getconsttable().eDamageSourceId )
			file.sourceNames[ value ] <- name
	}
	return ( id in file.sourceNames ) ? file.sourceNames[ id ] : "source " + id
}

// A bot killed by nobody: what did it (a fall, its own rocket, an ejection...), one line each.
function Learn_LogWorldDeath( victim, damageInfo )
{
	local attacker = damageInfo.GetAttacker()
	local inflictor = damageInfo.GetInflictor()
	local own = IsValid( attacker ) && attacker == victim
	local cause = Learn_SourceName( damageInfo.GetDamageSourceIdentifier() ) + ( own ? " (self)" : "" )
	file.worldDeaths[ cause ] <- ( cause in file.worldDeaths ) ? file.worldDeaths[ cause ] + 1 : 1

	local org = victim.GetOrigin()
	LearnLog( "world or self death: " + victim.GetPlayerName() + ( victim.IsTitan() ? " (titan)" : " (pilot)" ) + " by " + cause
		+ ", damage " + damageInfo.GetDamage()
		+ ", attacker " + ( own ? "self" : ( IsValid( attacker ) ? attacker.GetClassname() : "none" ) )
		+ ", inflictor " + ( IsValid( inflictor ) ? inflictor.GetClassname() : "none" )
		+ format( ", at %.0f %.0f %.0f", org.x, org.y, org.z ) )
}

function Learn_RecordKill( victim, damageInfo )
{
	local attacker = damageInfo.GetAttacker()
	// A titan's kills belong to its pilot (the titan itself is the player while piloted).
	if ( IsValid( attacker ) && attacker.IsNPC() && attacker.GetClassname() == "npc_titan" )
	{
		local boss = null
		try { boss = attacker.GetBossPlayer() }
		catch ( e ) {}
		if ( IsValid( boss ) )
			attacker = boss
	}
	local attackerPlayer = IsValid( attacker ) && attacker.IsPlayer() && attacker != victim ? attacker : null
	local map = ::PilotBotsLearning.map

	local victimBot = IsValid( victim ) && victim.IsBot() && IsManagedBot( victim )
	if ( victimBot )
	{
		file.sawBots = true
		LearnAdd( map, LearnCellKey( victim.GetOrigin() ), LEARN_C_BOT_DEATHS, LEARN_C_SLOTS )
		local kind = Learn_KillerKind( attacker, victim )
		file.botKillers[ kind ] <- ( kind in file.botKillers ) ? file.botKillers[ kind ] + 1 : 1
		if ( kind == "world or self" )
		{
			try { Learn_LogWorldDeath( victim, damageInfo ) }
			catch ( e ) { LearnLog( "world death log failed: " + e ) }
		}
	}
	else if ( LearnIsHuman( victim ) )
		LearnAdd( map, LearnCellKey( victim.GetOrigin() ), LEARN_C_HUMAN_DEATHS, LEARN_C_SLOTS )

	if ( attackerPlayer == null || !PilotBots_AreEnemies( attackerPlayer, victim ) )
		return
	local dist = Distance( attackerPlayer.GetOrigin(), victim.GetOrigin() )

	if ( attackerPlayer.IsBot() && IsManagedBot( attackerPlayer ) )
	{
		LearnAdd( map, LearnCellKey( attackerPlayer.GetOrigin() ), LEARN_C_BOT_KILLS, LEARN_C_SLOTS )
		// A human killed by a bot: at what range (the human lost that fight).
		if ( LearnIsHuman( victim ) )
			LearnAddPlayer( victim, LearnRangeKey( dist ), 1, 2 )	// e <range> <won> <lost>
	}
	else if ( LearnIsHuman( attackerPlayer ) )
	{
		LearnAdd( map, LearnCellKey( attackerPlayer.GetOrigin() ), LEARN_C_HUMAN_KILLS, LEARN_C_SLOTS )
		LearnAddPlayer( attackerPlayer, LearnRangeKey( dist ), 0, 2 )
		LearnAddPlayer( attackerPlayer, "w " + damageInfo.GetDamageSourceIdentifier(), 0, 1 )
	}
}
