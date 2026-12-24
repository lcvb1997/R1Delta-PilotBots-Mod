//=========================================================
// Pilot Bots: first-person kill replays of bots (R1Delta autorun, client side)
//
// Only runs when the killer is a bot; replays of human killers are left as the game makes them.
// The server (autorun/sv_pilotbots.nut, "Kill replays") queues "replay|<mode>|<victim>" for every replay:
//   0 = not a bot, 1 = first person, 2 = first person with the shots this client sees drawn here,
//   3 = third person.
// In 1 and 2 this script also sets up the titan cockpit again when the game gave up on it, and sends the server
// a line for pilotbots.log. The queue is in pilotbots.dll, so this only works in the host's own game.
//=========================================================

const PB_REPLAY_COCKPIT_TRIES	= 3
const PB_REPLAY_TRACE_DIST		= 8000.0

::PilotBotsReplay <- { run = 0, active = false, lastSeq = 0 }

function PilotBotsReplay_Main()
{
	if ( IsLobby() )
		return
	if ( !( "PilotBotsBannerPoll" in getroottable() ) )
		return
	try { RegisterButtonPressedCallback( KEY_F4, PilotBotsReplay_KeyPressed ) }
	catch ( e ) { printt( "PilotBots replay key failed: " + e ) }
	PilotBotsReplay_ReadMode( "" )	// skip what was queued before this map
	thread PilotBotsReplay_WatchThread()
}

// F4: next kill replay camera (the server answers with a message on the screen).
function PilotBotsReplay_KeyPressed( player )
{
	local me = GetLocalClientPlayer()
	if ( IsValid( me ) )
		me.ClientCommand( "PilotBotsReplayCam" )
}

// The client's clock jumps back when a replay starts, which can hold up a waiting thread for the whole
// replay: the game's own "replay started" callback starts a fresh one. The loop is the fallback.
function PilotBotsReplay_WatchThread()
{
	while ( !( "killReplayStartCallbacks" in level ) )
		wait 0.25
	AddKillReplayStartedCallback( PilotBotsReplay_OnStarted )

	while ( true )
	{
		wait 0.25
		if ( !PilotBotsReplay.active && IsWatchingKillReplay() )
			PilotBotsReplay_OnStarted()
	}
}

function PilotBotsReplay_OnStarted()
{
	if ( PilotBotsReplay.active )
		return	// the fallback was first
	PilotBotsReplay.run++
	PilotBotsReplay.active = true
	thread PilotBotsReplay_Thread( PilotBotsReplay.run )
}

// Newest mode queued for this player since the last call, -1 without one.
function PilotBotsReplay_ReadMode( playerName )
{
	local mode = -1
	local text = PilotBotsBannerPoll( PilotBotsReplay.lastSeq )
	local entrySep = ( 0x1d ).tochar()
	local seqSep = ( 0x1e ).tochar()
	local start = 0
	while ( start < text.len() )
	{
		local next = text.find( entrySep, start )
		if ( next == null )
			next = text.len()
		local entry = text.slice( start, next )
		start = next + 1

		local at = entry.find( seqSep )
		if ( at == null )
			continue
		PilotBotsReplay.lastSeq = max( PilotBotsReplay.lastSeq, entry.slice( 0, at ).tointeger() )
		local body = entry.slice( at + 1 )
		// "replay|<one digit>|<name>"
		if ( body.len() > 9 && body.slice( 0, 7 ) == "replay|" && body.slice( 9 ) == playerName )
			mode = body.slice( 7, 8 ).tointeger()
	}
	return mode
}

function PilotBotsReplay_Thread( run )
{
	local info = { mode = -1, frames = 0, weapon = "none", firstClip = -1, lastClip = -1, shots = 0, drawn = 0,
		viewmodel = 0, titan = 0, who = "", track = [], clock = 0.0, cockpit = "none", tries = 0, nextTry = 0, error = "" }

	// The callback can come a few frames before IsWatchingKillReplay says so.
	local waited = 0
	while ( !IsWatchingKillReplay() && waited < 30 )
	{
		waited++
		wait 0
	}

	while ( run == PilotBotsReplay.run && IsWatchingKillReplay() )
	{
		try { PilotBotsReplay_Frame( info ) }
		catch ( e )
		{
			info.error = "" + e
			printt( "PilotBots replay failed: " + e )
			break
		}
		wait 0
	}

	// After an error: stay "active" until the replay is over, so that the fallback doesn't start it again.
	while ( run == PilotBotsReplay.run && IsWatchingKillReplay() )
		wait 0.1

	if ( run == PilotBotsReplay.run )
		PilotBotsReplay.active = false

	try { PilotBotsReplay_Report( info ) }
	catch ( e2 ) { printt( "PilotBots replay report failed: " + e2 ) }
}

function PilotBotsReplay_Frame( info )
{
	if ( info.mode < 0 )
	{
		local me = GetLocalClientPlayer()
		if ( IsValid( me ) )
			info.mode = PilotBotsReplay_ReadMode( me.GetPlayerName() )
	}
	if ( info.mode != 1 && info.mode != 2 )
		return

	local view = GetLocalViewPlayer()
	if ( !IsValid( view ) || view == GetLocalClientPlayer() || !view.IsPlayer() )
		return
	info.frames++
	info.who = view.GetPlayerName()
	PilotBotsReplay_Track( view, info )

	if ( view.IsTitan() )
	{
		info.titan = 1
		PilotBotsReplay_FixCockpit( view, info )
	}

	local viewmodel = view.GetViewModelEntity()
	if ( IsValid( viewmodel ) )
		info.viewmodel = 1

	local weapon = view.GetActiveWeapon()
	if ( !IsValid( weapon ) )
		return
	local name = weapon.GetClassname()
	local clip = weapon.GetWeaponPrimaryClipCount()
	if ( name != info.weapon )
	{
		info.weapon = name
		info.firstClip = clip
		info.lastClip = clip
		return
	}
	local fired = clip < info.lastClip
	info.lastClip = clip
	if ( !fired )
		return
	info.shots++
	if ( info.mode == 2 )
		PilotBotsReplay_DrawShot( view, viewmodel, weapon, info )
}

// What the camera shows, a few times a second: client time, camera pitch and yaw, the bot's eye yaw, clip, place.
function PilotBotsReplay_Track( view, info )
{
	if ( info.track.len() >= 30 || ( info.track.len() > 0 && fabs( Time() - info.clock ) < 0.3 ) )
		return
	info.clock = Time()
	local weapon = view.GetActiveWeapon()
	local clip = IsValid( weapon ) ? weapon.GetWeaponPrimaryClipCount() : -1
	local cam = view.CameraAngles()
	local eye = view.EyeAngles()
	local pos = view.GetOrigin()
	info.track.append( format( "%.1f p%.0f y%.0f eye y%.0f clip %d at %.0f %.0f %.0f", Time().tofloat(), cam.x.tofloat(), cam.y.tofloat(),
		eye.y.tofloat(), clip.tointeger(), pos.x.tofloat(), pos.y.tofloat(), pos.z.tofloat() ) )
}

function PilotBotsReplay_WeaponKey( weapon, key )
{
	local value = weapon.GetWeaponInfoFileKeyField( key )
	return ( value == null || value == "" ) ? null : value
}

function PilotBotsReplay_DrawShot( view, viewmodel, weapon, info )
{
	local attach = PilotBotsReplay_WeaponKey( weapon, "fx_muzzle_flash_attach" )
	if ( attach == null )
		attach = "muzzle_flash"
	local flash = PilotBotsReplay_WeaponKey( weapon, "fx_muzzle_flash_view" )
	if ( flash != null )
	{
		weapon.PlayWeaponEffect( flash, null, attach )
		info.drawn++
	}

	local tracer = PilotBotsReplay_WeaponKey( weapon, "tracer_effect_first_person" )
	if ( tracer == null )
		tracer = PilotBotsReplay_WeaponKey( weapon, "tracer_effect" )
	if ( tracer == null )
		return

	local eye = view.CameraPosition()
	local dir = view.GetViewVector()
	local hit = TraceLine( eye, eye + dir * PB_REPLAY_TRACE_DIST, view, TRACE_MASK_SHOT, TRACE_COLLISION_GROUP_NONE )
	local from = eye + dir * 30.0 - Vector( 0, 0, 6 )
	if ( IsValid( viewmodel ) )
	{
		local id = viewmodel.LookupAttachment( attach )
		if ( id > 0 )
			from = viewmodel.GetAttachmentOrigin( id )
	}
	local handle = StartParticleEffectInWorldWithHandle( GetParticleSystemIndex( tracer ), from, view.CameraAngles() )
	EffectSetControlPointVector( handle, 1, hit.endPos )
}

// client/cl_titan_cockpit.nut builds the cockpit's body once, when the cockpit entity appears, and gives up
// if the player being watched isn't alive yet at that moment.
function PilotBotsReplay_FixCockpit( view, info )
{
	local cockpit = view.GetCockpit()
	if ( !IsValid( cockpit ) )
	{
		info.cockpit = "missing"
		return
	}
	if ( !IsTitanCockpitModelName( cockpit.GetModelName() ) )
	{
		info.cockpit = "other"
		return
	}
	if ( "body" in cockpit.s )
	{
		info.cockpit = info.tries > 0 ? "fixed" : "ok"
		return
	}
	info.cockpit = "nobody"
	if ( info.tries >= PB_REPLAY_COCKPIT_TRIES || info.frames < info.nextTry || !IsAlive( view ) )
		return
	info.tries++
	info.nextTry = info.frames + 15
	if ( !( "inTitanCockpit" in view.s ) )
		view.s.inTitanCockpit <- false
	if ( !( "__fileScopes" in getroottable() ) )
		return
	foreach ( name, scope in __fileScopes )
	{
		if ( !scope.rawin( "TitanCockpitInit" ) )
			continue
		try { scope.TitanCockpitInit( cockpit, false ) }
		catch ( e ) { info.error = "cockpit " + e }
		return
	}
	info.cockpit = "noinit"
}

function PilotBotsReplay_Report( info )
{
	local me = GetLocalClientPlayer()
	if ( !IsValid( me ) || info.mode == 0 || info.mode == 3 )	// -1 is worth knowing about
		return
	// One quoted argument.
	local text = "mode " + info.mode + ", frames " + info.frames + ", " + info.weapon + ", viewmodel " + info.viewmodel
		+ ", clip " + info.firstClip + " to " + info.lastClip + ", shots seen " + info.shots + ", drawn " + info.drawn
		+ ", titan " + info.titan + ", cockpit " + info.cockpit + " after " + info.tries + " tries"
	if ( info.error != "" )
		text += ", error " + PilotBotsReplay_NoQuotes( info.error )
	me.ClientCommand( "PilotBotsReplayReport \"" + text + "\"" )

	local line = "client, seen through " + PilotBotsReplay_NoQuotes( info.who ) + ":"
	foreach ( i, entry in info.track )
	{
		line += " [" + entry + "]"
		if ( i % 3 != 2 && i != info.track.len() - 1 )
			continue
		wait 0.1
		if ( !IsValid( me ) )
			return
		me.ClientCommand( "PilotBotsReplayReport \"" + line + "\"" )
		line = "client:"
	}
}

function PilotBotsReplay_NoQuotes( text )
{
	local out = ""
	for ( local i = 0; i < text.len() && i < 120; i++ )
	{
		local c = text.slice( i, i + 1 )
		out += ( c == "\"" || c == ";" || c == "\n" ) ? " " : c
	}
	return out
}

PilotBotsReplay_Main()
