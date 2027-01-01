const VM_CAM_ATTACHMENT = "HATCH_HEAD"//"CAMERA_EYE"//"HATCH_HEAD"//
random_execs_npc <- [ "tone_prime", "bt_kickshoot", "ion", "northstar" ]//"scorch", "northstar_prime", "bt_flip", "tone", 
random_execs <- [ "atlas", "stryder", "tone_prime", "bt_kickshoot", "ion", "northstar" ]

if ( IsServer() ) // FO
{
	RAGDOLL_IMPACT_TABLE_IDX <- PrecacheImpactEffectTable( "ragdoll_human" )
}

function main()
{
	local table =
	{
		attackerOriginFunc = GetEyeOrigin
		targetOriginFunc = GetEyeOrigin
		array = []
		meleeThreadShared = Bind( MeleeThread_TitanVsTitan )
	}
	level.allMeleeActions[ "titan" ][ "titan" ] <- table

	local action =
	{
		enabled = true
		direction = Vector( 1, 0, 0 ),
		distance = TITAN_EXECUTION_RANGE
	}
	AddMeleeAction( "titan", "titan", action )

}

function MeleeThread_TitanVsTitan( actions, action, attacker, target )
{
	// function off for reload scripts
	MeleeThread_TitanVsTitan_Internal( actions, action, attacker, target )
}

function MeleeThread_TitanVsTitan_Internal( actions, action, attacker, target )
{
	Assert( target.IsTitan(), target + " is not Titan target" )
	Assert( attacker.IsPlayer() && attacker.IsTitan(), attacker + " is not Titan attacker" )

	OnThreadEnd(
		function() : ( attacker, target )
		{
			if ( IsValid( attacker ) && attacker.IsPlayer() )
			{
				attacker.PlayerMelee_SetState( PLAYER_MELEE_STATE_NONE )
			}
		}
	)

	if ( IsServer() )
	{
		printt( "Player", attacker, "attempting to melee", target, "TitanVsTitanMelee" )
	}

	if ( attacker.ContextAction_IsActive() || target.ContextAction_IsActive() )
	{
		printt("Either attacker or target already in ContextAction! Exiting Titan Vs Titan melee attempt")
		return
	}

	local func

	if ( !IsAlive( attacker ) )
		return

	if ( !IsAlive( target ) )
		return


	// should rename TitanType

	local execution_prefix = "ion_execution"

	local titanType = GetSoulTitanType(attacker.GetTitanSoul())
	
	// Identify the default, safe execution for the attacker's chassis
	local defaultFunc = MeleeThread_AtlasVsTitan
	if ( titanType == "stryder" )
		defaultFunc = MeleeThread_StryderVsTitan
	else if ( titanType == "ogre" )
		defaultFunc = MeleeThread_OgreVsTitan

	if ( target.IsNPC() && !TitanHasPilotInTitan( target ) )
	{
		local execution_type = Random( random_execs_npc )

		switch( titanType )
		{
			case "ogre":
			case "stryder":
			case "atlas":
				func = MeleeThread_AtlasVsTitanNPC
				break
					
			default:
				switch ( execution_type )
				{
					case "atlas":
						func = MeleeThread_AtlasVsTitanNPC
						break
					case "ogre":
						func = MeleeThread_OgreVsTitan
						break
					
					case "ion":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "ion_execution"
						break
					case "tone":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "tone_execution"
						break
					case "tone_prime":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "tone_prime_execution"
						break
					case "northstar":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "northstar_execution"
						break
					case "northstar_prime":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "northstar_prime_execution"
						break
					case "scorch":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "scorch_execution"
						break
					case "bt_kickshoot":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "bt_kickshoot_execution"
						break
					case "bt_flip":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "bt_flip_execution"
						break
					case "bt_pilot_rip":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "bt_pilot_rip_execution"
						break
					
					default:
						func = MeleeThread_AtlasVsTitanNPC
						break
				}
		}
	}
	else
	{
		// Map titan type to the matching execution func
		local execution_type = Random( random_execs )
		//if ( titanType == ( "special_ogre" || "ogre" ) ) //just in case
			//execution_type = Random( [ execution_type, "ogre" ] )

		switch( titanType )
		{
			case "ogre":
			case "stryder":
			case "atlas":
				// FO: choose one of the titan execution handlers at random
				func = Random( [ MeleeThread_AtlasVsTitan, MeleeThread_StryderVsTitan, MeleeThread_OgreVsTitan ] )
				break

			default:
				switch ( execution_type )
				{
					case "stryder":
						func = MeleeThread_StryderVsTitan
						break
					case "atlas":
						func = MeleeThread_AtlasVsTitan
						break
					
					case "ion":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "ion_execution"
						break
					case "tone":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "tone_execution"
						break
					case "tone_prime":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "tone_prime_execution"
						break
					case "northstar":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "northstar_execution"
						break
					case "northstar_prime":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "northstar_prime_execution"
						break
					case "scorch":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "scorch_execution"
						break
					case "bt_kickshoot":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "bt_kickshoot_execution"
						break
					case "bt_flip":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "bt_flip_execution"
						break
					case "bt_pilot_rip":
						func = MeleeThread_AllStarVsTitan
						execution_prefix = "bt_pilot_rip_execution"
						break
					
					default:
						func = MeleeThread_AtlasVsTitan
						break
				}
		}

		// If attacker is player, ensure the viewmodel has the required first-person anim,
		// otherwise fall back to the chassis default.
		if ( attacker.IsPlayer() )
		{
			local viewmodel = attacker.GetFirstPersonProxy()
			local requiredAnim = ""
			
			// Map the selected function to the first-person animation it requires
			if ( func == MeleeThread_OgreVsTitan )
				requiredAnim = "ogpov_melee_armrip_attacker"
			else if ( func == MeleeThread_StryderVsTitan )
				requiredAnim = "strypov_melee_sync_frontkill"
			else if ( func == MeleeThread_AtlasVsTitan )
				requiredAnim = "atpov_melee_sync_frontkill"

			// If the viewmodel is missing the animation, fallback to default
			if ( IsValid( viewmodel ) && requiredAnim != "" && !viewmodel.Anim_HasSequence( requiredAnim ) )
			{
				printt( "Viewmodel missing anim: " + requiredAnim + ". Falling back to " + titanType + " default." )
				func = defaultFunc
			}
		}
	}

	if ( !func )
		return

	attacker.PlayerMelee_ExecutionStartAttacker( 0 )
	target.PlayerMelee_ExecutionStartTarget( attacker )

	local hadPilot = false
	local isCaptain = false

	if ( typeof( TitanHasPilotInTitan ) == "function" )
		hadPilot = TitanHasPilotInTitan( target )
	else if ( "pilotedtitans" in file )
		hadPilot = ( target in file.pilotedtitans )

	if ( "pilotIsNPCCaptain" in target.s )
		isCaptain = target.s.pilotIsNPCCaptain

	local awardAttrition = ( func == MeleeThread_OgreVsTitan || func == MeleeThread_AllStarVsTitan )

	// Atlas/Stryder: the Titan can be destroyed before the Pilot prop is killed, so by the time this
	// function resumes the Titan is invalid and the splash has no name. The prop pays the "Terminated"
	// splash itself when it dies (see PilotPropTerminated in _score.nut), while it is still valid.
	local propPaysTermination = ( ( func == MeleeThread_AtlasVsTitan || func == MeleeThread_StryderVsTitan ) && target.IsNPC()
		&& ( "pilotIsNPCCaptain" in target.s || "isFO_Titan" in target.s ) )

	if ( func == MeleeThread_AllStarVsTitan )
		waitthread func( actions, action, attacker, target, execution_prefix )
	else
		waitthread func( actions, action, attacker, target )

	if ( propPaysTermination )
		return

	printt( "Titan execution finished: hadPilot=" + hadPilot + " isCaptain=" + isCaptain + " attackerValid=" + IsValid( attacker ) )
	thread AwardPilotTermination( attacker, IsValid( target ) ? target : null, hadPilot, isCaptain, awardAttrition )
}



function TitanMeleeRestoreTarget( target, e )
{
	target.ClearParent()
	target.Anim_Stop()
	if ( target.IsPlayer() )
		target.ClearAnimViewEntity()

	if ( !target.IsNPC() )
	{
		target.EnableWeaponViewModel()
		UnStuck( target, e.startOrigin )
	}
}

function MeleeThread_AtlasVsTitanNPC( actions, action, attacker, target )
{
	if ( !IsAlive( attacker ) )
		return

	if ( !IsAlive( target ) )
		return


	Assert( target.IsNPC(), "NPC ONLY" )
	local attackerAnimation1p = "atpov_melee_sync_frontkill_autotitan"
	local attackerAnimation3p = "at_melee_sync_frontkill_autotitan"
	local targetAnimation3p = "at_melee_sync_frontdeath_autotitan"

	target.Signal( "TitanStopsThinking" ) // in future, need to make titan scripted anims co-exist better and not require gotcha stuff like this -Mackey

	local e = {}
	e.attackerViewBody <- null

	e.attackerStartOrg <- attacker.GetOrigin()

	local ref = CreateMeleeScriptMoverBetweenEnts( attacker, target )

	local attackerSequence = CreateFirstPersonSequence()
	attackerSequence.blendTime = 0.25
	attackerSequence.attachment = "ref"
	attackerSequence.enablePlanting = true
	attackerSequence.useAnimatedRefAttachment = true

	local targetSequence = clone attackerSequence

	attackerSequence.thirdPersonAnim = attackerAnimation3p
	// attackerSequence.thirdPersonAnimIdle = "at_melee_sync_frontkill_end_idle"

    if ( attacker.IsPlayer() )
		attackerSequence.firstPersonAnim = attackerAnimation1p
	targetSequence.thirdPersonAnim = targetAnimation3p
	targetSequence.blendTime = 0.25

	target.s.meleeExecutionAttacker <- attacker

	// attacker.SetInvulnerable()
	target.SetInvulnerable()    //HACK: Have to SetInvulnerable first before attacker holsters weapon, because if the attacker is vortexing, holster will release bullets caught and kill off the victim if low enough health
	if ( ShouldHolsterWeaponForMelee( attacker ) )
		attacker.HolsterWeapon()

	local attackerViewBody

	// needs shortened verions
	EmitDifferentSoundsOnEntityForPlayerAndWorld( "Titan_1p_Sync_Melee_vs_AutoTitan", "Titan_3p_Sync_Melee_vs_AutoTitan", attacker, attacker )

	local soul = target.GetTitanSoul()
	soul.SetInvalidHealthBarEnt( true )

	if ( !( "isRodeoEnabled" in target.s ) )
		target.s.isRodeoEnabled <- null
	target.s.isRodeoEnabled = false
	AddAnimEvent( target, "rider_rodeo_over", ForceRodeoOver  )

	target.SetInvulnerable() //Setting target of execution as invulnerable to prevent them dying mid-way
	HideTitanEyePartial( target )

	OnThreadEnd(
		function() : ( ref, attacker, target, e  )
		{
			if ( IsValid( ref ) )
			{
				if ( IsValid( attacker ) )
					attacker.ClearParent()

				if ( IsValid( target ) )
					target.ClearParent()

				AssertNoPlayerChildren( ref )
				ref.Kill()
			}

			if ( IsValid( attacker ) )
			{
				attacker.ClearInvulnerable()
				if ( attacker.IsPlayer() )
				{
					attacker.UnforceStand()
					attacker.ClearAnimViewEntity()
					attacker.DeployWeapon()
				}
				attacker.ClearParent()
				attacker.PlayerMelee_ExecutionEndAttacker()

				if ( IsAlive( attacker ) )
				{
					// if we got into solid, teleport back to safe place
					UnStuck( attacker, e.attackerStartOrg )
				}
			}

			if ( IsValid( target ) )
			{
				target.PlayerMelee_ExecutionEndTarget()

				if ( IsAlive( target ) )
				{
					local attack = attacker
					if ( !IsValid( attack ) )
						attack = null

					target.Die( attack, attack, { scriptType = 0, damageSourceId = eDamageSourceId.titan_melee } )
				}
				if ( "meleeExecutionAttacker" in target.s )
				{
					delete target.s.meleeExecutionAttacker
				}
			}
		}
	)

	thread FirstPersonSequence( targetSequence, target, ref )
	waitthread FirstPersonSequence( attackerSequence, attacker, ref )

	//wait ( 50.0 / 30.0 ) // 37 frames in
}


function MeleeThread_StryderVsTitan( actions, action, attacker, target )
{
	local e = {}
	e.gib <- true
	e.attackerAnimation1p <- "strypov_melee_sync_frontkill"
	e.attackerAnimation3p <- "stry_melee_sync_frontkill"
	e.targetAnimation3p <- "stry_melee_sync_frontdeath"
	e.targetPilotAnimationForAttacker <- "pt_stry_melee_sync_front_pilotkill_1st"
	e.targetPilotAnimationForObserver <- "pt_stry_melee_sync_front_pilotkill_3rd"
	e.targetPilotAnimationForObserver1st <- "ptpov_stry_tvtmelee_targetdeath"
	e.TitanSpecific1pSyncMeleeSound <- "Stryder_1p_Sync_Melee"
	e.TitanSpecific3pSyncMeleeSound <- "Stryder_3p_Sync_Melee"

	MeleeThread_TitanRipsPilot( e, actions, action, attacker, target )
}

function MeleeThread_AtlasVsTitan( actions, action, attacker, target )
{
	local e = {}
	e.gib <- false
	e.attackerAnimation1p <- "atpov_melee_sync_frontkill"
	e.attackerAnimation3p <- "at_melee_sync_frontkill"
	e.targetAnimation3p <- "at_melee_sync_frontdeath"
	e.targetPilotAnimationForAttacker <- "pt_melee_sync_front_pilotkill_1st"
	e.targetPilotAnimationForObserver <- "pt_melee_sync_front_pilotkill_3rd"
	e.targetPilotAnimationForObserver1st <- "ptpov_tvtmelee_targetdeath"
	e.TitanSpecific1pSyncMeleeSound <- "Atlas_1p_Sync_Melee"
	e.TitanSpecific3pSyncMeleeSound <- "Atlas_3p_Sync_Melee"

	MeleeThread_TitanRipsPilot( e, actions, action, attacker, target )
}

function MeleeThread_TitanRipsPilot( e, actions, action, attacker, target )
{
	e.attackerViewBody <- null
	e.target <- target
	e.attacker <- attacker

	e.attackerStartOrg <- attacker.GetOrigin()

	local ref = CreateMeleeScriptMoverBetweenEnts( attacker, target )

	local attackerSequence = CreateFirstPersonSequence()
	attackerSequence.blendTime = 0.25
	attackerSequence.attachment = "ref"
	attackerSequence.enablePlanting = true
	attackerSequence.useAnimatedRefAttachment = true

	local targetSequence = clone attackerSequence

	attackerSequence.thirdPersonAnim = e.attackerAnimation3p
	// attackerSequence.thirdPersonAnimIdle = "at_melee_sync_frontkill_end_idle"

    if ( attacker.IsPlayer() )
		attackerSequence.firstPersonAnim = e.attackerAnimation1p
	targetSequence.thirdPersonAnim = e.targetAnimation3p
	targetSequence.blendTime = 0.25

	target.s.meleeExecutionAttacker <- attacker

	// attacker.SetInvulnerable()
	target.SetInvulnerable()    //HACK: Have to SetInvulnerable first before attacker holsters weapon, because if the attacker is vortexing, holster will release bullets caught and kill off the victim if low enough health
	if ( ShouldHolsterWeaponForMelee( attacker ) )
		attacker.HolsterWeapon()

	if ( !target.IsNPC() )
		target.DisableWeaponViewModel()

	local attackerViewBody

	EmitDifferentSoundsOnEntityForPlayerAndWorld( e.TitanSpecific1pSyncMeleeSound, e.TitanSpecific3pSyncMeleeSound, attacker, attacker )

    local attackerViewBody //= Wallrun_CreateCopyOfPilotModel( target ) //attackerViewBody is the model of the pilot getting ripped out of the cockpit
	if ( target.IsPlayer() )
	    attackerViewBody = Wallrun_CreateCopyOfPilotModel( target )
	else
	    attackerViewBody = CreateCopyOfPilotModel( target )
	attackerViewBody.SetOrigin( ref.GetOrigin() )
	e.attackerViewBody = attackerViewBody
	attackerViewBody.SetOwner( attacker )
	attackerViewBody.kv.VisibilityFlags = 1 //owner only
	attackerViewBody.SetRagdollImpactFX( RAGDOLL_IMPACT_TABLE_IDX )
	attackerViewBody.SetContinueAnimatingAfterRagdoll( true )

	local attackerBodySequence = CreateFirstPersonSequence()
	attackerBodySequence.attachment = "ref"
	attackerBodySequence.teleport = true
	attackerBodySequence.thirdPersonAnim = e.targetPilotAnimationForAttacker

	local targetBodySequence = CreateFirstPersonSequence()
	targetBodySequence.attachment = "ref"
	targetBodySequence.blendTime = 0.25
	targetBodySequence.thirdPersonAnim = e.targetPilotAnimationForObserver
	if ( target.IsPlayer() )
	    targetBodySequence.firstPersonAnim = e.targetPilotAnimationForObserver1st


	local soul = target.GetTitanSoul()
	soul.SetInvalidHealthBarEnt( true )

    local targetTitan = target
    if ( target.IsPlayer() )
	{
	    e.oldPlayerSettings <- target.s.storedPlayerSettings

		switch( GetSoulTitanType( soul ) )
		{
			case "stryder":
				target.s.storedPlayerSettings = "pilot_titan_cockpit_stryder"
				break

			case "ogre":
			case "destroyer":
				target.s.storedPlayerSettings = "pilot_titan_cockpit_ogre"
				break

			default:
				target.s.storedPlayerSettings = "pilot_titan_cockpit" // needs to be per titan
				break
		}

		targetTitan = CreateTitanFromPlayer( target ) //TargetTitan is the NPC Titan that is created temporarily during execution
	}

//	if ( !( "isRodeoEnabled" in targetTitan.s ) )
//		targetTitan.s.isRodeoEnabled <- null

	targetTitan.s.isRodeoEnabled <- false

	if ( GameRules.GetGameMode() == CAPTURE_THE_FLAG && PlayerHasEnemyFlag( target ) )
	{
		ReturnFlagFromPlayer( target, attacker )
	}

	if ( GameRules.GetGameMode() == CAPTURE_THE_FLAG_PRO && PlayerHasEnemyFlag( target ) )
	{
		ReturnFlagFromPlayer( target, attacker )
	}

    if ( target.IsPlayer() )
	    TitanBecomesPilot( target, targetTitan )
	local prop
    if ( !target.IsPlayer() )
	{
	    prop = CreateEntity( "npc_soldier" )
	    DispatchSpawn( prop )
	    prop.SetOrigin( target.GetOrigin() )
	    prop.SetInvulnerable()
	    prop.SetTeam( target.GetTeam() )

		local pilotName = target.GetName()
		prop.SetTitle( pilotName )
		prop.SetName( pilotName )
		prop.s.pilotName <- pilotName

	    prop.SetModel( attackerViewBody.GetModelName() )

		if ( ( "pilotIsNPCCaptain" in target.s) || ( "isFO_Titan" in target.s ) )
		{
			prop.s.isPilotProp <- true
			prop.s.pilotPropIsCaptain <- ( "pilotIsNPCCaptain" in target.s )
		}
	}

	local soul = targetTitan.GetTitanSoul()
	Assert( soul )
	soul.ClearRodeoAllowed()

	AddAnimEvent( targetTitan, "rider_rodeo_over", ForceRodeoOver )

	targetTitan.SetOwner( target )
	targetTitan.kv.VisibilityFlags = 6 //owner cant see
	targetTitan.SetInvulnerable() //Setting target of execution as invulnerable to prevent them dying mid-way
	HideTitanEyePartial( targetTitan )
	targetTitan.s.noLongerCountsForLTS <- true

    if ( target.IsPlayer() )
	{
	    target.SetOwner( attacker )
	    target.kv.VisibilityFlags = 6 //owner cant see
	    targetTitan.PlayerMelee_ExecutionStartTarget( attacker )
	}
	else if ( IsValid( prop ) )
	{
		prop.SetOwner( attacker )
		prop.kv.VisibilityFlags = 6 //owner cant see
		targetTitan.s.pilotHandledByExecution <- true   // Titan death must not pay pilot bonus
		target = prop
	}
	e.targetTitan <- targetTitan
	if ( GameRules.GetGameMode() == ATTRITION )
		e.gaveTitanAttritionPoints <- false

	OnThreadEnd(
		function() : ( ref, attacker, target, targetTitan, e  )
		{
			if ( IsValid( ref ) )
			{
				if ( IsValid( attacker ) )
				{
					printtodiag( Time() + ": MeleeThread_TitanRipsPilot: OnThreadEnd: Attacker is " + attacker + "\n" )
					if ( attacker.IsPlayer() )
					{
						printtodiag( Time() + ": MeleeThread_TitanRipsPilot: OnThreadEnd: Attacker player name is: " + attacker.GetPlayerName() + "\n"  )
					}
					attacker.ClearParent()
				}
				else
				{
					printtodiag( Time() + ": MeleeThread_TitanRipsPilot: OnThreadEnd: Attacker is not valid. Going to TryClearParent().\n"  )
					TryClearParent( attacker )
				}

				if ( IsValid( target ) )
				{
					printtodiag( Time() + ": MeleeThread_TitanRipsPilot: OnThreadEnd: Target is " + target + "\n"  )
					if ( target.IsPlayer() )
					{
						printtodiag( Time() + ": MeleeThread_TitanRipsPilot: OnThreadEnd: Target player name is: " + target.GetPlayerName() + "\n"  )
					}
					target.ClearParent()
				}
				else
				{
					printtodiag( Time() + ": MeleeThread_TitanRipsPilot: OnThreadEnd: Target is not valid. Going to TryClearParent().\n"  )
					TryClearParent( target )
				}

				AssertNoPlayerChildren( ref )
				ref.Kill()
			}

			if ( IsValid( attacker ) )
			{
				if ( attacker.IsPlayer() )
				{
				    attacker.UnforceStand()
				    attacker.ClearAnimViewEntity()
				    attacker.DeployWeapon()
				}
				attacker.ClearParent()
				attacker.PlayerMelee_ExecutionEndAttacker()

				if ( IsAlive( attacker ) )
				{
					// if we got into solid, teleport back to safe place
					UnStuck( attacker, e.attackerStartOrg )
				}
			}

			if ( IsValid( target ) )
			{
				if ( target.IsPlayer() )
				{
				    target.PlayerMelee_ExecutionEndTarget()
				    if ( HasAnimEvent( target, "pink_mist" ) )
					    DeleteAnimEvent( target, "pink_mist", MeleePinkMist )
				}

				if ( IsAlive( e.target ) )
					MeleePinkMist( null, e )
				
				// The Stryder execution can be interrupted by the attacker's death
				// before the pink_mist event fires. Clear the flag here too, so a
				// target killed by the interrupt cannot stay invulnerable.
				target.ClearInvulnerable()
			}

			if ( IsValid( e.attackerViewBody ) )
				e.attackerViewBody.Kill()

			if ( IsValid( target ) )
			{
				if ( "meleeExecutionAttacker" in target.s )
					delete target.s.meleeExecutionAttacker
			}
		}
	)

	waitthread TitanSyncedMeleeAnimationsPlay( attackerBodySequence, attackerViewBody, ref, targetBodySequence, target, attackerSequence, attacker, targetSequence, targetTitan, e )
}

function TitanSyncedMeleeAnimationsPlay( attackerBodySequence, attackerViewBody, ref, targetBodySequence, target, attackerSequence, attacker, targetSequence, targetTitan, e )
{
	e.thrown <- false
	OnThreadEnd (
		function () : ( targetTitan, target, attacker, e )
		{
			if ( IsValid( attacker ) && !IsAlive( attacker ) )
			{
				attacker.Anim_Stop()

				if ( IsValid( target ) && !e.thrown && IsAlive( target ) && target.IsPlayer() )
				{
					target.Anim_Stop()
					target.SetOwner( null )
					target.GetFirstPersonProxy().Anim_Stop()
					target.ClearAnimViewEntity()
					target.SetPlayerSettings( e.oldPlayerSettings )
					target.kv.VisibilityFlags = 7 // all can see
					target.Die( attacker, attacker, { damageSourceId = eDamageSourceId.titan_execution, scriptType = DF_GIB } )
				}
			}
			else if ( !IsValid( attacker ) && IsValid( target ) && !e.thrown && IsAlive( target ) && target.IsPlayer() )
			{
				target.Anim_Stop()
				target.SetOwner( null )
				target.GetFirstPersonProxy().Anim_Stop()
				target.ClearAnimViewEntity()
				target.SetPlayerSettings( e.oldPlayerSettings )
				target.kv.VisibilityFlags = 7 // all can see
			    target.Die( target, target, { damageSourceId = eDamageSourceId.titan_execution, scriptType = DF_GIB } )
			}
		}
	)

	attacker.EndSignal( "OnDestroy" )
	attacker.EndSignal( "OnDeath" )
	attacker.EndSignal( "Disconnected" )
	target.EndSignal( "Disconnected" )
//	target.EndSignal( "OnDeath" )

	targetTitan.Anim_AdvanceCycleEveryFrame( true )

	thread FirstPersonSequence( attackerBodySequence, attackerViewBody, ref )
	thread FirstPersonSequence( targetBodySequence, target, ref )
	thread FirstPersonSequence( attackerSequence, attacker, ref )
	thread FirstPersonSequence( targetSequence, targetTitan, ref )
	thread HandlePlayerTitanKill( target, targetTitan )
	if ( !target.IsPlayer() )
		thread KillTarget( attacker, target )
	local duration = attacker.GetSequenceDuration( attackerSequence.thirdPersonAnim )

	if ( e.targetAnimation3p == "at_melee_sync_frontdeath" )
	{
		thread MeleeThrowIntoWallSplat( attacker, target, e )
	}
	else if ( attacker.IsPlayer() || target.IsPlayer() )
	{
		AddAnimEvent( target, "pink_mist", MeleePinkMist, e )
	}

	local timer = 1

	wait timer

	// first the victim cant see his titan, as a pilot, and then he can
	targetTitan.SetNextThinkNow()
	targetTitan.kv.VisibilityFlags = 7 // owner can see
	targetTitan.SetNextThinkNow()
	wait duration - timer
}

function KillTarget( attacker, target )
{
	target.EndSignal( "OnDestroy" )
	target.EndSignal( "OnDeath" )
	OnThreadEnd (
		function () : ( attacker, target )
		{
			if ( IsValid( target ) && IsAlive( target ) && IsValid( attacker ) )
			    target.Die( attacker, attacker, { damageSourceId = eDamageSourceId.titan_execution, scriptType = DF_GIB } )
			else if ( IsValid( target ) && IsAlive( target ) && !IsValid( attacker ) )
			    target.Die( target, target, { damageSourceId = eDamageSourceId.titan_execution, scriptType = DF_GIB } )
		}
	)
	target.WaittillAnimDone()
}

function HandlePlayerTitanKill( target, targetTitan )
{
	targetTitan.EndSignal( "OnDestroy" )
	target.EndSignal( "OnDestroy" )
	targetTitan.EndSignal( "OnDeath" )
	target.EndSignal( "OnDeath" )
	OnThreadEnd (
		function () : ( targetTitan )
		{
			if ( IsValid( targetTitan ) && IsAlive( targetTitan ) )
			targetTitan.Die()
		}
	)
	targetTitan.WaittillAnimDone()
}

function MeleePinkMist( _, e ) //first parameter isn't used, but function signature is like this because it's being called from an anim event
{
	local target = e.target

	if ( !IsAlive( target ) )
		return
	local gibModel = GetGibModel( target )
	local vec = e.attackerViewBody.GetOrigin() - e.attacker.GetOrigin()
	vec.Norm()
	if ( target.IsPlayer() )
		e.attackerViewBody.Gib( gibModel, vec, false )

	// [LJS]원래 코드. 스트라이더가 타이탄 gib 시 파일럿 혈흔.
	e.attackerViewBody.Dissolve( ENTITY_DISSOLVE_PINKMIST, Vector( 0, 0, 0 ), 0 )
	// 워게임 형식으로 변경.
	e.attackerViewBody.Dissolve( ENTITY_DISSOLVE_NORMAL, Vector( 0, 0, 0 ), 0 )

	if ( IsValid( e.attacker ) )
	{
		target.Die( e.attacker, e.attacker, { damageSourceId = eDamageSourceId.titan_execution, scriptType = DF_GIB } )
	}
	else
	{
		target.Die( e.target, target, { damageSourceId = eDamageSourceId.titan_execution, scriptType = DF_GIB } )
	}

    if ( target.IsPlayer() )
		target.ClearAnimViewEntity()

	target.ClearInvulnerable()
}

function MeleeThrowIntoWallSplat( attacker, target, e )
{
	OnThreadEnd(
		function () : ( target, e )
		{
			if ( IsValid( target ) )
			{
				TitanMeleeRestoreTarget( target, e )
				target.ClearInvulnerable()
			}
		}
	)

    target.EndSignal( "OnDestroy" )
	target.EndSignal( "OnDeath" )
	target.EndSignal( "Disconnected" )

	e.startOrigin <- target.GetOrigin()
	wait 2.8
	e.thrown = true


	// attacker got killed? saved!
	if ( !IsAlive( attacker ) )
		return

	local angles = attacker.GetAngles()
	angles = angles.AnglesCompose( Vector( -15, 0, 0 ) )
	local forward = angles.AnglesToForward()

	local endPos
	for ( ;; )
	{
		if ( !target.Anim_IsActive() )
			break

		local org = target.GetOrigin()
		if ( IsAlive( attacker ) )
		{
			local titanPilotTrace = TraceLine( attacker.EyePosition(), org, attacker )

			if ( titanPilotTrace.fraction < 1.0 )
			{
				endPos = titanPilotTrace.endPos
				break
			}
		}


		local result = TraceLine( org, org + forward * 200 )
		if ( result.fraction < 1.0 )
		{
			wait result.fraction * 0.06
			break
		}

		wait 0
	}

	if ( endPos )
	{
		target.SetOrigin( endPos )
	}

	Assert( IsAlive( target ) )

	target.ClearInvulnerable()

	target.BecomeRagdoll( Vector(0,0,0) )

	wait 0 // ragdoll take hold!
	EmitSoundOnEntity( target, "Titan_Victim_Wall_Splat" )

	if ( e.gib )
	{
		local force = Vector(0,0,0)
		if ( IsAlive( attacker ) )
		{
			local vec = target.GetOrigin() - attacker.GetOrigin()
			vec.Norm()
			force = vec
		}
		target.Die( attacker, attacker, { scriptType = DF_GIB | DF_KILLSHOT, force = force, damageSourceId = eDamageSourceId.titan_execution } )
	}
	else
	{
		target.Die( attacker, attacker, { scriptType = DF_KILLSHOT, damageSourceId = eDamageSourceId.titan_execution } )
	}
}


function MeleeAnimThrow( attacker, target, throwDuration )
{
	attacker.EndSignal( "OnDestroy" )
	attacker.EndSignal( "OnDeath" )
	target.EndSignal( "OnDestroy" )
	target.EndSignal( "OnDeath" )
	target.EndSignal( "Disconnected" )
	wait throwDuration - 0.2

	local angles = attacker.GetAngles()
	local forward = angles.AnglesToForward()
	target.ClearParent()
	target.SetVelocity( forward * 500 )


	target.Die( attacker, attacker, { scriptType = DF_KILLSHOT, damageSourceId = eDamageSourceId.titan_melee } )
	return
	//target.BecomeRagdoll( forward )

	local endTime = Time() + 5.0
	for ( ;; )
	{
		if ( Time() > endTime )
			break
		local org = target.GetOrigin()
		local result = TraceLine( org, org + forward * 200 )
		if ( result.fraction >= 1.0 )
		{
			wait 0
			continue
		}

		wait result.fraction * 0.15
		break
	}

//	wait 0.5
	// target could die before this point, but is always dead after
	target.Die( attacker, attacker, { scriptType = DF_KILLSHOT, damageSourceId = eDamageSourceId.titan_melee } )
}



// ogre vs titan melee
function MeleeThread_OgreVsTitan( actions, action, attacker, target )
{
	local attackerAnimation1p = "ogpov_melee_armrip_attacker"
	local attackerAnimation3p = "og_melee_armrip_attacker"
	local targetAnimation1p = "ogpov_melee_armrip_victim"
	local targetAnimation3p = "og_melee_armrip_victim"

	local e = {}
	e.attackerStartOrg <- attacker.GetOrigin()
	e.lostArm <- false
	e.targetStartOrg <- target.GetOrigin()

	local ref = CreateMeleeScriptMoverBetweenEnts( target, attacker )

	local attackerSequence = CreateFirstPersonSequence()
	attackerSequence.blendTime = 0.25
	attackerSequence.attachment = "ref"
	attackerSequence.enablePlanting = true
	attackerSequence.useAnimatedRefAttachment = true

	local targetSequence = clone attackerSequence
	printt( "MeleeThread_OgreVsTitan" )
	attackerSequence.thirdPersonAnim = attackerAnimation3p
	if ( attacker.IsPlayer() )
	    attackerSequence.firstPersonAnim = attackerAnimation1p
	if ( target.IsPlayer() )
	    targetSequence.firstPersonAnim = targetAnimation1p
	targetSequence.thirdPersonAnim = targetAnimation3p
	targetSequence.blendTime = 0.25

	target.s.meleeExecutionAttacker <- attacker
	if ( ShouldHolsterWeaponForMelee( attacker ) )
		attacker.HolsterWeapon()

	if ( !target.IsNPC() )
		target.DisableWeaponViewModel()

	// attacker.SetInvulnerable()
	target.SetInvulnerable()

	local soul = target.GetTitanSoul()
	soul.SetInvalidHealthBarEnt( true )

	if ( !( "isRodeoEnabled" in target.s ) )
		target.s.isRodeoEnabled <- null

	target.s.isRodeoEnabled = false

	OnThreadEnd(
		function() : ( ref, attacker, target, e )
		{
			if ( IsValid( ref ) )
			{
				if ( IsValid( attacker ) )
					attacker.ClearParent()

				if ( IsValid( target ) )
					target.ClearParent()

				AssertNoPlayerChildren( ref )
				ref.Kill()
			}

			if ( IsValid( attacker ) )
			{
				if ( attacker.IsPlayer() )
				{
				    attacker.UnforceStand()
				    attacker.ClearAnimViewEntity()
				    attacker.DeployWeapon()
				}
				attacker.ClearParent()
				attacker.PlayerMelee_ExecutionEndAttacker()

				if ( IsAlive( attacker ) )
				{
					// if we got into solid, teleport back to safe place
					UnStuck( attacker, e.attackerStartOrg )
				}
			}

			if ( IsValid( target ) )
			{
				delete target.s.isRodeoEnabled
				DeleteAnimEvent( target, "lost_arm", TitanLostArm )

				if ( "meleeExecutionAttacker" in target.s )
					delete target.s.meleeExecutionAttacker

				target.ClearParent()
				target.ClearInvulnerable()
				if ( target.IsPlayer() )
				{
				    target.ClearAnimViewEntity()
				    target.EnableWeaponViewModel()
				}
				target.PlayerMelee_ExecutionEndTarget()

				if ( e.lostArm && IsAlive( target ) )
				{
					target.Die( attacker, attacker, { scriptType = DF_KILLSHOT, damageSourceId = eDamageSourceId.titan_melee } )
					return
				}
				else
				if ( !target.IsNPC() )
				{
					UnStuck( target, e.targetStartOrg )
				}
			}
		}
	)

	attacker.EndSignal( "OnDestroy" )
	attacker.EndSignal( "OnDeath" )
	attacker.EndSignal( "Disconnected" )

	EmitDifferentSoundsOnEntityForPlayerAndWorld( "Ogre_1p_Sync_Melee", "Ogre_3p_Sync_Melee", attacker, attacker )

	AddAnimEvent( target, "lost_arm", TitanLostArm, e )


	thread FirstPersonSequence( targetSequence, target, ref )
	waitthread FirstPersonSequence( attackerSequence, attacker, ref )
}

function TitanLostArm( titan, e )
{
	e.lostArm = true
}


function MeleeThread_AllStarVsTitan( actions, action, attacker, target, execution_type = "ion_execution" )
{
	//local attackerAnimation1p = execution_type + "_attacker"
	local attackerAnimation3p = execution_type + "_attacker"
	//local targetAnimation1p = execution_type + "_victim"
	local targetAnimation3p = execution_type + "_victim"

	local e = { Eattacker = attacker, Etarget = target, attacker_client_model = null, target_client_model = null, attackerStartOrg = attacker.GetOrigin(), attacker_primary = attacker.GetActiveWeapon(),	target_center_attachment = "CHESTFOCUS", targetStartOrg = target.GetOrigin() }

	local ref = CreateMeleeScriptMoverBetweenEnts( target, attacker )

	local attackerSequence = CreateFirstPersonSequence()
	attackerSequence.blendTime = 0.25
	attackerSequence.enablePlanting = true
	attackerSequence.useAnimatedRefAttachment = true
	attackerSequence.attachment = "ref"
	attackerSequence.viewConeFunction = ViewConeZero

	local targetSequence = clone attackerSequence
	printt( "MeleeThread_AllStarVsTitan" )
	attackerSequence.thirdPersonAnim = attackerAnimation3p

	if ( attacker.IsPlayer() )
	   e.attacker_client_model = CreateFakeTitanVM( attacker, e )
	if ( target.IsPlayer() )
	   e.target_client_model = CreateFakeTitanVM( target, e )

	targetSequence.thirdPersonAnim = targetAnimation3p
	targetSequence.blendTime = 0.25

	target.s.meleeExecutionAttacker <- attacker

	attacker.DeployWeapon()
	attacker.DisableWeaponViewModel()

	if ( !target.IsNPC() )
		target.DisableWeaponViewModel()

	// attacker.SetInvulnerable()
	target.SetInvulnerable()

	local soul = target.GetTitanSoul()
	soul.SetInvalidHealthBarEnt( true )

	if ( !( "isRodeoEnabled" in target.s ) )
		target.s.isRodeoEnabled <- null

	target.s.isRodeoEnabled = false

	OnThreadEnd(
		function() : ( ref, attacker, target, e )
		{
			
			if ( IsValid( ref ) )
			{
				if ( IsValid( attacker ) )
					attacker.ClearParent()

				if ( IsValid( target ) )
					target.ClearParent()

				AssertNoPlayerChildren( ref )
				ref.Kill()
			}

			if ( IsValid( attacker ) )
			{
				if ( attacker.IsPlayer() )
				{
				    attacker.UnforceStand()
				    if ( e.attacker_client_model != null )
						DetachCam( attacker, e.attacker_client_model )
				    attacker.DeployWeapon()
					attacker.EnableWeaponViewModel()
				}
				attacker.ClearParent()
				DeleteAnimEvent( attacker, "fire_primary", TitanFirePrimary )
				//DeleteAnimEvent( attacker, "give_ammo", TitanGiveAmmo )
				attacker.PlayerMelee_ExecutionEndAttacker()

				if ( IsAlive( attacker ) )
				{
					// if we got into solid, teleport back to safe place
					UnStuck( attacker, e.attackerStartOrg )
				}
			}

			if ( IsValid( target ) )
			{
				delete target.s.isRodeoEnabled
				//DeleteAnimEvent( target, "fire_primary", TitanFirePrimary )
				//DeleteAnimEvent( target, "give_ammo", TitanGiveAmmo ) //dumb, why did I do this?

				if ( "meleeExecutionAttacker" in target.s )
					delete target.s.meleeExecutionAttacker

				target.ClearParent()
				target.ClearInvulnerable()
				if ( target.IsPlayer() )
				{
				    if ( e.target_client_model != null )
						DetachCam( target, e.target_client_model )
				    target.EnableWeaponViewModel()
				}
				target.PlayerMelee_ExecutionEndTarget()
				if ( IsAlive( target ) )
				{
					target.Die( attacker, attacker, { scriptType = DF_KILLSHOT, damageSourceId = eDamageSourceId.titan_melee } )
					return
				}
				else if ( !target.IsNPC() )
				{
					UnStuck( target, e.targetStartOrg )
				}
			}
		}
	)

	attacker.EndSignal( "OnDestroy" )
	attacker.EndSignal( "OnDeath" )
	attacker.EndSignal( "Disconnected" )

	//EmitDifferentSoundsOnEntityForPlayerAndWorld( "Ogre_1p_Sync_Melee", "Ogre_3p_Sync_Melee", attacker, attacker )

	AddAnimEvent( attacker, "fire_primary", TitanFirePrimary, e )
	//AddAnimEvent( attacker, "give_ammo", TitanGiveAmmo, e )
	/*
	local prop//use for ai pilot
    if ( !target.IsPlayer() )
	{
	    prop = CreateEntity( "npc_soldier" )
	    DispatchSpawn( prop )
	    prop.SetOrigin( target.GetOrigin() )
	    prop.SetInvulnerable()
	    prop.SetTeam( target.GetTeam() )
	    prop.SetModel( attackerViewBody.GetModelName() )
	}
	*/
	thread FirstPersonSequence( targetSequence, target, ref )
	if ( e.target_client_model != null )
		thread FirstPersonSequence( targetSequence, e.target_client_model, ref )
	if ( e.attacker_client_model != null )
		thread FirstPersonSequence( attackerSequence, e.attacker_client_model, ref )
	waitthread FirstPersonSequence( attackerSequence, attacker, ref )
}

function CreateFakeTitanVM( player, e )//I'm not creating anims for the R2 Exec ports
{
	if ( !IsValid( player ) )
		return null
	local fake_titan = CreateTitanFromPlayer( player )
	fake_titan.SetInvulnerable()
	if ( player == e.Eattacker )
		fake_titan.PlayerMelee_ExecutionStartAttacker( 0 )
	if ( player == e.Etarget )
		fake_titan.PlayerMelee_ExecutionStartTarget( e.Eattacker )
	fake_titan.Anim_AdvanceCycleEveryFrame( true )
	fake_titan.s.cam_control <- CreateCam( fake_titan )

	fake_titan.SetOwner( player )
	fake_titan.kv.VisibilityFlags = 1

	player.SetViewEntity( fake_titan.s.cam_control, false )
	
	return fake_titan
}

function CreateCam( model )
{
	local camera = CreateScriptMover()
	camera.kv.spawnflags = 56
	camera.SetParent( model, VM_CAM_ATTACHMENT, false, 0 )
	camera.SetLocalOrigin( Vector( 55, 0, 10 ) )
	return camera
}

function DetachCam( player, vm_fake )
{
	if ( IsValid ( player ) )
	{
		player.SetViewEntity( player, false )
		player.DeployWeapon()
		player.EnableWeapon()
		player.EnableWeaponViewModel()
		player.GetFirstPersonProxy().RenderWithViewModels( true )
		player.SetVelocity( Vector( 0, 0, 0 ) )
		player.SetAngles( vm_fake.GetAngles() )
	}
	if( IsValid( vm_fake ) )
	{
		vm_fake.ClearParent()
		vm_fake.Kill()
	}
}

function HUD_Toggle( player, show )// Just in case
{
	if ( show && HasCinematicFlag( player, CE_FLAG_PERMANENT_HIDEHUD ) )
		RemoveCinematicFlag( player, CE_FLAG_PERMANENT_HIDEHUD )
	else if ( show == false )
		AddCinematicFlag( player, CE_FLAG_PERMANENT_HIDEHUD )
}

function TitanFirePrimary( titan, e )
{
	local target = e.Etarget
	local params = { pos = titan.GetAttachmentOrigin( target.LookupAttachment( e.target_center_attachment ) ), dir = titan.GetAngles().AnglesToForward() }

	if ( ( IsValid( target ) && IsAlive( target ) ) && target.IsTitan() )
	{
		local targetTagPos = target.GetAttachmentOrigin( target.LookupAttachment( e.target_center_attachment ) ) + RandomVec( 30 )
		params.dir = params.dir.AnglesCompose( targetTagPos - params.pos )
	}

	titan.EnableWeapon()
	local weapon = titan.GetActiveWeapon()
	switch ( weapon.GetWeaponClassName() )
	{
		case "mp_titanweapon_sniper":
			//weapon.FireWeaponBolt( attack_params.pos, attack_params.dir, 10000, DF_GIB | DF_BULLET | DF_ELECTRICAL, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "Weapon_Titan_Sniper_Level_4" )
			break
		case "mp_titanweapon_rocket_launcher":
			if ( weapon.HasMod( "rapid_fire_missiles" ) )
			{
				//weapon.FireMissile( attackParams, PROJECTILE_PREDICTED )
				weapon.EmitWeaponSound( "Weapon_Titan_Rocket_Launcher.RapidFire" )
				break
			}
			//weapon.FireSpiralMissiles( attackParams, PROJECTILE_PREDICTED, 4 )
			weapon.EmitWeaponSound( "Weapon_Titan_Rocket_Launcher.Fire" )
			break
		case "mp_titanweapon_40mm":
			//weapon.FireWeaponBolt( attackParams.pos, attackParams.dir, speed, damageTypes.GibBullet | DF_IMPACT | DF_EXPLOSION | DF_SPECTRE_GIB, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "Weapon_40mm_Fire_fp" )
			weapon.EmitWeaponSound( "Weapon_40mm_Fire" )
			break
		case "mp_titanweapon_triple_threat":
			//weapon.FireWeaponBolt( attackParams.pos, attackParams.dir, speed, damageTypes.GibBullet | DF_IMPACT | DF_EXPLOSION | DF_SPECTRE_GIB, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "Weapon_titantriplethreat.Fire" )
			break
		case "mp_titanweapon_arc_cannon":
			//weapon.FireWeaponBolt( attackParams.pos, attackParams.dir, speed, damageTypes.GibBullet | DF_IMPACT | DF_EXPLOSION | DF_SPECTRE_GIB, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "arc_cannon_fire_SmallShot" )
			break
		default:
			//weapon.FireWeaponBullet( attackParams.pos, attackParams.dir, 1, damageTypes.LargeCaliber | DF_STOPS_TITAN_REGEN )
			weapon.EmitWeaponSound( "Weapon.XO16_fire_first" )
			weapon.EmitWeaponSound( "Weapon.XO16_fire_first_3P" )
			break
	}
	titan.DisableWeapon()
}

function TitanGiveAmmo( titan, e )//intended for attacker to get
{
	e.attacker_primary.SetWeaponPrimaryClipCount( titan.GetWeaponPrimaryClipCount() + 1 )
}
/*
function PrimaryFireSelector( titan, weapon, attack_params )
{
	switch ( weapon.GetWeaponClassName() )
	{
		case "mp_titanweapon_sniper":
			//weapon.FireWeaponBolt( attack_params.pos, attack_params.dir, 10000, DF_GIB | DF_BULLET | DF_ELECTRICAL, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "Weapon_Titan_Sniper_Level_4" )
			return
		case "mp_titanweapon_rocket_launcher":
			if ( weapon.HasMod( "rapid_fire_missiles" ) )
			{
				//weapon.FireMissile( attackParams, PROJECTILE_PREDICTED )
				weapon.EmitWeaponSound( "Weapon_Titan_Rocket_Launcher.RapidFire" )
				return
			}
			//weapon.FireSpiralMissiles( attackParams, PROJECTILE_PREDICTED, 4 )
			weapon.EmitWeaponSound( "Weapon_Titan_Rocket_Launcher.Fire" )
			return
		case "mp_titanweapon_40mm":
			//weapon.FireWeaponBolt( attackParams.pos, attackParams.dir, speed, damageTypes.GibBullet | DF_IMPACT | DF_EXPLOSION | DF_SPECTRE_GIB, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "Weapon_40mm_Fire" )
			return
		case "mp_titanweapon_triple_threat":
			//weapon.FireWeaponBolt( attackParams.pos, attackParams.dir, speed, damageTypes.GibBullet | DF_IMPACT | DF_EXPLOSION | DF_SPECTRE_GIB, DF_EXPLOSION | DF_RAGDOLL | DF_SPECTRE_GIB, true )
			weapon.EmitWeaponSound( "Weapon_titantriplethreat.Fire" )
			return
		default:
			//weapon.FireWeaponBullet( attackParams.pos, attackParams.dir, 1, damageTypes.LargeCaliber | DF_STOPS_TITAN_REGEN )
			weapon.EmitWeaponSound( "Weapon.XO16_fire_loop_3P" )
			return
	}
}
*/
//if ( target.IsPlayer() )
	    //TitanBecomesPilot( target, targetTitan )