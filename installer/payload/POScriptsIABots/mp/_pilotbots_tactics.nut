//=========================================================
// Pilot Bots: tactics (what works, learned from the bots' own fights)
//
// The bot brain (mp/_pilotbots_ai.nut) asks here when a choice could go either way: hurt in a fight, press or
// back off; cloak now for an ambush or keep it to get away; send a Hologram ahead or save it; from how far to
// snipe, and whether to move after the shot. Each choice is followed for a few seconds, and how it ended (a
// kill, still alive, dead) goes into the mode's record, tactics_<mode>.txt, kept between matches by
// mp/_pilotbots_learning.nut. The next choice leans towards what has been working.
//
// A bot that always answers the same way gets read and killed, so:
// - It never stops trying: an option keeps at least TACTIC_MIN_SHARE of the odds, and one that hasn't come up
//   for a while is played whatever the record says.
// - What works against the human in the fight counts more than what works in general, and is kept with them.
// - It answers at once: an option that just got a bot killed by that human drops for the next bot too, and one
//   used on them several times in a row makes way for another. When the player adapts, the bots move on.
// This match counts more than the saved ones (TACTIC_LIVE_WEIGHT).
// Without this file, without data, or on any error, the brain rolls with its own odds.
//=========================================================

const TACTIC_LIVE_WEIGHT	= 2.0	// this match's record counts this much on top of the saved one (which has it too)
const TACTIC_HUMAN_WEIGHT	= 2.0	// a fight against a human counts as this many between bots...
const TACTIC_PLAYER_WEIGHT	= 3.0	// ...and, choosing against that same human, this much more on top
const TACTIC_DEATH_SCALE	= 0.4	// odds of an option, per bot in a row that human killed with it...
const TACTIC_DEATH_MAX		= 2		// ...up to this many
const TACTIC_REPEAT			= 3		// an option used on a human this many times running...
const TACTIC_REPEAT_SCALE	= 0.4	// ...has its odds cut to this
const TACTIC_PRIOR			= 8.0	// an option needs about this many tries before its record means much
const TACTIC_STRENGTH		= 10.0	// how hard the record pulls (odds x2 per 0.1 above the topic's average)
const TACTIC_MAX_SHIFT		= 2.5	// ...at most x5.7, up or down
const TACTIC_MIN_SHARE		= 0.2	// of the odds, never less
const TACTIC_CHECK_INTERVAL	= 0.5
// How a choice ended, as a share of good (the rest is bad)
const TACTIC_ALIVE			= 0.6	// got through it without a kill...
const TACTIC_ALIVE_ONE_LIFE	= 0.7	// ...with one life per round (Live Fire)
const TACTIC_TRADE			= 0.4	// killed someone and died
const TACTIC_TRADE_ONE_LIFE	= 0.2

function main()
{
	file.open <- {}			// bot -> { topic -> { key, topic, option, until, kill, human, weight } }: choices still being followed
	file.oneLife <- GameRules.GetGameMode() == "lf"
	file.summaryLogged <- false
	file.unused <- {}		// topic -> { option -> choices since it last came up }
	file.recent <- {}		// human -> { topic -> { last, run, deaths = { option -> killed in a row } } }

	if ( !( "PilotBotsLearning" in getroottable() ) || !::PilotBotsLearning.active || !( "LearnTactic" in getroottable() ) )
		return

	Globalize( PilotBots_TacticPick )
	Globalize( PilotBots_TacticBegin )
	Globalize( PilotBots_TacticSpotRisk )
	AddCallback_OnPlayerKilled( Tactics_OnPlayerKilled )
	AddDeathCallback( "npc_soldier", Tactics_OnNPCKilled )
	AddDeathCallback( "npc_spectre", Tactics_OnNPCKilled )
	thread Tactics_Thread()
}

function TacticsLog( text )
{
	printt( "PilotBots tactics:", text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( "tactics: " + text )
}

// index: 0 good, 1 bad
function TacticsValue( key, index )
{
	local total = 0.0
	local saved = ::PilotBotsLearning.tactics.values
	if ( ( key in saved ) && index < saved[ key ].len() )
		total += saved[ key ][ index ]
	local live = ::PilotBotsLearning.tacticsLive.values
	if ( ( key in live ) && index < live[ key ].len() )
		total += live[ key ][ index ] * TACTIC_LIVE_WEIGHT
	return total
}

// The same, against one human (saved, plus this match).
function TacticsPlayerValue( name, key, index )
{
	key = "t_" + key
	local total = 0.0
	local saved = ::PilotBotsLearning.players
	if ( ( name in saved ) && ( key in saved[ name ].values ) && index < saved[ name ].values[ key ].len() )
		total += saved[ name ].values[ key ][ index ]
	local live = ::PilotBotsLearning.live
	if ( ( name in live ) && ( key in live[ name ].values ) && index < live[ name ].values[ key ].len() )
		total += live[ name ].values[ key ][ index ] * TACTIC_LIVE_WEIGHT
	return total * TACTIC_PLAYER_WEIGHT
}

function TacticsIsHuman( player )
{
	return player != null && IsValid( player ) && player.IsPlayer() && !player.IsBot()
}

// What the bots did to this human lately, for one topic.
function TacticsRecent( human, topic )
{
	if ( !( human in file.recent ) )
		file.recent[ human ] <- {}
	local topics = file.recent[ human ]
	if ( !( topic in topics ) )
		topics[ topic ] <- { last = "", run = 0, deaths = {} }
	return topics[ topic ]
}

// Notes the choice, for telling which options haven't come up and which are being repeated.
function TacticsChosen( topic, options, choice, human )
{
	local unused = file.unused[ topic ]
	foreach ( option in options )
		unused[ option ] = option == choice ? 0 : unused[ option ] + 1
	if ( human != null )
	{
		local recent = TacticsRecent( human, topic )
		recent.run = recent.last == choice ? recent.run + 1 : 1
		recent.last = choice
	}
	return choice
}

// One of options (strings), rolled with weights shifted by the record. influence: 0..1, how much this bot
// goes by it (bot lethality). enemy: who it is about.
function PilotBots_TacticPick( topic, options, weights, influence, enemy )
{
	local human = TacticsIsHuman( enemy ) ? enemy : null
	local name = human != null ? LearnPlayerName( human ) : null

	// Left out for too long: its turn, whatever the record says.
	if ( !( topic in file.unused ) )
		file.unused[ topic ] <- {}
	local unused = file.unused[ topic ]
	foreach ( i, option in options )
	{
		if ( !( option in unused ) )
			unused[ option ] <- 0
		if ( weights[i] > 0.0 && unused[ option ] >= options.len() * 2 + 1 )
			return TacticsChosen( topic, options, option, human )
	}

	local good = []
	local tries = []
	local goodAll = 0.0
	local triesAll = 0.0
	foreach ( option in options )
	{
		local key = topic + "_" + option
		local g = TacticsValue( key, 0 )
		local n = g + TacticsValue( key, 1 )
		if ( name != null )
		{
			local against = TacticsPlayerValue( name, key, 0 )
			g += against
			n += against + TacticsPlayerValue( name, key, 1 )
		}
		good.append( g )
		tries.append( n )
		goodAll += g
		triesAll += n
	}
	local average = ( goodAll + 1.0 ) / ( triesAll + 2.0 )

	local shifted = []
	local total = 0.0
	foreach ( i, weight in weights )
	{
		// (Few tries: close to the topic's average, so hardly a shift.)
		local rate = ( good[i] + average * TACTIC_PRIOR ) / ( tries[i] + TACTIC_PRIOR )
		local shift = ( rate - average ) * TACTIC_STRENGTH * influence
		shift = max( -TACTIC_MAX_SHIFT, min( TACTIC_MAX_SHIFT, shift ) )
		local odds = weight * pow( 2.0, shift )
		if ( human != null )
		{
			local recent = TacticsRecent( human, topic )
			if ( options[i] in recent.deaths )
				odds *= pow( TACTIC_DEATH_SCALE, min( TACTIC_DEATH_MAX, recent.deaths[ options[i] ] ) )
			if ( recent.last == options[i] && recent.run >= TACTIC_REPEAT )
				odds *= TACTIC_REPEAT_SCALE
		}
		shifted.append( odds )
		total += odds
	}
	local rollTotal = 0.0
	foreach ( i, odds in shifted )
	{
		if ( weights[i] > 0.0 )
			shifted[i] = max( odds, total * TACTIC_MIN_SHARE )
		rollTotal += shifted[i]
	}
	local roll = RandomFloat( 0.0, rollTotal )
	foreach ( i, odds in shifted )
	{
		roll -= odds
		if ( roll <= 0.0 && odds > 0.0 )
			return TacticsChosen( topic, options, options[i], human )
	}
	return TacticsChosen( topic, options, options[0], human )
}

// The bot went with option: follow it for duration seconds. enemy: who it is about (or null).
function PilotBots_TacticBegin( bot, topic, option, enemy, duration )
{
	if ( !( bot in file.open ) )
		file.open[ bot ] <- {}
	local open = file.open[ bot ]
	// The same question again: the last answer got the bot here alive.
	if ( topic in open )
		Tactics_Close( open[ topic ], true )
	local human = TacticsIsHuman( enemy ) ? enemy : null
	open[ topic ] <- { key = topic + "_" + option, topic = topic, option = option, until = Time() + duration, kill = false, human = human,
		weight = human != null ? TACTIC_HUMAN_WEIGHT : 1.0 }
}

// killer: who killed the bot, when it died.
function Tactics_Close( entry, alive, killer = null )
{
	if ( entry.human != null && IsValid( entry.human ) )
	{
		// (Someone else's kill says nothing about what that human has worked out.)
		local deaths = TacticsRecent( entry.human, entry.topic ).deaths
		if ( alive )
			deaths[ entry.option ] <- 0
		else if ( killer == entry.human )
			deaths[ entry.option ] <- ( entry.option in deaths ) ? deaths[ entry.option ] + 1 : 1
	}
	local good
	if ( alive )
		good = entry.kill ? 1.0 : ( file.oneLife ? TACTIC_ALIVE_ONE_LIFE : TACTIC_ALIVE )
	else
		good = entry.kill ? ( file.oneLife ? TACTIC_TRADE_ONE_LIFE : TACTIC_TRADE ) : 0.0
	LearnTactic( entry.key, good * entry.weight, ( 1.0 - good ) * entry.weight, entry.human )
}

function Tactics_Thread()
{
	while ( true )
	{
		wait TACTIC_CHECK_INTERVAL
		try { Tactics_CloseExpired() }
		catch ( e ) { TacticsLog( "check failed: " + e ) }
		local over = GetGameState() >= eGameState.WinnerDetermined
		if ( over && !file.summaryLogged )
		{
			try { Tactics_LogSummary() }
			catch ( e ) { TacticsLog( "summary failed: " + e ) }
		}
		file.summaryLogged = over
	}
}

function Tactics_CloseExpired()
{
	local now = Time()
	local gone = []
	foreach ( bot, open in file.open )
	{
		if ( !IsValid( bot ) )
		{
			gone.append( bot )
			continue
		}
		local done = []
		foreach ( topic, entry in open )
		{
			if ( now >= entry.until )
				done.append( topic )
		}
		foreach ( topic in done )
		{
			Tactics_Close( open[ topic ], true )
			delete open[ topic ]
		}
	}
	foreach ( bot in gone )
		delete file.open[ bot ]
}

function Tactics_OnPlayerKilled( victim, damageInfo )
{
	try { Tactics_NoteKill( victim, damageInfo ) }
	catch ( e ) { TacticsLog( "kill note failed: " + e ) }
}

// Grunts and spectres only count as a kill for the choices about fighting them ("group", "npc2_<range>").
function Tactics_OnNPCKilled( npc, damageInfo )
{
	try
	{
		local attacker = damageInfo.GetAttacker()
		if ( !IsValid( attacker ) || !( attacker in file.open ) )
			return
		foreach ( topic, entry in file.open[ attacker ] )
		{
			if ( topic == "group" || topic.find( "npc" ) == 0 )
				entry.kill = true
		}
	}
	catch ( e ) { TacticsLog( "npc kill note failed: " + e ) }
}

function Tactics_NoteKill( victim, damageInfo )
{
	local attacker = damageInfo.GetAttacker()
	if ( IsValid( attacker ) && attacker.IsNPC() && attacker.GetClassname() == "npc_titan" )
		attacker = attacker.GetBossPlayer()		// the auto-titan's owner
	if ( IsValid( attacker ) && attacker != victim && ( attacker in file.open ) )
	{
		foreach ( topic, entry in file.open[ attacker ] )
			entry.kill = true
	}
	if ( victim in file.open )
	{
		foreach ( topic, entry in file.open[ victim ] )
			Tactics_Close( entry, false, attacker )
		delete file.open[ victim ]
	}
}

// How dangerous the map has been for bots around pos: 1 = they only die there, -1 = they only kill, 0 = unknown.
function PilotBots_TacticSpotRisk( pos )
{
	local key = LearnCellKey( pos )
	local cells = ::PilotBotsLearning.map.values
	if ( !( key in cells ) || cells[ key ].len() < 3 )
		return 0.0
	local deaths = cells[ key ][1]		// LEARN_C_BOT_DEATHS, LEARN_C_BOT_KILLS (mp/_pilotbots_learning.nut)
	local kills = cells[ key ][2]
	return ( deaths - kills ) / ( deaths + kills + 4.0 )
}

// The record so far, for the mode and against each human.
function Tactics_LogSummary()
{
	if ( ::PilotBotsLearning.tacticsLive.values.len() == 0 )
		return
	Tactics_LogRecord( "", ::PilotBotsLearning.tactics.values, "" )
	foreach ( name, data in ::PilotBotsLearning.players )
		Tactics_LogRecord( "against " + name + ": ", data.values, "t_" )
}

// A few entries per line: "hurt_near_back 62% of 14". Only keys starting with prefix, shown without it.
function Tactics_LogRecord( title, values, prefix )
{
	local line = ""
	foreach ( key, nums in values )
	{
		if ( key == "matches" || nums.len() < 2 || ( prefix != "" && key.find( prefix ) != 0 ) )
			continue
		local tries = nums[0] + nums[1]
		if ( tries <= 0.0 )
			continue
		line += ( line == "" ? "" : ", " ) + key.slice( prefix.len() ) + " " + ( nums[0] * 100.0 / tries ).tointeger() + "% of " + tries.tointeger()
		if ( line.len() > 160 )
		{
			TacticsLog( title + line )
			line = ""
		}
	}
	if ( line != "" )
		TacticsLog( title + line )
}
