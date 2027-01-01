//PrecacheWeaponAssets()
const EMP_BLAST_EFFECT = "P_titan_core_atlas_blast"
const EMP_BLAST_CHARGE_EFFECT = "P_titan_core_atlas_charge"
const EMP_CORE_EFFECT = "P_titan_core_atlas_blast"
const EMP_BLAST_RADIUS = 512

//PrecacheWeaponAssets()
PrecacheParticleSystem( EMP_BLAST_CHARGE_EFFECT )
PrecacheParticleSystem( EMP_BLAST_EFFECT )
PrecacheParticleSystem( EMP_CORE_EFFECT )

is_hovering	<- false

player <- self.GetWeaponOwner()

primary_before_replace <- "mp_titanweapon_xo16"
ordnance_before_replace <- "mp_titanweapon_salvo_rockets"
special_before_replace <- "mp_titanweapon_vortex_shield"
p_mods <- []
o_mods <- []
s_mods <- []

function main()
{
	Globalize( TakePlayerWeapons )
	Globalize( RegisterPreviousWeapons )
	Globalize( ReplaceTitanWeapon )
	Globalize( HoverTitanWizardry )
}

function OnWeaponPrimaryAttack( attackParams )
{
	local ownerPlayer = self.GetWeaponOwner()
	thread PlayerUsedTitanCore( ownerPlayer )
	return 1
}

function PlayerUsedTitanCore( player )
{
	// shouldn't be possible for a dead player to use core but evidence leads us to believe that it can happen.
	if ( !IsAlive( player ) )
		return
	Assert( IsValid( player ) && player.IsPlayer() && player.IsTitan() )
	local soul = player.GetTitanSoul()
	if ( !IsValid( soul.GetTitan() ) )
		return

	if ( Time() < soul.GetNextCoreChargeAvailable() || player.GetDoomedState() )
	{
		if ( Time() > soul.GetCoreChargeExpireTime() && IsClient() )
			TitanCockpit_PlayDialog( player, "core_denied" )
		return
	}

	if ( IsClient() )
	{
		thread CoreActivatedVO( player )
		return
	}

	player.EndSignal( "Disconnected" )
	soul.EndSignal( "OnDeath" )
	soul.EndSignal( "OnDestroy" )
	soul.EndSignal( "OnTitanDeath" )
	soul.EndSignal( "Doomed" )

	local marathon = PlayerHasPassive( player, PAS_MARATHON_CORE )

	local coreDuration = GetTitanCoreActiveTime( player )
	local coreWaitTime = coreDuration + TITAN_CORE_CHARGE_TIME
	soul.SetCoreChargeExpireTime( Time() + coreWaitTime )
	soul.SetNextCoreChargeAvailable( Time() + 1000 )

	local passive
	local startSoulFunc, startPlayerFunc
	local endSoulFunc, endPlayerFunc

	//MODDED

	switch ( player.GetPlayerSettingsField( "footstep_type" ) )
	{
		case "ogre":
			passive = PAS_SHIELD_BOOST
			startSoulFunc = StartShieldCore
			break

		case "atlas":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartDamageCore
			endSoulFunc = EndDamageCore
			break

		case "stryder":
			passive = PAS_FUSION_CORE
			startPlayerFunc = StartDashCore
			endPlayerFunc = EndDashCore
			break
		
		/*case "missile_core":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartMissileCore
			endSoulFunc = EndMissileCore
			break
		
		case "smart_core":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartSmartCore
			endSoulFunc = EndSmartCore
			break
		
		case "bullet_storm":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartBulletStormCore
			endSoulFunc = EndBulletStormCore
			break
		
		case "piercer_core":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartPiercerCore
			endSoulFunc = EndPiercerCore
			break
		
		case "auto_burst_core":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartAutoBurstCore
			endSoulFunc = EndAutoBurstCore
			break
		
		case "flight_core":
			passive = PAS_FUSION_CORE
			startSoulFunc = StartFlightCore
			endSoulFunc = EndFlightCore
			break*/
		
		default:
			passive = PAS_FUSION_CORE
			local loop_max = MasterModdedTitans.len()
			for( local E = 0; E < loop_max; E++ )
			{
				if( loop_max > 0 )
				{
					local t_a = MasterModdedTitans[ E ]

					if( t_a.setfile == GetSoulPlayerSettings( soul ) )
					{
						if( t_a.core_start != null && t_a.core_end != null )
						{
							startSoulFunc = t_a.core_start
							endSoulFunc = t_a.core_end
							printl("EEEEEEEEEEEEEEEEEEEE")
							printl( startSoulFunc )
							break
						}
					}
				}
			}
			//startSoulFunc = StartDamageCore
			//endSoulFunc = EndDamageCore
			//printl("AAAAAAAAAAAAAAAAAA")
			//break
	}

	SetCoreEffect( player, CreateChargeEffect )

	OnThreadEnd(
		function() : ( player, soul, passive, startSoulFunc, startPlayerFunc, endSoulFunc, endPlayerFunc )
		{
			if ( IsValid( soul ) )
			{
				soul.SetNextCoreChargeAvailable( Time() + TITAN_CORE_BUILD_TIME )

				if ( passive != null )
					TakePassive( soul, passive )

				if ( endSoulFunc != null )
					endSoulFunc( soul )


				if ( "coreEffect" in soul.s && IsValid( soul.s.coreEffect.ent ) )
				{
					soul.s.coreEffect.ent.Kill()
				}

				delete soul.s.coreEffect
			}

			if ( IsValid( player ) )
			{
				StopSoundOnEntity( player, EMP_BLAST_CHARGE_SOUND )
				if ( endPlayerFunc != null )
					endPlayerFunc( player )
			}
		}
	)

	local titan = soul.GetTitan()
	EmitSoundOnEntity( titan, EMP_BLAST_CHARGE_SOUND )

	wait TITAN_CORE_CHARGE_TIME

	if ( IsValid( titan ) )
		StopSoundOnEntity( titan, EMP_BLAST_CHARGE_SOUND )

	titan = soul.GetTitan()
	if ( !IsAlive( titan ) )
		return

	if ( marathon )
		EmitSoundOnEntity( titan, "Titan_CoreAbility_Sustain_Long" )
	else
		EmitSoundOnEntity( titan, "Titan_CoreAbility_Sustain" )

	PhysicsBlast( titan )
	BlastScreenShake( titan )
	//PushEverythingAway( titan )

	SetCoreEffect( titan, CreateCoreEffect )

	if ( passive != null )
		GivePassive( soul, passive )

	// Shields start charging right away
	soul.s.nextRegenTime = Time()

	if ( startSoulFunc != null && IsValid( soul ) )
		startSoulFunc( soul )

	if ( IsAlive( player ) )
	{
		if ( startPlayerFunc != null )
			startPlayerFunc( player )

		if ( player.IsTitan() )
			thread CoreColorCorrection( player, soul, coreDuration )
	}

	wait coreDuration
}

function SetCoreEffect( titan, func )
{
	Assert( IsAlive( titan ) )
	Assert( titan.IsTitan() )
	local soul = titan.GetTitanSoul()
	local chargeEffect = func( titan )
	if ( "coreEffect" in soul.s )
	{
		soul.s.coreEffect.ent.Kill()
	}
	else
	{
		soul.s.coreEffect <- null
	}

	soul.s.coreEffect = { ent = chargeEffect, func = func }
}

////////////////////////////////////////////////////////////////////////
// custom core functions
////////////////////////////////////////////////////////////////////////

//how kind of the devs to segment it.

function StartShieldCore( soul )
{
	local health = soul.GetShieldHealthMax()
	soul.SetShieldHealth( health )
}

function StartDamageCore( soul )
{
	AddToTitanDamageScaling( soul, 1.4 )
}

function EndDamageCore( soul )
{
	ClearTitanDamageScaling( soul )
}

function EndDashCore( player )
{
	player.SetDodgePowerDelayScale( 1.0 )
	player.SetPowerRegenRateScale( 1.0 )
}

function StartDashCore( player )
{
	// Dash recharges fast
	player.SetDodgePowerDelayScale( 0.05 )
	player.SetPowerRegenRateScale( 16.0 )
}

function EndSmartCore( soul )
{
	local titan = soul.GetTitan()
	local player = self.GetWeaponOwner()
	local weapon = titan.GetActiveWeapon().GetWeaponClassName()

	if ( weapon != null )
	{
		titan.TakeWeapon( weapon )
	}
	thread ReplaceTitanWeapon( titan, primary_before_replace, p_mods, "primary" )
}

function StartSmartCore( soul )//do i use minigun....do i use XO16? do i use... idk
{
	local titan = soul.GetTitan()
	RegisterPreviousWeapons( titan )
	local player = self.GetWeaponOwner()
	local weapon = titan.GetActiveWeapon().GetWeaponClassName()
	if ( weapon != null )
	{
		titan.TakeWeapon( weapon )
	}//one of these days a mf gonna make a smart 40mm cannon
	thread ReplaceTitanWeapon( titan, "mp_titanweapon_xo16", ["smart_core"], "primary" )

	//titan.GiveWeapon( "mp_weapon_mega3", ["smart_core"] )//super smort
	//shit, i got a calculating bitfield error, hol on. the _passives_shared doesnt include gun passives though..., not so smort now ;-;
}

function HoverTitanWizardry( player, soul, vel_z )
{
	local subtractor = 10
	local seconds_flight_ease = 0.05
	//player.kv.gravity = 0.0
	local vel = player.GetVelocity()
	vel.z = vel_z
	player.SetVelocity( vel )
	wait( seconds_flight_ease )
	//player.kv.gravity = 0.0
	if ( vel_z > 3 && is_hovering == true )
	{
		if ( vel_z < subtractor )
		{
			vel_z = 3
		}
		else
		{
			vel_z -= subtractor
		}
		HoverTitanWizardry( player, soul, vel_z )
		return
	}
	else if ( is_hovering == true ) //TitanCoreInUse( player )
	{
		HoverTitanWizardry( player, soul, vel_z )
		return
	}
	return
}

// AllStar: make sure they don't have vortex out or it breaks. Pilot Bots compat: players only, the titan can
// be an NPC by the time the core ends (its pilot left).
function PutAwayVortex( titan )
{
	if ( !titan.IsPlayer() )
		return
	titan.HolsterWeapon()
	titan.DeployWeapon()
}

// Pilot Bots compat: the weapons before the core are kept on the titan's soul too, so each titan gets
// its own back (these globals were shared by every titan in its core at the same time). The cores call
// TakePlayerWeapons before they read the globals to give the weapon back: it sets them to this soul's.
function RegisterPreviousWeapons( titan )
{
	PutAwayVortex( titan )
	local active = titan.GetActiveWeapon()
	local ordnance = titan.GetOffhandWeapon( 0 )
	local special = titan.GetOffhandWeapon( 1 )
	primary_before_replace <- IsValid( active ) ? active.GetWeaponClassName() : null
	ordnance_before_replace <- IsValid( ordnance ) ? ordnance.GetWeaponClassName() : null
	special_before_replace <- IsValid( special ) ? special.GetWeaponClassName() : null
	p_mods <- IsValid( active ) ? active.GetMods() : []
	o_mods <- IsValid( ordnance ) ? ordnance.GetMods() : [] //mods
	s_mods <- IsValid( special ) ? special.GetMods() : [] //mods

	local soul = titan.GetTitanSoul()
	if ( IsValid( soul ) )
	{
		soul.s.weaponsBeforeCore <- { primary = primary_before_replace, ordnance = ordnance_before_replace, special = special_before_replace,
			p_mods = p_mods, o_mods = o_mods, s_mods = s_mods }
	}
}

function TakePlayerWeapons( soul, weapon_type )
{
	if ( IsValid( soul ) && "weaponsBeforeCore" in soul.s )
	{
		local before = soul.s.weaponsBeforeCore
		primary_before_replace <- before.primary
		ordnance_before_replace <- before.ordnance
		special_before_replace <- before.special
		p_mods <- before.p_mods
		o_mods <- before.o_mods
		s_mods <- before.s_mods
	}

	local titan = IsValid( soul ) ? soul.GetTitan() : null
	if ( !IsValid( titan ) )
		return
	PutAwayVortex( titan )

	local weapon = null
	switch ( weapon_type )
	{
		case "primary":
			weapon = titan.GetActiveWeapon()
			break

		case "ordnance":
			weapon = titan.GetOffhandWeapon( 0 )
			break

		case "special":
			weapon = titan.GetOffhandWeapon( 1 )
			break
	}
	if ( IsValid( weapon ) )
		titan.TakeWeapon( weapon.GetWeaponClassName() )
}

function ReplaceTitanWeapon( titan, weapon, mods, slot_string )
{
	local soul = IsValid( titan ) ? titan.GetTitanSoul() : null

	wait( 0.5 )//I am a wizard, who conjours magic numbers

	if ( weapon == null )
	{
		if ( slot_string == "primary" )
			weapon = "mp_titanweapon_xo16"
		else if ( slot_string == "ordnance" )
			weapon = "mp_titanweapon_salvo_rockets"
		else
			weapon = "mp_titanweapon_vortex_shield"
	}

	// While a titan executes another (melee) its weapon is put away and the game refuses to give one
	// ("Couldn't give weapon"): the core's weapon was taken already, so the titan was left with none.
	// Tried again until the execution is over.
	local giveUntil = Time() + 10.0
	while ( true )
	{
		// The pilot may have left the titan or got in meanwhile: the weapon goes to whoever is the titan now.
		if ( IsValid( soul ) )
			titan = soul.GetTitan()
		if ( !IsValid( titan ) || !IsAlive( titan ) )
			return

		try
		{
			if ( slot_string == "primary" )
			{
				// Not taken if it was put away when the core ended: replaced now.
				foreach ( held in titan.GetMainWeapons() )
				{
					if ( IsValid( held ) && held.GetWeaponClassName() == weapon )
						titan.TakeWeapon( weapon )
				}
				titan.GiveWeapon( weapon, mods )
				titan.SetActiveWeapon( weapon )
			}
			else
			{
				local slot = slot_string == "ordnance" ? 0 : 1
				// The other offhand slot has it already (Piercer Core's Charge Cannon on an Ion that has it
				// as its tactical): the game refuses a weapon in two slots, so this slot stays empty.
				local other = titan.GetOffhandWeapon( 1 - slot )
				if ( IsValid( other ) && other.GetWeaponClassName() == weapon )
					return
				if ( IsValid( titan.GetOffhandWeapon( slot ) ) )
					titan.TakeOffhandWeapon( slot )
				titan.GiveOffhandWeapon( weapon, slot, mods )
			}
			return
		}
		catch ( e )
		{
			if ( Time() > giveUntil )
			{
				printt( "ReplaceTitanWeapon: could not give " + weapon + " (" + slot_string + "): " + e )
				return
			}
		}
		wait( 0.25 )
	}
}

//References
//TakeOffhandWeapon( slot_num )
//GiveOffhandWeapon( weapon, slot_num, mods )
//GetOffhandWeapon( slot_num )
//player.GetActiveWeapon()
//ReplaceActiveWeapon( name )

//EX:  titan.GetOffhandWeapon( 0 ) this is ordnance, 1 is special

////////////////////////////////////////////////////////////////////////
// core fx and color correction
////////////////////////////////////////////////////////////////////////
function CreateCoreEffect( player )
{
	Assert( player.IsTitan() )

	local chargeEffect = CreateEntity( "info_particle_system" )
	chargeEffect.kv.start_active = 1
	chargeEffect.kv.VisibilityFlags = 6 // everyone but owner
	chargeEffect.kv.effect_name = EMP_CORE_EFFECT
	chargeEffect.SetName( UniqueString() )
	chargeEffect.SetParent( player, "hijack", false, 0 )
	chargeEffect.SetOwner( player )
	DispatchSpawn( chargeEffect, false )
	return chargeEffect
}


function CreateChargeEffect( player )
{
	Assert( player.IsTitan() )

	local chargeEffect = CreateEntity( "info_particle_system" )
	chargeEffect.kv.start_active = 1
	chargeEffect.kv.VisibilityFlags = 6 // everyone but owner
	chargeEffect.kv.effect_name = EMP_BLAST_CHARGE_EFFECT
	chargeEffect.SetName( UniqueString() )
	chargeEffect.SetParent( player, "hijack", false, 0 )
	chargeEffect.SetOwner( player )
	DispatchSpawn( chargeEffect, false )
	return chargeEffect
}

function CoreColorCorrection( player, soul, duration )
{
	player.EndSignal( "OnDeath" )
	player.EndSignal( "Disconnected" )
	player.EndSignal( "TitanEjectionStarted" )
	player.EndSignal( "SettingsChanged" )
	soul.EndSignal( "Doomed" )
	soul.EndSignal( "OnDestroy" )

	local colorCorrection	= GetColorCorrectionByFileName( player, "materials/correction/overdrive1.raw" )

	if ( !colorCorrection )
		return null

	local fadeInDuration = 0.5
	local fadeOutDuration = 0.5
	local colorTime = duration
	local maxweight = 1
	local isMaster = 0

	colorCorrection.kv.fadeInDuration = fadeInDuration
	colorCorrection.kv.fadeOutDuration = fadeOutDuration
	colorCorrection.kv.maxweight = maxweight
	colorCorrection.kv.spawnflags = isMaster

	colorCorrection.Fire( "Enable" )
	colorCorrection.Fire( "Disable", "", colorTime + fadeInDuration )

	OnThreadEnd(
		function() : ( colorCorrection )
		{
			if ( !IsValid( colorCorrection ) )
				return

			colorCorrection.Fire( "Disable" )
		}
	)

	wait duration + fadeInDuration + fadeOutDuration + 1.0
}


////////////////////////////////////////////////////////////////////////
// Core-start effect functions
////////////////////////////////////////////////////////////////////////


function PhysicsBlast( titan )
{
	// Physics explosion
	local knockback = CreateEntity( "env_physexplosion" )
	knockback.kv.magnitude = 2500
	knockback.kv.radius = EMP_BLAST_RADIUS
	knockback.kv.spawnflags = 3 //11 // No Damage - Only Force, Push Players, Test LOS
	knockback.SetName( UniqueString() )
	knockback.SetOrigin( titan.GetOrigin() + Vector( 0, 0, 32 ) )
	knockback.SetTeam( titan.GetTeam() )
	DispatchSpawn( knockback, false )
	knockback.Fire( "Explode" )
	knockback.Kill( 2.0 )
}

function BlastScreenShake( titan )
{
	// Screen shake
	local amplitude = 16
	local frequency = 5.0
	local duration = 2.0
	local radius = 1500
	local shake = CreateShake( titan.GetOrigin(), amplitude, frequency, duration, radius )
	shake.SetParent( titan, "CHESTFOCUS" )
	shake.Kill( 3.0 )
}

function PushEverythingAway( titan )
{
	// Push everything away
	local pushableEnts = []
	pushableEnts.extend( GetPlayerArray() )
	pushableEnts.extend( GetNPCArray() )

	local radiusSq = EMP_BLAST_RADIUS * EMP_BLAST_RADIUS
	local dist
	local maxPushBackScale
	local upVel
	local targetVelocity
	local directionVec
	local settings

	local team = titan.GetTeam()
	local soul = titan.GetTitanSoul()

	foreach ( ent in pushableEnts )
	{
		if ( ent.GetTeam() == team )
			continue

		dist = DistanceSqr( ent.GetOrigin(), titan.GetOrigin() )
		if ( dist >= radiusSq )
			continue

		upVel = ent.IsTitan() ? 100 : 50

		if ( IsPilot( ent ) )
		{
			if ( ent.GetPetTitan() == titan )
				continue

			maxPushBackScale = 250
			if ( ent.GetTitanSoulBeingRodeoed() == soul )
			{
				ent.Signal( "RodeoOver" )
				ent.ClearParent()
			}
		}
		else if ( ent.IsTitan() )
		{
			settings = ent.GetPlayerSettings()
			maxPushBackScale = GetPlayerSettingsFieldForClassName( settings, "meleePushback" ) * TITAN_CORE_PUSHBACK_MULTIPLIER_VS_TITANS
		}
		else
		{
			maxPushBackScale = 400
		}

		if ( ent.GetTeam() == titan.GetTeam() )
			maxPushBackScale *= 0.2

		maxPushBackScale = GraphCapped( dist, 0, radiusSq, maxPushBackScale * 2.0, maxPushBackScale * 0.5 )

		directionVec = ( ent.GetOrigin() + Vector( 0, 0, upVel ) ) - titan.GetOrigin()
		directionVec.Norm()

		targetVelocity = ent.GetVelocity()
		targetVelocity += directionVec * maxPushBackScale

		//targetVelocity = ClampVerticalVelocity( targetVelocity, TITAN_MELEE_MAX_VERTICAL_PUSHBACK  )
		ent.SetVelocity( targetVelocity )
	}
}

main()
