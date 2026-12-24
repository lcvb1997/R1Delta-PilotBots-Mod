//=========================================================
// Pilot Bots: captain banners (R1Delta autorun, client side)
//
// Shows the captain's entrance with the game's own announcement HUD (the centered banner of "TITANFALL
// INCOMING" and Frontier Defense's waves): "ENEMY CAPTAIN" in red or "ALLIED CAPTAIN" in gold, "<name> has
// entered the battle" under it, with a sound. The server can't call a client function a mod adds (remote
// functions are numbered while _remote_functions.nut loads), so the server VM queues the banner in
// pilotbots.dll (PilotBotsBannerPost) and this script picks it up (PilotBotsBannerPoll). That only works in the
// host's own game (same process); other players get plain HUD text from the server instead.
// The texts are in resource/pilotbots_<language>.txt (PB_CAPTAIN_*).
//=========================================================

const PB_BANNER_POLL		= 0.25		// seconds between checks for a new banner
const PB_BANNER_READY_EVERY	= 5.0		// tell the server we show banners this often (it may not be listening yet)

function PilotBotsBanner_Main()
{
	if ( IsLobby() )
		return
	if ( !( "PilotBotsBannerPoll" in getroottable() ) )
		return
	thread PilotBotsBanner_Thread()
}

// Splits text on a one-character separator (no sqstdlib split in the game's Squirrel).
function PilotBotsBanner_Split( text, sep )
{
	local parts = []
	local start = 0
	while ( start <= text.len() )
	{
		local next = text.find( sep, start )
		if ( next == null )
			next = text.len()
		parts.append( text.slice( start, next ) )
		start = next + 1
	}
	return parts
}

function PilotBotsBanner_Thread()
{
	local entrySep = ( 0x1d ).tochar()
	local seqSep = ( 0x1e ).tochar()

	// Banners queued before this map's client started are old news: start after the newest one.
	local last = 0
	foreach ( entry in PilotBotsBanner_Split( PilotBotsBannerPoll( 0 ), entrySep ) )
	{
		local at = entry.find( seqSep )
		if ( at != null )
			last = max( last, entry.slice( 0, at ).tointeger() )
	}

	local nextReady = 0.0
	while ( true )
	{
		wait PB_BANNER_POLL
		local player = GetLocalClientPlayer()
		if ( !IsValid( player ) )
			continue
		if ( Time() >= nextReady )
		{
			nextReady = Time() + PB_BANNER_READY_EVERY
			player.ClientCommand( "PilotBotsBannerReady" )
		}

		local text = PilotBotsBannerPoll( last )
		if ( text == "" )
			continue
		foreach ( entry in PilotBotsBanner_Split( text, entrySep ) )
		{
			local at = entry.find( seqSep )
			if ( at == null )
				continue
			last = max( last, entry.slice( 0, at ).tointeger() )
			try { PilotBotsBanner_Show( player, PilotBotsBanner_Split( entry.slice( at + 1 ), "|" ) ) }
			catch ( e ) { printt( "PilotBots banner failed: " + e ) }
		}
	}
}

// fields: [ "captain", kind (enemy / ally / titan / defeated / fallen), the player it is for, the captain's name ]
function PilotBotsBanner_Show( player, fields )
{
	if ( fields.len() < 4 || fields[0] != "captain" || fields[2] != player.GetPlayerName() )
		return

	local kind = fields[1]
	local name = fields[3]
	local announcement
	if ( kind == "ally" )
	{
		announcement = CAnnouncement( "#PB_CAPTAIN_ALLY" )
		announcement.SetSubText( "#PB_CAPTAIN_ENTERED" )
		announcement.SetTitleColor( [ 255, 190, 0 ] )
		announcement.SetSoundAlias( "ui_ingame_burncardearned" )
		announcement.SetDuration( 4.0 )
	}
	else if ( kind == "titan" )
	{
		announcement = CAnnouncement( "#PB_CAPTAIN_ENEMY" )
		announcement.SetSubText( "#PB_CAPTAIN_TITAN" )
		announcement.SetTitleColor( [ 255, 70, 50 ] )
		announcement.SetSoundAlias( "BurnCard_SpiderSense_DistantWarn" )
		announcement.SetDuration( 3.5 )
	}
	else if ( kind == "defeated" )
	{
		// The enemy captain is down: good news, in gold.
		announcement = CAnnouncement( "#PB_CAPTAIN_DOWN_ENEMY" )
		announcement.SetSubText( "#PB_CAPTAIN_DEFEATED" )
		announcement.SetTitleColor( [ 255, 190, 0 ] )
		announcement.SetSoundAlias( "ui_ingame_burncardearned" )
		announcement.SetDuration( 4.0 )
	}
	else if ( kind == "fallen" )
	{
		// Our own captain is down, in red.
		announcement = CAnnouncement( "#PB_CAPTAIN_DOWN_ALLY" )
		announcement.SetSubText( "#PB_CAPTAIN_FALLEN" )
		announcement.SetTitleColor( [ 255, 70, 50 ] )
		announcement.SetSoundAlias( "BurnCard_SpiderSense_DistantWarn" )
		announcement.SetDuration( 4.0 )
	}
	else if ( kind == "enemy" )
	{
		announcement = CAnnouncement( "#PB_CAPTAIN_ENEMY" )
		announcement.SetSubText( "#PB_CAPTAIN_ENTERED" )
		announcement.SetTitleColor( [ 255, 70, 50 ] )
		announcement.SetSoundAlias( "UI_InGame_MarkedForDeath_CountdownToYouAreMarked" )
		announcement.SetDuration( 5.0 )
	}
	else
		return
	announcement.SetOptionalSubTextArgsArray( [ name ] )
	announcement.SetPurge( true )
	announcement.SetPriority( 100 )
	announcement.SetHideOnDeath( false )
	AnnouncementFromClass( player, announcement )
}

PilotBotsBanner_Main()
