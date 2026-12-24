//=========================================================
// Pilot Bots: strategist (the second brain)
//
// Reads what mp/_pilotbots_learning.nut knows about a human (saved from earlier matches, plus this match so
// far) and turns it into a plan for a bot: how to fight that player and where to look for them. It never
// moves or aims a bot: the bot brain (mp/_pilotbots_ai.nut) asks for the plan and uses it in a few choices
// (temperament, fighting range, flank chance, where to hunt with no lead). No plan, or any error here, and
// the bot plays exactly as without this file.
//
// For now only captains (the "major") use it, against an enemy human (see IsBotCaptainBrain):
// - Style: a player who stands still a lot gets flanked; one who wallruns / jumps a lot is waited for,
//   holding angles; otherwise the captain goes straight at them.
// - Range: the captain fights at the range where the player has lost the most fights against bots.
// - Hunt: with no lead on anyone, the captain heads for where the player likes to be: this match's
//   heat (delayed, see LEARN_HEAT_DELAY: not a wallhack) weighed above the earlier matches on the map.
// Everything is weighed by how much is known: with little data the captain keeps its own rolled style.
//=========================================================

const STRAT_REFRESH			= 10.0		// seconds a plan is reused before being worked out again
const STRAT_LIVE_WEIGHT		= 3.0		// this match's samples count this much more than the saved ones
const STRAT_FULL_SAMPLES	= 240.0		// style samples (seconds of play) for full confidence...
const STRAT_MIN_CONFIDENCE	= 0.35		// ...and the least confidence to change the captain's style
const STRAT_STILL_SHARE		= 0.35		// standing still this share of the time: a camper, flank them
const STRAT_MOBILE_SHARE	= 0.30		// wallrunning / in the air this share: hold angles, let them come
const STRAT_MIN_FIGHTS		= 4.0		// fights (won + lost, all ranges) before picking a range
const STRAT_HUNT_TOP		= 3			// hunt among this many best cells...
const STRAT_HUNT_NEAR		= 700.0		// ...not counting cells this close to the bot (already there)
const STRAT_HUNT_TIME		= 25.0		// a hunt spot is kept this long, or until reached
const STRAT_HUNT_REACHED	= 300.0
const STRAT_HEAT_LIVE		= 3.0		// hunt cell score: this match's heat...
const STRAT_HEAT_SEEN		= 1.0		// ...where the player was in earlier matches...
const STRAT_HEAT_KILLS		= 2.0		// ...and where the player killed from

// Map cell layout, as in mp/_pilotbots_learning.nut (LEARN_C_*)
const STRAT_C_HUMAN_SEEN	= 0
const STRAT_C_HUMAN_KILLS	= 4
const STRAT_C_SLOTS			= 5

// range key -> rangeFactor (scales the weapon's full-damage range, see GetPilotPreferredDist)
::PilotBots_StratRangeFactor <- { near = 0.55, mid = 0.9, far = 1.3 }

function main()
{
	file.plans <- {}		// bot -> { plan, until }
	file.hunts <- {}		// bot -> { pos, until }
	file.logged <- {}		// bot -> plan summary last logged (one line per change)
	file.huntEmptyLogged <- {}	// bot -> true once "nothing known" was logged

	if ( !( "PilotBotsLearning" in getroottable() ) || !::PilotBotsLearning.active || !( "LearnPlayerName" in getroottable() ) )
		return

	Globalize( PilotBots_CaptainPlan )
	Globalize( PilotBots_CaptainHuntGoal )
}

function StratLog( text )
{
	printt( "PilotBots strategist:", text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( "strategist: " + text )
}

//---------------------------------------------------------
// Knowledge about one human
//---------------------------------------------------------
// The value of key/index in the saved data plus STRAT_LIVE_WEIGHT x this match's.
function StratValue( name, key, index )
{
	local total = 0.0
	local saved = ::PilotBotsLearning.players
	if ( ( name in saved ) && ( key in saved[ name ].values ) && index < saved[ name ].values[ key ].len() )
		total += saved[ name ].values[ key ][ index ]
	local live = ::PilotBotsLearning.live
	if ( ( name in live ) && ( key in live[ name ].values ) && index < live[ name ].values[ key ].len() )
		total += live[ name ].values[ key ][ index ] * STRAT_LIVE_WEIGHT
	return total
}

// { confidence, still, mobile, titan, range, rangeWin, fights }: shares of the time spent in each state,
// and the range where the player wins the fewest fights (null if too few fights to tell).
function StratProfile( name )
{
	local states = [ "titan", "wallrun", "air", "still", "sprint", "move" ]
	local counts = {}
	local total = 0.0
	foreach ( state in states )
	{
		counts[ state ] <- StratValue( name, "s " + state, 0 )
		total += counts[ state ]
	}
	local profile = { confidence = min( 1.0, total / STRAT_FULL_SAMPLES ), still = 0.0, mobile = 0.0, titan = 0.0,
		range = null, rangeWin = 0.0, fights = 0.0 }
	if ( total > 0.0 )
	{
		// (Shares of the time on foot for still / mobile: in a titan nobody wallruns.)
		local onFoot = max( 1.0, total - counts.titan )
		profile.still = counts.still / onFoot
		profile.mobile = ( counts.wallrun + counts.air ) / onFoot
		profile.titan = counts.titan / total
	}

	local best = null
	local bestWin = 2.0
	foreach ( range in [ "near", "mid", "far" ] )
	{
		local won = StratValue( name, "e " + range, 0 )
		local lost = StratValue( name, "e " + range, 1 )
		profile.fights += won + lost
		// (One fight won and one lost added to each: a range with a single fight doesn't look decided.)
		local winRate = ( won + 1.0 ) / ( won + lost + 2.0 )
		if ( winRate < bestWin )
		{
			best = range
			bestWin = winRate
		}
	}
	if ( profile.fights >= STRAT_MIN_FIGHTS )
	{
		profile.range = best
		profile.rangeWin = bestWin
	}
	return profile
}

//---------------------------------------------------------
// Captain plan
//---------------------------------------------------------
// The enemy human a captain plays against: the one who has won the most fights this match (one human
// in almost every match with a captain against the player), or null.
function StratChooseHuman( bot )
{
	local best = null
	local bestWins = -1.0
	foreach ( player in GetPlayerArray() )
	{
		if ( !IsValid( player ) || player.IsBot() || !PilotBots_AreEnemies( player, bot ) )
			continue
		local name = LearnPlayerName( player )
		local wins = 0.0
		local live = ::PilotBotsLearning.live[ name ].values
		foreach ( range in [ "near", "mid", "far" ] )
		{
			local key = "e " + range
			if ( key in live )
				wins += live[ key ][0]
		}
		if ( wins > bestWins )
		{
			best = player
			bestWins = wins
		}
	}
	return best
}

// { human, name, temperament, rangeFactor, flankChance, summary }, any of the three choices null to leave
// the bot's own, or null with no enemy human. Reused for STRAT_REFRESH seconds.
function PilotBots_CaptainPlan( bot )
{
	local now = Time()
	if ( ( bot in file.plans ) && now < file.plans[ bot ].until )
		return file.plans[ bot ].plan

	local plan = null
	local human = StratChooseHuman( bot )
	if ( human != null )
	{
		local name = LearnPlayerName( human )
		local profile = StratProfile( name )
		local matches = 0
		local saved = ::PilotBotsLearning.players
		if ( ( name in saved ) && ( "matches" in saved[ name ].values ) )
			matches = saved[ name ].values.matches[0].tointeger()
		// (range: the range key picked, for the captain's announcement; matches: matches known of this player)
		plan = { human = human, name = name, temperament = null, rangeFactor = null, flankChance = null, range = null,
			matches = matches, summary = "" }
		local why = []
		if ( profile.confidence >= STRAT_MIN_CONFIDENCE )
		{
			if ( profile.still >= STRAT_STILL_SHARE )
			{
				plan.temperament = "flanker"
				plan.flankChance = 90
				why.append( "flanker (still " + ( profile.still * 100 ).tointeger() + "%)" )
			}
			else if ( profile.mobile >= STRAT_MOBILE_SHARE )
			{
				plan.temperament = "cautious"
				plan.flankChance = 40
				why.append( "cautious, holds angles (wallrun/air " + ( profile.mobile * 100 ).tointeger() + "%)" )
			}
			else
			{
				plan.temperament = "aggressive"
				why.append( "aggressive (still " + ( profile.still * 100 ).tointeger() + "%, wallrun/air "
					+ ( profile.mobile * 100 ).tointeger() + "%)" )
			}
		}
		else
			why.append( "own style (little data, confidence " + ( profile.confidence * 100 ).tointeger() + "%)" )
		if ( profile.range != null )
		{
			plan.rangeFactor = ::PilotBots_StratRangeFactor[ profile.range ]
			plan.range = profile.range
			why.append( "fights " + profile.range + " (player wins " + ( profile.rangeWin * 100 ).tointeger() + "% there, "
				+ profile.fights.tointeger() + " fights)" )
		}
		else
			why.append( "own range (" + profile.fights.tointeger() + " fights known)" )
		plan.summary = bot.GetPlayerName() + " vs " + name + ":"
		foreach ( i, part in why )
			plan.summary += ( i == 0 ? " " : ", " ) + part
	}

	file.plans[ bot ] <- { plan = plan, until = now + STRAT_REFRESH }
	local summary = plan != null ? plan.summary : bot.GetPlayerName() + ": no enemy human, no plan"
	if ( !( bot in file.logged ) || file.logged[ bot ] != summary )
	{
		file.logged[ bot ] <- summary
		StratLog( summary )
	}
	return plan
}

// Highest score first.
function StratSortByScore( a, b )
{
	if ( a.score > b.score )
		return -1
	return a.score < b.score ? 1 : 0
}

//---------------------------------------------------------
// Captain hunt: where to look for the player with no lead
//---------------------------------------------------------
// A spot where the player likes to be (see the header), or null with nothing known. Kept for
// STRAT_HUNT_TIME or until reached; then another of the best few, so the captain doesn't walk one loop.
function PilotBots_CaptainHuntGoal( bot )
{
	local now = Time()
	local origin = bot.GetOrigin()
	if ( bot in file.hunts )
	{
		local hunt = file.hunts[ bot ]
		if ( now < hunt.until && Distance( origin, hunt.pos ) > STRAT_HUNT_REACHED )
			return hunt.pos
		delete file.hunts[ bot ]
	}

	local plan = PilotBots_CaptainPlan( bot )
	if ( plan == null )
		return null

	// cell -> { score, pos }
	local cells = {}
	local heat = ::PilotBotsLearning.liveHeat[ plan.name ]
	foreach ( cell, entry in heat )
	{
		if ( entry.pos != null )
			cells[ cell ] <- { score = entry.count * STRAT_HEAT_LIVE, live = entry.count * STRAT_HEAT_LIVE, pos = entry.pos }
	}
	foreach ( key, nums in ::PilotBotsLearning.map.values )
	{
		if ( key.find( "c " ) != 0 || nums.len() < STRAT_C_SLOTS + 3 )
			continue
		local score = nums[ STRAT_C_HUMAN_SEEN ] * STRAT_HEAT_SEEN + nums[ STRAT_C_HUMAN_KILLS ] * STRAT_HEAT_KILLS
		local cell = key.slice( 2 )
		if ( cell in cells )
			cells[ cell ].score += score
		else
			cells[ cell ] <- { score = score, live = 0.0, pos = Vector( nums[ STRAT_C_SLOTS ], nums[ STRAT_C_SLOTS + 1 ], nums[ STRAT_C_SLOTS + 2 ] ) }
	}

	local ranked = []
	foreach ( cell, entry in cells )
	{
		if ( entry.score > 0.0 && Distance( origin, entry.pos ) > STRAT_HUNT_NEAR )
			ranked.append( entry )
	}
	if ( ranked.len() == 0 )
	{
		if ( !( bot in file.huntEmptyLogged ) )
		{
			file.huntEmptyLogged[ bot ] <- true
			StratLog( bot.GetPlayerName() + ": nothing known yet about where " + plan.name + " likes to be, roams" )
		}
		return null
	}
	ranked.sort( StratSortByScore )

	// One of the best few, weighed by score.
	local top = min( STRAT_HUNT_TOP, ranked.len() )
	local total = 0.0
	for ( local i = 0; i < top; i++ )
		total += ranked[i].score
	local roll = RandomFloat( 0.0, total )
	local pick = ranked[0]
	for ( local i = 0; i < top; i++ )
	{
		roll -= ranked[i].score
		if ( roll <= 0.0 )
		{
			pick = ranked[i]
			break
		}
	}
	file.hunts[ bot ] <- { pos = pick.pos, until = now + STRAT_HUNT_TIME }
	StratLog( bot.GetPlayerName() + " hunts " + plan.name + " at " + pick.pos.x.tointeger() + " " + pick.pos.y.tointeger()
		+ " " + pick.pos.z.tointeger() + " (score " + pick.score.tointeger() + ": this match " + pick.live.tointeger()
		+ ", earlier matches " + ( pick.score - pick.live ).tointeger() + "; " + cells.len() + " cells known, "
		+ Distance( origin, pick.pos ).tointeger() + " away)" )
	return pick.pos
}
