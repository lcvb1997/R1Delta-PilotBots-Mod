//=========================================================
// Bot slot manager
// Fills the match with script-driven pilot bots up to delta_bot_fill_target
// (humans + bots). Bots join as soon as the first human connects, so the match starts
// with them; a bot leaves whenever a human joins and comes back when one leaves.
//=========================================================

const BOT_RECONCILE_DELAY = 1.0
// BotCreate fails when the engine has no free client slot (e.g. a human still loading the map holds
// one). The reconcile is tried again after this delay, a few times, instead of leaving the bot out.
const BOT_CREATE_RETRY_DELAY = 5.0
const BOT_CREATE_MAX_RETRIES = 6
// The bot count and the team split are checked again this often, so a bot lost on the way (a failed
// create, a kick that raced a join) comes back and the teams don't stay 6 vs 4.
const BOT_CHECK_INTERVAL = 10.0
// Private match bot count (pm_bot_count, see ui/menu_mode_select.nut); kept here rather than in
// _consts.nut so mods that replace _consts.nut don't remove them.
const BOT_PM_COUNT_MAX = 10
const BOT_PM_COUNT_DEFAULT = 10	// private matches without the setting applied
// Captains (Frontier Overhaul, Attrition and Hardpoint): a bot that replaces one of its team's dead bots, one in the whole
// match at a time. Against the player only when one human is playing (alone against bots): the bots'
// team gets one after losing this many bots. For the player: a human's team that falls this far behind
// on score gets one (GetBotCaptainAssistDeficit). It arrives in a titan (titanfall, see ShouldSpawnAsTitan in
// sv_pilotbots.nut; the first captain of the match waits for the first titan) with amped weapons and
// more health and shield, wears the captain model on foot and plays at the elite lethality
// (BOT_CAPTAIN_LETHALITY in _pilotbots_ai). One per team at a time; when it dies it leaves, a regular
// bot takes its slot, and the count starts over.
const BOT_CAPTAIN_LOSSES_NORMAL		= 8
const BOT_CAPTAIN_LOSSES_HIGH		= 6
const BOT_CAPTAIN_LOSSES_VERY_HIGH	= 5
const BOT_CAPTAIN_MODEL_CHECK		= 0.5	// the set file puts the pilot model back (respawn, leaving the titan)
const BOT_CAPTAIN_TITAN_HEALTH_SCALE	= 1.5	// captain titans: health...
const BOT_CAPTAIN_TITAN_SHIELD_SCALE	= 2.0	// ...and shield
// A human's team this far behind gets a captain: a share of the score limit, 50 of Attrition's 300
// (playlists.txt AT_scorelimit; the private match setting can change it, e.g. 100 gives 17), 67 of
// Hardpoint's 400 (CP_scorelimit)...
const BOT_CAPTAIN_ASSIST_DEFICIT_FRAC	= 0.1667
const BOT_CAPTAIN_ASSIST_DEFICIT_MIN	= 5		// ...never under this
const BOT_CAPTAIN_ASSIST_DEFICIT		= 50	// ...and this with no score limit
// Not once the leading team is this close to the limit: the match would be over before it got there.
const BOT_CAPTAIN_ASSIST_LATE_FRAC		= 0.9
const BOT_CAPTAIN_COOLDOWN			= 60.0	// after a captain dies, no new one for this long
const BOT_CAPTAIN_VS_BOT_TITAN_DAMAGE	= 1.5	// a captain's damage to bot titans (never a human's titan)
const BOT_CAPTAIN_TITAN_RECALL_DELAY	= 15.0	// a captain still alive this long after losing its titan gets a new one

function main()
{
	Globalize( IsManagedBot )
	Globalize( BotManagerEnabledForMode )
	Globalize( GetBotFillTarget )
	Globalize( BotRandomizeLoadouts )
	Globalize( IsBotCaptain )

	RegisterSignal( "BotReconcile" )

	level.managedBots <- {}
	// Names of bots inside BotCreate: the engine runs the connect/first-spawn callbacks
	// before BotCreate returns, so this is how IsManagedBot recognises them that early.
	level.pendingBotNames <- {}
	level.botsBeforeCreate <- null	// inside BotCreate: the bots there before it (see AddManagedBot)
	file.reconcileQueued <- false
	file.watchStarted <- false
	file.createRetries <- 0
	file.creatingCaptain <- false	// inside BotCreate for a captain (see BotManager_OnClientConnected)
	level.botCaptainLosses <- {}	// team -> bots lost to the enemy since the last captain
	level.botCaptainQueued <- {}	// team -> why a captain is coming in ("enemy" / "assist"), or false (see BotCaptainSwap)
	file.captainCooldownUntil <- 0.0
	level.botCaptainTitanSeen <- false	// a titan has been in the match (see AnyTitanInMatch)
	foreach ( team in [ TEAM_IMC, TEAM_MILITIA ] )
	{
		level.botCaptainLosses[ team ] <- 0
		level.botCaptainQueued[ team ] <- false
	}

	if ( !BotManagerEnabledForMode() )
	{
		printt( "BotManager: disabled for game mode", GameRules.GetGameMode() )
		return
	}

	// Bots spawn as pilots and call titans themselves (ShouldSpawnAsTitan answers !PilotBot for bots).
	// Titan Brawl and the modes like it are titans only: there they spawn in one like everybody else.
	if ( IsBotTitanOnlyMode() )
		FlagClear( "PilotBot" )
	else
		FlagSet( "PilotBot" )

	PrecacheModel( TEAM_IMC_CAPTAIN_MDL )
	PrecacheModel( TEAM_MILITIA_CAPTAIN_MDL )

	AddCallback_OnClientConnected( BotManager_OnClientConnected )
	AddCallback_OnClientDisconnected( BotManager_OnClientDisconnected )
	AddCallback_OnPlayerKilled( BotManager_OnPlayerKilled )
	AddClientCommandCallback( "PilotBotsBannerReady", BotCaptain_ClientCommand_BannerReady )
	AddDamageCallback( "player", BotCaptain_OnTitanDamaged )
	AddDamageCallback( "npc_titan", BotCaptain_OnTitanDamaged )
	thread BotManager_GameStateWatchThread()
}

// Not AddCallback_GameStateEnter: SetGameState runs those from a table keyed by function name, in
// table order, and one more name reshuffles the game's own. Frontier Defense on Dig Site then ran
// CoopTD_Prematch before ClassicMP_Dropship_PrematchCallback had set the intro length ("arith op +
// between 'float' and 'null'" in CoopTD_Prematch): no waves, a 15 minute wait, and a win. Fine without
// PilotBots. SetGameState signals GameStateChange on level.ent (state already set) before its callbacks.
function BotManager_GameStateWatchThread()
{
	wait 0
	while ( true )
	{
		level.ent.WaitSignal( "GameStateChange" )
		local state = GetGameState()
		if ( state == eGameState.WaitingForPlayers || state == eGameState.Prematch || state == eGameState.Playing )
			BotManager_OnMatchStateEnter()
	}
}

function BotManager_OnMatchStateEnter()
{
	if ( !file.watchStarted )
	{
		file.watchStarted = true
		thread BotFillTargetWatchThread()
	}
	QueueBotReconcile()
}

// delta_bot_fill_target can be changed from the console mid-match; nothing else would notice it.
// Also reconciles every BOT_CHECK_INTERVAL.
function BotFillTargetWatchThread()
{
	local lastTarget = GetBotFillTarget()
	local nextCheck = Time() + BOT_CHECK_INTERVAL
	while ( true )
	{
		wait 1.0
		local target = GetBotFillTarget()
		if ( target != lastTarget )
		{
			printt( "BotManager: fill target changed to", target )
			lastTarget = target
			QueueBotReconcile()
		}
		else if ( Time() >= nextCheck )
		{
			QueueBotReconcile()
		}
		else
		{
			continue
		}
		nextCheck = Time() + BOT_CHECK_INTERVAL
	}
}

// A dead bot can change sides without anyone seeing it go (see RebalanceBotTeams).
function BotManager_OnPlayerKilled( player, damageInfo )
{
	try { BotCaptain_LogKill( player, damageInfo ) }
	catch ( e ) { BotCaptainLog( "BotManager: captain kill log failed: " + e ) }
	if ( !IsManagedBot( player ) )
		return
	BotCaptain_OnBotKilled( player, damageInfo )
	QueueBotReconcile()
}

function BotManagerEnabledForMode()
{
	// The bot natives come from tier0.dll (server/ai/bot_control.cpp). Without them (an older
	// tier0.dll) these scripts do nothing and the game behaves like stock.
	if ( !( "BotCreate" in getroottable() ) )
		return false

	// Capture Point is played as an objective mode (see GetObjectivePoint in _pilotbots_ai).
	// Frontier Defense (coop): every bot joins the players' team against the AI waves and defends
	// the harvester (see GetDefenseGoal in _pilotbots_ai).
	switch ( GameRules.GetGameMode() )
	{
		case ATTRITION:
		case TEAM_DEATHMATCH:
		case CAPTURE_POINT:
		case COOPERATIVE:
		case TITAN_BRAWL:
		// (The names, not the constants: a mod's own older _consts.nut may not have them.)
		case "ps":				// Pilot Skirmish
		case "lf":				// Live Fire
		case "ttdm_turbo":		// Titan Brawl Turbo
		case "ttdm_auto":		// Titan Brawl Auto
		case "ffa":				// Free For All, and the modes built on it:
		case "gg":				// Gun Game
		case "bce":				// Burn Card Escalation
		case "tffa":			// Titan Free For All
		case "tffa_turbo":		// Titan Free For All Turbo
			return true
		case "fireteam":		// Attrition Fireteam: four teams of three
		case "wffa":			// Wingman FFA: eight teams of two
			return PilotBots_IsMultiTeam()
	}
	return false
}

function IsBotTitanOnlyMode()
{
	switch ( GameRules.GetGameMode() )
	{
		case TITAN_BRAWL:
		case "ttdm_turbo":
		case "ttdm_auto":
		case "tffa":
		case "tffa_turbo":
			return true
	}
	return false
}

// Live Fire, a round under way: whoever comes in now has missed it (one life a round; a player who still
// hasn't spawned after the first seconds is eliminated). Bots come in between rounds.
function IsBotRoundClosed()
{
	return GameRules.GetGameMode() == "lf" && GetGameState() == eGameState.Playing
}

function IsManagedBot( player )
{
	if ( player in level.managedBots )
		return true
	if ( !player.IsBot() )
		return false
	if ( level.botsBeforeCreate != null && !( player in level.botsBeforeCreate ) )
		return true
	return player.GetPlayerName() in level.pendingBotNames
}

function GetBotFillTarget()
{
	local target = GetConVarInt( "delta_bot_fill_target" )
	if ( target <= 0 )
		return 0

	// Always keep one slot open so a human can connect; the bot leaves right after.
	// (Not in Frontier Defense, see GetDesiredBotCount.)
	local maxPlayers = GetCurrentPlaylistVarInt( "max players", 12 )
	return min( target, GameRules.GetGameMode() == COOPERATIVE ? maxPlayers : maxPlayers - 1 )
}

// How many bots the match should have with this many humans. The private match settings
// (bot_count, 0-10, see the match settings menu; 10 in a private match until set) ask for that many
// bots, as long as there's room; outside private matches delta_bot_fill_target fills up to a total of
// humans + bots. Either way bots are
// spread over the teams by GetTeamNeedingPlayer, and one slot is always kept open for a human.
// slotHumans: humans holding a client slot, including the ones still loading the map and the ones
// the server is expecting (GetPendingClientsCount); they aren't in GetPlayerArray yet, but a bot
// can't have their slot.
function GetDesiredBotCount( humanCount, slotHumans )
{
	// No humans, no bots: an empty server stays empty (and can hibernate).
	if ( humanCount == 0 )
		return 0

	// Frontier Defense is made for a full squad of 4: bots fill every slot there (whoever is still
	// loading holds theirs, see slotHumans), so a solo player gets three bots, not two.
	// With Frontier Overhaul (a single-player modpack) too: the match fills up, 6 vs 6 with one human,
	// and no slot is kept open for another human to join.
	local fullFill = "GetRandomPilotName" in getroottable()
	local reserved = ( GameRules.GetGameMode() == COOPERATIVE || fullFill ) ? 0 : 1
	local maxPlayers = GetCurrentPlaylistVarInt( "max players", 12 )
	// Fireteam and Wingman FFA: never more players than their teams hold.
	if ( PilotBots_IsMultiTeam() )
		maxPlayers = min( maxPlayers, GetMultiTeamCount() * GetMultiTeamSize() )
	local room = maxPlayers - reserved - max( humanCount, slotHumans )

	// A private match where the setting was never applied gets the menu's default.
	local count = GetCurrentPlaylistVarInt( "bot_count", -1 )
	if ( count < 0 && IsPrivateMatch() )
		count = BOT_PM_COUNT_DEFAULT
	// Frontier Overhaul: the menu's top value (and no setting at all) means as many as fit.
	if ( fullFill && ( count < 0 || count >= BOT_PM_COUNT_MAX ) )
		return max( 0, room )
	if ( count < 0 )
		return max( 0, min( GetBotFillTarget() - humanCount, room ) )

	return max( 0, min( min( count, BOT_PM_COUNT_MAX ), room ) )
}

// Humans with a client slot: connected, connecting, and expected by the server.
function GetSlotHumanCount()
{
	local count = 0
	foreach ( player in GetConnectingAndConnectedPlayerArray() )
	{
		if ( !player.IsBot() )
			count++
	}
	if ( "GetPendingClientsCount" in getroottable() )
		count += GetPendingClientsCount()
	return count
}

function BotManager_OnClientConnected( player )
{
	if ( !player.IsBot() )
	{
		QueueBotReconcile()
		return
	}

	// The stock connect code gives every bot the same template (SetBotPilotLoadout/SetBotTitanLoadout)
	// right before these callbacks, and bot_randomize_loadout is answered 0 (sv_pilotbots.nut), so
	// this is where a managed bot gets its own loadout. Once: the callbacks can run twice for a bot.
	if ( file.creatingCaptain && IsManagedBot( player ) && !( "botCaptain" in player.s ) )
		player.s.botCaptain <- true

	if ( IsManagedBot( player ) && !( "pilotBotsLoadoutRolled" in player.s ) )
	{
		player.s.pilotBotsLoadoutRolled <- true
		try
		{
			BotRandomizeLoadouts( player )
		}
		catch ( e )
		{
			printt( "BotManager: loadout roll failed for", player.GetPlayerName(), e )
			if ( "PilotBotsLog" in getroottable() )
				PilotBotsLog( "BotManager: loadout roll failed for " + player.GetPlayerName() + ": " + e )
		}
	}
}

function BotManager_OnClientDisconnected( player )
{
	if ( player in level.managedBots )
		delete level.managedBots[ player ]

	if ( !player.IsBot() )
		QueueBotReconcile()
}

function QueueBotReconcile()
{
	if ( file.reconcileQueued )
		return

	file.reconcileQueued = true
	thread BotReconcileThread()
}

function BotReconcileThread()
{
	// Let connects/disconnects settle so counts are not off by the player in transit.
	wait BOT_RECONCILE_DELAY
	file.reconcileQueued = false

	local state = GetGameState()
	// Filling during WaitingForPlayers lets both teams be populated right away, so the
	// match leaves the lobby wait as soon as the first human is in.
	if ( state < eGameState.WaitingForPlayers || state >= eGameState.WinnerDetermined )
		return
	// The bots were just kicked for a map change (sv_pilotbots.nut).
	if ( ( "PilotBots_LeavingMapUntil" in getroottable() ) && Time() < PilotBots_LeavingMapUntil )
		return

	AdoptOrphanBots()

	local humans = []
	local bots = []
	foreach ( player in GetPlayerArray() )
	{
		if ( player.IsBot() )
		{
			if ( player in level.managedBots )
				bots.append( player )
		}
		else
		{
			humans.append( player )
		}
	}

	local slotHumans = GetSlotHumanCount()
	local desiredBots = GetDesiredBotCount( humans.len(), slotHumans )

	// Bots are removed right away, alive or dead: a joining human must never wait for a slot.
	for ( local i = bots.len() - 1; i >= 0; i-- )
	{
		if ( !IsValid( bots[ i ] ) )
			bots.remove( i )
	}

	// The kick goes through the command buffer, so the team counts don't drop until later: keep our
	// own, or two humans joining at once (one per team) would both take a bot off the same team.
	local teamCounts = {}
	foreach ( team in GetBotTeams() )
		teamCounts[ team ] <- PilotBots_IsMultiTeam() ? GetPlayerArrayOfTeam( team ).len() : GetTeamPlayerCount( team )
	local countChanged = bots.len() != desiredBots
	while ( bots.len() > desiredBots )
	{
		local bot = ChooseBotToRemove( bots, teamCounts )
		ArrayRemove( bots, bot )
		local team = bot.GetTeam()
		if ( team in teamCounts )
			teamCounts[ team ]--
		RemoveManagedBot( bot )
	}

	// Live Fire: missing bots wait for the next round (its Prematch queues a reconcile).
	if ( bots.len() < desiredBots && IsBotRoundClosed() )
		return

	for ( local count = bots.len(); count < desiredBots; count++ )
	{
		local team = GetTeamNeedingPlayer()
		local captain = team in level.botCaptainQueued && level.botCaptainQueued[ team ] != false
		if ( AddManagedBot( team, captain ) )
			continue

		// No point trying the rest now: the engine is out of slots. Come back for them later.
		BotCreateFailed( humans.len(), slotHumans, count, desiredBots )
		return
	}
	file.createRetries = 0
	if ( countChanged && ( "PilotBots_RefreshAutoTitans" in getroottable() ) )
	{
		try { PilotBots_RefreshAutoTitans() }
		catch ( e ) { printt( "BotManager: Titan Brawl Auto roster refresh failed:", e ) }
	}

	if ( !countChanged && !BotCaptainSwap( bots ) )
		RebalanceBotTeams( bots )
}

// Bots come and go as humans join, leave and switch sides, and that can leave the teams 2+ apart,
// e.g. 4 humans + 2 bots against 4 bots. A dead bot on the bigger team leaves and the next pass brings
// one in on the smaller team (GetTeamNeedingPlayer): 6 vs 5 again. Living bots are left alone.
function RebalanceBotTeams( bots )
{
	// (Nor with no teams to even out, where leaving would also cost the bot its score, nor with more than two.
	// Live Fire: mid-round the replacement couldn't come in.)
	if ( GameRules.GetGameMode() == COOPERATIVE || PilotBots_IsFFA() || PilotBots_IsMultiTeam() || IsBotRoundClosed() )
		return

	local imcCount = GetTeamPlayerCount( TEAM_IMC )
	local militiaCount = GetTeamPlayerCount( TEAM_MILITIA )
	local diff = imcCount - militiaCount
	if ( diff < 2 && diff > -2 )
		return

	local bigTeam = diff > 0 ? TEAM_IMC : TEAM_MILITIA
	foreach ( bot in bots )
	{
		if ( bot.GetTeam() != bigTeam || IsAlive( bot ) )
			continue

		local text = "BotManager: teams " + imcCount + " IMC vs " + militiaCount + " Militia, moving "
			+ bot.GetPlayerName() + " to the other side"
		printt( text )
		if ( "PilotBotsLog" in getroottable() )
			PilotBotsLog( text )

		RemoveManagedBot( bot )
		QueueBotReconcile()
		return
	}
}

function BotCreateFailed( humanCount, slotHumans, botCount, desiredBots )
{
	file.createRetries++
	// The periodic check keeps trying; the log only gets the first few.
	if ( file.createRetries > BOT_CREATE_MAX_RETRIES )
		return

	local text = "BotManager: failed to create bot " + ( botCount + 1 ) + " of " + desiredBots
		+ " (humans " + humanCount + ", humans with a slot " + slotHumans
		+ ", players " + GetConnectingAndConnectedPlayerArray().len()
		+ ", max players " + GetCurrentPlaylistVarInt( "max players", 12 )
		+ ", state " + GetGameState() + "), try " + file.createRetries + " of " + BOT_CREATE_MAX_RETRIES
	printt( text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( text )

	if ( file.createRetries <= BOT_CREATE_MAX_RETRIES )
		thread BotCreateRetryThread()
}

function BotCreateRetryThread()
{
	wait BOT_CREATE_RETRY_DELAY
	QueueBotReconcile()
}

function AnyHumanDead()
{
	foreach ( player in GetPlayerArray() )
	{
		if ( !player.IsBot() && !IsAlive( player ) )
			return true
	}
	return false
}

// The teams players can be on in this mode.
function GetBotTeams()
{
	return PilotBots_IsMultiTeam() ? GetMultiTeams() : [ TEAM_IMC, TEAM_MILITIA ]
}

function GetTeamNeedingPlayer()
{
	// Fireteam / Wingman FFA: the team the mode would give a player who joins now (Fireteam: the emptiest,
	// Wingman FFA: the first with room, so a human alone gets a wingman). BotCreate puts the bot on it and
	// the mode keeps whoever arrives on one of its teams.
	if ( PilotBots_IsMultiTeam() )
	{
		local counts = {}
		foreach ( team in GetMultiTeams() )
			counts[ team ] <- GetPlayerArrayOfTeam( team ).len()
		return PickMultiTeam( counts )
	}
	// Frontier Defense: one team of players (level.nv.attackingTeam), the other side is the AI waves.
	if ( GameRules.GetGameMode() == COOPERATIVE )
		return level.nv.attackingTeam
	return GetTeamPlayerCount( TEAM_IMC ) <= GetTeamPlayerCount( TEAM_MILITIA ) ? TEAM_IMC : TEAM_MILITIA
}

// Remove from the larger team so the human who just joined keeps teams even.
// Within that team prefer a dead bot, then a pilot, and leave titan bots for last.
// teamCounts: players per team, minus the bots already being kicked this pass.
function ChooseBotToRemove( bots, teamCounts )
{
	local biggest = 0
	foreach ( team, count in teamCounts )
		biggest = max( biggest, count )
	// (Even: off the IMC, as always.)
	local preferredTeam = null
	foreach ( team in GetBotTeams() )
	{
		if ( preferredTeam == null && teamCounts[ team ] == biggest )
			preferredTeam = team
	}
	local wingmen = GameRules.GetGameMode() == "wffa"

	local best = null
	local bestScore = -1
	foreach ( bot in bots )
	{
		local score = 0
		local team = bot.GetTeam()
		// Wingman FFA: a bot on its own first, then one of a pair of bots, a human's wingman last.
		if ( wingmen )
			score += TeamHasHuman( team ) ? 0 : ( ( team in teamCounts ) && teamCounts[ team ] <= 1 ? 8 : 4 )
		else if ( team == preferredTeam )
			score += 4
		if ( !IsAlive( bot ) )
			score += 2
		else if ( !bot.IsTitan() )
			score += 1

		if ( score > bestScore )
		{
			best = bot
			bestScore = score
		}
	}
	return best
}

function AddManagedBot( team, captain = false )
{
	local requestedName = captain ? GenerateCaptainName() : GenerateBotName( team )
	// BotCreate hands back the name we asked for, but the engine renames a bot whose name is still
	// held by a client slot (a bot kicked a moment ago is still disconnecting): "(1)Pilot Osman". By
	// name alone that bot was never recognised: it spawned without a think thread and stood there.
	// So the bot is also known as the one that wasn't there before the call.
	local botsBefore = {}
	foreach ( player in GetConnectingAndConnectedPlayerArray() )
	{
		if ( player.IsBot() )
			botsBefore[ player ] <- true
	}
	level.pendingBotNames[ requestedName ] <- true
	level.botsBeforeCreate = botsBefore
	file.creatingCaptain = captain
	local name = ""
	try
	{
		name = BotCreate( team, requestedName )
	}
	catch ( e )
	{
		printt( "BotManager: BotCreate failed:", e )
	}
	level.botsBeforeCreate = null
	file.creatingCaptain = false
	delete level.pendingBotNames[ requestedName ]

	if ( name == "" )
		return false

	foreach ( player in GetConnectingAndConnectedPlayerArray() )
	{
		if ( player.IsBot() && !( player in botsBefore ) && !( player in level.managedBots ) )
		{
			level.managedBots[ player ] <- true
			if ( captain )
				BotCaptainArrived( player, team )
			if ( player.GetPlayerName() != name )
			{
				local text = "BotManager: bot '" + name + "' came in as '" + player.GetPlayerName() + "'"
				printt( text )
				if ( "PilotBotsLog" in getroottable() )
					PilotBotsLog( text )
			}
			return true
		}
	}

	// Created but not found: it isn't counted as ours, so the next reconcile would add one more.
	local text = "BotManager: bot '" + name + "' created but not found among the players"
	printt( text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( text )
	return true
}

// A bot we don't know: it respawns at the map's default spawn (bots skip the spawn search unless
// managed, see RespawnTitanPilot) and has no think thread, so it stands there to be shot: "(1)Pilot Eta"
// on Box, a second bot under a name Frontier Overhaul's renaming had already given out. Whatever
// brought it in, it becomes one of ours: counted, spawned like the others, and BotThinkWatchdog
// starts its think thread.
function AdoptOrphanBots()
{
	foreach ( player in GetPlayerArray() )
	{
		if ( !player.IsBot() || player in level.managedBots )
			continue
		local team = player.GetTeam()
		if ( !ArrayContains( GetBotTeams(), team ) )
			continue
		level.managedBots[ player ] <- true
		local text = "BotManager: adopted unmanaged bot '" + player.GetPlayerName() + "' (team " + team
			+ ", alive " + IsAlive( player ) + ", " + GetPlayerArray().len() + " players)"
		printt( text )
		if ( "PilotBotsLog" in getroottable() )
			PilotBotsLog( text )
		if ( !( "pilotBotsLoadoutRolled" in player.s ) )
		{
			player.s.pilotBotsLoadoutRolled <- true
			try { BotRandomizeLoadouts( player ) }
			catch ( e ) { printt( "BotManager: loadout roll failed for", player.GetPlayerName(), e ) }
		}
	}
}

function RemoveManagedBot( bot )
{
	if ( bot in level.managedBots )
		delete level.managedBots[ bot ]

	BotClearInput( bot )
	ServerCommand( "kickid " + bot.GetUserId() )
}

//---------------------------------------------------------
// Names
//---------------------------------------------------------
const BOT_NAME_MAX_LEN = 31

function PickRandom( array )
{
	return array[ RandomInt( array.len() ) ]
}

// Frontier Overhaul has its own pilot names per team (GetRandomPilotName, "Pilot Eta" / "Pilot Gundyr"):
// those when it's installed, ours otherwise. Its list repeats names, so they're checked like ours: a
// name already taken came in as "(1)Pilot Eta".
function GenerateBotName( team )
{
	local useFrontierNames = "GetRandomPilotName" in getroottable()
	// (It only knows the two teams.)
	if ( team != TEAM_IMC && team != TEAM_MILITIA )
		team = RandomInt( 2 ) == 0 ? TEAM_IMC : TEAM_MILITIA
	local name = useFrontierNames ? GetRandomPilotName( team ) : GenerateAnyBotName()
	for ( local attempt = 0; attempt < 10 && !BotNameAvailable( name ); attempt++ )
		name = useFrontierNames ? GetRandomPilotName( team ) : GenerateAnyBotName()

	if ( !BotNameAvailable( name ) )
		name = name + RandomInt( 1000 )

	if ( name.len() > BOT_NAME_MAX_LEN )
		name = name.slice( 0, BOT_NAME_MAX_LEN )
	return name
}

function GenerateAnyBotName()
{
	switch ( RandomInt( 3 ) )
	{
		case 0:
			return GenerateGamertag()
		case 1:
			return GenerateCallsign()
	}
	return GenerateFrontierName()
}

function BotNameAvailable( name )
{
	if ( name in level.pendingBotNames )
		return false

	// Connecting and disconnecting clients hold their names too.
	foreach ( player in GetConnectingAndConnectedPlayerArray() )
	{
		if ( player.GetPlayerName() == name )
			return false
	}
	return true
}

// Online-player style: xNightHawk, Viper_77, darkghost99, TheRaptorTV
function GenerateGamertag()
{
	local prefixes = [ "x", "The", "Dark", "Lil", "Mr", "Big", "Its", "Real", "Pro", "Sir", "Hyper", "Toxic" ]
	local words = [ "Viper", "NightHawk", "Ghost", "Raptor", "Shadow", "Blaze", "Phantom", "Reaper", "Falcon", "Havoc",
		"Venom", "Nova", "Striker", "Wolf", "Cobra", "Titan", "Pulse", "Rogue", "Frost", "Onyx", "Specter", "Bandit",
		"Jackal", "Nomad", "Hunter", "Sniper", "Rocket", "Ninja", "Panda", "Tornado", "Kraken", "Vortex", "Glitch",
		"Pixel", "Blitz", "Comet", "Fury", "Banshee", "Cyclone", "Wraith" ]
	local seconds = [ "Runner", "Slayer", "King", "Hawk", "Fox", "Storm", "Shot", "Byte", "Strike", "Rider", "Main", "Gamer" ]
	local suffixes = [ "77", "99", "01", "13", "420", "1337", "007", "TV", "YT", "BR", "Pro", "X", "2k", "_GG" ]

	local name = PickRandom( words )
	if ( RandomInt( 3 ) == 0 )
		name = name + PickRandom( seconds )
	if ( RandomInt( 3 ) == 0 )
		name = PickRandom( prefixes ) + name

	local roll = RandomInt( 4 )
	if ( roll == 0 )
		name = name + "_" + PickRandom( suffixes )
	else if ( roll == 1 )
		name = name + PickRandom( suffixes )
	else if ( roll == 2 )
		name = name + RandomInt( 100 )

	if ( RandomInt( 5 ) == 0 )
		name = name.tolower()
	return name
}

// Titanfall style: Sgt. Blackwood, Raptor-6, Lt. Kane, Echo Mercer
function GenerateCallsign()
{
	local ranks = [ "Pvt.", "Cpl.", "Sgt.", "SSgt.", "Lt.", "Capt.", "Maj.", "Col.", "Cmdr." ]
	local codenames = [ "Raptor", "Echo", "Bravo", "Hammer", "Anvil", "Talon", "Saber", "Vulture", "Jester", "Warden",
		"Halo", "Zulu", "Sierra", "Kilo", "Mako", "Bolt", "Ranger", "Outlaw", "Hydra", "Lancer" ]

	switch ( RandomInt( 3 ) )
	{
		case 0:
			return PickRandom( ranks ) + " " + PickRandom( GetBotSurnames() )
		case 1:
			return PickRandom( codenames ) + "-" + ( RandomInt( 9 ) + 1 )
	}
	return PickRandom( codenames ) + " " + PickRandom( GetBotSurnames() )
}

// Frontier style: Elena Castro, Pilot Hudson, Marauder 2-1, Santiago [MCOR], Yuma Actual
function GenerateFrontierName()
{
	local firstNames = [ "Elena", "Marco", "Rafael", "Isabel", "Tomas", "Nadia", "Victor", "Mara", "Owen", "Rhea",
		"Dmitri", "Ana", "Hector", "Jun", "Felix", "Iris", "Mateo", "Leon", "Sofia", "Ezra", "Yara", "Andre",
		"Lucas", "Daniel", "Kai", "Teresa", "Samuel", "Ines", "Gabriel", "Lena" ]
	// IMC and Militia units, ships and Frontier worlds
	local units = [ "Marauder", "Frontier", "Typhon", "Demeter", "Harmony", "Hammond", "Odyssey", "Redeye",
		"Bastion", "Yuma", "Boneyard", "Outpost", "Nexus", "Relic", "Colony", "Fracture", "Freeport", "Sentinel" ]
	local tags = [ "[IMC]", "[MCOR]", "[6-4]", "[APEX]", "[MRC]", "[SRS]" ]
	local pilotRanks = [ "Pilot", "Pilot", "Ace", "Rifleman", "Vanguard" ]

	switch ( RandomInt( 5 ) )
	{
		case 0:		// Elena Castro
			return PickRandom( firstNames ) + " " + PickRandom( GetBotSurnames() )
		case 1:		// Pilot Hudson
			return PickRandom( pilotRanks ) + " " + PickRandom( GetBotSurnames() )
		case 2:		// Marauder 2-1, Typhon-4
			return PickRandom( units ) + ( RandomInt( 2 ) == 0 ? " " + ( RandomInt( 6 ) + 1 ) + "-" + ( RandomInt( 9 ) + 1 ) : "-" + ( RandomInt( 9 ) + 1 ) )
		case 3:		// Santiago [MCOR]
			return PickRandom( GetBotSurnames() ) + " " + PickRandom( tags )
	}
	return PickRandom( units ) + " " + PickRandom( [ "Actual", "Lead", "Two", "Three", "Six" ] )
}

function GetBotSurnames()
{
	return [ "Blackwood", "Kane", "Mercer", "Reyes", "Voss", "Hale", "Bishop", "Cross", "Steele",
		"Ward", "Drake", "Rourke", "Navarro", "Okafor", "Sato", "Ivanov", "Novak", "Silva", "Holt", "Briggs", "Vance",
		"Kowalski", "Mbeki", "Larsen", "Ortega", "Costa", "Fischer", "Tanaka", "Ramos",
		"Castro", "Hudson", "Marques", "Santiago", "Alphonse", "Moreau", "Delgado", "Rocha", "Abara", "Kessler",
		"Lindqvist", "Okoro", "Petrov", "Quintero", "Soto", "Varga", "Whitlock", "Yilmaz", "Zhou", "Ferreira" ]
}

//---------------------------------------------------------
// Loadouts: rolled once when the bot connects and kept for the whole match
//---------------------------------------------------------
function BotRandomizeLoadouts( player )
{
	local pilotTable = player.playerClassData[ level.pilotClass ]
	BotRollLoadout( pilotTable, false )
	pilotTable.passive1 <- PassiveBitfieldFromEnum( PickRandomItemRef( itemType.PILOT_PASSIVE1 ) )
	pilotTable.passive2 <- PassiveBitfieldFromEnum( PickRandomItemRef( itemType.PILOT_PASSIVE2 ) )
	OverrideBotLoadout( pilotTable, false )

	local titanTable = player.playerClassData[ "titan" ]
	BotRollLoadout( titanTable, true )
	titanTable.passive1 <- PassiveBitfieldFromEnum( PickRandomItemRef( itemType.TITAN_PASSIVE1 ) )
	titanTable.passive2 <- PassiveBitfieldFromEnum( PickRandomItemRef( itemType.TITAN_PASSIVE2 ) )
	OverrideBotLoadout( titanTable, true )
	// After OverrideBotLoadout: it clears the mods.
	if ( IsBotCaptain( player ) )
		BotApplyCaptainLoadout( player )

	printt( "BotManager:", player.GetPlayerName(), "pilot", pilotTable.primaryWeapon, pilotTable.secondaryWeapon,
		pilotTable.sidearmWeapon, pilotTable.offhandWeapons[0].weapon, pilotTable.offhandWeapons[1].weapon,
		"| titan", titanTable.playerSetFile, titanTable.primaryWeapon, titanTable.offhandWeapons[0].weapon,
		titanTable.offhandWeapons[1].weapon )
}

// Same picks as the stock RandomizeBotLoadout (_utility.nut), but with RandomInt: that one uses
// Squirrel's rand(), which is never seeded, so every match would roll the same loadouts.
function BotRollLoadout( table, isTitan )
{
	table.primaryWeapon = PickRandomItemRef( isTitan ? itemType.TITAN_PRIMARY : itemType.PILOT_PRIMARY )
	table.primaryWeaponMods = BotRandomWeaponMods( table.primaryWeapon )
	if ( !isTitan )
	{
		table.secondaryWeapon = PickRandomItemRef( itemType.PILOT_SECONDARY )
		local secondaryMods = BotRandomWeaponMods( table.secondaryWeapon )
		if ( "secondaryWeaponMods" in table )
			table.secondaryWeaponMods = secondaryMods
		else
			table.secondaryWeaponMods <- secondaryMods
		table.sidearmWeapon = PickRandomItemRef( itemType.PILOT_SIDEARM )
		local sidearmMods = BotRandomWeaponMods( table.sidearmWeapon )
		if ( "sidearmWeaponMods" in table )
			table.sidearmWeaponMods = sidearmMods
		else
			table.sidearmWeaponMods <- sidearmMods
	}
	table.offhandWeapons[0].weapon = PickRandomItemRef( isTitan ? itemType.TITAN_ORDNANCE : itemType.PILOT_ORDNANCE )
	table.offhandWeapons[0].mods = BotRandomWeaponMods( table.offhandWeapons[0].weapon )
	table.offhandWeapons[1].weapon = PickRandomItemRef( isTitan ? itemType.TITAN_SPECIAL : itemType.PILOT_SPECIAL )
	table.offhandWeapons[1].mods = BotRandomWeaponMods( table.offhandWeapons[1].weapon )
	local setFile = BotPickSetFile( isTitan )
	if ( setFile != null )
		table.playerSetFile = setFile
}

// One random attachment (sight) and one random weapon mod for the weapon, where it has any.
// GetAllItemAttachments/GetAllItemMods only list items the menus show, so hidden burn-card mods
// (like the captain's amped weapons) are not picked here.
function BotRandomWeaponMods( weapon )
{
	local mods = []
	if ( weapon == null )
		return mods

	local attachments = GetAllItemAttachments( weapon )
	if ( attachments.len() > 0 )
		mods.append( PickRandom( attachments ).ref )

	local weaponMods = GetAllItemMods( weapon )
	if ( weaponMods.len() > 0 )
		mods.append( PickRandom( weaponMods ).ref )

	return mods
}

// A set file this map accepts, or null (the stock one is kept then). The item list has set files
// the game rejects on some maps ("Given classname 'pilot_male_dm' is invalid" on Airbase,
// pilot_male_cq on Box): the spawn errored out and the bot never came in. Pilots also keep to the
// bodies with the dropship intro animations (pilot_female_dm gets the female_cq body, which has
// none: the intro errored and the bot stayed on the ship).
function BotPickSetFile( isTitan )
{
	local key = isTitan ? "titan" : "pilot"
	if ( !( "botSetFiles" in file ) )
		file.botSetFiles <- {}
	if ( !( key in file.botSetFiles ) )
	{
		local pilotBodies = [ "pilot_male_br", "pilot_female_br", "pilot_male_cq" ]
		local found = []
		foreach ( item in GetAllItemsOfType( isTitan ? itemType.TITAN_SETFILE : itemType.PILOT_SETFILE ) )
		{
			if ( !isTitan && !ArrayContains( pilotBodies, item.ref ) )
				continue
			try
			{
				GetPlayerSettingsFieldForClassName( item.ref, "class" )
				found.append( item.ref )
			}
			catch ( e )
			{
				printt( "BotManager: set file", item.ref, "not usable on this map" )
			}
		}
		file.botSetFiles[ key ] <- found
	}
	local usable = file.botSetFiles[ key ]
	return usable.len() > 0 ? PickRandom( usable ) : null
}

function PickRandomItemRef( type )
{
	return PickRandom( GetAllItemsOfType( type ) ).ref
}

//---------------------------------------------------------
// Captains (Frontier Overhaul)
//---------------------------------------------------------
function BotCaptainsEnabled()
{
	// Attrition and Hardpoint only. A pilots-only playlist: they arrive in titans.
	local mode = GameRules.GetGameMode()
	if ( !( "GetRandomPilotName" in getroottable() ) || ( mode != ATTRITION && mode != CAPTURE_POINT ) )
		return false
	return !( "Riff_TitanAvailability" in getroottable() ) || Riff_TitanAvailability() != eTitanAvailability.Never
}

function IsBotCaptain( player )
{
	return IsValid( player ) && "botCaptain" in player.s
}

// The one human playing when there is exactly one, else null.
function GetLoneHuman()
{
	local lone = null
	foreach ( player in GetPlayerArray() )
	{
		if ( player.IsBot() )
			continue
		if ( lone != null )
			return null
		lone = player
	}
	return lone
}

function TeamHasHuman( team )
{
	foreach ( player in GetPlayerArray() )
	{
		if ( !player.IsBot() && player.GetTeam() == team )
			return true
	}
	return false
}

// A captain in the match (either team) or one on its way.
function AnyBotCaptain()
{
	foreach ( team, queued in level.botCaptainQueued )
	{
		if ( queued != false || GetBotCaptain( team ) != null )
			return true
	}
	return false
}

// The team's captain still in the match (not one that died and is leaving), or null.
function GetBotCaptain( team )
{
	foreach ( bot, val in level.managedBots )
	{
		if ( IsValid( bot ) && bot.GetTeam() == team && IsBotCaptain( bot ) && !( "botCaptainRetired" in bot.s ) )
			return bot
	}
	return null
}

function GetBotCaptainLossCount()
{
	local skillLevel = "GetBotSkill" in getroottable() ? GetBotSkill().level : 1
	if ( skillLevel >= 3 )
		return BOT_CAPTAIN_LOSSES_VERY_HIGH
	if ( skillLevel == 2 )
		return BOT_CAPTAIN_LOSSES_HIGH
	return BOT_CAPTAIN_LOSSES_NORMAL
}

// A kill by a captain, with the damage source the kill feed gets: the feed showed captains' kills with an
// empty weapon ("Capt. Navarro [] Pilot X"), which happens when that source has no name in damageSourceStrings.
function BotCaptain_LogKill( victim, damageInfo )
{
	local attacker = damageInfo.GetAttacker()
	if ( IsValid( attacker ) && attacker.IsNPC() && attacker.IsTitan() )
		attacker = attacker.GetBossPlayer()		// the captain's auto-titan
	if ( !IsValid( attacker ) || !attacker.IsPlayer() || !IsBotCaptain( attacker ) )
		return

	local source = damageInfo.GetDamageSourceIdentifier()
	local sourceName = "?"
	foreach ( name, id in getconsttable().eDamageSourceId )
	{
		if ( id == source )
		{
			sourceName = name
			break
		}
	}
	local feedName = "damageSourceStrings" in getroottable() && source in damageSourceStrings ? damageSourceStrings[ source ] : "NONE (empty in the kill feed)"
	local inflictor = damageInfo.GetInflictor()
	BotCaptainLog( "BotManager: captain " + attacker.GetPlayerName() + " killed " + victim.GetPlayerName() + ": source " + source + " " + sourceName
		+ ", kill feed name " + feedName + ", inflictor " + ( IsValid( inflictor ) ? inflictor.GetClassname() : "none" )
		+ ", captain in titan " + attacker.IsTitan() )
}

function BotCaptain_OnBotKilled( player, damageInfo )
{
	if ( !BotCaptainsEnabled() || GetGameState() != eGameState.Playing )
		return

	local team = player.GetTeam()
	if ( !( team in level.botCaptainLosses ) )
		return

	if ( IsBotCaptain( player ) )
	{
		if ( "botCaptainRetired" in player.s )
			return
		// Leaves on the next reconcile (BotCaptainSwap), a regular bot takes the slot.
		player.s.botCaptainRetired <- true
		level.botCaptainLosses[ team ] = 0
		file.captainCooldownUntil = Time() + BOT_CAPTAIN_COOLDOWN
		BotCaptainAnnounceDefeat( player, team )
		BotCaptainLog( "BotManager: captain " + player.GetPlayerName() + " (team " + team + ") died" )
		return
	}

	local attacker = damageInfo.GetAttacker()
	if ( !IsValid( attacker ) || attacker.GetTeam() == team )
		return
	// Against the player only when one human plays, on the other side.
	local lone = GetLoneHuman()
	if ( lone == null || lone.GetTeam() == team || TeamHasHuman( team ) )
		return
	if ( AnyBotCaptain() || Time() < file.captainCooldownUntil )
		return

	level.botCaptainLosses[ team ]++
	if ( level.botCaptainLosses[ team ] < GetBotCaptainLossCount() )
		return

	level.botCaptainLosses[ team ] = 0
	level.botCaptainQueued[ team ] = "enemy"
	BotCaptainLog( "BotManager: team " + team + " lost " + GetBotCaptainLossCount() + " bots, a captain is coming in" )
}

// From BotReconcileThread when the bot count is right: a dead captain leaves, or a dead regular bot
// leaves to make room for a queued captain. The next pass adds the replacement on that team (the
// smaller one now, see GetTeamNeedingPlayer). True when a bot was removed.
function BotCaptainSwap( bots )
{
	BotCaptainCheckAssist()

	foreach ( bot in bots )
	{
		if ( IsBotCaptain( bot ) && "botCaptainRetired" in bot.s )
		{
			RemoveManagedBot( bot )
			QueueBotReconcile()
			return true
		}
	}

	foreach ( team, queued in level.botCaptainQueued )
	{
		if ( !queued )
			continue
		local lone = GetLoneHuman()
		local hasBots = false
		foreach ( bot in bots )
		{
			if ( bot.GetTeam() == team )
				hasBots = true
		}
		// An "assist" team without bots has no slot to give: the queue would block every other captain.
		local stillWanted = hasBots && ( queued == "assist" || ( lone != null && lone.GetTeam() != team && !TeamHasHuman( team ) ) )
		if ( !BotCaptainsEnabled() || !stillWanted || GetBotCaptain( TEAM_IMC ) != null || GetBotCaptain( TEAM_MILITIA ) != null )
		{
			level.botCaptainQueued[ team ] = false
			continue
		}
		// Captains arrive in titans: the first one only once somebody has called one in.
		if ( !level.botCaptainTitanSeen )
		{
			if ( !AnyTitanInMatch() )
				continue
			level.botCaptainTitanSeen = true
		}
		// Only a dead one, so nobody sees it go. None dead yet: the periodic check tries again.
		foreach ( bot in bots )
		{
			if ( bot.GetTeam() != team || IsAlive( bot ) || IsBotCaptain( bot ) )
				continue
			BotCaptainLog( "BotManager: " + bot.GetPlayerName() + " makes room for a captain (team " + team + ")" )
			RemoveManagedBot( bot )
			QueueBotReconcile()
			return true
		}
	}
	return false
}

// The match's score limit, or 0 for none (or a mode without one).
function GetBotCaptainScoreLimit()
{
	if ( !( "GetScoreLimit_FromPlaylist" in getroottable() ) )
		return 0
	local limit = GetScoreLimit_FromPlaylist()
	return limit != null && limit > 0 ? limit : 0
}

function GetBotCaptainAssistDeficit()
{
	local limit = GetBotCaptainScoreLimit()
	if ( limit <= 0 )
		return BOT_CAPTAIN_ASSIST_DEFICIT
	return max( BOT_CAPTAIN_ASSIST_DEFICIT_MIN, ( limit * BOT_CAPTAIN_ASSIST_DEFICIT_FRAC + 0.5 ).tointeger() )
}

// A human's team losing by GetBotCaptainAssistDeficit gets a captain on its side, unless the leader is
// about to win anyway. Checked with the reconcile (every BOT_CHECK_INTERVAL).
function BotCaptainCheckAssist()
{
	if ( !BotCaptainsEnabled() || GetGameState() != eGameState.Playing )
		return
	if ( AnyBotCaptain() || Time() < file.captainCooldownUntil )
		return

	local limit = GetBotCaptainScoreLimit()
	local needed = GetBotCaptainAssistDeficit()
	foreach ( team in [ TEAM_IMC, TEAM_MILITIA ] )
	{
		if ( !TeamHasHuman( team ) )
			continue
		local leaderScore = GameRules.GetTeamScore( GetOtherTeam( team ) )
		local deficit = leaderScore - GameRules.GetTeamScore( team )
		if ( deficit < needed )
			continue
		if ( limit > 0 && leaderScore >= limit * BOT_CAPTAIN_ASSIST_LATE_FRAC )
			continue
		level.botCaptainQueued[ team ] = "assist"
		BotCaptainLog( "BotManager: team " + team + " is " + deficit + " points behind (" + needed + " of a "
			+ limit + " limit), a captain comes to help" )
		return
	}
}

function GenerateCaptainName()
{
	local name = ""
	for ( local attempt = 0; attempt < 10; attempt++ )
	{
		name = PickRandom( [ "Maj.", "Capt." ] ) + " " + PickRandom( GetBotSurnames() )
		if ( BotNameAvailable( name ) )
			return name
	}
	return name + RandomInt( 100 )
}

function BotCaptainArrived( player, team )
{
	level.botCaptainQueued[ team ] = false
	level.botCaptainLosses[ team ] = 0
	if ( !( "botCaptain" in player.s ) )
		player.s.botCaptain <- true
	// The connect callback may have rolled the loadout before the flag was there.
	if ( "pilotBotsLoadoutRolled" in player.s )
		BotApplyCaptainLoadout( player )

	local titanTable = player.playerClassData[ "titan" ]
	BotCaptainLog( "BotManager: captain " + player.GetPlayerName() + " (team " + team + ") titan "
		+ titanTable.primaryWeapon + " mods " + titanTable.primaryWeaponMods.len() + " "
		+ titanTable.offhandWeapons[0].mods.len() + " " + titanTable.offhandWeapons[1].mods.len() )
	BotCaptainAnnounceArrival( player, team )
	thread BotCaptainThread( player )
}

// Amped titan weapons: burn_mod_titan_<weapon> on the primary, ordnance and tactical, where the game
// has one (Frontier Overhaul weapons like the minigun don't).
function BotApplyCaptainLoadout( player )
{
	local titanTable = player.playerClassData[ "titan" ]
	local mod = GetBotCaptainAmpedMod( titanTable.primaryWeapon )
	titanTable.primaryWeaponMods = mod != null ? [ mod ] : []
	foreach ( offhand in titanTable.offhandWeapons )
	{
		mod = GetBotCaptainAmpedMod( offhand.weapon )
		offhand.mods = mod != null ? [ mod ] : []
	}
}

function GetBotCaptainAmpedMod( weapon )
{
	if ( weapon == null )
		return null
	local mod = null
	foreach ( prefix in [ "mp_titanweapon_", "mp_titanability_" ] )
	{
		if ( weapon.find( prefix ) == 0 )
			mod = "burn_mod_titan_" + weapon.slice( prefix.len() )
	}
	if ( mod == null )
		return null
	if ( "SubitemDefined" in getroottable() && !SubitemDefined( weapon, mod ) )
		return null
	return mod
}

// Captain model on foot (the set file puts the pilot one back on every respawn and when leaving the
// titan), and a tougher titan: more health and shield, once per titan (soul).
function BotCaptainThread( player )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "Disconnected" )

	local model = player.GetTeam() == TEAM_IMC ? TEAM_IMC_CAPTAIN_MDL : TEAM_MILITIA_CAPTAIN_MDL
	local hadTitan = false		// in a titan, or ours on the map, at the last check
	local titanLostAt = null	// when the titan was lost (destroyed, ejected from), while we lived on
	while ( true )
	{
		wait BOT_CAPTAIN_MODEL_CHECK
		if ( !IsAlive( player ) )
		{
			hadTitan = false
			titanLostAt = null
			continue
		}
		// Titan destroyed (or ejected from) and the captain still alive BOT_CAPTAIN_TITAN_RECALL_DELAY later: right
		// then it calls in a new titan (called from here, not left to the brain, which could put the call off
		// with an enemy close by; UpdateTitanDecisions in _pilotbots_ai retries if this one doesn't go through).
		local hasTitan = player.IsTitan() || IsAlive( player.GetPetTitan() )
		if ( hasTitan )
			titanLostAt = null
		else if ( hadTitan )
			titanLostAt = Time()
		hadTitan = hasTitan
		if ( titanLostAt != null && Time() - titanLostAt >= BOT_CAPTAIN_TITAN_RECALL_DELAY )
		{
			titanLostAt = null
			local called = false
			try
			{
				// The build timer is a time: one already past means the titan is ready (as DecrementBuildTimer does).
				if ( !player.IsTitanReady() )
					player.SetTitanRespawnTime( Time() )
				if ( IsReplacementTitanAvailable( player ) )
				{
					ClientCommand_ReplacementTitan( player )
					called = true
				}
			}
			catch ( e ) { BotCaptainLog( "BotManager: captain titan call failed: " + e ) }
			BotCaptainLog( "BotManager: captain " + player.GetPlayerName() + " survived " + BOT_CAPTAIN_TITAN_RECALL_DELAY
				+ " s after losing its titan: new titan " + ( called ? "called in" : "ready, call deferred to the brain" )
				+ " (titan ready " + player.IsTitanReady() + ")" )
			BotCaptainAnnounceTitan( player )
		}
		if ( player.IsTitan() )
		{
			BotCaptainToughenTitan( player )
			continue
		}
		if ( player.GetModelName() != model )
			player.SetModel( model )
	}
}

function BotCaptainToughenTitan( player )
{
	local soul = player.GetTitanSoul()
	if ( !IsValid( soul ) || "botCaptainTough" in soul.s || player.GetDoomedState() )
		return
	soul.s.botCaptainTough <- true

	local frac = player.GetHealth().tofloat() / player.GetMaxHealth()
	local maxHealth = ( player.GetMaxHealth() * BOT_CAPTAIN_TITAN_HEALTH_SCALE ).tointeger()
	player.SetMaxHealth( maxHealth )
	player.SetHealth( ( maxHealth * frac ).tointeger() )
	local maxShield = ( soul.GetShieldHealthMax() * BOT_CAPTAIN_TITAN_SHIELD_SCALE ).tointeger()
	soul.SetShieldHealthMax( maxShield )
	soul.SetShieldHealth( maxShield )
	BotCaptainLog( "BotManager: captain " + player.GetPlayerName() + " titan health " + maxHealth + ", shield " + maxShield )
}

// The first captain waits for the first titan: one standing, or a player in one.
function AnyTitanInMatch()
{
	foreach ( player in GetPlayerArray() )
	{
		if ( !IsAlive( player ) )
			continue
		if ( player.IsTitan() || IsValid( player.GetPetTitan() ) )
			return true
	}
	return false
}

// A captain hits bot titans harder: bots in titans, their auto-titans, and AI titans (Frontier
// Overhaul's). A titan of a human or of another captain, piloted or not, takes the usual damage.
function BotCaptain_OnTitanDamaged( ent, damageInfo )
{
	if ( !IsValid( ent ) || !ent.IsTitan() )
		return
	local attacker = damageInfo.GetAttacker()
	if ( !IsValid( attacker ) || !attacker.IsPlayer() || !IsBotCaptain( attacker ) || attacker.GetTeam() == ent.GetTeam() )
		return

	// Nor another captain's titan (its auto-titan included): captains fight each other evenly.
	local human = ent.IsPlayer() ? ent : ent.GetBossPlayer()
	if ( IsValid( human ) && human.IsPlayer() && ( !human.IsBot() || IsBotCaptain( human ) ) )
		return

	damageInfo.SetDamage( damageInfo.GetDamage() * BOT_CAPTAIN_VS_BOT_TITAN_DAMAGE )
}

// The captain's entrance, for every human: the game's own announcement banner ("ENEMY CAPTAIN" in red, or
// "ALLIED CAPTAIN" in gold, "<name> has entered the battle" under it, with a sound) through the client
// script autorun/cl_pilotbots_captain.nut (see BotCaptainBanner). A human whose game has no such script
// (another machine's client, an older install) gets the same in plain HUD text instead. Against the human,
// also a short red flash. What the captain learned about the human is not shown (only logged, see the strategist).
function BotCaptainAnnounceArrival( captain, team )
{
	local name = captain.GetPlayerName()
	foreach ( human in GetPlayerArray() )
	{
		if ( !IsValid( human ) || human.IsBot() )
			continue
		local enemy = human.GetTeam() != team
		try
		{
			if ( !BotCaptainBanner( human, enemy ? "enemy" : "ally", name ) )
			{
				if ( enemy )
				{
					SendHudMessage( human, "ENEMY CAPTAIN\n" + name + " has entered the battle", -1, 0.22, 255, 70, 55, 255, 0.4, 5.0, 1.5 )
					EmitSoundOnEntityOnlyToPlayer( human, human, "UI_InGame_MarkedForDeath_CountdownToYouAreMarked" )
				}
				else
				{
					SendHudMessage( human, "ALLIED CAPTAIN\n" + name + " has entered the battle", -1, 0.22, 255, 200, 80, 255, 0.4, 4.0, 1.5 )
					EmitSoundOnEntityOnlyToPlayer( human, human, "ui_ingame_burncardearned" )
				}
			}
			if ( enemy )
				ScreenFade( human, 180, 20, 10, 60, 0.9, 0.2, 0x0001 | 0x0010 )	// a red flash fading out (in + purge)
		}
		catch ( e )
		{
			BotCaptainLog( "BotManager: captain announcement failed: " + e )
		}
	}
	BotCaptainLog( "BotManager: captain " + name + " announced" )
}

// The captain survived losing its titan and calls in a new one (see BotCaptainThread): the enemy humans hear of it.
function BotCaptainAnnounceTitan( captain )
{
	local name = captain.GetPlayerName()
	foreach ( human in GetPlayerArray() )
	{
		if ( !IsValid( human ) || human.IsBot() || human.GetTeam() == captain.GetTeam() )
			continue
		try
		{
			if ( !BotCaptainBanner( human, "titan", name ) )
			{
				SendHudMessage( human, name + " is calling in a new Titan", -1, 0.3, 255, 90, 70, 255, 0.3, 3.0, 1.0 )
				EmitSoundOnEntityOnlyToPlayer( human, human, "BurnCard_SpiderSense_DistantWarn" )
			}
		}
		catch ( e )
		{
			BotCaptainLog( "BotManager: titan recall announcement failed: " + e )
		}
	}
}

// The captain is down (it leaves the match, see BotCaptain_OnBotKilled): the same banner as its entrance, for
// every human. "ENEMY CAPTAIN DOWN" in gold for its enemies, "ALLIED CAPTAIN DOWN" in red for its own side.
function BotCaptainAnnounceDefeat( captain, team )
{
	local name = captain.GetPlayerName()
	foreach ( human in GetPlayerArray() )
	{
		if ( !IsValid( human ) || human.IsBot() )
			continue
		local enemy = human.GetTeam() != team
		try
		{
			if ( !BotCaptainBanner( human, enemy ? "defeated" : "fallen", name ) )
			{
				if ( enemy )
				{
					SendHudMessage( human, "ENEMY CAPTAIN DOWN\n" + name + " has been defeated", -1, 0.22, 255, 200, 80, 255, 0.4, 4.0, 1.5 )
					EmitSoundOnEntityOnlyToPlayer( human, human, "ui_ingame_burncardearned" )
				}
				else
				{
					SendHudMessage( human, "ALLIED CAPTAIN DOWN\n" + name + " has fallen", -1, 0.22, 255, 70, 55, 255, 0.4, 4.0, 1.5 )
					EmitSoundOnEntityOnlyToPlayer( human, human, "BurnCard_SpiderSense_DistantWarn" )
				}
			}
		}
		catch ( e )
		{
			BotCaptainLog( "BotManager: captain defeat announcement failed: " + e )
		}
	}
	BotCaptainLog( "BotManager: captain " + name + " defeat announced" )
}

// Hands a banner to the human's own game (the host: the client VM in this process, see PilotBotsBannerPost in
// pilotbots.dll), if its client script said it is there (PilotBotsBannerReady). kind: enemy / ally / titan / defeated / fallen.
// False when the human can't get one (then the caller shows plain text).
function BotCaptainBanner( human, kind, captainName )
{
	if ( !( "pilotBotsBanner" in human.s ) || !( "PilotBotsBannerPost" in getroottable() ) )
		return false
	// "captain|<kind>|<who it is for>|<captain>" (the client checks the name against its own player)
	PilotBotsBannerPost( "captain|" + kind + "|" + human.GetPlayerName() + "|" + captainName )
	return true
}

// The client script (autorun/cl_pilotbots_captain.nut) says this game can show banners.
function BotCaptain_ClientCommand_BannerReady( player, ... )
{
	if ( IsValid( player ) && !( "pilotBotsBanner" in player.s ) )
	{
		player.s.pilotBotsBanner <- true
		BotCaptainLog( "BotManager: " + player.GetPlayerName() + " shows captain banners" )
	}
	return true
}

function BotCaptainLog( text )
{
	printt( text )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( text )
}
