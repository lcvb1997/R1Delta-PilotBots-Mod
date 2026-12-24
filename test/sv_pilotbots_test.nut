//=========================================================
// Pilot Bots: in-game test helpers. NOT part of the release (the installer never ships it): copy it by hand
// into <client>\r1delta\scripts\vscripts\autorun\ for a test session, and delete it afterwards.
//
// Turns on the PBTEST diagnostics (BotTestLog in mp/_pilotbots_ai.nut), written to the game log and to
// r1delta\bin_delta\pilotbots.log, and adds a console command for the host:
//   pbtest arc | rail        every bot's titan gets the Arc Cannon / the Railgun (from its next titan)
//   pbtest mtm | slaved      every bot's titan gets Multi-Target Missiles / Slaved Warheads
//   pbtest stryder | atlas | ogre   every bot's titan chassis
//   pbtest titan             every bot's titan is ready now
//   pbtest killbots          kills every bot (they respawn with the new loadout; on War Games they dissolve)
//   pbtest status            lists the bots and their titan loadout
// If the console says the command is unknown, type it as: cmd pbtest arc
//=========================================================

::PilotBotsTestLog <- true

::PilotBotsTest_Log <- function( text )
{
	// pilotbots.log only, not the console
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( "PBTEST: " + text )
}

// mp/_simulation.nut and sv_pilotbots.nut look BotTestLog up in the root table, but the AI's BotTestLog is
// not globalized: without this their PBTEST lines (dissolve, respawn after the dissolve) never print.
if ( !( "BotTestLog" in getroottable() ) )
	::BotTestLog <- PilotBotsTest_Log

::PilotBotsTest_Bots <- function()
{
	local bots = []
	foreach ( player in GetPlayerArray() )
	{
		if ( player.IsBot() )
			bots.append( player )
	}
	return bots
}

::PilotBotsTest_Cmd <- function( player, ... )
{
	if ( vargc < 1 )
	{
		PilotBotsTest_Log( "usage: pbtest arc|rail|mtm|slaved|stryder|atlas|ogre|titan|killbots|status" )
		return true
	}
	local cmd = vargv[0].tolower()
	local primaries = { arc = "mp_titanweapon_arc_cannon", rail = "mp_titanweapon_sniper" }
	local ordnances = { mtm = "mp_titanweapon_shoulder_rockets", slaved = "mp_titanweapon_homing_rockets" }
	local chassis = { stryder = "titan_stryder", atlas = "titan_atlas", ogre = "titan_ogre" }
	local bots = PilotBotsTest_Bots()

	if ( cmd in primaries || cmd in ordnances || cmd in chassis )
	{
		foreach ( bot in bots )
		{
			local titanTable = bot.playerClassData[ "titan" ]
			if ( cmd in primaries )
			{
				titanTable.primaryWeapon = primaries[ cmd ]
				titanTable.primaryWeaponMods = []
			}
			else if ( cmd in ordnances )
			{
				titanTable.offhandWeapons[0].weapon = ordnances[ cmd ]
				titanTable.offhandWeapons[0].mods = []
			}
			else
				titanTable.playerSetFile = chassis[ cmd ]
		}
		PilotBotsTest_Log( bots.len() + " bots: titan " + cmd + " (from their next titan; pbtest titan / pbtest killbots to get there sooner)" )
	}
	else if ( cmd == "titan" )
	{
		foreach ( bot in bots )
			bot.SetNextTitanRespawnAvailable( 0 )
		PilotBotsTest_Log( bots.len() + " bots: titan ready" )
	}
	else if ( cmd == "killbots" )
	{
		local killed = 0
		foreach ( bot in bots )
		{
			if ( !IsAlive( bot ) )
				continue
			bot.Die( null, null, { scriptType = 0, damageSourceId = eDamageSourceId.suicide } )
			killed++
		}
		PilotBotsTest_Log( killed + " bots killed" )
	}
	else if ( cmd == "status" )
	{
		foreach ( bot in bots )
		{
			local t = bot.playerClassData[ "titan" ]
			PilotBotsTest_Log( bot.GetPlayerName() + " team " + bot.GetTeam() + ( IsAlive( bot ) ? ( bot.IsTitan() ? " in titan" : " on foot" ) : " dead" )
				+ " | titan " + t.playerSetFile + " " + t.primaryWeapon + " " + t.offhandWeapons[0].weapon + " " + t.offhandWeapons[1].weapon
				+ " | invulnerable " + ( IsAlive( bot ) && bot.IsInvulnerable() ) )
		}
	}
	else
		PilotBotsTest_Log( "unknown: " + cmd )
	return true
}

try
{
	AddClientCommandCallback( "pbtest", PilotBotsTest_Cmd )
	PilotBotsTest_Log( "test helpers loaded, map " + GetMapName() )
}
catch ( e )
{
	PilotBotsTest_Log( "ERROR registering pbtest: " + e )
}
