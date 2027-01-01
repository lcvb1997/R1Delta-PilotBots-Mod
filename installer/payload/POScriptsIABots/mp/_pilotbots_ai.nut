//=========================================================
// Pilot bot brain
// Drives managed bots (see _pilotbots_botmanager.nut) through the native BotSetInput/BotPressButtons
// usercmd injection and NavFindPath node-graph pathfinding provided by R1Delta.
//=========================================================

const BOT_THINK_INTERVAL		= 0.1
const BOT_DEBUG_HUD				= false	// shows one bot's movement diagnostics on screen
const BOT_DEBUG_SPAWN_DEATHS	= false	// log any player death within BOT_SPAWN_DEATH_WINDOW of spawning
const BOT_SPAWN_DEATH_WINDOW	= 3.0
const BOT_SPAWN_TRACE_TIME		= 1.2	// per-tick bot log kept this long after spawning (dumped on a spawn death)
const BOT_SIGHT_RANGE			= 4000.0
const BOT_SIGHT_RADIUS			= 4000	// int copy for GetNPCArrayEx
const BOT_NPC_TARGET_BIAS		= 1.8	// pilots are the real fight: a grunt/spectre must be much closer to be picked first
const BOT_TARGET_MEMORY			= 4.0	// seconds to keep chasing the last seen position
const BOT_AWARE_FADE_TIME		= 2.0	// seconds for a full awareness to fade away once the enemy is out of sight
const BOT_AWARE_FAR_DIST		= 1800.0	// beyond this an enemy is noticed more slowly...
const BOT_AWARE_FAR_SCALE		= 0.6
const BOT_AWARE_TITAN_SCALE		= 3.0	// ...a titan is big and loud, noticed faster...
const BOT_AWARE_FAST_SPEED		= 260.0	// ...and so is a pilot running past
const BOT_AWARE_FAST_SCALE		= 1.5
const BOT_REPATH_INTERVAL		= 5.0
const BOT_GOAL_REPATH_DIST		= 256.0
const BOT_PATROL_TIME			= 30.0
const BOT_STUCK_TIME			= 1.0
const BOT_STUCK_DIST			= 24.0
// Doors and interiors: wall-seeking parkour near a building entrance makes bots stick to the
// facade beside the door and hop at it forever. Near a roofed waypoint, indoors, and for a while
// after getting stuck, bots walk the path precisely instead ("careful" mode).
const BOT_DOOR_APPROACH_DIST	= 700.0	// careful once a roofed waypoint is this close
const BOT_CAREFUL_NODE_REACHED	= 40.0	// tighter waypoint radius, so doorways are walked through, not cut
const BOT_INDOOR_CHECK_INTERVAL	= 0.5
const BOT_CAREFUL_AFTER_STUCK	= 5.0
// Stuck that isn't standing still: bouncing around without getting closer to the waypoint.
const BOT_WAYPOINT_PROGRESS		= 48.0
const BOT_WAYPOINT_STUCK_TIME	= 2.5
const BOT_STUCK_RESET_TIME		= 5.0	// stuck again within this escalates (hop, back off, new route)
const BOT_UNSTICK_TIME			= 0.6
const BOT_TRAP_ESCAPE_TIME		= 2.0	// trapped: run (and jump) for the nearest open node this long
const BOT_TRAP_ESCAPE_MIN_DIST	= 96.0	// ...not the node we're standing on
const BOT_LOS_CHECK_INTERVAL	= 0.3	// how often a pilot checks it can still see its next waypoint
const BOT_BACKTRACK_TIME		= 1.0	// stepping back to the previous waypoint, at most this long
const BOT_BACKTRACK_NODE_REACHED	= 24.0
const BOT_BACKTRACK_AGAIN		= 8.0	// stepped back for a waypoint: not for the same one again this soon, just go for it
const BOT_BACKTRACK_HEAD		= 72.0	// in sight from up here: only the ground's own rise is in the way, not a wall
const BOT_WHISKER_OFFSET		= 18.0	// side rays this far off center (about the pilot's half width)
const BOT_WHISKER_LENGTH		= 96.0
const BOT_WHISKER_STRENGTH		= 0.7
const BOT_PILOT_NODE_REACHED	= 72.0
// Nodes no walking route leads to (roofs, mostly: up to a fifth of a map's graph), see IsNodeReachable.
const BOT_REACH_SAMPLE			= 12		// nodes compared to find the main walkable area
const BOT_REACH_NEAR_CHECKS		= 40		// nodes tried for the nearest reachable one to a goal
const BOT_REACH_END_WAIT		= 3.0		// as close as walking gets to a lead: this long to climb or see it, then it's cold
const BOT_WALKABLE_RADIUS		= 250.0		// a reachable node in sight this close, about at our height: on the ground, not a roof
const BOT_WALKABLE_MAX_DZ		= 56.0
const BOT_WALKABLE_CHECK		= 0.5
// Where a pilot looks while travelling: along the way, the head only gently up and down.
const BOT_TRAVEL_LOOK_DIST		= 250.0		// closer waypoints tilt the view as if this far away
const BOT_TRAVEL_PITCH_MAX		= 25.0
const BOT_TRAVEL_PITCH_SMOOTH	= 0.2		// share of the way there each think
const BOT_TITAN_NODE_REACHED	= 180.0
const BOT_TITAN_ENGAGE_DIST		= 1500.0
const BOT_PILOT_AT_ENGAGE_DIST	= 1600.0	// on foot vs a titan: hold this range and shoot the anti-titan weapon
const BOT_TITAN_TOO_CLOSE_DIST	= 450.0		// on foot, a titan closer than this is a stomp waiting to happen: run
const BOT_AT_BURST				= 1.6		// longer trigger holds for anti-titan weapons (charge rifle needs the charge)
const BOT_AT_PAUSE				= 0.4
const BOT_PILOT_AT_TITAN_BIAS	= 0.5		// on foot with a loaded anti-titan weapon, titans are picked over anything at up to 2x the distance...
const BOT_PILOT_NO_AT_TITAN_BIAS	= 1.5	// ...without one, only when nothing else is around
const BOT_AT_KEEP_TIME			= 6.0		// keep the anti-titan weapon out this long after a titan was the target / in sight
const BOT_AT_PILOT_SWAP_DIST	= 600.0		// an enemy pilot in sight this close: primary out, whatever titans are around
const BOT_AT_CHARGE_MAX_HOLD	= 3.0		// charge rifle: let go after this long even if never lined up
const BOT_AT_CHARGE_START_ANGLE	= 20.0		// ...and only start charging within this many degrees of the target
const BOT_ARCHER_LOCK_ANGLE		= 10.0		// Archer: sights within this many degrees of a titan count as locking on...
const BOT_ARCHER_LOCK_TIME		= 1.2		// ...and after this long without the game's lock, the lock is set from script
const BOT_ARCHER_FIRE_CHECK		= 1.0		// a locked press is checked this long later to have fired (the clip dropped)
const BOT_ARCHER_MAX_MISSES		= 3			// locked presses in a row that fire nothing: the Archer is dropped for the map
const BOT_LOCK_WARN_AIM_GAP		= 0.3		// lock-on warning: the Archer counts as still locking this long after its last locking think
const BOT_LOCK_WARN_STALE		= 0.4		// a warning no think has kept up for this long is taken down (dead bot, cinematic hold...)
const BOT_SMART_LOCK_ANGLE		= 30.0		// smart pistol: pull the trigger on a lock while the target is this far into the 45 degree search cone
const BOT_SMART_EARLY_CHANCE	= 15		// smart pistol: percent of shots fired one lock short of full (the margin of error)
const BOT_SMART_SETTLE_MIN		= 0.0		// smart pistol: extra wait after the lock is there before the press...
const BOT_SMART_SETTLE_MAX		= 0.15		// ...up to this long
const BOT_SMART_SIGHT_GAP		= 0.3		// smart pistol: the lock only builds on a target seen this recently (not through walls while suppressing)
const BOT_SMART_REPRESS			= 0.25		// smart pistol: gap after a press so the burst plays out and the locks reset
const BOT_TITAN_FLEE_MIN		= 1.2		// with an anti-titan weapon, a titan too close is only run from this long...
const BOT_TITAN_FLEE_MAX		= 2.2		// ...before turning to shoot it again
const BOT_WEAPON_HOLD_TIME		= 4.0	// keep a weapon at least this long after switching to it
const BOT_WEAPON_DEPLOY_TIME	= 1.0	// no trigger while the switch animation plays
const BOT_WEAPON_SWITCH_CHECK	= 2.5	// by now the switch should show in GetActiveWeapon; logged if not

// Rodeo defence
const BOT_RODEO_TARGET_BIAS		= 0.4	// riders get picked as targets over anything at up to 2.5x the distance
const BOT_RODEO_REACTION_MIN	= 0.5	// time before hopping out to shoot the rider...
const BOT_RODEO_REACTION_MAX	= 1.2
const BOT_RODEO_SMOKE_GRACE		= 0.7	// ...plus this when a charged electric smoke gets the first try
const BOT_RODEO_SMOKE_RETRY		= 3.0
const BOT_RODEO_HOP_GAP			= 8.0	// at least this long between two hops out of the titan
// A rider on while an enemy titan is on us: hopping out there just hands that titan a pilot on
// foot. Finish the fight (when winning) or back off out of its sight, then hop out (see UpdateRodeoDefense).
const BOT_RODEO_FIGHT_DIST		= 3000		// an enemy titan in sight this close is a fight still going on (integer: Get*ArrayEx radius)
const BOT_RODEO_FIGHT_MEMORY	= 1.5		// a titan target seen this recently still counts, even with no line on it now
const BOT_RODEO_FIGHT_MARGIN	= 0.1		// stay and fight when the enemy titan's health is at most ours plus this
const BOT_RODEO_RETREAT_MIN		= 2.0		// one leg of backing off (renewed while that titan is still in sight)
const BOT_RODEO_RETREAT_MAX		= 3.5
const BOT_RODEO_AIM_DEPTH		= 0.35	// rider aims this far from the hatch towards the titan's center (the hatch hitbox)
const BOT_TITAN_RIDER_BIAS		= 0.7	// in a titan: a pilot riding a friendly titan is picked over others at up to 1.4x the distance
const BOT_RIDER_HELP_DIST		= 1800.0	// on foot: an enemy riding a friendly titan this close is gone after...
const BOT_RIDER_SCAN_INTERVAL	= 0.3		// ...looked for this often
const BOT_RIDER_ANGLE_DIST		= 450.0		// no line on the rider: go round to this far from the titan, on the rider's side
const BOT_RIDER_ANGLE_REFRESH	= 1.0		// (that spot follows the titan this often)
const BOT_RIDER_KEEP_PILOT_DIST	= 900.0		// an enemy pilot in sight this close stays the target instead

// Rodeo attacks (kept occasional on purpose)
const BOT_RODEO_DECISION_MIN	= 8.0	// how often a bot near an enemy titan considers jumping on it
const BOT_RODEO_DECISION_MAX	= 15.0
const BOT_RODEO_MAX_START_DIST	= 900.0
const BOT_RODEO_JUMP_DIST		= 300.0	// leap for the hatch from this far out
const BOT_RODEO_APPROACH_TIMEOUT	= 8.0
const BOT_RODEO_NO_AT_BONUS		= 45	// percent added to the rodeo chance with no usable anti-titan weapon...
const BOT_RODEO_CLOSE_BONUS		= 25	// ...and with the titan already too close to fight from range
const BOT_RODEO_DECISION_NO_AT_MIN	= 2.0	// without an anti-titan weapon a rodeo is the only answer: considered this often
const BOT_RODEO_DECISION_NO_AT_MAX	= 4.0
const BOT_RODEO_MIN_HEALTH		= 0.6	// only start one when healthy...
const BOT_RODEO_ABORT_HEALTH	= 0.4	// ...give up the approach below this...
const BOT_RODEO_BAIL_HEALTH		= 0.35	// ...and jump off the titan below this (electric smoke etc.)
const BOT_RODEO_CLIMB_TIME		= 3.0	// the climb on (and hatch rip) keeps the weapon holstered about this long: no switch tries counted then
const BOT_RODEO_SWITCH_RETRY	= 0.5	// on the titan with the anti-titan weapon still out: ask for the primary this often...
const BOT_RODEO_SWITCH_ALT_TRIES	= 3		// ...from this many tries on, alternate primary / sidearm...
const BOT_RODEO_SWITCH_FORCE_TRIES	= 5	// ...once at this many, holster and redeploy to push the switch through...
const BOT_RODEO_SWITCH_GIVE_UP	= 7.0	// ...and still stuck on the launcher this long into the ride (climb included): jump off

// Riding friendly titans. Code starts a rodeo on any titan a pilot touches mid-air, so bots, always
// jumping and wallrunning around their own titans, kept climbing on by accident. With the server's
// "hold to rodeo" set to friendly-only (player.s.holdToRodeoState, HOLD_RODEO_FRIENDLY in
// _rodeo_shared.nut) a friendly titan needs +use, which bots never press; enemy titans stay automatic.
// A bot only switches that off for a ride it chose: a way out of a fight it's running from.
const BOT_HOLD_RODEO_AUTO		= 0		// HOLD_RODEO_DISABLED: any titan, no +use
const BOT_HOLD_RODEO_FRIENDLY	= 2		// HOLD_RODEO_FRIENDLY: friendly titans only with +use
const BOT_RIDE_DIST				= 450.0	// running away with a friendly titan this close: hitch a ride...
const BOT_RIDE_CHANCE			= 40	// ...this often per check...
const BOT_RIDE_DECISION			= 3.0	// ...checked this often
const BOT_RIDE_APPROACH_TIMEOUT	= 4.0
const BOT_RIDE_MIN_TIME			= 4.0	// stay on this long...
const BOT_RIDE_MAX_TIME			= 10.0	// ...up to this, then jump off and carry on
const BOT_EMBARK_DIST			= 250.0
const BOT_TITAN_CALL_RETRY		= 5.0
const BOT_TITAN_CALL_DELAY_MIN	= 5.0	// extra wait once the titan meter is full
const BOT_TITAN_CALL_DELAY_MAX	= 45.0
const BOT_TITAN_HOLD_FOR_ENEMY	= 30.0	// some bots keep the titan until they see someone, up to this long
const BOT_TITAN_CALL_SAFE_DIST	= 800.0	// don't stand still calling a titan with an enemy this close
const BOT_TITAN_BALANCE_CHECK	= 3.0	// titans out on each team counted this often while a titan is ready
const BOT_TITAN_LEAD_HOLD		= 2		// our team has this many more titans out than theirs: hold the call...
const BOT_TITAN_LEAD_HOLD_MAX	= 60.0	// ...for at most this long after the meter filled
// Ejecting only once doomed (the red health bar): the old 15% of normal health check ejected out of
// a titan that still had its whole doomed health left to fight with. Doomed health drains in ~6 s.
const BOT_EJECT_DOOMED_FRAC		= 0.35	// doomed: eject when doomed health falls below this...
const BOT_EJECT_DOOMED_DELAY_MIN	= 0.6	// ...or this long after the titan got doomed, whichever comes first
const BOT_EJECT_DOOMED_DELAY_MAX	= 2.5
const BOT_WALL_CHECK_DIST		= 72.0

// Exploration
const BOT_EXPLORE_CANDIDATES	= 8
const BOT_EXPLORE_FAR_DIST		= 4000.0
const BOT_VISITED_MEMORY		= 6
const BOT_VISITED_RADIUS		= 800.0
const BOT_EXPLORE_MATE_DIST		= 1200.0	// roaming goals near a teammate's roaming goal score lower
const BOT_PREY_MIN_TIME			= 10.0	// how long a bot sticks with one prey
const BOT_PREY_MAX_TIME			= 25.0
const BOT_OBSTACLE_CHECK_DIST	= 64.0
const BOT_WALLRUN_MIN_DIST		= 300.0	// a wallrun just for speed only when the goal is at least this far
const BOT_WALL_COMBAT_DIST		= 260.0	// in a fight, take to a wall this close instead of strafing on the ground
const BOT_WALL_AIR_DIST			= 160.0	// in a fight, in the air, double jump onto walls this close

// Planned wallruns (see PlanWallrun / UpdateWallrun): along a wall that takes us towards where the
// route goes, up to a ledge, or across a gap; with a planned way off it.
const BOT_DEBUG_WALLRUN			= false	// log each planned wallrun and how it ended (+ IsOnGround on a wall, once)
const BOT_INPUT_FOLLOWS_AIM		= true	// turn the move input with the aim at the end of the tick (see BotThinkTick)
const BOT_WR_PLAN_INTERVAL		= 0.4	// look for a wall to run this often on foot...
const BOT_WR_PLAN_INTERVAL_UP	= 0.2	// ...and this often when the way on is up
const BOT_WR_MIN_SPEED			= 160.0	// only plan / jump onto the wall running at least this fast
const BOT_WR_LEAD				= 96.0	// probe for the wall this far ahead of us
const BOT_WR_SIDE_DIST			= 240.0	// ...and up to this far to the side
const BOT_WR_MAX_ANGLE_COS		= 0.42	// |wall normal . route| under this = wall within ~25 deg of the route
const BOT_WR_RUN_LENGTH			= 320.0	// room along the wall needed for a run
const BOT_WR_WALL_OFFSET		= 28.0	// where we run: this far off the face
const BOT_WR_MIN_WALL_HEIGHT	= 110.0	// the face must reach at least this high above our feet
const BOT_WR_MIN_PROGRESS		= 0.4	// the run must bring us this fraction of its length closer to the target
const BOT_WR_LAND_AHEAD			= 120.0	// past the end of the run there must be no void this far on
const BOT_WR_UP_MIN				= 48.0	// a target this much above us = run for the height
const BOT_WR_UP_MAX_DIST		= 900.0	// ...when it's within this (2D)
const BOT_WR_GAP_AHEAD			= 160.0	// a gap this far ahead = run along the wall across it
const BOT_WR_LOOKAHEAD_DIST		= 300.0	// steer for the waypoint after the next one when the next is this close
const BOT_WR_APPROACH_ANGLE		= 25.0	// come in at the wall at this angle (deg)...
const BOT_WR_APPROACH_ANGLE_FAR	= 40.0	// ...or steeper when still far off it...
const BOT_WR_FAR_LATERAL		= 140.0	// ...farther than this
const BOT_WR_JUMP_LEAD			= 0.42	// jump this many seconds (of speed into the wall) before reaching it...
const BOT_WR_JUMP_MIN			= 40.0	// ...but from no closer than this...
const BOT_WR_JUMP_MAX			= 120.0	// ...and no farther than this
const BOT_WR_APPROACH_TIME		= 1.8	// not at the wall by then: the plan is off
const BOT_WR_LATCH_TIME			= 0.8	// jumped and not on the wall by then: missed it
const BOT_WR_LEAN				= 0.3	// on the wall, lean into it this much so the run sticks
const BOT_WR_AIR_LEAN			= 0.7	// in the air, steer into the wall this much
const BOT_WR_MIN_RUN			= 0.35	// ride the wall at least this long (unless it ends)...
const BOT_WR_MAX_RUN			= 1.5	// ...and at most this long before kicking off
const BOT_WR_KICK_AHEAD			= 96.0	// kick off when the target is less than this far further along the wall
const BOT_WR_KICK_REACH			= 280.0	// a kick off must not land in the void this far out
const BOT_WR_KICK_AWAY			= 0.35	// a kick off always pushes at least this much away from the wall
const BOT_WR_HOP_DIST			= 300.0	// a facing wall this close = hop across to it
const BOT_WR_HOP_CHECK			= 0.2	// look for one this often
const BOT_WR_MAX_CHAIN			= 4		// wallruns chained in one go, at most
const BOT_WR_END_CHECK			= 72.0	// the wall ending this far ahead = kick off now
const BOT_WR_FAIL_COOLDOWN		= 3.0	// no new plan this long after one failed
const BOT_WR_BAD_WALL_TIME		= 20.0	// a wall we missed isn't tried again for this long...
const BOT_WR_BAD_WALL_RADIUS	= 150.0	// ...within this of where we aimed
const BOT_WR_STALE				= 0.35	// UpdateWallrun not run for this long (rodeo, fight): the plan is dropped
const BOT_WR_REACH_BONUS		= 300.0	// goal score for spots a wallrun gets us up to (scaled by wallLove, style)

// Gunfight movement (pilots keep moving while they shoot)
const BOT_COMBAT_STRAFE_MIN		= 1.0	// how long before switching the circling direction
const BOT_COMBAT_STRAFE_MAX		= 2.5
const BOT_COMBAT_RANGE_SLACK	= 150.0	// tolerance around the preferred range before closing in / backing off
const BOT_COMBAT_RADIAL_SPEED	= 0.7	// how hard to close in / back off, relative to circling
const BOT_COMBAT_WALL_LEAN		= 0.5	// lean into the wall while running along it, so the wallrun sticks
const BOT_COMBAT_HOP_MIN		= 1.2	// jumps during a fight
const BOT_COMBAT_HOP_MAX		= 2.8
const BOT_COMBAT_DOUBLE_JUMP_CHANCE	= 50
const BOT_AT_PREFERRED_DIST		= 1100.0	// range held against titans with the anti-titan weapon

// Ranged fights: the gunfight range comes from the weapon's damage falloff, so rifles fight
// from afar and shotguns/SMGs close in. At range, bots plant themselves and aim down sights.
const BOT_RANGE_FACTOR_MIN		= 0.7	// each bot holds this fraction of its weapon's full-damage range
const BOT_RANGE_FACTOR_MAX		= 1.0
const BOT_PILOT_RANGE_MIN		= 300.0
const BOT_PILOT_RANGE_MAX		= 1100.0
const BOT_BACKOFF_FRACTION		= 0.35		// only back off from an enemy closer than this fraction of the preferred range...
const BOT_BACKOFF_MIN_PREFERRED	= 1000.0	// ...and only with a long-range weapon (preferred range above this)
const BOT_PILOT_ENGAGE_MIN		= 900.0		// stop travelling and fight inside the weapon's falloff range, clamped to this
const BOT_PILOT_ENGAGE_MAX		= 2500.0
const BOT_HOLD_DIST				= 700.0		// farther than this, fight from a steady spot instead of hopping around
const BOT_HOLD_MOVE_SCALE		= 0.4		// slow side steps while holding (keeps the spread tight)
const BOT_UNDER_FIRE_MIN		= 1.0		// after taking a hit, dodge for this long before settling again
const BOT_UNDER_FIRE_MAX		= 2.0
const BOT_ADS_MIN_DIST			= 450.0		// hipfire inside this, aim down sights beyond it
// Kraber (mp_weapon_sniper): one slow, heavy round per bolt, useless from the hip, and a miss leaves
// the bot wide open. Always through the scope, a steadier hand than with other guns, and one
// deliberate shot once the crosshair has settled on the target (see UpdateSniperFiring); a pilot
// or grunt up close gets the sidearm instead.
const BOT_SNIPER_CLASS			= "mp_weapon_sniper"
const BOT_SNIPER_AIM_ERROR_SCALE	= 0.35		// aim error with it (scoped)
const BOT_SNIPER_HIT_RADIUS		= 14.0		// the shot goes when the aim is within this many units of the aim point...
const BOT_SNIPER_MIN_ANGLE		= 0.6		// ...(as an angle, never tighter than this)...
const BOT_SNIPER_SETTLE_TIME	= 0.2		// ...and has stayed close to it this long
const BOT_SNIPER_NEAR_SCALE		= 3.0		// "close to it": within this many times that angle
const BOT_SNIPER_FORCE_TIME		= 1.2		// held close this long without settling: shoot if nearly on it...
const BOT_SNIPER_FORCE_SCALE	= 1.5		// ...(within this many times that angle)
const BOT_SNIPER_LAST_TIME		= 2.5		// still not: shoot anyway, or a target that never holds still is never shot at
const BOT_SNIPER_BOLT_SPEED		= 10000.0	// speed of the round: only in the weapon's script (mp_weapon_sniper.nut), not in its file
const BOT_FO_BOW				= "mp_weapon_bow"	// Frontier Overhaul's Bocek: arrows fly faster the further it's drawn
const BOT_SNIPER_CLOSE_DIST		= 550.0		// a pilot or grunt in sight this close: sidearm out
const BOT_SNIPER_CLOSE_HOLD		= 2.5		// ...for at least this long
// Snipers (Kraber and Longbow): the distance to fight a pilot from, and changing spots after shooting, are
// tactics the bots learn (see GetSnipeDist, UpdateSniperMove).
const BOT_DMR_CLASS				= "mp_weapon_dmr"
const BOT_SNIPE_DIST_MID		= 900.0
const BOT_SNIPE_DIST_FAR		= 1500.0
const BOT_SNIPE_DIST_LONG		= 2200.0
const BOT_SNIPE_BACK_OFF		= 0.6		// closer than this share of it: give ground while shooting
const BOT_SNIPE_MOVE_MIN_DIST	= 700.0		// no changing spots with the enemy closer than this
const BOT_SNIPE_MOVE_SHOTS_DMR	= 4			// shots from one spot before thinking of moving (Kraber: one)
const BOT_SNIPE_PERCH_BONUS		= 600.0		// roaming: high spots score this much more with a sniper

// Tactics: choices that go by what has worked before (mp/_pilotbots_tactics.nut)
const BOT_TACTIC_HURT_HEALTH	= 0.6		// losing a duel below this health: press or back off?
const BOT_TACTIC_TITAN_HURT		= 0.5		// titans, health and shield together over full health
const BOT_TACTIC_HOLD			= 3.0		// a decision to press is kept this long...
const BOT_TACTIC_RETREAT_GAP	= 10.0		// ...and no optional retreat this soon after the last one started
const BOT_TACTIC_FOLLOW			= 8.0		// a decision is judged by the seconds after it
const BOT_RETREAT_ODDS_SURVIVAL	= 0.35		// backing off from a losing fight: odds in the survival modes (IsBotSurvivalMode)...
const BOT_RETREAT_ODDS_TEAM	= 0.3		// ...and in the other modes, where a team covers a death (none in Frontier Defense)
const BOT_RETREAT_COVER_DIST	= 900.0		// backing off: to the nearest spot out of the enemy's sight within this...
const BOT_RETREAT_REACHED		= 60.0
const BOT_RETREAT_EXPOSED_MAX	= 300.0		// no turning our back on a pilot aiming at us for cover with more than this to run in their sight...
const BOT_RETREAT_EXPOSED_COST	= 2.0		// ...and of two spots, the one with less of it (each unit in sight counts as this many more to run)
const BOT_RETREAT_EXPOSED_STEP	= 100.0		// how finely the way there is checked for that...
const BOT_RETREAT_EXPOSED_STEPS	= 6			// ...in at most this many points
const BOT_DUEL_WINNABLE			= 0.47		// a duel with at least this chance is fought out (see GetDuelChance)...
const BOT_DUEL_TURNED			= 0.6		// ...and one that gets this good while backing off is gone back to...
const BOT_DUEL_TURN_AFTER		= 0.8		// ...this long after the retreat began
const BOT_RETREAT_REPICK		= 2.0		// ...another one if they come after us there, this often at most
const BOT_RETREAT_SPRINT_DIST	= 300.0		// cover this close: just run for it. Farther: shooting back on the way...
const BOT_RETREAT_SHOOT_DIST	= 1500.0	// ...at an enemy this close
const BOT_RECOVER_HEALTH		= 0.8		// after a retreat: stay out of the fight until back to this health...
const BOT_RECOVER_SHIELD		= 0.7		// ...or this much titan shield...
const BOT_RECOVER_MAX			= 14.0		// ...this long at most, counted from the start of the retreat...
const BOT_RECOVER_MAX_TEAM	= 9.0		// ...less in the other modes
const BOT_CLOAK_CLASS			= "mp_ability_cloak"
const BOT_CLOAK_AMBUSH_MIN		= 500.0		// cloaking to sneak up on a pilot this far...
const BOT_CLOAK_AMBUSH_MAX		= 1800.0
const BOT_CLOAK_THINK			= 12.0		// ...asked this often
const BOT_CLOAK_STALK_TIME		= 7.0		// sneaking up cloaked lasts this long at most...
const BOT_CLOAK_STALK_DIST		= 380.0		// ...and shooting starts this close
const BOT_ABILITY_CONFIRM		= 0.8		// a press only counts if the ability is seen working by then
// NPCs that are a danger to a pilot (see GetNPCThreat): how much each counts...
const BOT_NPC_DANGER_GRUNT		= 1.0
const BOT_NPC_DANGER_SPECTRE	= 1.2
const BOT_NPC_DANGER_CAPTAIN	= 1.75		// Frontier Overhaul's grunt captains,
const BOT_NPC_DANGER_TURRET		= 2.5
const BOT_NPC_DANGER_DRONE		= 2.5		// combat drones,
const BOT_NPC_DANGER_PILOT		= 3.0		// NPC pilots
const BOT_NPC_DANGER_GUNSHIP	= 4.0		// and gunships
const BOT_NPC_DANGER_HIGH		= 1.15		// ...times this with the match's AI lethality on high...
const BOT_NPC_DANGER_VERY_HIGH	= 1.4		// ...or very high (they aim several times better)...
const BOT_NPC_DANGER_IDLE		= 0.5		// ...and this for one busy with somebody else
const BOT_NPC_DANGER_MIN		= 3.0		// together from here up they are fought with care, below that they are fodder
const BOT_NPC_DANGER_RADIUS		= 1800
const BOT_NPC_DANGER_AIR_RADIUS	= 3000.0	// drones and gunships shoot from farther
const BOT_NPC_DANGER_TRACES		= 8			// sight checks per look, at most
const BOT_NPC_DANGER_INTERVAL	= 0.5
const BOT_NPC_FIGHT_HOLD		= 6.0		// keeping back or pushing in: decided for this long
const BOT_NPC_COVER_HEALTH		= 0.75		// keeping back: to cover when shot at or below this health...
const BOT_NPC_COVER_COOLDOWN	= 4.0		// ...again this long after the last time
const BOT_NPC_PILOT_BIAS		= 1.0		// target score of an NPC pilot or drone (a plain grunt: BOT_NPC_TARGET_BIAS)
const BOT_NPC_GUNSHIP_BIAS		= 3.0		// a gunship shrugs off a rifle: anything else in sight first
const BOT_SPOT_RISK_WEIGHT		= 600.0		// spots where bots keep dying score this much less

// Aim: an error offset that's rolled when a target is picked up and then settles while tracking,
// instead of fresh random shake every tick. Moving/airborne/hipfire keep it from settling as much.
const BOT_AIM_FLICK_ERROR		= 2.0		// initial error, in multiples of the skill's aim error
const BOT_AIM_SETTLE			= 0.72		// error kept per think while tracking
const BOT_AIM_NOISE				= 0.3		// fresh wobble per think, in multiples of the skill's aim error
const BOT_AIM_TRACK_SMOOTH		= 0.45		// on foot the aim moves along with the target (see TrackTarget): how fast it picks up a new course
const BOT_AIM_TRACK_LOW			= 0.5		// share of it at the low lethality levels (no lead of their own)
const BOT_AIM_LEAD_TIME			= 0.1		// lead moving targets by one think (the view lags the target by that much)
const BOT_FIRE_HESITATE_CHANCE	= 15		// percent of burst gaps that run long (re-aiming, like a person would)

// In a titan, a bot is a sharper, more aggressive shooter: steadier aim, quicker reactions,
// longer bursts, and it always leads (titan weapons are mostly slow projectiles).
const BOT_TITAN_AIM_ERROR_SCALE	= 0.5
const BOT_TITAN_MIN_LEAD_SKILL	= 0.9
const BOT_TITAN_REACTION_SCALE	= 0.6
// ...but those three are for titan duels. Against pilots, grunts and spectres a titan bot aims and
// reacts no better than a pilot (titans were mowing pilots down, so whichever team got its titans
// out first kept the other one from ever coming back).
const BOT_TITAN_VS_SMALL_AIM_ERROR_SCALE	= 1.3
const BOT_TITAN_VS_SMALL_REACTION_SCALE	= 1.15
const BOT_TITAN_TRIGGER_ANGLE	= 8.0		// open fire within this many degrees at most
const BOT_TITAN_PAUSE_SCALE		= 0.6
// Titan ordnance (see UpdateTitanOrdnance). The button is held through BotSetInput, not pulsed:
// Multi-Target Missiles only build locks while it's held and fire on release, Slaved Warheads
// dry-fire (and waste their cooldown) without a full lock, the rest fire on a short tap.
const BOT_TITAN_ORDNANCE_CHECK	= 0.3		// how often a titan looks for an ordnance shot
const BOT_TITAN_ORDNANCE_TAP_HOLD	= 0.3	// a "tap" is held this long (a single think could miss the press)
const BOT_TITAN_ORDNANCE_AFTER	= 1.0		// after a release, wait this long before trying again
const BOT_TITAN_ORDNANCE_VERIFY	= 0.5		// ...and check this long after it that something went out
const BOT_TITAN_ORDNANCE_ANGLE	= 6.0		// dumb-fire ordnance only within this many degrees of the target
const BOT_TITAN_ORDNANCE_MIN_DIST	= 250.0
const BOT_TITAN_ORDNANCE_MAX_DIST	= 3000.0
const BOT_TITAN_ORDNANCE_LOCK_MIN	= 0.8	// Multi-Target Missiles: held at least this long...
const BOT_TITAN_ORDNANCE_LOCK_MAX	= 3.0	// ...at most this long...
const BOT_TITAN_ORDNANCE_LOCKS	= 3.0		// ...and let go early once this many locks are on
const BOT_TITAN_ORDNANCE_GROUP	= 2			// grunts/spectres only get ordnance when this many are bunched up...
const BOT_TITAN_ORDNANCE_PILOT_CHANCE	= 40	// ...pilots this percent of the time; titans always
const BOT_TITAN_ORDNANCE_PILOT_SKIP	= 3.0		// a lost pilot roll holds the ordnance back from pilots this long
const BOT_TITAN_ORDNANCE_LOCK_REPORT	= 6.0	// Slaved Warheads wanted this long without ever locking: logged once
const BOT_TITAN_SLAVED_LOCK_TIME	= 1.5	// Slaved Warheads: target this long in front of us without the game's lock, then it's set from script...
const BOT_TITAN_SLAVED_LOCK_ANGLE	= 15.0	// ...counting only while it's within this many degrees of our view
const BOT_TITAN_MTM_LOCK_TIME	= 0.45	// Multi-Target Missiles: one lock per this much hold (built from script, see UpdateTitanOrdnance)
const BOT_TITAN_ORDNANCE_FIRE_WINDOW	= 0.6	// after the press / release, the lock is kept up this long for the shot to use it
// Projectile speeds (units/s) for leading shots; weapons not listed are treated as hitscan.
// From the weapon scripts (PROJECTILE_SPEED, missileSpeed, ...).
const BOT_LEAD_MAX_TIME			= 1.2		// never lead further ahead than this
// Learning how far to lead, by weapon and distance (see UpdateLeadLearning, GetLearnedLead).
const BOT_LEAD_LEARN_MIN_SPEED	= 60.0		// slower across the view than this: says nothing about the lead
const BOT_LEAD_LEARN_MAX_OFF	= 3.0		// degrees off the intended aim: a wild shot, says nothing either
const BOT_LEAD_LEARN_PRIOR		= 25.0		// evidence (speed / 100 squared, per shot) for half the correction
const BOT_LEAD_LEARN_MAX_BASE	= 0.1		// the correction goes up to this...
const BOT_LEAD_LEARN_MAX_FLIGHT	= 0.6		// ...plus this share of the shot's flight time
const BOT_LEAD_LEARN_STALE		= 0.35		// no think for this long: the shot isn't followed any more
const BOT_LEAD_STEADY_HIGH		= 0.8		// with practice this much of a bot's own over / underlead goes away (lethality high and up)
const BOT_LEAD_STEADY_LOW		= 0.25		// ...and at the lower levels

// Map knowledge. Bots don't know where enemies are: only where they (or a teammate) last saw
// one, where a shot at them came from, and an occasional radar-like ping (in the game the
// minimap shows enemies that fire). With no leads they roam the map and fight what they meet.
const BOT_INTEL_MEMORY			= 20.0		// a sighting is a lead for this long
const BOT_INTEL_CLEAR_DIST		= 350.0		// reached a lead and nobody's there: it went cold
const BOT_INTEL_PING_MIN		= 15.0		// per team, a random enemy pilot's rough position leaks this often
const BOT_INTEL_PING_MAX		= 30.0
const BOT_INTEL_PING_SPREAD		= 700.0
const BOT_INTEL_PING_LF_SCALE	= 0.5		// Live Fire: this much sooner
// Who fights whom in this mode (file.sidesMode, see EnemySide)
const BOT_SIDES_TEAMS			= 0		// two teams
const BOT_SIDES_FFA				= 1		// everyone for themselves (Free For All and what is built on it)
const BOT_SIDES_MULTI			= 2		// more than two teams (Fireteam, Wingman FFA)
const BOT_ALERT_TIME			= 4.0		// shot by someone out of sight: turn and go that way for this long

// Route variety
// Teammates spread out: prey already hunted by other bots looks farther away, bots near each
// other going for the same prey take different flanks, and bots travelling too close push apart.
const BOT_PREY_CLAIM_PENALTY	= 0.8		// each teammate already on a prey adds this much to its distance score
const BOT_PREY_NPC_WEIGHT		= 1.6		// grunts/spectres count as this much farther away than pilots when hunting
const BOT_PREY_RANDOMNESS		= 0.3		// +- this fraction of noise on prey scores, so picks vary
const BOT_CROWD_DIST			= 900.0		// a teammate this close heading for the same prey means take another route
const BOT_ALLY_SPACING_DIST		= 260.0		// travelling pilots closer than this to a teammate drift apart
const BOT_ALLY_SPACING_STRENGTH	= 0.8
const BOT_FLANK_MIN_DIST		= 900.0		// only bother flanking prey farther than this

// Tactics. Each bot has a route style (rolled per life, balanced across the team):
//   direct - goes straight at the prey; flank - wide side routes; high - elevated nodes,
//   rooftops and overwatch; indoor - covered routes (tunnels, interiors).
// Waypoints are picked from the AI node graph by scoring sampled nodes for the style.
const BOT_NAV_CELL				= 512.0		// grid cell size for the node cache
const BOT_TACTIC_SAMPLES		= 14		// sample spots per tactical point decision
const BOT_TACTIC_NODES_PER_CELL	= 3
const BOT_TACTIC_MAX_DETOUR		= 0.9		// extra travel allowed, as a fraction of the direct distance (+600)
const BOT_HIGH_ELEVATION_BONUS	= 2.5		// score per unit of height above the local ground (high style)
const BOT_HIGH_ELEVATION_MAX	= 500.0
const BOT_INDOOR_ROUTE_BONUS	= 700.0		// score for a covered node (indoor style)
const BOT_TEAMMATE_POINT_DIST	= 600.0		// a teammate's waypoint this close is someone else's route
// Overwatch: high-style bots that reach an elevated point hold it and watch the prey's area.
const BOT_VANTAGE_MIN_ELEVATION	= 120.0

// Going up through the building: a wall that can't be climbed from outside (or a climb that just
// failed) sends the bot inside to an upper floor / roof node near it, which the node graph reaches by
// the stairs; up there it watches the streets below for a while (see TryGoUpstairs).
const BOT_STAIRS_SEARCH_RADIUS	= 700.0	// upper-floor nodes this close (2D) to the wall
const BOT_STAIRS_MIN_RISE		= 100.0	// ...at least this far above us
const BOT_STAIRS_CHANCE			= 35	// percent, no climbable roof ahead but a wall: go in and up instead
const BOT_STAIRS_TIMEOUT		= 25.0	// not up there by then: forget it
const BOT_STAIRS_REACHED		= 96.0
const BOT_STAIRS_HOLD_MIN		= 4.0	// watching from up there this long
const BOT_STAIRS_HOLD_MAX		= 9.0
const BOT_STAIRS_COOLDOWN		= 40.0	// before the next trip upstairs

// Leaving an upper floor through a window / off a balcony instead of walking back down: pilots
// take no fall damage, so an opening towards a goal that's below us is the quick way out.
const BOT_WINDOW_CHECK_INTERVAL	= 1.0
const BOT_WINDOW_MIN_GOAL_DIST	= 700.0	// only for a goal this far away...
const BOT_WINDOW_MIN_GOAL_DROP	= 120.0	// ...and this far below us
const BOT_WINDOW_AHEAD			= 140.0	// opening checked this far ahead, at chest and head height
const BOT_WINDOW_MIN_DROP		= 120.0	// floor beyond it at least this far down...
const BOT_WINDOW_MAX_DROP		= 1500.0	// ...and at most this
const BOT_WINDOW_EXIT_TIME		= 1.5	// run and jump out that way for at most this long
const BOT_WINDOW_JUMP_LIFT		= 40.0	// the body fit is checked this high up (the jump over the sill)
const BOT_WINDOW_FAIL_COOLDOWN	= 12.0	// a jump out that didn't take us down: no window tries for this long
const BOT_VANTAGE_HOLD_MIN		= 4.0
const BOT_VANTAGE_HOLD_MAX		= 10.0
const BOT_VANTAGE_BREAK_DIST	= 600.0		// prey this close ends the hold
// Leaving brawls: non-direct bots in a crowded fight sometimes break off to come back from
// a new angle or from above, shooting on the way.
const BOT_BRAWL_CHECK_INTERVAL	= 2.0
const BOT_BRAWL_ENEMY_COUNT		= 2			// visible enemy pilots within BOT_BRAWL_RADIUS...
const BOT_BRAWL_ALLY_COUNT		= 1			// ...with this many teammates around = a brawl
const BOT_BRAWL_RADIUS			= 1500.0
const BOT_DUEL_DIST				= 900.0		// target closer than this: never break off to reposition
const BOT_BUNCHED_DIST			= 500.0		// teammates this close in a fight...
const BOT_BUNCHED_ALLY_COUNT	= 2			// ...this many of them = bunched up, spread out
const BOT_CHASE_SPREAD_MIN_DIST	= 500.0		// lost target closer than this: just go to where it was
const BOT_COMBAT_SPACING_DIST	= 400.0		// in a gunfight, drift away from teammates closer than this
const BOT_COMBAT_SPACING_STRENGTH	= 1.2
const BOT_REPOSITION_TIME		= 6.0
const BOT_REPOSITION_COOLDOWN	= 12.0
const BOT_REPOSITION_RADIUS_MIN	= 600.0
const BOT_REPOSITION_RADIUS_MAX	= 1400.0
// Rooftops: climb buildings along the route (wall + double jump + mantle), run across roofs
// straight at the goal (the node graph doesn't go up there), and leap gaps at roof edges.
const BOT_CLIMB_CHECK_INTERVAL	= 1.0
const BOT_CLIMB_WALL_DIST		= 260.0		// a wall this far ahead along the route...
const BOT_CLIMB_MIN_HEIGHT		= 90.0		// ...topped by a walkable roof this high...
const BOT_CLIMB_MAX_HEIGHT		= 170.0		// ...up to what a jump + double jump + mantle surely reaches,
// With a wallrun up the face first: jump onto the wall (up to ~80), ride it up a little, jump off it
// (~320 up/s = ~68 more; the wall gave the double jump back) and double jump at the top of that
// (~80 more) with the automantle catching the edge. ~340 is about what that reliably reaches.
const BOT_CLIMB_WALLRUN_MAX_HEIGHT	= 400.0	// ...or up to this with wallruns up the face (kick, double jump back onto it, again: see climbRecatch),
const BOT_CLIMB_CHAIN_MAX_HEIGHT	= 460.0	// ...or up to this in an alley: wall to facing wall and back, each touch a new double jump
										// (kept under BOT_CLIMB_WALLRUN_MAX_HEIGHT + 72, the height FindClimbableRoof probes from)
const BOT_CLIMB_REACH			= 400.0		// highest roof bots plan on climbing anywhere (roof spots; = BOT_CLIMB_WALLRUN_MAX_HEIGHT)
const BOT_CLIMB_RECATCH_MAX		= 2			// kicks off our wall short of the edge with a double jump back onto it, per climb
const BOT_CLIMB_RECATCH_DELAY	= 0.2		// the double jump back in this long after the kick (clear of the wall, still rising)
const BOT_CLIMB_RECATCH_TIME	= 1.0		// not back on the wall this long after the kick: on for the edge instead
const BOT_CLIMB_KICK_REACH		= 160.0		// on the wall: kick + double jump + mantle reaches a top this far above our feet
const BOT_CLIMB_CHAIN_GAP		= 280.0		// alley chain: the facing wall at most this far behind us...
const BOT_CLIMB_CHAIN_WALLS		= 2			// ...and at most this many extra wall touches in one climb
const BOT_CLIMB_EDGE_INSET		= 48.0		// in the air, steer for a point this far past the edge, onto the roof
const BOT_CLIMB_WALLRUN_LENGTH	= 220.0		// room along the wall needed for the wallrun
const BOT_CLIMB_WALLRUN_TIME	= 0.5		// ride the wall at most this long before kicking off towards the roof...
const BOT_CLIMB_WALLRUN_MIN_TIME	= 0.15	// ...and at least this long (then kick once we stop rising)
const BOT_CLIMB_DOUBLE_VZ		= 90.0		// double jump once the rise slows under this (near the top of the arc)
const BOT_WALL_KICK_UP_TIME		= 1.2		// kicked up off a wall we didn't plan: the double jump at the top is ours this long
const BOT_WALLHANG_TIME			= 0.4		// hanging on a wall (wall hang) this long while travelling: jump off it...
const BOT_WALLHANG_FIGHT_TIME	= 1.5		// ...this long in a fight (a firing spot for a moment)...
const BOT_WALLHANG_DROP_AFTER	= 1.5		// ...and still hanging this long after that: duck to let go
const BOT_WALLHANG_JUMP_EVERY	= 0.35
const BOT_CLIMB_TIMEOUT			= 3.5
const BOT_CLIMB_RETRY			= 8.0
const BOT_CLIMB_PROGRESS_TIME	= 1.6		// this long after the first jump without gaining height = give up
const BOT_CLIMB_APPROACH_TIME	= 2.2		// not jumped by this long into a climb = give up
const BOT_CLIMB_RUNUP_MIN		= 60.0		// wallrun climb: closer to the wall than this, back off for a run-up first
const BOT_BAD_CLIMB_RADIUS		= 300.0		// failed climbs are remembered (team-wide) around the wall spot...
const BOT_BAD_CLIMB_TIME		= 60.0		// ...for this long (roof hop takeoffs too)
const BOT_BAD_HOP_RADIUS		= 100.0
// Ledges: jump, double jump and mantle onto anything in reach that's in the way up, the way a
// player does it without thinking: when stuck against it, when the route or the target we're
// chasing is up there, and off a wall we're running along (see TryStartLedgeMantle).
const BOT_LEDGE_MIN_HEIGHT		= 30.0		// below this it's a step: walked or hopped
const BOT_LEDGE_WALL_DIST		= 110.0		// the ledge's face this close ahead
const BOT_LEDGE_UP_DIST			= 40.0		// route / target at least this far above us: worth going up
const BOT_LEDGE_GOAL_DIST		= 1200.0	// a goal up high this close (2D) counts too (reposition / flank points)
const BOT_LEDGE_CHECK_INTERVAL	= 0.3
const BOT_LEDGE_TIMEOUT			= 1.6
const BOT_LEDGE_WALLRUN_REACH	= 200.0		// running along a wall: a top up to this far above us
const BOT_LEDGE_WALLRUN_CHECK	= 0.2
const BOT_CLIMB_CHANCE_OTHERS	= 10		// percent of climb chances non-high bots take too...
const BOT_CLIMB_CHANCE_ROOF_LOVE	= 40	// ...plus this times the bot's roofLove (see WantsClimb)
const BOT_ROOF_GOAL_BONUS		= 600.0		// roaming: an elevated goal scores this much more (times roofLove)
const BOT_ROOF_ROUTE_SCALE		= 0.4		// non-high bots weigh route point height at this fraction (times roofLove)
const BOT_ROOF_EXTRA_CANDIDATES	= 4			// roof lovers look at this many more roaming goals
const BOT_ROOF_HOLD_CHANCE		= 35		// percent (times roofLove) to stop a while on a high roaming goal...
const BOT_ROOF_HOLD_MIN			= 2.0		// ...for this long
const BOT_ROOF_HOLD_MAX			= 5.0
// Roof spots: walkable roofs next to the node graph (most roofs have no nodes of their own), found
// from ground nodes by tracing for a wall with a roof behind it, a few nodes at a time.
const BOT_ROOF_SCAN_INTERVAL	= 0.05		// one scan step this often (shared by all bots)...
const BOT_ROOF_SCAN_NODES		= 4			// ...looking around this many nodes
const BOT_ROOF_SCAN_MAX_ELEV	= 48.0		// only from nodes about at street level
const BOT_ROOF_SPOT_MIN_GAP		= 260.0		// one spot per this much roof
const BOT_ROOF_SPOT_MAX			= 400
const BOT_ROOF_SPOT_INSET		= 150.0		// the spot lies this far behind the wall face, on the roof
const BOT_ROOF_SPOT_CHANCE		= 0.75		// roaming: a roof spot instead of a node this often (times roofLove, 1 for high style)...
const BOT_ROOF_SPOT_CANDIDATES	= 8			// ...out of this many looked at
const BOT_ROOF_SPOT_FLANK_CHANCE	= 0.6	// hunting: a roof spot near the prey as the flank point this often (times roofLove)
const BOT_ROOF_SPOT_FLANK_MIN	= 650.0		// ...this far from the prey (past BOT_VANTAGE_BREAK_DIST, or the hold ends on arrival)...
const BOT_ROOF_SPOT_FLANK_MAX	= 1600.0	// ...up to this
const BOT_ROOF_SPOT_HOP_MAX		= 1600.0	// already up on the roofs: the next roof spot within this...
const BOT_ROOF_SPOT_HOP_DZ		= 220.0		// ...and this height of ours
const BOT_ROOF_BASE_REACHED		= 110.0		// at the spot's foot (the node it was found from): climb now
const BOT_ROOF_CLIMB_STAGE_TIME	= 14.0		// not up there this long after reaching the foot: the spot is bad (room for a climb and one retry)
const BOT_ROOF_SPOT_BAD_TIME	= 90.0
const BOT_ROOF_SPOT_HOLD_CHANCE	= 50		// percent (plus 40 times roofLove) to stay a while on a roof spot reached...
const BOT_ROOF_SPOT_HOLD_MIN	= 4.0		// ...for this long
const BOT_ROOF_SPOT_HOLD_MAX	= 10.0
const BOT_OFFGRAPH_HEIGHT		= 110.0		// path's next node this far below us = we're up on something (low roofs too)
const BOT_OFFGRAPH_BLOCK_TIME	= 6.0

// Utility routes (pilots): the destination is chosen first, exactly as before (hunt lead / flank
// point, objective, roaming goal); only then is the way there picked. A GROUND route (the path
// graph) and a HIGH route (up a roof spot near us, then across the roofs off the graph) are scored
// by time, risk, tactics, taste and what the team is already doing, and the better one is followed
// (see GetRouteGoal). A high route that goes wrong falls back to the ground route to the SAME
// destination. false: the old random roof-spot rolls and staging, untouched.
const BOT_UTILITY_ROUTES		= true
const BOT_ROUTE_RUN_SPEED		= 300.0		// rough sprint speed for the time estimates
const BOT_ROUTE_GROUND_WIND		= 1.3		// the path graph winds this much more than a straight line...
const BOT_ROUTE_ROOF_WIND		= 1.15		// ...the roofs a little less
const BOT_ROUTE_CLIMB_TIME		= 3.0		// seconds a climb costs
const BOT_ROUTE_HIGH_MIN_DIST	= 1000.0	// a climb isn't worth it for a destination closer than this
const BOT_ROUTE_ENTRY_RADIUS	= 1200.0	// roof spots to climb looked for within this of us...
const BOT_ROUTE_ENTRY_MAX_DZ	= 200.0		// ...with their foot about at our height...
const BOT_ROUTE_ENTRY_MIN_GAIN	= 200.0		// ...that bring us at least this much closer to the destination...
const BOT_ROUTE_MAX_DETOUR		= 700.0		// ...for at most this much extra (or 35% of the trip, if more)
const BOT_ROUTE_ENTRY_MATE_COST	= 600.0		// a spot a teammate is going for costs this much detour more
const BOT_ROUTE_RISK_CLIMB		= 0.3		// risk of a climb at full height (BOT_CLIMB_REACH)...
const BOT_ROUTE_RISK_WALLRUN_CLIMB	= 0.15	// ...plus this when it needs a wallrun (above BOT_CLIMB_MAX_HEIGHT)...
const BOT_ROUTE_RISK_BAD_WALL	= 0.5		// ...a wall a climb already failed at...
const BOT_ROUTE_RISK_UNDER_FIRE	= 0.4		// ...climbing while shot at...
const BOT_ROUTE_RISK_EXPOSED	= 0.3		// ...an enemy lead within BOT_ROUTE_EXPOSED_DIST of the foot...
const BOT_ROUTE_EXPOSED_DIST	= 1200.0
const BOT_ROUTE_RISK_PER_FAIL	= 0.3		// ...and each high route this life that failed at the climb (up to 3)
const BOT_ROUTE_TACT_ABOVE_PREY	= 0.35		// the roofs put us above the prey
const BOT_ROUTE_TACT_OPEN_DEST	= 0.15		// the destination is under open sky (reachable from the roofs)...
const BOT_ROUTE_INDOOR_DEST_PENALTY	= 0.6	// ...or under a roof (we'd have to come back down)
const BOT_ROUTE_OBJECTIVE_PENALTY	= 0.3	// capture points are taken on the ground
const BOT_ROUTE_TASTE_HIGH		= 0.5		// route style taste for the high route: "high"...
const BOT_ROUTE_TASTE_FLANK		= 0.1		// ..."flank" ("direct" 0)...
const BOT_ROUTE_TASTE_INDOOR	= -0.8		// ..."indoor"
const BOT_ROUTE_TASTE_ROOF_LOVE	= 1.0		// times ( roofLove - 0.3 )
const BOT_ROUTE_TASTE_LETHALITY	= 0.5		// times ( lethality roofSpotChanceScale - 1 )
const BOT_ROUTE_TEAM_HIGH_SHARE	= 0.4		// share of the team we'd like up high...
const BOT_ROUTE_TEAM_WEIGHT		= 1.0		// ...and how much that pulls
const BOT_ROUTE_SAME_PENALTY	= 0.25		// per teammate already taking that kind of route to the same place
const BOT_ROUTE_SAME_DEST_DIST	= 1200.0	// (destinations this close count as the same place)
const BOT_ROUTE_NOISE			= 0.4		// random spread on each score
const BOT_ROUTE_DEST_MOVE		= 800.0		// re-plan when the destination moves more than this...
const BOT_ROUTE_STALE_TIME		= 3.0		// ...or the route wasn't asked for this long
const BOT_ROUTE_FOOT_SLACK		= 6.0		// extra seconds to get to the foot of the climb
const BOT_ROUTE_CLIMB_MAX_TIME	= 10.0		// at the foot this long without getting up: back to the ground route
const BOT_ROUTE_CLIMB_START_TIME	= 3.0	// ...or this long without a climb even starting
const BOT_ROUTE_ROOFS_GRACE		= 1.0		// just up: not "back on the street" yet for this long
const BOT_ROUTE_ROOF_MAX_TIME	= 40.0		// longest roof run allowed
const BOT_ROUTE_HIGH_ARRIVE_DIST	= 500.0	// this close to the destination on the roofs: the high route is done
const BOT_ROUTE_EDGE_SEARCH_TIME	= 2.0	// at an edge with no roof to hop to this long: drop down, ground route
const BOT_ROUTE_FALLBACK_HOLD	= 10.0		// after a fallback, no new high route (and no casual climbs) this long

// The void: maps with open edges (War Games' simulation, ledges over the sky) kill whoever falls
// past them with a trigger. Before a pilot on the ground moves somewhere, the floor just ahead is
// probed: nothing below, or a floor deeper than the lowest node of the graph, is a pit (see IsVoidAt).
const BOT_VOID_AHEAD			= 120.0		// floor probed this far ahead of the move
const BOT_VOID_AHEAD_TITAN		= 220.0		// ...for a titan (see AvoidVoidTitan)...
const BOT_VOID_DASH_TITAN		= 660.0		// ...the way it dashes...
const BOT_VOID_STEP_TITAN		= 110.0		// ...looking every this far...
const BOT_VOID_HULL_TITAN		= 60.0		// ...and this far to each side: the hull is wide
const BOT_VOID_SLIDE_SPEED		= 350.0		// a titan faster than this is checked the way it's sliding, too...
const BOT_VOID_SLIDE_TIME		= 0.4		// ...this many seconds on
const BOT_VOID_AHEAD_JUMP		= 260.0		// a pilot's jump comes down about here
const BOT_SLOPE_RISE_MAX		= 300.0		// ground this much higher ahead is still looked for (see IsGroundRisingTo)
const BOT_VOID_PROBE			= 2500.0	// ...down this far
const BOT_VOID_MARGIN			= 128.0		// floor this far below the lowest graph node: a pit
const BOT_GAP_CHECK_AHEAD		= 72.0
const BOT_GAP_DROP				= 100.0		// no floor this far down just ahead = an edge: jump it
const BOT_FLANK_REACHED			= 350.0
const BOT_FLANK_TIMEOUT			= 20.0
const BOT_NO_NAV_ROAM_DIST		= 1500.0
const BOT_HUNT_SPREAD			= 600.0

// Threats
const BOT_FLEE_TITAN_DIST		= 1500.0
const BOT_OUTNUMBER_DIST		= 1200.0
const BOT_GRENADE_DANGER_DIST	= 350.0
// Integer copies: the radius argument of GetProjectileArrayEx/GetNPCArrayEx must be an int.
const BOT_GRENADE_DANGER_RADIUS	= 350
const BOT_FLEE_TITAN_RADIUS		= 1500
const BOT_PILOT_FLEE_HEALTH		= 0.35	// badly hurt (longer retreats, see UpdateThreat)

// Pilot brain, in layers: Perceive (what is going on) -> Decide (which action) -> ExecuteAction
// (what that action changes in the plan for this tick). Each pilot has a temperament, rolled per
// life and balanced across the team, that sets the rules of the Decide step (see ApplyTemperament
// for the per-temperament numbers) and its route style:
//   aggressive - attacks whatever is near, keeps attacking when hurt, chases what runs away
//   cautious   - looks for cover when an enemy is near, falls back when hurt, repositions when blind
//   flanker    - doesn't attack right away: finds another route, arrives from the side, then attacks
const BOT_ACTION_MIN_TIME		= 1.0	// an action is kept at least this long (except retreating)
const BOT_FLANKER_MIN_DIST		= 600.0	// flankers go around enemies farther than this (and not under fire)
const BOT_RELOAD_FRAC			= 0.2	// clip fraction under which a bot in a fight reloads first
const BOT_RELOAD_MIN_ENEMY_DIST	= 350.0	// ...unless the enemy is this close
const BOT_CHASE_LEAD_TIME		= 1.5	// aggressive bots chase where a fleeing enemy is heading, up to this far ahead (seconds of its velocity)

// Cover. Cover spots are graph nodes that are hidden from the threat, with a peek spot a step to
// the side that can see it. A bot goes there, hides (reloading, ducked), peeks to shoot, hides again.
const BOT_COVER_SAMPLES			= 14
const BOT_COVER_MIN_DIST		= 120.0
const BOT_COVER_MAX_DIST		= 600.0
const BOT_COVER_PEEK_OFFSET		= 64.0
const BOT_COVER_REACHED			= 48.0
const BOT_COVER_HIDE_MIN		= 1.0
const BOT_COVER_HIDE_MAX		= 2.2
const BOT_COVER_PEEK_MIN		= 1.0
const BOT_COVER_PEEK_MAX		= 1.8
const BOT_COVER_MAX_TIME		= 14.0	// a cover episode ends after this long
const BOT_COVER_COOLDOWN		= 4.0	// before looking for cover again after an episode
const BOT_COVER_FAIL_COOLDOWN	= 1.5	// before looking again after finding nothing
const BOT_COVER_MATE_DIST		= 250.0	// a spot this close to a teammate's cover scores lower
const BOT_COVER_FAIL_REPOSITION	= 50	// percent: no cover found, change the angle instead

// Titan crossfire. When friendly and enemy titans are fighting near a pilot on foot, the pilot
// gets out of the line of fire: it takes cover hidden from every titan involved (and stays there
// until the fight moves away), instead of wandering through it. Pilots with an anti-titan weapon
// (and not the cautious kind) peek out to shoot at the titans.
const BOT_TITAN_FIGHT_RADIUS	= 1800		// titans within this of the pilot are looked at...
const BOT_TITAN_FIGHT_PAIR_DIST	= 1800.0	// ...and it's a fight if a friendly and an enemy one are this close
const BOT_TITAN_SCAN_INTERVAL	= 0.5
const BOT_TITAN_COVER_MIN_DIST	= 600.0		// cover spots at least this far from every titan involved
const BOT_TITAN_COVER_MAX_DIST	= 900.0		// ...and up to this far from the pilot
const BOT_TITAN_COVER_MAX_TIME	= 12.0
const BOT_TITAN_COVER_PILOT_DIST	= 500.0	// an enemy pilot this close is fought, not hidden from
const BOT_TITAN_COVER_EYE_HEIGHT	= 150.0	// titans see over what hides a pilot from another pilot
const BOT_TITAN_PEEK_MIN		= 2.5		// out on the peek spot this long (time to lock on / charge)...
const BOT_TITAN_PEEK_MAX		= 4.0
const BOT_TITAN_PEEK_HARD_MAX	= 6.5		// ...never longer than this per peek, even mid-lock
const BOT_TITAN_HIDE_MIN		= 1.5		// back behind cover this long between peeks
const BOT_TITAN_HIDE_MAX		= 3.0
const BOT_TITAN_PEEK_MIN_HEALTH	= 0.35		// below this, just hide

// Getting into our own titan once it has been called and is on the map: the first thing a pilot
// does (the titan is the better place to fight from), from anywhere within this distance.
const BOT_EMBARK_MAX_DIST		= 4000.0

// Out-of-world watchdog: how far outside the area the node graph covers a bot may be before it
// is put back (see UpdateBoundsWatchdog).
const BOT_INTRO_FLAG_MAX		= 15.0	// campaign ground intro: once the match is on, stay with the intro at most this long...
const BOT_INTRO_SETTLE_MIN		= 3.0	// ...then still standing this long more (see UpdateCinematicHold)...
const BOT_INTRO_SETTLE_MAX		= 6.0
const BOT_INTRO_LOOK_RANGE		= 70.0	// ...looking around up to this far from where we face...
const BOT_INTRO_LOOK_TIME_MIN	= 1.5	// ...a new direction every so often...
const BOT_INTRO_LOOK_TIME_MAX	= 4.0
const BOT_INTRO_TURN_STEP		= 4.0	// ...turned to at most this much per think
const BOT_BOUNDS_CHECK_INTERVAL	= 2.0
const BOT_BOUNDS_MARGIN_XY		= 2500.0
const BOT_BOUNDS_BELOW			= 1000.0
const BOT_BOUNDS_ABOVE			= 3000.0
const BOT_FLEE_MIN_TRAVEL		= 300.0
const BOT_FLEE_MAX_TRAVEL		= 3000.0
const BOT_FLEE_CANDIDATES		= 16
const BOT_FLEE_INDOOR_BONUS		= 900.0	// flee spots under a roof...
const BOT_FLEE_HIDDEN_BONUS		= 700.0	// ...and out of the threat's line of sight score higher
const BOT_ROOF_CHECK_HEIGHT		= 600.0
const BOT_NPC_GRENADE_GROUP		= 2		// grunts/spectres always get a grenade when this many are bunched up...
const BOT_ORDNANCE_NPC_CHANCE	= 45	// ...a lone one this percent of the checks...
const BOT_ORDNANCE_SPECTRE_EMP_BONUS	= 35	// ...more with an arc grenade against a spectre
const BOT_NPC_GROUP_RADIUS		= 350

// Abilities and ordnance
const BOT_TACTICAL_RETRY_MIN	= 4.0	// pressing an uncharged ability does nothing; just retry later
const BOT_TACTICAL_RETRY_MAX	= 8.0

// Frontier Overhaul gear (an addon, absent from the base game). Everything below is keyed on these
// weapon classes, so none of it does anything unless a bot actually carries one. Older versions of
// the addon named them mp_weapon_megaN: BotWeaponClass maps those to these names.
const BOT_FO_KNIFE				= "mp_weapon_throwing_knife"	// Throwing Knife (ordnance): one-shot on anything human-sized
const BOT_FO_COVER				= "mp_ability_deployable_cover"	// Deployable Cover (tactical): a bullet-proof dome around where it sticks
const BOT_FO_HOLOGRAM			= "mp_ability_hologram"			// Hologram (tactical): a fake pilot runs off the way we face, we cloak
const BOT_FO_MINIGUN			= "mp_titanweapon_minigun"		// AG-8 Thunderbolt (titan): spins up, overheats when the clip runs dry
const BOT_AS_LEGION_GUN		= "mp_weapon_mega6"				// R1.5Delta AllStar Legion's Predator Cannon (titan): fires only with the sights up
const BOT_KNIFE_MAX_DIST		= 600.0	// the knife flies straight, but only this far is a sure hit
const BOT_COVER_ARM_TIME		= 1.0	// the dome comes up this long after the cover sticks (PROXIMITY_MINE_ARMING_DELAY)...
const BOT_COVER_FIND_TIME		= 3.0	// ...no dome of ours this long after the throw: it didn't go out
const BOT_COVER_HOLD_MAX		= 10.0	// arming + the dome's 8 seconds
const BOT_COVER_DOME_RADIUS		= 230.0	// the dome (MINION_BUBBLE_SHIELD_RADIUS in Frontier Overhaul)
const BOT_COVER_STAY_RADIUS		= 110.0	// stay this close to the dome's center (its radius is 230)
const BOT_COVER_STRAFE			= 70.0	// side-steps inside it, so we're not a still target
const BOT_COVER_COOLDOWN		= 20.0	// after a dome went up (it recharges in 25 s, 16.7 with Power Cell)
const BOT_COVER_RETRY			= 10.0	// after a toss that brought no dome up (pressed while still recharging)
const BOT_HOLOGRAM_ENGAGE_CHANCE	= 35	// percent of new fights opened with a decoy sent at the enemy, before what they learned
const BOT_MINIGUN_STOP_FRAC		= 0.12	// let go before the clip runs dry (empty = overheated until fully regenerated)...
const BOT_MINIGUN_RESUME_FRAC	= 0.6	// ...and spin up again once it has regenerated this far
const BOT_MINIGUN_KEEP_ANGLE	= 3.0	// once spinning, keep holding while within this many times the trigger angle
const BOT_ORDNANCE_COOLDOWN_MIN	= 3.0	// between throws (the grenade's own recharge still applies)
const BOT_ORDNANCE_COOLDOWN_MAX	= 6.0
const BOT_ORDNANCE_NOT_READY	= 1.0	// no charge left: check again this soon
const BOT_ORDNANCE_RETRY_MIN	= 0.6	// nothing worth a grenade this check: look again this soon
const BOT_ORDNANCE_RETRY_MAX	= 1.2
const BOT_ORDNANCE_BUSY_RETRY	= 0.5	// mid weapon switch / mid lock-on: look again this soon
const BOT_ORDNANCE_DROP_DIST	= 900.0	// running from someone this close: drop a satchel / mine behind us...
const BOT_ORDNANCE_DROP_PITCH	= 80.0	// ...tossed down at our feet (pitch, down) without turning around
const BOT_ORDNANCE_MIN_DIST		= 250.0	// don't frag yourself
const BOT_ORDNANCE_MAX_DIST		= 1400.0
const BOT_ORDNANCE_PILOT_CHANCE	= 55	// percent per check against a pilot in sight (always when losing)
const BOT_ORDNANCE_COVER_CHANCE	= 70	// percent per check against a pilot that just ducked behind cover...
const BOT_ORDNANCE_COVER_MIN	= 0.4	// ...gone out of sight this long ago...
const BOT_ORDNANCE_COVER_MAX	= 3.0	// ...but not longer
const BOT_ORDNANCE_LOB_TIME		= 0.7	// aim is held on the arc this long (the toss leaves the hand on a later anim event)
const BOT_SATCHEL_TRIGGER_DIST	= 220.0	// an enemy this close to one of our satchels sets them off...
const BOT_SATCHEL_TITAN_DIST	= 320.0	// ...a titan (bigger hull) from a bit farther...
const BOT_SATCHEL_SAFE_DIST		= 320.0	// ...unless we're this close to that satchel ourselves
const BOT_SATCHEL_SCAN_RADIUS	= 400	// int, for GetNPCArrayEx
const BOT_SATCHEL_REACTION_MIN	= 0.15
const BOT_SATCHEL_REACTION_MAX	= 0.45

// Epilogue evac
const BOT_EVAC_CLIMB_RISE		= 170.0		// no way there on foot: routes with a climb this high (jump, double jump, mantle)...
const BOT_EVAC_CLIMB_RISE_WALL	= 260.0		// ...or, failing that, this high (up along the wall)...
const BOT_EVAC_CLIMB_GAP		= 300.0		// ...at most this far across
const BOT_EVAC_CLIMB_MIN		= 72.0		// the next point of the route this far above us is such a climb...
const BOT_EVAC_CLIMB_NEAR		= 320.0		// ...once this close
const BOT_EVAC_ROOF_FLAT		= 1300.0	// launch point on a roof no route leads to: up a climbable wall (see RoofSpotScanStep) this close to it...
const BOT_EVAC_ROOF_BELOW		= 90.0		// ...onto a roof at most this far below it...
const BOT_EVAC_ROOF_ABOVE		= 260.0		// ...or above it (one hop up or down)
const BOT_EVAC_EDGE_DIRS		= 16		// ...found from that roof's own edges, looked for this many ways...
const BOT_EVAC_EDGE_STEP		= 40.0
const BOT_EVAC_EDGE_MAX			= 800.0		// ...up to this far
const BOT_EVAC_EDGE_OUT			= 50.0		// the foot of the climb: this far out from the edge
const BOT_EVAC_CLIMB_STAGE_TIME	= 7.0		// not up this long after reaching the foot: another way up
const BOT_EVAC_VIA_CHECKS		= 4			// climbs checked for a route to their foot, per search
const BOT_EVAC_SHIP_GONE_DIST	= 300.0		// taking off: too late once its ramp is this far from where it waited
const BOT_EVAC_SHIP_DOWN_DIST	= 120.0		// the dropship is down once its ramp is this close to where it will hover (see GetEvacPrediction)
const BOT_EVAC_RAMP_UP			= 32.0		// the boarding point is this far above the ramp attachment (EvacShipTrigger)
// No spot close by: a ledge further out on a level with the ship, run off its edge (see GetEvacLedges).
const BOT_EVAC_LEDGE_NEAR		= 300.0		// graph nodes this far from the ramp (flat)...
const BOT_EVAC_LEDGE_FAR		= 1000.0	// ...up to this far are walked from, towards the ramp, to the edge...
const BOT_EVAC_LEDGE_STEP		= 32.0
const BOT_EVAC_LEDGE_STOP		= 200.0		// ...or until this close to the ramp
const BOT_EVAC_LEDGE_NODES		= 16		// nodes walked from, per ramp...
const BOT_EVAC_LEDGE_APART		= 96.0		// ...this far apart
const BOT_EVAC_LEDGE_SPEED		= 260.0		// a sprinting pilot: the jump may not need more
const BOT_EVAC_LEDGE_AHEAD		= 40.0		// jump with the edge this close (every bit of the ledge counts)
const BOT_EVAC_LEDGE_REACHED	= 150.0		// at the edge: over a pit bots stop well short of it (see AvoidVoid)
const BOT_EVAC_LEDGE_BONUS		= 300.0		// over a roof that has to be climbed first
const BOT_EVAC_WAIT_CHECKS		= 3			// places to wait at checked for a route, per search
const BOT_EVAC_HOLD_DIST		= 96.0		// waiting for the ship: at the spot this close to it...
const BOT_EVAC_HOLD_LEASH		= 200.0		// ...and back to it once this far off (fighting around it meanwhile)
const BOT_EVAC_CLAIM_RADIUS		= 80.0		// a spot a teammate is already waiting at...
const BOT_EVAC_CLAIM_COST		= 90.0		// ...looks this much worse
const BOT_EVAC_UNDER_FLAT		= 140.0		// waiting spots closer to the ramp than this are under the hull...
const BOT_EVAC_UNDER_COST		= 150.0		// ...and look this much worse
const BOT_EVAC_SHIP_NEAR_NODE	= 1000.0	// ...or, not knowing where that is, this close to the evac point
const BOT_EVAC_BOARD_DIST		= 500.0		// from here, run and jump straight at the ramp
const BOT_EVAC_TITAN_EXIT_DIST	= 1500.0	// titans hop out this close to the evac point (they can't board)
// Boarding needs the head (HeadFocus, ~60 above the feet) within 120 of the ramp trigger. A ramp
// higher than a jump + double jump reaches from the ground is boarded from a launch point instead:
// a roof or ledge next to the ship, climbed onto first, jumped from (see UpdateEvacLaunch).
// Real pilot physics: a jump rises 80, the double jump another fixed 80 (one per airtime, given back
// by landing or a wallrun), so the head tops out ~160 above where it started; with the 120 boarding
// sphere that's 280 at best, right under the ramp point. Less in practice: the jump also has to
// carry us across to it, and the top of the jump doesn't land exactly under it.
const BOT_EVAC_HEAD_HEIGHT		= 60.0		// head above the feet
const BOT_EVAC_HEAD_MARGIN		= 60.0		// keep jumping while the head is no more than this above the ramp
const BOT_EVAC_HEAD_REACH		= 220.0		// a ramp up to this far above the standing head is in reach of a jump + double jump
const BOT_EVAC_GROUND_REACH		= 280.0		// a ramp up to this high above the ground under it (= head height + the above) is boarded from the ground...
const BOT_EVAC_GROUND_PROBE		= 2000.0	// (how far down the ground is looked for)
const BOT_EVAC_GROUND_TRIES		= 2			// ...and after this many missed jumps from the ground, a launch point anyway
const BOT_EVAC_GROUND_JUMP_DIST	= 250.0		// from the ground, jump this close to the ramp...
const BOT_EVAC_JUMP_SPEED		= 0.9		// ...with at least this much of the speed the jump needs to get there (see GetEvacJumpSpeed)
const BOT_EVAC_RUNUP_TIME		= 0.8
const BOT_EVAC_RAMP_MOVED		= 150.0		// the ramp moved this far (ship still settling): judge it again
const BOT_EVAC_LAUNCH_MIN_GAP	= 60.0		// launch points: this far from the ramp (flat)...
const BOT_EVAC_LAUNCH_MAX_GAP	= 380.0		// ...up to this far...
const BOT_EVAC_LAUNCH_MAX_RISE	= 180.0		// ...with the ramp at most this far above the head (less than BOT_EVAC_HEAD_REACH: the gap has to be crossed too)...
const BOT_EVAC_LAUNCH_MAX_DROP	= 250.0		// ...or at most this far below it
const BOT_EVAC_LAUNCH_SIDE_BONUS	= 200.0	// spots on the ship's open (ramp) side score higher
const BOT_EVAC_LAUNCH_CHECKS	= 6			// best spots checked for a clear jump line, per search
const BOT_EVAC_ROOF_DIRS		= 12		// roof probes around the ramp
const BOT_EVAC_LAUNCH_JUMP_DIST	= 300.0		// from a launch point, jump this close to the ramp (or at its edge)
const BOT_EVAC_LAUNCH_REACHED	= 64.0
const BOT_EVAC_LAUNCH_REACH_TIME	= 20.0	// a launch point not reached within this (once closer than the next) is dropped...
const BOT_EVAC_LAUNCH_REACH_SHIP	= 6.0		// ...or within this with the ship already down
const BOT_EVAC_LAUNCH_TIMER_DIST	= 1000.0
const BOT_EVAC_LAUNCH_TRIES		= 2			// ...as is one jumped from this many times without boarding
const BOT_EVAC_LAUNCH_LOST_DROP	= 96.0		// back on the ground this far below the launch point: climb up again
const BOT_EVAC_LAUNCH_SEARCH_RETRY	= 1.0
const BOT_EVAC_BAD_LAUNCH_RADIUS	= 120.0	// dropped launch points are avoided (team-wide) this close
const BOT_EVAC_AIM_CONE			= 55.0		// running for the ship: only turn to shoot what's within this many degrees of the run (keeps the sprint)...
const BOT_EVAC_SHOOT_DIST		= 1500.0	// ...and this close
const BOT_EVAC_GRENADE_DODGE_MIN	= 0.5	// a grenade on the evac run: hop aside this long, not the usual 1-1.5 s
const BOT_EVAC_GRENADE_DODGE_MAX	= 0.8
// The boarding run only starts with the ramp in sight from out in the open (an indoor bot "close"
// to the ramp ran at a wall); until then the bot heads for an outdoor approach node next to the
// ship, with a clear line to the ramp (see UpdateEvacApproach).
const BOT_EVAC_APPROACH_MIN_FLAT	= 40.0		// approach nodes: this far from the ramp (flat)...
const BOT_EVAC_APPROACH_MAX_FLAT	= 440.0		// ...up to this far (inside BOT_EVAC_BOARD_DIST, so boarding starts from there)
const BOT_EVAC_APPROACH_CHECKS	= 8			// best nodes looked at per search...
const BOT_EVAC_APPROACH_PATHS	= 2			// ...and at most this many of them path-checked
const BOT_EVAC_APPROACH_REACHED	= 96.0		// standing on the approach node: board from here whatever the line check says
const BOT_EVAC_APPROACH_RETRY	= 1.0
const BOT_EVAC_APPROACH_SIDE_BONUS	= 250.0	// approach nodes on the ship's open (ramp) side score higher (jumping in from behind hits the hull)
const BOT_EVAC_DOUBLE_JUMP_VZ	= 50.0		// boarding: double jump once the jump has slowed to this vertical speed (near its top)
const BOT_EVAC_WALL_KICK_DELAY	= 0.15		// boarding: on a wall this long before jumping off it towards the ramp
const BOT_EVAC_LOS_INTERVAL		= 0.25		// ramp-in-sight check
const BOT_EVAC_BOARD_MAX_TIME	= 5.0		// boarding from the ground this long without getting on: try another approach...
const BOT_EVAC_BOARD_BLOCK		= 1.0		// ...no boarding run for this long meanwhile
const BOT_EVAC_FORCE_APPROACH_TIME	= 5.0	// ...and, if it wasn't from an approach node, only from one for this long
const BOT_TACTICAL_LOW_HEALTH	= 0.6

// Paths. A failed path search is retried this soon (not every tick: that ran A* every think and
// steered straight at the goal through walls meanwhile); a finished path no sooner than this.
const BOT_PATH_FAIL_RETRY		= 1.0
const BOT_PATH_END_REPATH		= 0.5
// Pilot paths start from a nearby node we can see (the nearest one can be behind a wall).
const BOT_START_NODE_RADIUS		= 600.0
const BOT_START_NODE_MAX_DZ		= 200.0
const BOT_START_NODE_CHECKS		= 6			// nearest few traced
// No-progress watch (see UpdateProgressWatch): a pilot sampled once a second that hasn't got
// closer to its goal and hasn't left a small area for BOT_OSC_SAMPLES seconds is trapped (hopping in
// a corner, running at a wall); each time escalates: detour, open-space escape, farther detour.
const BOT_OSC_SAMPLE_INTERVAL	= 1.0
const BOT_OSC_SAMPLES			= 5
const BOT_OSC_RADIUS			= 180.0		// every sample within this of their mean...
const BOT_OSC_MIN_GAIN			= 150.0		// ...and less than this closer to the goal
const BOT_OSC_NEAR_GOAL			= 400.0		// this close with a clear line to the goal: arrived (waiting, holding a spot), not trapped
const BOT_OSC_LEVEL_RESET		= 30.0		// escalation starts over after this long without one
const BOT_OSC_SUICIDE_LEVEL		= 6			// escalated this often: respawn (never in the epilogue)
const BOT_DETOUR_TIME			= 10.0		// detour point (reachable node away from here): head there this long...
const BOT_DETOUR_REACHED		= 96.0		// ...or until this close
const BOT_DETOUR_MIN_DIST		= 350.0
const BOT_DETOUR_MAX_DIST		= 1400.0
const BOT_DETOUR_MAX_CELLS		= 4			// node grid cells searched around us (each way)
const BOT_DETOUR_PATH_TRIES		= 3
const BOT_ESCAPE_RAYS			= 12		// open-space escape: rays around us...
const BOT_ESCAPE_RAY_LEN		= 600.0
const BOT_ESCAPE_TIME			= 2.5		// ...run (hopping obstacles) along the most open one this long
const BOT_FIGHT_STUCK_MAX		= 3			// pinned mid-fight this many times in a row: treat it as stuck for real
const BOT_PILOT_BAD_NODE_TIME	= 45.0		// nodes pilots got trapped going for are avoided this long (team-wide)...
const BOT_PILOT_BAD_NODE_RADIUS	= 160.0		// ...within this radius
const BOT_PILOT_BAD_NODE_MAX	= 48

// Rooftops (see GetRoofRunDir): up off the graph, a roof edge in the way is jumped only with a
// landing found on the other side (another roof, not the street); roof lovers that just climbed
// up keep running across the roofs for a while.
const BOT_ROOF_MIN_ELEVATION	= 120.0		// a landing at least half this above the local ground counts as a roof
const BOT_ROOF_CHECK_INTERVAL	= 0.25
const BOT_ROOF_EDGE_AHEAD		= 96.0		// edge looked for this far ahead
// A roof hop is a real jump (see RoofHopButtons): sprint (270) off the edge, double jump near the
// top of the arc, air control on the way. That carries a pilot ~350-400 across between roofs of the
// same height, measured from the edge; the distances below are from the bot, which decides up to
// ~100 before the edge (so a landing at the far end is still in reach from the takeoff).
const BOT_ROOF_HOP_MIN			= 140.0		// landings probed from this far...
const BOT_ROOF_HOP_MAX			= 430.0		// ...to this far...
const BOT_ROOF_HOP_STEP			= 58.0		// (140 + 5 steps = 430: the far end is probed too)
const BOT_ROOF_HOP_MAX_RISE		= 90.0		// ...at most this much higher (jump + double jump top out ~160 up; the feet must clear the far lip, the mantle does the rest)...
const BOT_ROOF_HOP_RISE_COST	= 1.0		// ...and every unit higher is a unit less across (the arc has to come down onto it sooner)
const BOT_ROOF_HOP_MAX_DROP		= 260.0		// ...or this much lower
const BOT_ROOF_HOP_TIMEOUT		= 2.5		// running for the edge this long without jumping: given up
const BOT_ROOF_HOP_FLIGHT_MAX	= 3.0		// in the air this long after the jump: given up (a miss)
const BOT_ROOF_HOP_MIN_PROGRESS	= 80.0		// a hop must get us at least this much closer to the goal
const BOT_ROOF_HOP_MIN_AIR		= 0.3		// on the ground this soon after the jump = still taking off, not landed
const BOT_ROOF_HOP_DOUBLE_VZ	= 40.0		// double jump once the rise has slowed to this (about the top of the arc)
const BOT_ROOF_HOP_WALL_KICK	= 0.1		// on a wall mid-hop this long (the wallrun has caught): kick off it
const BOT_ROOF_HOP_MAX_KICKS	= 2
const BOT_ROOF_HOP_LANDED_DIST	= 220.0		// down this close to the landing (and not below it): made it
const BOT_ROOF_RUN_MIN			= 8.0		// after a climb, roof lovers stay up on the roofs this long (times roofLove)
const BOT_ROOF_RUN_MAX			= 16.0
const BOT_ROOF_EDGE_PROBE_UP	= 64.0		// roof edges: probed down from this high (a lip lower than this doesn't hide the drop)
const BOT_ROOF_HOP_LAUNCH_DIST	= 64.0		// the jump: with the edge this close (or right at a lip before it)...
const BOT_ROOF_HOP_BLOCKED_TIME	= 0.6		// ...or after this long stopped at a lip
const BOT_ROOF_EDGE_GUARD		= 64.0		// fighting up on a roof: never a step towards a drop this close
const BOT_ROOF_LOST_HOLD		= 3.0		// up on a roof, a target lost below: hold the height this long instead of chasing

// Targeting (see UpdateTarget). Scores are distances: lower wins, so these biases are below 1.
const BOT_TARGET_STICKY_BIAS	= 0.75		// the current target, seen a moment ago (no flip-flopping between two)
const BOT_TARGET_STICKY_TIME	= 0.6
const BOT_TARGET_ATTACKER_BIAS	= 0.7		// whoever just shot us...
const BOT_TARGET_ATTACKER_TIME	= 2.0
const BOT_TARGET_LOOKING_BIAS	= 0.85		// ...a pilot looking at us...
const BOT_TARGET_WEAK_BIAS		= 0.85		// ...or badly hurt
const BOT_TARGET_WEAK_FRAC		= 0.4
const BOT_TARGET_REACQUIRE_TIME	= 1.5		// back to a target dropped this recently: quicker reaction
const BOT_TARGET_REACQUIRE_SCALE	= 0.35
// Fighting vs travelling has some hysteresis: a fight goes on a little farther out than it starts,
// and through a short loss of sight (no flicker between strafing and running the route).
const BOT_ENGAGE_EXIT_SCALE		= 1.2
const BOT_ENGAGE_LOS_GRACE		= 0.5
// Primary dry with a pilot close: out with the sidearm instead of reloading in its face.
const BOT_SIDEARM_SWAP_DIST		= 700.0
const BOT_SIDEARM_HOLD_TIME		= 3.0		// kept out this long, then back to the primary (which reloads)...
const BOT_SIDEARM_SWAP_COOLDOWN	= 8.0		// ...and not swapped again this soon (time for that reload)

const BOT_DEFAULT_LETHALITY		= 1		// delta_bot_difficulty's default (normal)...
const BOT_FO_DEFAULT_LETHALITY	= 3		// ...and the default with Frontier Overhaul (very high, see GetBotSkill)
const BOT_CAPTAIN_LETHALITY		= 4		// elite, captain bots only (see GetBotSkill)
const BOT_WATCHDOG_INTERVAL	= 3.0	// BotThinkWatchdog looks this often...
const BOT_WATCHDOG_GRACE		= 4.0	// ...and restarts a bot that has been without a think thread this long

// Capture Point (Hardpoint Domination), see UpdateCapturePoint: each bot picks one of the points to
// take or hold, by what it's worth to the team, how far it is and how many teammates already go there.
const BOT_CP_TITAN_CLEAR_DIST	= 1100.0	// a titan that isn't needed at its point (ours, nobody on it) stays this far from it: it blocks the way in
const BOT_CP_PICK_MIN			= 6.0		// the pick is judged again this often...
const BOT_CP_PICK_MAX			= 10.0
const BOT_CP_SCORE_NEUTRAL		= 100.0		// nobody's point: grab it
const BOT_CP_SCORE_ENEMY		= 85.0		// theirs: take it
const BOT_CP_SCORE_THREATENED	= 130.0		// ours with enemies on it, or being taken: save it
const BOT_CP_DIST_PENALTY		= 0.012		// per unit away (3000u = -36)
const BOT_CP_CROWD_PENALTY		= 20.0		// per teammate already going there (or standing on it)
const BOT_CP_STICK_BONUS		= 25.0		// the point we're already going to
const BOT_CP_BIAS_MAX			= 20.0		// per-life taste for each point, so the team doesn't move as one
const BOT_CP_LEASH_DIST			= 900.0		// this close to its point a bot stays on it: no chasing, roaming or vantage holds
const BOT_CP_TITAN_EXIT_DIST	= 700.0		// a titan this close to a point it has to take gets out and takes it on foot...
const BOT_CP_FOOT_DIST			= 1600.0	// ...and the pilot stays out while within this of it
const BOT_FOOT_MAX_TIME			= 75.0		// on foot for a task this long without finishing: back in the titan...
const BOT_FOOT_BLOCK_TIME		= 60.0		// ...and no new try for this long
const BOT_FOOT_ENEMY_DIST		= 1400.0	// a titan doesn't get out with an enemy in sight this close
const BOT_CP_LEASH_PULL			= 0.8		// fighting off the point this close to it: pulled back onto it
const BOT_CP_HOLD_RADIUS		= 200.0		// on the point: move between spots this far around it...
const BOT_CP_SPOT_TIME_MIN		= 2.0		// ...a new one this often (a still target is an easy one)
const BOT_CP_SPOT_TIME_MAX		= 4.5
const BOT_CP_SPOT_REACHED		= 40.0
const BOT_CP_INSIDE_MAX			= 24		// positions seen inside each point's trigger, remembered for spots
const BOT_CP_INSIDE_SPACING		= 64.0

// AI node graph hulls. The titan hull index still has to be confirmed against the .ain link data;
// until then titans path on the human graph and rely on stuck detection.
const BOT_HULL_PILOT			= 0
const BOT_HULL_TITAN			= 0
// NPC traverse links a pilot path may still use (see NavFindPathPilot): climbing at most this
// high (jump + double jump + mantle) and crossing at most this far. Going down is always fine.
const BOT_PILOT_MAX_RISE		= 120.0
const BOT_PILOT_MAX_GAP			= 450.0

// usercmd button bits. Movement/jump/sprint are confirmed by R1Delta's vehicle input fallback;
// the rest follow the Source layout.
const BOT_IN_ATTACK				= 0x1
const BOT_IN_ADS				= 0x80000
const BOT_IN_JUMP				= 0x2
const BOT_IN_DUCK				= 0x4
const BOT_IN_RELOAD				= 0x2000
const BOT_IN_SPEED				= 0x20000
// Offhand slots, from server.dll's own Bot_Think: bot_force_offhand 1..4 sets bits 23..26.
// Slot 0 is ordnance (grenades / titan rockets), slot 1 the tactical ability.
const BOT_IN_OFFHAND_ORDNANCE	= 0x800000
const BOT_IN_OFFHAND_TACTICAL	= 0x1000000
// Titan dash: its own button (+dodge, bit 29), tapped with a move direction. Not sprint: in a titan
// the dash keys are bound to +dodge on the client (cl_player.nut SetAbilityBinding), and server.dll's
// jump/dodge movement code starts a dash on a fresh press of 0x20000000 (IN_SPEED does nothing there).
const BOT_IN_DODGE				= 0x20000000
// Titan core: +offhand3, bit 25 (client.dll has +offhand1..4 for bits 23..26, no +offhand0: 0x4000000
// was +offhand4 and did nothing). In a titan the client binds ability 1 (V, "+ability 1" in
// config_default_pc.cfg) to +offhand3 (cl_player.nut SetAbilityBinding).
const BOT_IN_OFFHAND_CORE		= 0x2000000
const BOT_TITAN_CORE_RETRY		= 1.0	// a press that didn't start the core: try again after this
const BOT_TITAN_CORE_MAX_FAILS	= 3		// presses in a row that started nothing: give up for this life (logged)
const BOT_TITAN_CORE_LOW_HEALTH	= 0.5	// below this, the core goes off against anything in sight
const BOT_TITAN_CORE_DASH_SCALE	= 0.3	// dash cooldown while the core runs (Dash Core: endless dashes)

// Melee goes through the same script callback code calls on +melee (CodeCallback_OnMeleePressed).
const BOT_PILOT_MELEE_RANGE		= 90.0	// kick range is 75, more with momentum
const BOT_PILOT_KICK_REACH		= 115.0	// a kick under way lands on its target up to here (see BotKickLands)
const BOT_KICK_EXECUTION_TIME	= 4.0	// an execution should be over by then
const BOT_TITAN_MELEE_RANGE		= 280.0	// TITAN_AIMASSIST_MELEE_ATTACK_RANGE is 300
const BOT_PILOT_MELEE_RUSH_DIST	= 250.0	// inside this, stop strafing and close in for the kick
const BOT_TITAN_MELEE_RUSH_DIST	= 450.0
const BOT_TITAN_LONG_RANGE_MIN	= 650.0	// a titan gun whose range band starts this far out is long-range (40mm, railgun, charge cannon)
// Arc Cannon / Railgun charged shots at enemy titans (UpdateTitanChargeFiring)
const BOT_TITAN_CHARGE_MIN_GOAL	= 0.5		// a shot is charged at least this far (elite titans: always full)
const BOT_TITAN_CHARGE_MAX_HOLD	= 6.0		// give a charge up after this long (railgun full charge is 3 s, arc cannon 3.7)
const BOT_TITAN_CHARGE_PAUSE	= 0.2		// between two charged shots
const BOT_TITAN_ARC_CLOSE_DIST	= 280.0		// an enemy titan closer than this: rapid arc cannon shots (its range band is 300-550)
const BOT_TITAN_RAIL_CLOSE_DIST	= 675.0		// ...and for the railgun (UpdateAds drops the sights inside BOT_TITAN_MELEE_RUSH_DIST * 1.5)
const BOT_TITAN_MARKSMAN_WOBBLE	= 0.3	// ...and with one, an elite titan's own movement shakes its aim this much as usual
const BOT_MELEE_COOLDOWN		= 1.2
const BOT_MELEE_HIT_DELAY		= 0.15	// into the swing before the hit is checked (see BotMeleeFollowUp)
const BOT_MELEE_SWING_TIME		= 0.6	// window in which a swing can still connect
const BOT_MELEE_MAX_MISSES		= 2		// swings in a row that didn't connect before giving up on melee...
const BOT_MELEE_BLOCK_MIN		= 5.0	// ...for this long, fighting with the gun instead
const BOT_MELEE_BLOCK_MAX		= 8.0
// Gun Game (see UpdateMeleeRush): nothing to shoot with, or a launcher in hand against a pilot
const BOT_GUNLESS_RUSH_DIST		= 1200.0	// no ammo at all (the knife level): run in for the kick from this far
const BOT_LAUNCHER_RUSH_DIST	= 450.0		// a launcher has one slow rocket: kick from closer in than that
const BOT_LAUNCHER_MIN_DIST		= 220.0		// no shot at a pilot closer than this...
const BOT_LAUNCHER_BLAST_MARGIN	= 50.0		// ...or than the blast radius of the weapon in hand plus this (the amped Archer's is 400)...
const BOT_LAUNCHER_HEIGHT_SCALE	= 0.8		// ...this much of it at one too far above or below to run in and kick
const BOT_LAUNCHER_RUSH_MARGIN	= 150.0		// the run for the kick starts this far outside of that distance
const BOT_MGL_CLASS				= "mp_weapon_mgl"	// Grenade Launcher: its blast reaches 250
const BOT_RUSH_MELEE_BLOCK		= 0.6		// after missed swings, instead of BOT_MELEE_BLOCK_MIN / _MAX
const BOT_GUNLESS_KNIFE_MIN		= 1.0		// between knife throws with nothing else to use
const BOT_GUNLESS_KNIFE_MAX		= 2.0
const BOT_MELEE_LOG_INTERVAL	= 10.0		// Gun Game: a melee the game refuses is logged this often per bot
const BOT_MELEE_TITAN_CLEARANCE	= 220.0	// on foot: no kick with an enemy titan this close (the kick cone would land on it)
const BOT_RUSH_TITAN_CLEARANCE	= 400.0	// ...and no rushing in at a pilot when we or it are this close to one
// Suicide spectres (Frontier Overhaul and stock): a kick sets them off (they blow up on damage) and they
// run at us to blow up anyway. Never meleed; shot from range, backing off from them.
const BOT_SUICIDE_MELEE_CLEARANCE	= 260	// (int: GetNPCArrayEx radius) no kick/punch with one this close (the melee cone picks whatever is in front)
const BOT_SUICIDE_KEEP_DIST			= 650.0	// on foot, keep at least this far from one (blast radius 400)
const BOT_SUICIDE_KEEP_DIST_TITAN	= 700.0	// from a titan (1500 titan damage per blast in Frontier Overhaul)
const BOT_SUICIDE_THREAT_DIST		= 1100.0	// inside this, one is the first thing to shoot...
const BOT_SUICIDE_TARGET_BIAS		= 0.3		// ...its score scaled by this (lower = picked first)
const BOT_TITAN_DASH_COOLDOWN_MIN	= 1.6
const BOT_TITAN_RIDER_DASH_BLOCK	= 1.5		// no titan dash this long after an enemy rider got off (the hull throws a pilot still against it)
const BOT_TITAN_DASH_COOLDOWN_MAX	= 3.2
const BOT_TITAN_DASH_TRAVEL_CHANCE	= 35	// % per try: dash on the way somewhere (no fight), road clear ahead
const BOT_TITAN_DASH_TRAVEL_RETRY	= 1.5	// a failed travel roll waits this long before the next one
const BOT_TITAN_DASH_CLEAR_DIST		= 450.0	// room needed ahead for a travel dash

// Rodeo interception: an enemy pilot closing in on a titan bot (or already right next to it)
// becomes its target over anything else, the titan turns on it faster than usual and punches it
// out of the air before it reaches the hatch; one coming from behind gets dashed away from.
const BOT_SWAT_DIST				= 500.0	// enemy pilots this close are checked...
const BOT_SWAT_CLOSE_DIST		= 260.0	// ...always a threat this close...
const BOT_SWAT_APPROACH_SPEED	= 150.0	// ...otherwise only when closing in at least this fast
const BOT_SWAT_TURN_BONUS		= 1.8	// faster turning while swatting
const BOT_SWAT_MELEE_RANGE		= 300.0
const BOT_SWAT_MELEE_ANGLE		= 40.0
const BOT_SWAT_COOLDOWN			= 0.8
const BOT_SWAT_DODGE_ANGLE		= 110.0	// pilot this far off our facing and close: dash instead
const BOT_SWAT_DODGE_DIST		= 350.0

// Titan fights: titans close in and brawl instead of trading shots from max range.
// Titan health doesn't regenerate, so they never retreat just for being hurt (they eject instead).
const BOT_TITAN_RANGE_MIN		= 350.0	// each bot's preferred titan-fight range is rolled in here (weapons without a band)
const BOT_TITAN_RANGE_MAX		= 750.0
const BOT_TITAN_ENGAGE_MARGIN	= 500.0	// a titan starts fighting this far beyond its preferred range

// Vortex shield (see UpdateTitanVortex): put up against an enemy titan shooting at us, held to
// catch a volley, let go to throw it back.
const BOT_VORTEX_MAX_DIST		= 2500.0
const BOT_VORTEX_PROJECTILE_RADIUS	= 900	// int, for GetProjectileArrayEx: enemy rockets / grenades this close
const BOT_VORTEX_MAX_START_CHARGE	= 0.4	// only put it up with at least this much of its time left (charge used)
const BOT_VORTEX_RELEASE_CHARGE	= 0.9	// let go before the game forces it at 1.0
const BOT_VORTEX_HOLD_MIN		= 1.0
const BOT_VORTEX_HOLD_MAX		= 2.2
const BOT_VORTEX_MIN_HOLD		= 0.5	// target gone: still hold this long before letting go
const BOT_VORTEX_COOLDOWN_MIN	= 1.5	// after a throw, before putting it up again
const BOT_VORTEX_COOLDOWN_MAX	= 3.0
const BOT_TITAN_PRESS_HEALTH	= 0.6	// target this hurt (or weaker than us): go in for the punch
const BOT_TITAN_TARGET_BIAS		= 0.5	// in a titan, enemy titans are picked over anything at up to 2x the distance
const BOT_TITAN_SMALL_TARGET_BIAS	= 1.6	// ...and grunts/spectres only when nothing better is in sight
const BOT_TITAN_SPACING_DIST	= 350.0	// friendly titans closer than this push apart instead of piling up
const BOT_TITAN_DASH_IN_DIST	= 400.0	// dash forward when this much farther out than the preferred range
const BOT_TITAN_OUTNUMBER_MARGIN	= 2		// titans only back off when facing this many more enemy titans than friendly ones
const BOT_TITAN_OUTNUMBER_RADIUS	= 1500
const BOT_TITAN_ORBIT_MIN		= 2.5	// a titan circles its target one way for this long...
const BOT_TITAN_ORBIT_MAX		= 5.0	// ...before (maybe) switching
const BOT_TITAN_COMBAT_SPACING_DIST	= 650.0	// in a fight, friendly titans closer than this push apart
const BOT_TITAN_BUNCHED_DIST	= 700.0	// a friendly titan this close in a fight = bunched up...
const BOT_TITAN_REPOSITION_CHANCE	= 60	// ...and this often one of them breaks off to a new angle
const BOT_TITAN_ELEVATED_TARGET_DIST	= 900.0	// back off this far from a pilot up on a roof to get an angle
const BOT_MELEE_MAX_HEIGHT_DIFF	= 120.0	// never charge in for melee at something this far above or below
// Enemies up on roofs and ledges (see GetVisibleTargetPoint, GetPilotCombatMove).
const BOT_SIGHT_HEAD_TRACES		= 2			// per think, head checks on enemies whose center is hidden (the current target doesn't count)
const BOT_SIGHT_HEAD_SCALE		= 1.75		// non-players: the head point is this far up the origin-to-center line
const BOT_SIGHT_TRACE_SLACK		= 12.0		// a sight trace stopped at most this short of the point still counts as clear (see IsSightTraceClear)
// Cloaked enemies (see CanSpotCloaked): only made out up close, like a player would.
const BOT_CLOAK_SPOT_DIST		= 500.0		// on foot, a cloaked enemy is seen within this...
const BOT_CLOAK_SPOT_DIST_TITAN	= 350.0		// ...from a titan cockpit, within this
const BOT_CLOAK_MOVING_SPEED	= 250.0		// moving faster than this (sprint, wallrun) the shimmer shows more...
const BOT_CLOAK_MOVING_SCALE	= 1.6		// ...and it's seen this much farther
const BOT_CLOAK_ATTACKER_SCALE	= 2.5		// one that just shot us (BOT_CLOAK_ATTACKER_TIME) gives itself away this much farther
const BOT_CLOAK_ATTACKER_TIME	= 1.0
const BOT_CLOAK_SWAT_DIST		= 200.0		// a titan only swats at a cloaked pilot this close (see FindRodeoThreat)
// Electric smoke (titan tactical): blocks a bot's sight like it blocks a player's. Clouds are noted when one
// goes off (ElectricSmokescreen wrapper) or when a bot takes smoke damage. See IsSmokeBetween.
// Frontier Defense (coop): the bots are the players' squad against the AI waves (see GetDefenseGoal).
const BOT_FD_PICK_INTERVAL		= 1.0		// how often the threat to go after is picked again
const BOT_FD_HARVESTER_WEIGHT	= 0.5		// threat score: its distance to us + this x its distance to the harvester (go meet them)
const BOT_FD_CLAIM_PENALTY		= 0.4		// each teammate bot already on a threat makes it look this much farther
const BOT_FD_TITAN_ON_FOOT		= 1.6		// on foot without an anti-titan weapon, titans look this much farther
// Team coordination (UpdateDefenseCoordination): squads sent after the priority targets.
const BOT_FD_ASSIGN_INTERVAL	= 0.75
// From this wave on (harder waves: titans reach the harvester), defenders are kept on what attacks it.
// Waves before it play as before (a version that stayed near the harvester early lost wave 1).
const BOT_FD_DEFEND_FROM_WAVE	= 4
const BOT_FD_DEFEND_RADIUS		= 1500.0	// enemies this close to the harvester are attacking it...
const BOT_FD_DEFEND_PER_ENEMY	= 3			// ...one defender, a second once there are this many
const BOT_FD_DEFEND_MAX			= 2
const BOT_FD_ATTACKED_TIME		= 4.0		// the harvester losing shield/health counts as under attack this long
const BOT_FD_MORTAR_SQUAD		= 2			// bots sent after each mortar titan (they shell the harvester from far out)
const BOT_FD_NUKE_SQUAD			= 2			// ...after each nuke titan
const BOT_FD_NUKE_URGENT_SQUAD	= 3			// ...after one this close to the harvester
const BOT_FD_NUKE_URGENT_DIST	= 2500.0
const BOT_FD_SQUAD_TITAN_COST	= 0.6		// squad pick cost (distance x): a bot in a titan...
const BOT_FD_SQUAD_AT_COST		= 1.0		// ...a pilot with an anti-titan weapon...
const BOT_FD_SQUAD_NO_AT_COST	= 2.5		// ...a pilot without one
const BOT_FD_ASSIGNED_BIAS		= 0.5		// target score of the bot's assigned threat (lower = picked first)
const BOT_FD_PRIORITY_BIAS		= 0.7		// ...of any mortar / nuke titan
const BOT_FD_NUKE_KEEP_DIST		= 900.0		// a nuke titan is fought from at least this far (never punched or ridden)
const BOT_FD_NUKE_DOOMED_TIME	= 4.0		// a doomed nuke titan counts as a nuke about to go off this long (file.nukes)
// Patrols between waves / with nothing to fight: along the waves' routes, out from the harvester.
const BOT_FD_PATROL_FRAC_MIN	= 0.25		// where on a route (0 = where the waves come in, 1 = the harvester)...
const BOT_FD_PATROL_FRAC_MAX	= 0.75
const BOT_FD_PATROL_TIME		= 25.0		// a patrol spot not reached in this long is given up
const BOT_FD_PATROL_HOLD_MIN	= 2.0		// at a spot: look around this long, then the next one
const BOT_FD_PATROL_HOLD_MAX	= 5.0
const BOT_FD_GUARD_MIN			= 600.0		// (no routes on the map: a ring around the harvester)
const BOT_FD_GUARD_MAX			= 1600.0
const BOT_FD_TURRET_DIST		= 1100.0	// sentry turrets go up within this of the harvester...
const BOT_FD_TURRET_MIN_DIST	= 250.0		// ...and at least this far from it
const BOT_FD_TURRET_CANDIDATES	= 30		// spots looked at per pick (nav nodes around the harvester)
const BOT_FD_TURRET_VIEW_DIST	= 2000.0	// openness: how far it sees around (12 directions)
const BOT_FD_TURRET_ROUTE_DIST	= 3500.0	// route points farther than this don't count as covered
const BOT_FD_TURRET_GIVE_UP		= 30.0		// a spot not reached in this long is dropped for another
const BOT_FD_TURRET_REACHED		= 90.0
const BOT_FD_TURRET_SPACING		= 300		// (int: GetNPCArrayEx radius) and not next to another one
const BOT_SMOKE_CLOUD_RADIUS	= 430.0		// sideways reach of the cloud from where it went off (damage radius 350 + the puffs)
const BOT_SMOKE_CLOUD_HEIGHT	= 300.0		// it rises this high above that point...
const BOT_SMOKE_CLOUD_BELOW		= 60.0		// ...and sinks this low
const BOT_SMOKE_CLOUD_LIFETIME	= 7.0		// ELECTRIC_SMOKESCREEN_FX_LIFETIME_TITAN, when the call doesn't say
const BOT_SMOKE_CLOUD_FADE		= 0.8		// the last bit of its life it's thin enough to see through
const BOT_SMOKE_SEE_CLOSE		= 110.0		// a shape this close is made out even in the smoke
// Above normal lethality a target the bot was already on is still tracked through the smoke for a short
// while (shooting at where it should be, badly). Normal and below never do.
const BOT_SMOKE_TRACK_TIME_HIGH	= 1.2		// lethality 2 (high)...
const BOT_SMOKE_TRACK_TIME_MAX	= 2.0		// ...and 3 (very high)
const BOT_SMOKE_AIM_ERROR_HIGH	= 4.0		// aim error while doing that (x the normal one)
const BOT_SMOKE_AIM_ERROR_MAX	= 3.0
const BOT_ELEVATED_TARGET_HEIGHT	= 120.0	// on foot, a target this far above us is "up there"...
const BOT_ELEVATED_STANDOFF_SCALE	= 1.2	// ...and is fought from at least this times its height away (flat), for an angle past the roof edge...
const BOT_ELEVATED_STANDOFF_MAX	= 900.0		// ...up to this far
// Titans stuck on stairs, steps and narrow passages (see TitanStuckResponse).
const BOT_TITAN_STUCK_RESET_TIME	= 6.0	// stuck again within this escalates (step out, skip / reposition, detour)
const BOT_TITAN_UNSTICK_TIME	= 1.0		// step out (with a dash) this long
const BOT_TITAN_STUCK_IGNORE_DIST	= 300.0	// in a fight, blocked this close to the target = body to body with it, not stuck
const BOT_TITAN_STEP_HEIGHT		= 20.0		// hull probes start this high, so they pass over steps
const BOT_TITAN_PROBE_DIST		= 160.0		// how far each probe looks for room to step out
const BOT_TITAN_PROBE_CLEAR		= 0.85		// fraction of a probe that must be free
const BOT_TITAN_PROBE_HULL_SCALE	= 0.85	// probes use a slightly narrower hull than the titan's
const BOT_TITAN_BACKOFF_TIME	= 4.0		// stuck in a fight: hold range (no charging in) this long
const BOT_TITAN_BAD_SPOT_TIME	= 60.0		// places titans got stuck for good are avoided this long...
const BOT_TITAN_BAD_SPOT_RADIUS	= 250.0		// ...within this radius
const BOT_TITAN_BAD_SPOT_MAX	= 24
const BOT_TITAN_DETOUR_TIME		= 10.0		// after giving up on a route: head for a detour point this long
const BOT_TITAN_NODE_REACH_Z	= 96.0		// a waypoint only counts as reached within this height (switchback stairs)
const BOT_TITAN_MAX_NODE_ELEVATION	= 200.0	// tactical points this far above the local ground are out of a titan's reach
const BOT_TITAN_MAX_RISE		= 24.0		// NPC traverse links a titan path may use (see NavFindPathPilot): barely any climb...
const BOT_TITAN_MAX_GAP			= 200.0		// ...and short gaps only
const BOT_TITAN_HULL_PROBE		= 4			// .ain hull tried first for titan paths (-1 = off); falls back to BOT_HULL_TITAN

// Titan awareness: nuclear ejections, our particle wall and our electric smoke.
// The smoke and wall numbers are estimates (their sizes live in the weapon files, not the scripts).
const BOT_NUKE_DANGER_RADIUS	= 1100.0	// a nuclear ejection hits titans out to ~750; room to run on top of that
const BOT_NUKE_THREAT_TIME		= 6.0		// eject (~2s) + fuse (1.3s) + blast (up to 1.7s), with a margin
const BOT_SHIELD_WALL_SCAN_INTERVAL	= 0.5
const BOT_SHIELD_WALL_COVER_DIST	= 160.0	// stand this far behind our particle wall, seen from the target...
const BOT_SHIELD_WALL_STRAFE	= 110.0		// ...side-stepping at most this far along it
const BOT_SHIELD_WALL_MAX_DIST	= 900.0		// a wall farther away than this isn't worth walking back to
const BOT_SMOKE_DURATION		= 6.0		// how long the electric smoke keeps cooking a rider
const BOT_SMOKE_STAY_RADIUS		= 120.0		// with a rider on, stay this close to where the smoke went off

function main()
{
	RegisterSignal( "BotStopThink" )
	Globalize( GetBotSkill )	// the bot manager's captains (GetBotCaptainLossCount)

	// Bot lethality levels: 0 = low, 1 = normal, 2 = high, 3 = very high.
	// Level 1 must keep every value neutral (bots behave exactly as without the setting).
	// pilot/titan aim keys: reaction (s), aim error (deg), turn speed (deg per think), burst (s), burst pause (s),
	// leadMin (floor on the per-life lead roll, 0.3..1.2), triggerAngleMax (cap on the per-life trigger roll, 4..14).
	// brain.skill points at one of the two sub-tables, picked every tick (see BotThinkTick).
	// Players asked for deadlier bots: the aim keys of levels 0-3 are about 15% sharper than before
	// (reaction, aimError and pause x0.85; turnSpeed and burst x1.15). Captains are unchanged.
	file.skill <- [
		{
			level = 0
			pilot = {
				reaction = 0.75, aimError = 7.5, turnSpeed = 29.0, burst = 0.45, pause = 0.5, leadMin = 0.0, triggerAngleMax = 14.0
				hopIntervalScale = 1.8		// longer gaps between combat hops
				doubleJumpChance = 20		// percent, see BOT_COMBAT_DOUBLE_JUMP_CHANCE
				wallrunScale = 0.4			// "long" wallrun chance only
				allowHighRoute = false		// no rooftop route style
				roofLoveScale = 0.35
				roofLoveAdd = 0.0
				roofSpotChanceScale = 0.3
				roofHoldChanceAdd = 0
				roofHoldTimeScale = 1.0
				centerBias = 0.6			// explore goals pulled toward the middle of the map
				flankerWeight = 15
				flankChanceScale = 0.5
				grenadeCooldownScale = 1.0
				grenadePilotChance = 55		// see BOT_ORDNANCE_PILOT_CHANCE
				grenadeCoverChance = 70		// see BOT_ORDNANCE_COVER_CHANCE
				grenadeLead = 0.0			// seconds of target velocity to lead a grenade by
				airControl = 0.5			// 0..1: how hard the move input steers a jump on the way (see GetAirSteerInput)
				airSteerError = 25.0		// degrees off the landing that steering can be
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
			titan = {
				reaction = 0.65, aimError = 6.0, turnSpeed = 37.0, burst = 0.6, pause = 0.45, leadMin = 0.0, triggerAngleMax = 14.0
				dashCooldownScale = 1.6
				dodgeOdds = 8
				dodgeOddsHurt = 3
				ordnancePilotChance = 20	// see BOT_TITAN_ORDNANCE_PILOT_CHANCE
				ordnanceDelayScale = 2.5
				tacticalHealth = 0.5
				vortexCooldownScale = 1.5
				rodeoReactionScale = 1.5
				rangeJitter = 0.3			// fraction of the preferred range rolled off per pick
				dashTravelChance = BOT_TITAN_DASH_TRAVEL_CHANCE	// % per try, see UpdateTitanDash
				dashInDist = BOT_TITAN_DASH_IN_DIST
				outnumberMargin = BOT_TITAN_OUTNUMBER_MARGIN	// back off only when this many titans down
				coreDelay = 3.0	// seconds the core sits ready before it is used
				meleeOnlyBelow = 0.0	// > 0: hand to hand with an enemy titan only below this health
				longRangeAimScale = 1.0	// aim error scale with a long-range titan gun (see IsLongRangeTitanWeapon)
				pressHealth = BOT_TITAN_PRESS_HEALTH	// go in for the punch below this target health
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
		},
		{
			level = 1
			pilot = {
				reaction = 0.5, aimError = 4.25, turnSpeed = 46.0, burst = 0.7, pause = 0.35, leadMin = 0.0, triggerAngleMax = 14.0
				hopIntervalScale = 1.0
				doubleJumpChance = BOT_COMBAT_DOUBLE_JUMP_CHANCE
				wallrunScale = 1.0
				allowHighRoute = true
				roofLoveScale = 1.0
				roofLoveAdd = 0.0
				roofSpotChanceScale = 1.0
				roofHoldChanceAdd = 0
				roofHoldTimeScale = 1.0
				centerBias = 0.0
				flankerWeight = 35
				flankChanceScale = 1.0
				grenadeCooldownScale = 1.0
				grenadePilotChance = BOT_ORDNANCE_PILOT_CHANCE
				grenadeCoverChance = BOT_ORDNANCE_COVER_CHANCE
				grenadeLead = 0.0
				airControl = 1.0			// 0..1: how hard the move input steers a jump on the way (see GetAirSteerInput)
				airSteerError = 10.0		// degrees off the landing that steering can be
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
			titan = {
				reaction = 0.5, aimError = 4.25, turnSpeed = 46.0, burst = 0.7, pause = 0.35, leadMin = 0.0, triggerAngleMax = 14.0
				dashCooldownScale = 1.0
				dodgeOdds = 5
				dodgeOddsHurt = 2
				ordnancePilotChance = BOT_TITAN_ORDNANCE_PILOT_CHANCE
				ordnanceDelayScale = 1.0
				tacticalHealth = 0.75
				vortexCooldownScale = 1.0
				rodeoReactionScale = 1.0
				rangeJitter = 0.0
				dashTravelChance = BOT_TITAN_DASH_TRAVEL_CHANCE	// % per try, see UpdateTitanDash
				dashInDist = BOT_TITAN_DASH_IN_DIST
				outnumberMargin = BOT_TITAN_OUTNUMBER_MARGIN	// back off only when this many titans down
				coreDelay = 1.0	// seconds the core sits ready before it is used
				meleeOnlyBelow = 0.0	// > 0: hand to hand with an enemy titan only below this health
				longRangeAimScale = 1.0	// aim error scale with a long-range titan gun (see IsLongRangeTitanWeapon)
				pressHealth = BOT_TITAN_PRESS_HEALTH	// go in for the punch below this target health
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
		},
		{
			level = 2
			pilot = {
				reaction = 0.3, aimError = 2.1, turnSpeed = 69.0, burst = 1.05, pause = 0.2, leadMin = 0.6, triggerAngleMax = 11.0
				hopIntervalScale = 1.0
				doubleJumpChance = BOT_COMBAT_DOUBLE_JUMP_CHANCE
				wallrunScale = 1.0
				allowHighRoute = true
				roofLoveScale = 1.0
				roofLoveAdd = 0.0
				roofSpotChanceScale = 1.0
				roofHoldChanceAdd = 0
				roofHoldTimeScale = 1.0
				centerBias = 0.0
				flankerWeight = 35
				flankChanceScale = 1.0
				grenadeCooldownScale = 1.0
				grenadePilotChance = BOT_ORDNANCE_PILOT_CHANCE
				grenadeCoverChance = BOT_ORDNANCE_COVER_CHANCE
				grenadeLead = 0.0
				airControl = 1.0			// 0..1: how hard the move input steers a jump on the way (see GetAirSteerInput)
				airSteerError = 5.0		// degrees off the landing that steering can be
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
			// titans on high play exactly like normal
			titan = {
				reaction = 0.5, aimError = 4.25, turnSpeed = 46.0, burst = 0.7, pause = 0.35, leadMin = 0.0, triggerAngleMax = 14.0
				dashCooldownScale = 1.0
				dodgeOdds = 5
				dodgeOddsHurt = 2
				ordnancePilotChance = BOT_TITAN_ORDNANCE_PILOT_CHANCE
				ordnanceDelayScale = 1.0
				tacticalHealth = 0.75
				vortexCooldownScale = 1.0
				rodeoReactionScale = 1.0
				rangeJitter = 0.0
				dashTravelChance = BOT_TITAN_DASH_TRAVEL_CHANCE	// % per try, see UpdateTitanDash
				dashInDist = BOT_TITAN_DASH_IN_DIST
				outnumberMargin = BOT_TITAN_OUTNUMBER_MARGIN	// back off only when this many titans down
				coreDelay = 1.0	// seconds the core sits ready before it is used
				meleeOnlyBelow = 0.0	// > 0: hand to hand with an enemy titan only below this health
				longRangeAimScale = 1.0	// aim error scale with a long-range titan gun (see IsLongRangeTitanWeapon)
				pressHealth = BOT_TITAN_PRESS_HEALTH	// go in for the punch below this target health
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
		},
		{
			level = 3
			pilot = {
				reaction = 0.17, aimError = 0.85, turnSpeed = 100.0, burst = 1.35, pause = 0.13, leadMin = 0.85, triggerAngleMax = 7.0
				hopIntervalScale = 1.0
				doubleJumpChance = BOT_COMBAT_DOUBLE_JUMP_CHANCE
				wallrunScale = 1.0
				allowHighRoute = true
				roofLoveScale = 1.0
				roofLoveAdd = 0.35			// lurk on rooftops
				roofSpotChanceScale = 1.3
				roofHoldChanceAdd = 30
				roofHoldTimeScale = 1.6
				centerBias = 0.0
				flankerWeight = 35
				flankChanceScale = 1.0
				grenadeCooldownScale = 0.6
				grenadePilotChance = 80
				grenadeCoverChance = 90
				grenadeLead = 0.5
				airControl = 1.0			// 0..1: how hard the move input steers a jump on the way (see GetAirSteerInput)
				airSteerError = 2.0		// degrees off the landing that steering can be
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
			titan = {
				reaction = 0.17, aimError = 0.85, turnSpeed = 100.0, burst = 1.35, pause = 0.13, leadMin = 0.9, triggerAngleMax = 6.0
				dashCooldownScale = 0.6
				dodgeOdds = 3
				dodgeOddsHurt = 1
				ordnancePilotChance = 75
				ordnanceDelayScale = 0.5
				tacticalHealth = 0.9
				vortexCooldownScale = 0.7
				rodeoReactionScale = 0.6
				rangeJitter = 0.0
				dashTravelChance = BOT_TITAN_DASH_TRAVEL_CHANCE	// % per try, see UpdateTitanDash
				dashInDist = BOT_TITAN_DASH_IN_DIST
				outnumberMargin = BOT_TITAN_OUTNUMBER_MARGIN	// back off only when this many titans down
				coreDelay = 0.3	// seconds the core sits ready before it is used
				meleeOnlyBelow = 0.0	// > 0: hand to hand with an enemy titan only below this health
				longRangeAimScale = 1.0	// aim error scale with a long-range titan gun (see IsLongRangeTitanWeapon)
				pressHealth = BOT_TITAN_PRESS_HEALTH	// go in for the punch below this target health
				humanTargetBias = 1.0	// target score scale for human players (lower = picked first)
			}
		},
		// Elite: captains only (Frontier Overhaul, see _pilotbots_botmanager.nut), never a lobby setting.
		{
			level = BOT_CAPTAIN_LETHALITY
			pilot = {
				reaction = 0.12, aimError = 0.5, turnSpeed = 110.0, burst = 1.5, pause = 0.1, leadMin = 1.0, triggerAngleMax = 5.0
				hopIntervalScale = 0.8
				doubleJumpChance = 85
				wallrunScale = 1.4
				allowHighRoute = true
				roofLoveScale = 1.0
				roofLoveAdd = 0.2
				roofSpotChanceScale = 1.3
				roofHoldChanceAdd = 15
				roofHoldTimeScale = 1.2
				centerBias = 0.0
				flankerWeight = 45
				flankChanceScale = 1.3
				grenadeCooldownScale = 0.5
				grenadePilotChance = 85
				grenadeCoverChance = 90
				grenadeLead = 0.6
				airControl = 1.0			// 0..1: how hard the move input steers a jump on the way (see GetAirSteerInput)
				airSteerError = 1.5		// degrees off the landing that steering can be
				humanTargetBias = 0.7	// target score scale for human players (lower = picked first)
			}
			titan = {
				reaction = 0.1, aimError = 0.35, turnSpeed = 130.0, burst = 1.8, pause = 0.08, leadMin = 1.1, triggerAngleMax = 4.0
				dashCooldownScale = 0.35
				dodgeOdds = 2
				dodgeOddsHurt = 1
				ordnancePilotChance = 90
				ordnanceDelayScale = 0.25
				tacticalHealth = 0.95
				vortexCooldownScale = 0.4
				rodeoReactionScale = 0.4
				rangeJitter = 0.0
				dashTravelChance = 100
				dashInDist = 250.0
				outnumberMargin = 4	// back off only when this many titans down
				coreDelay = 0.0	// seconds the core sits ready before it is used
				meleeOnlyBelow = 0.25	// > 0: hand to hand with an enemy titan only below this health
				longRangeAimScale = 0.4	// aim error scale with a long-range titan gun (see IsLongRangeTitanWeapon)
				pressHealth = 0.25	// go in for the punch below this target health
				humanTargetBias = 0.55	// target score scale for human players (lower = picked first)
			}
		},
	]

	// What the bots notice (see UpdateAwareness). One row per lethality level, 0..3, and 4 for captains (elite).
	// fov: half-angle (deg) of the cone around the view where an enemy is noticed at all; periphery: how quickly
	// the outer half of it works compared with the center; notice: seconds a full-speed (center of the view,
	// close, still) enemy takes to be noticed; hearDist: an enemy this close is noticed behind us too, at
	// hearScale of the speed. Level 3 reacts within a think, and sees almost all around: as deadly as before.
	file.perception <- [
		{ fov = 75.0,  periphery = 0.30, notice = 0.80, hearDist = 260.0, hearScale = 0.35 },
		{ fov = 90.0,  periphery = 0.40, notice = 0.40, hearDist = 320.0, hearScale = 0.45 },
		{ fov = 110.0, periphery = 0.55, notice = 0.18, hearDist = 400.0, hearScale = 0.6 },
		{ fov = 135.0, periphery = 0.80, notice = 0.08, hearDist = 500.0, hearScale = 1.0 },
		{ fov = 150.0, periphery = 0.90, notice = 0.05, hearDist = 600.0, hearScale = 1.0 },	// 4: elite (captains)
	]
	// A missing key would throw inside a think stage and silently switch that feature off: catch it here.
	foreach ( part in [ "pilot", "titan" ] )
	{
		foreach ( key, val in file.skill[ 1 ][ part ] )
		{
			foreach ( lvl in file.skill )
			{
				if ( !( key in lvl[ part ] ) )
					printt( "BotAI: lethality level", lvl.level, part, "is missing", key )
			}
		}
	}

	file.brains <- {}			// bot -> brain, for team coordination
	file.coreConfirmed <- false	// a bot's core press started a core (logged once, see UpdateTitanCore)
	file.nav <- null			// node cache for tactical points, built on first use (see GetNavCache)
	file.badClimbSpots <- []	// walls bots failed to climb this map: { pos, until }
	file.badHopSpots <- []		// roof edges a hop from failed: { pos, until }
	file.cpInside <- {}			// capture point -> positions bots stood on while touching it (see UpdateCapturePoint)
	file.wrGroundLogged <- false	// BOT_DEBUG_WALLRUN: IsOnGround on a wall reported once
	file.hasPilotNav <- "NavFindPathPilot" in getroottable()
	if ( !file.hasPilotNav )
		printt( "BotAI: NavFindPathPilot not available (older DLL), pilot paths may include NPC-only climbs" )
	InstallSmokeWatch()			// electric smoke clouds, see IsSmokeBetween
	file.fdAssign <- {}			// Frontier Defense: bot -> priority titan its squad goes after (UpdateDefenseCoordination)
	file.fdNextAssign <- 0.0
	file.fdWave <- -1
	file.fdHarvesterHp <- -1.0	// harvester shield + health at the last look (under attack when it drops)
	file.fdAttackedUntil <- 0.0
	file.sidesMode <- PilotBots_IsFFA() ? BOT_SIDES_FFA : ( PilotBots_IsMultiTeam() ? BOT_SIDES_MULTI : BOT_SIDES_TEAMS )
	// How readily bots back off when it isn't in their nature, before what they learned comes in; 0 = they don't
	// give up ground for it, hide to recover or keep off deadly spots (see DecideRetreat).
	file.retreatOdds <- IsBotSurvivalMode() ? BOT_RETREAT_ODDS_SURVIVAL : ( GameRules.GetGameMode() == COOPERATIVE ? 0.0 : BOT_RETREAT_ODDS_TEAM )
	file.recoverMax <- IsBotSurvivalMode() ? BOT_RECOVER_MAX : BOT_RECOVER_MAX_TEAM
	file.intel <- {}			// team (the bot itself with no teams, see IntelKey) -> { enemy -> { pos, time } }, see ReportIntel
	file.nextIntelPing <- {}	// team -> time of the next radar-like ping
	file.weaponRanges <- {}		// weapon class -> { near, far }
	file.clipSizes <- {}		// weapon class -> magazine size
	file.noAds <- {}			// weapon class -> true if aiming down sights breaks it (see WeaponBlocksAds)
	file.semiAuto <- {}			// weapon class -> true if it needs a fresh trigger press per shot
	file.projectileSpeeds <- {
		mp_titanweapon_40mm = 8000.0
		mp_titanweapon_rocket_launcher = 2300.0
		mp_titanweapon_dumbfire_rockets = 2500.0
		mp_titanweapon_shotgun = 2500.0
		mp_titanweapon_sniper = 10000.0
		mp_titanweapon_charge_cannon = 10000.0
	}
	// ADS button: Source's IN_ZOOM. (It used to be looked for on every map, and a search that failed left all
	// bots without sights for the match.)
	file.adsBit <- BOT_IN_ADS
	file.nukes <- []			// nuclear ejections going off soon: { pos, team, owner, until }, see BotAI_OnTitanEject
	file.titanBadSpots <- []	// places titans got stuck for good: { pos, until }, see MarkTitanBadSpot
	// Titan-sized .ain hull for titan paths, dropped for the map if it hardly ever finds one (see BuildTitanPath).
	file.titanHull <- BOT_TITAN_HULL_PROBE >= 0 ? BOT_TITAN_HULL_PROBE : null
	file.titanHullTries <- 0
	file.titanHullHits <- 0
	file.evacPrediction <- null	// where the ship will hover: { node, ramp, out }, see GetEvacPrediction
	file.evacSpots <- null		// waiting spots by the ramp, shared: { ramp, spots }, see GetEvacSpots
	file.evacRoofClimbs <- []	// climbs onto the roofs launch points are on: { pos, spots }, see GetEvacRoofClimbs
	file.evacLedges <- null		// ledges to run off for the ship and places to wait: { ramp, spots, waits }, see GetEvacLedges
	file.evacDownAt <- 0.0		// when the ship came down...
	file.evacLeft <- false		// ...and whether it has gone (for the log)
	file.evacBadLaunches <- []	// evac launch points that didn't work out (team-wide), see UpdateEvacLaunch
	file.pilotBadNodes <- []	// nodes pilots got trapped going for: { pos, until }, see MarkPilotBadNode
	file.roofSpots <- []		// { pos, base, dir, height, badUntil }, see RoofSpotScanStep
	file.roofSpotCells <- {}	// grid cell -> roof spot indices
	file.roofScanIndex <- 0
	file.roofScanNext <- 0.0
	// Pilot ordnance, per class: throw range, how much the arc is lifted per unit of distance (and at
	// most), and whether it's worth dropping behind us while running away. Satchels and mines are
	// tossed slowly, so they only reach short distances and need a much higher arc.
	file.ordnanceProfiles <- {
		mp_weapon_frag_grenade = { minDist = 250.0, maxDist = 1400.0, lift = 0.008, liftMax = 12.0, drop = false }
		mp_weapon_grenade_emp = { minDist = 200.0, maxDist = 1500.0, lift = 0.008, liftMax = 12.0, drop = false }
		mp_weapon_satchel = { minDist = 150.0, maxDist = 500.0, lift = 0.04, liftMax = 30.0, drop = true }
		mp_weapon_proximity_mine = { minDist = 100.0, maxDist = 450.0, lift = 0.04, liftMax = 30.0, drop = true }
		// Frontier Overhaul's throwing knife: thrown flat and fast, aimed straight at the body, close up only.
		mp_weapon_throwing_knife = { minDist = 0.0, maxDist = BOT_KNIFE_MAX_DIST, lift = 0.0, liftMax = 0.0, drop = false, straight = true }
	}
	file.ordnanceMissReported <- {}	// titan ordnance class -> true once a held press was seen not firing
	file.archerBroken <- false		// locked Archer presses kept firing nothing: not an anti-titan weapon this map
	file.archerReported <- {}		// Archer log lines already written (see ArcherLog)
	// Titan main weapons: the range band each one does its damage in. A titan fights from inside its
	// own weapon's band (rolled per bot within it, see UpdateTitanPreferredDist): the shotgun and the
	// arc cannon only hurt up close, the railgun / charge cannon want distance. Weapons not listed
	// use their weapon file's damage falloff distances.
	file.titanWeaponRanges <- {
		mp_titanweapon_shotgun = { min = 200.0, max = 400.0 }
		mp_titanweapon_arc_cannon = { min = 300.0, max = 550.0 }
		mp_titanweapon_triple_threat = { min = 400.0, max = 700.0 }
		mp_titanweapon_rocket_launcher = { min = 500.0, max = 850.0 }
		mp_titanweapon_xo16 = { min = 550.0, max = 1000.0 }
		mp_titanweapon_minigun = { min = 450.0, max = 900.0 }	// Frontier Overhaul's Thunderbolt
		mp_titanweapon_40mm = { min = 650.0, max = 1100.0 }
		mp_titanweapon_sniper = { min = 1200.0, max = 2000.0 }
		mp_titanweapon_charge_cannon = { min = 1100.0, max = 1800.0 }
	}

	if ( !BotManagerEnabledForMode() )
		return

	AddCallback_OnPlayerRespawned( BotAI_OnPlayerRespawned )
	AddDamageCallback( "player", BotAI_OnPlayerDamaged )
	AddCallback_OnTitanEject( BotAI_OnTitanEject )
	AddCallback_OnRodeoStarted( BotAI_OnRodeoStarted )
	AddCallback_OnPlayerKilled( BotAI_LogEvacDeath )
	if ( BOT_DEBUG_SPAWN_DEATHS )
		AddCallback_OnPlayerKilled( BotAI_DebugSpawnDeath )
	thread BotThinkWatchdog()
}

// A living managed bot without a think thread just stands there (bots filled in mid-match were seen
// doing that: the spawn callback missed them, or their thread ended). Every few seconds, any such bot
// that has been brainless for a while gets BotThink started.
function BotThinkWatchdog()
{
	local brainlessSince = {}
	while ( true )
	{
		wait BOT_WATCHDOG_INTERVAL
		if ( GetGameState() != eGameState.Playing )
		{
			brainlessSince = {}
			continue
		}
		local now = Time()
		foreach ( bot in GetPlayerArray() )
		{
			if ( !IsValid( bot ) || !bot.IsBot() || !IsManagedBot( bot ) )
				continue
			if ( !IsAlive( bot ) || bot in file.brains )
			{
				if ( bot in brainlessSince )
					delete brainlessSince[ bot ]
				continue
			}
			if ( !( bot in brainlessSince ) )
			{
				brainlessSince[ bot ] <- now
				continue
			}
			if ( now - brainlessSince[ bot ] < BOT_WATCHDOG_GRACE )
				continue
			delete brainlessSince[ bot ]
			local text = "BotAI: " + bot.GetPlayerName() + " was standing without a think thread, starting one"
			printt( text )
			if ( "PilotBots_Log" in getroottable() )
				PilotBots_Log( text )
			thread BotThink( bot )
		}
	}
}

// A bot just got on an enemy titan. The game holsters the weapon and deploys it again once the
// climb is done (PlayerBeginsRodeo); asking for the primary now means that's what comes out,
// instead of the anti-titan weapon that's useless up there.
function BotAI_OnRodeoStarted( player )
{
	if ( !IsValid( player ) || !( player in file.brains ) )
		return
	local brain = file.brains[ player ]
	brain.rideSince = Time()
	brain.rideSwitchTries = 0
	brain.rideSwitchForced = false
	brain.rideGaveUp = false
	local active = player.GetActiveWeapon()
	if ( IsValid( active ) && IsAntiTitanWeapon( active ) )
		BotRequestRideWeapon( player, brain, GetBotRodeoWeapon( player ) )
}

// A titan is ejecting: if it's a nuclear ejection, remember where for a few seconds so titan
// bots can get clear of the blast (see FindNukeThreat).
function BotAI_OnTitanEject( player, soul )
{
	if ( !IsValid( soul ) )
		return
	local titan = soul.GetTitan()
	if ( !IsValid( titan ) )
		return
	local payload = IsValid( player ) ? GetNuclearPayload( player ) : NPC_GetNuclearPayload( titan )
	if ( payload <= 0 )
		return
	file.nukes.append( { pos = titan.GetOrigin(), team = titan.GetTeam(), owner = player, until = Time() + BOT_NUKE_THREAT_TIME } )
}

// A bot got hit: its team learns where the shooter is, and the bot turns and heads that way
// even if the shooter is out of sight.
function BotAI_OnPlayerDamaged( player, damageInfo )
{
	if ( !IsValid( player ) || !( player in file.brains ) )
		return
	local attacker = GetHiddenGunOwner( damageInfo.GetAttacker() )
	// Cooked by electric smoke: there is a cloud here even if its start was missed.
	if ( damageInfo.GetDamageSourceIdentifier() == eDamageSourceId.mp_titanability_smoke )
		PilotBots_NoteSmoke( player.GetOrigin(), null, true )
	if ( !IsValid( attacker ) || attacker == player || !BotIsEnemy( player, attacker ) )
		return
	if ( !attacker.IsPlayer() && !attacker.IsNPC() && !IsFOAirTarget( attacker ) )
		return

	ReportIntel( IntelKey( player ), attacker, attacker.GetOrigin() )
	local brain = file.brains[ player ]
	brain.alertPos = attacker.GetOrigin()
	brain.alertUntil = Time() + BOT_ALERT_TIME
	// Whoever is shooting us is the one to shoot back at (see UpdateTarget).
	brain.lastAttacker = attacker
	brain.lastAttackerTime = Time()
}

function BotAI_OnPlayerRespawned( player )
{
	// Spawn-death diagnostic: where this life started, and a fresh per-tick log for it.
	if ( BOT_DEBUG_SPAWN_DEATHS )
	{
		player.s.dbgSpawnOrigin <- player.GetOrigin()
		player.s.dbgSpawnTrace <- []
	}

	if ( IsManagedBot( player ) )
		thread BotThink( player )
}

// Spawn-death diagnostic helpers: short, safe descriptions for the log lines below.
function BotAI_DbgF( value )
{
	if ( value == null )
		return "null"
	return format( "%.2f", value.tofloat() )
}

function BotAI_DbgVec( vec )
{
	if ( vec == null )
		return "null"
	return format( "(%.0f %.0f %.0f)", vec.x, vec.y, vec.z )
}

function BotAI_DbgEnt( ent )
{
	if ( ent == null )
		return "null"
	if ( !IsValid( ent ) )
		return "invalid"
	local text = ent.GetClassname() + " '" + ent.GetName() + "' #" + ent.GetEntIndex()
	if ( ent.IsPlayer() )
		text += " (" + ent.GetPlayerName() + ")"
	return text
}

// One line per think for the first BOT_SPAWN_TRACE_TIME seconds of a life (see BotAI_DebugSpawnDeath).
function BotAI_DebugSpawnTrace( bot, brain )
{
	if ( !( "dbgSpawnTrace" in bot.s ) || !( "respawnTime" in bot.s ) )
		return
	local alive = Time() - bot.s.respawnTime
	if ( alive > BOT_SPAWN_TRACE_TIME )
		return

	local line = "t=" + BotAI_DbgF( alive )
	line += " org=" + BotAI_DbgVec( bot.GetOrigin() )
	line += " vel=" + BotAI_DbgVec( bot.GetVelocity() )
	line += " ground=" + ( bot.IsOnGround() ? "1" : "0" )
	line += " hp=" + bot.GetHealth()
	line += " parent=" + BotAI_DbgEnt( bot.GetParent() )
	line += " anim=" + ( bot.Anim_IsActive() ? "1" : "0" )
	local input = brain.dbgInput
	if ( input != null )
		line += " in: fwd=" + BotAI_DbgF( input.forward ) + " side=" + BotAI_DbgF( input.side ) + " pitch=" + BotAI_DbgF( input.pitch ) + " yaw=" + BotAI_DbgF( input.yaw ) + " buttons=" + input.buttons + " pressed=" + input.pressed
	else
		line += " in: none"
	bot.s.dbgSpawnTrace.append( line )
}

// Logs any player who dies within BOT_SPAWN_DEATH_WINDOW of spawning: what killed them, where, and
// (for our bots) what they did each think since spawning. Quiet otherwise.
function BotAI_DebugSpawnDeath( player, damageInfo )
{
	try
	{
		if ( !IsValid( player ) )
			return
		local now = Time()
		local sincePrevDeath = ( "dbgLastDeathTime" in player.s ) ? now - player.s.dbgLastDeathTime : null
		player.s.dbgLastDeathTime <- now

		if ( !( "respawnTime" in player.s ) )
			return
		local alive = now - player.s.respawnTime
		if ( alive > BOT_SPAWN_DEATH_WINDOW )
			return

		local spawnOrigin = ( "dbgSpawnOrigin" in player.s ) ? player.s.dbgSpawnOrigin : null
		printt( "BotAI-DBG: SPAWN DEATH", player.GetPlayerName(), "bot =", player.IsBot(), "alive =", BotAI_DbgF( alive ),
			"sincePrevDeath =", BotAI_DbgF( sincePrevDeath ), "origin =", BotAI_DbgVec( player.GetOrigin() ),
			"spawnOrigin =", BotAI_DbgVec( spawnOrigin ), "vel =", BotAI_DbgVec( player.GetVelocity() ),
			"onGround =", player.IsOnGround(), "titan =", player.IsTitan() )
		printt( "BotAI-DBG:   dmg =", damageInfo.GetDamage(), "dmgType =", damageInfo.GetDamageType(),
			"custom =", damageInfo.GetCustomDamageType(), "sourceId =", damageInfo.GetDamageSourceIdentifier(),
			"forceKill =", damageInfo.GetForceKill(), "pos =", BotAI_DbgVec( damageInfo.GetDamagePosition() ) )
		printt( "BotAI-DBG:   attacker =", BotAI_DbgEnt( damageInfo.GetAttacker() ), "| inflictor =", BotAI_DbgEnt( damageInfo.GetInflictor() ),
			"| weapon =", BotAI_DbgEnt( damageInfo.GetWeapon() ), "| parent =", BotAI_DbgEnt( player.GetParent() ) )

		if ( "dbgSpawnTrace" in player.s )
		{
			foreach ( line in player.s.dbgSpawnTrace )
				printt( "BotAI-DBG:     " + line )
		}
	}
	catch ( e )
	{
		printt( "BotAI-DBG: BotAI_DebugSpawnDeath failed:", e )
	}
}

function GetBotSkill( bot = null )
{
	if ( bot != null && "botCaptain" in bot.s )
		return file.skill[ BOT_CAPTAIN_LETHALITY ]

	// The private match settings (bot_lethality) win over the console's delta_bot_difficulty. Not set
	// and the console left at its default: very high with Frontier Overhaul (its soldiers are too, see
	// autorun/sv_pilotbots_settings.nut), normal without.
	local skillLevel = GetCurrentPlaylistVarInt( "bot_lethality", -1 )
	if ( skillLevel < 0 )
	{
		skillLevel = GetConVarInt( "delta_bot_difficulty" )
		if ( skillLevel == BOT_DEFAULT_LETHALITY && "GetRandomPilotName" in getroottable() )
			skillLevel = BOT_FO_DEFAULT_LETHALITY
	}
	skillLevel = max( 0, min( BOT_CAPTAIN_LETHALITY - 1, skillLevel ) )
	return file.skill[ skillLevel ]
}

function BotThink( bot )
{
	bot.Signal( "BotStopThink" )
	bot.EndSignal( "BotStopThink" )
	bot.EndSignal( "OnDeath" )
	bot.EndSignal( "OnDestroy" )
	bot.EndSignal( "Disconnected" )

	OnThreadEnd(
		function() : ( bot )
		{
			if ( bot in file.brains )
				delete file.brains[ bot ]
			if ( IsValid( bot ) )
				BotClearInput( bot )
		}
	)

	local angles = bot.EyeAngles()
	local lethality = GetBotSkill( bot )
	local brain = {
		skill = lethality.pilot		// switched to lethality.titan while in a titan (see BotThinkTick)
		lethality = lethality
		pitch = 0.0
		yaw = angles.y
		path = []
		pathIndex = 0
		pathGoal = null
		nextRepathTime = 0.0
		patrolGoal = null
		patrolUntil = 0.0
		target = null
		fdThreat = null				// Frontier Defense: the enemy NPC this bot is going after (GetDefenseGoal)
		fdNextPick = 0.0
		fdGuardSpot = null			// ...or, with none around, the patrol spot it's heading to
		fdGuardUntil = 0.0
		fdPatrolRoute = null		// the wave route that spot is on (bots spread over the routes)
		fdHoldUntil = 0.0			// at the spot: looking around until then
		fdNextTurretTry = 0.0
		fdTurretSpot = null			// where this bot's sentry turret goes (PickTurretSpot)...
		fdTurretYaw = 0.0			// ...facing this way
		fdTurretUntil = 0.0
		footTask = null				// "turret" / "capture": what this bot needs to do outside its titan (see UpdateOnFootTask)
		footSince = 0.0
		footBlockUntil = 0.0
		footExitRetry = 0.0
		smokeTrackUntil = 0.0		// tracking brain.target through electric smoke until then (see UpdateTarget)
		inSmokeAim = false			// this tick's target was only "seen" through smoke: aim worse (AimAtTarget)
		targetLastSeenPos = null
		targetLastSeenTime = -999.0
		targetAcquiredTime = 0.0
		firing = false
		nextFireToggle = 0.0
		lastProgressPos = bot.GetOrigin()
		lastProgressTime = Time()
		careful = false
		carefulUntil = 0.0
		indoors = false
		nextIndoorCheck = 0.0
		roofCheckPath = null
		roofCheckIndex = -1
		waypointIndoor = false
		stuckCount = 0
		lastStuckTime = -999.0
		unstickUntil = 0.0
		trapPos = null
		trapTime = -999.0
		trapCount = 0
		unstickDir = null
		wpProgressIndex = -1
		wpProgressPath = null
		nextLosCheck = 0.0
		backtrackUntil = 0.0
		backtrackFor = null		// the waypoint we last stepped back for, when, and how often this life (for the log)
		backtrackTime = 0.0
		backtrackCount = 0
		wpProgressDist = 0.0
		wpProgressTime = 0.0
		prey = null
		preyUntil = 0.0
		// Personality, rolled every life so bots don't all behave (or path) the same.
		flankChance = RandomInt( 30, 81 )
		flankSide = 0.0	// -1 / 1 = which side of the straight line this bot is taking to its prey
		temperament = ChooseTemperament( bot, lethality )
		routeStyle = "direct"		// set from the temperament by ApplyTemperament
		fleeMargin = 0.25			// ...as are these: retreat rules, memory, how often to reposition
		outnumberMargin = 2
		repositionChance = 50
		targetMemory = BOT_TARGET_MEMORY
		targetLastSeenVel = null
		mode = "navigate"
		action = "move"
		actionSince = 0.0
		cover = null
		nextCoverTime = 0.0
		wantReload = false
		nextBoundsCheck = 0.0
		triggerPulse = false
		sniperNearSince = 0.0		// Kraber: aim close to the shot since then (see UpdateSniperFiring)...
		aimIdealYaw = 0.0			// ...where AimAtTarget wants the aim, before its error
		aimIdealPitch = 0.0
		embarkTitan = null
		titanFight = false
		titanThreats = []
		nextTitanScan = 0.0
		flankElevation = 0.0
		holdUntil = 0.0
		holdWatch = null
		nextHoldLook = 0.0
		alertPos = null
		alertUntil = 0.0
		chaseFor = null
		chaseSeenTime = -1.0
		chasePoint = null
		repositionUntil = 0.0
		repositionPoint = null
		nextBrawlCheck = 0.0
		nextRepositionTime = 0.0
		climbUntil = 0.0
		climbDir = null
		climbTopZ = 0.0
		climbWall = null
		climbAlong = null
		climbMoveDir = null
		climbKicked = false
		climbWallrunStart = 0.0
		climbStart = 0.0
		climbStartZ = 0.0
		climbIsLedge = false	// the climb is a quick ledge mantle (see TryStartLedgeMantle), not a building
		climbJumpTime = 0.0		// first jump of the climb (0 = still running up to the wall)
		climbAltAlong = null	// wallrun climb: the other side to run along, if the first one fails...
		climbTries = 0			// ...and how many times we switched
		climbAirTarget = null	// in the air on a climb: steer for this point past the edge (see GetClimbMoveInput)...
		climbLookAt = null		// ...and look at the edge, so the automantle catches it
		climbChainLeft = 0		// alley climb: kicks over to the facing wall still allowed (see UpdateClimb)
		climbToFacing = false	// ...kicked off towards the facing wall (no double jump on the way over)
		climbKickTime = 0.0		// last kick off a wall on a climb
		climbLastJump = -999.0	// last jump pressed from the floor on a climb (no repeat press while it lifts off)
		climbRecatch = false	// kicked off our wall short of the edge: double jump back onto it (see UpdateClimb)...
		climbRecatchLeft = 0	// ...this many more times on this climb
		climbForceWallrun = false	// next climb found: run up the wall even if a jump would do (retry at a roof spot)
		roofClimbRetried = false	// the climb at this roof spot's foot already failed once
		wallKickUpUntil = 0.0	// kicked up off a wall we didn't plan towards a way on above: double jump at the top until then
		wallHangStart = 0.0		// hanging on a wall since then (0 = not hanging), see UpdateWallHang
		wallHangNextJump = 0.0
		nextLedgeCheck = 0.0
		nextWallLedgeCheck = 0.0
		nextClimbCheck = 0.0
		offGraph = false
		offGraphBlockedUntil = 0.0
		planGapDouble = false
		wallLove = RandomFloat( 0.6, 1.0 )
		roamUntil = RandomInt( 100 ) < 40 ? Time() + RandomFloat( 5.0, 15.0 ) : 0.0
		flankPoint = null
		flankFor = null
		flankUntil = 0.0
		wallrunStartTime = -999.0
		wallrunHopAfter = RandomFloat( 0.6, 1.4 )
		wasWallRunning = false
		// Planned wallrun (see UpdateWallrun): the phase, why, and how we mean to get off the wall...
		wrPhase = "none"		// "none" / "approach" / "air" / "run" / "kick"
		wrReason = null			// "up" / "gap" / "long" / "adopted" (on a wall we didn't plan)
		wrExit = null			// "goal" (kick towards the route) / "ledge" (up onto it) / "hop" (to the facing wall)
		wrInto = null			// ...flat unit vector into the wall...
		wrAlong = null			// ...and along it, the way we run
		wrWallPoint = null		// point on the face we're coming in at
		wrTarget = null			// where the run is taking us (route point / goal)
		wrMoveDir = null		// this tick's move direction (world) while the plan is on...
		wrLookDir = null		// ...and where to look
		wrKickDir = null		// direction of the kick off the wall
		wrPhaseStart = 0.0
		wrRunStart = 0.0
		wrChain = 0				// wallruns in this go
		wrPlanDouble = false	// double jump after the kick off
		wrJumped = false		// we jumped for the wall (not just bumped off the ground on the way)
		wrNextPlan = 0.0
		wrNextHopCheck = 0.0
		wrLastTick = 0.0		// last time UpdateWallrun ran (a gap = the plan is stale)
		wrBadWall = null		// wall we last missed, not tried again...
		wrBadUntil = 0.0		// ...until then
		rangeFactor = RandomFloat( BOT_RANGE_FACTOR_MIN, BOT_RANGE_FACTOR_MAX )
		fleeHealth = 0.2
		combatHold = false
		underFireUntil = 0.0
		lastHealth = bot.GetHealth()
		wantAds = false
		adsHeldBit = 0
		// Shooting habits, rolled per life: sprayers vs tappers, trigger-happy vs patient,
		// good vs bad at leading, quick vs smooth on the mouse, early reloaders vs dry reloaders.
		burstScale = RandomFloat( 0.6, 1.6 )
		pauseScale = RandomFloat( 0.7, 1.5 )
		triggerAngle = RandomFloat( 4.0, 14.0 )
		leadSkill = RandomFloat( 0.3, 1.2 )
		aimSmooth = RandomFloat( 0.4, 0.75 )
		overshootChance = RandomInt( 40, 81 )
		suppressTime = RandomInt( 100 ) < 55 ? RandomFloat( 0.3, 1.0 ) : 0.0
		reloadAt = RandomFloat( 0.0, 0.4 )
		nextReloadCheck = 0.0
		reactionTime = 0.5
		aimErrTarget = null
		trackTarget = null			// on foot, how fast the aim point is moving across the view (see TrackTarget)
		trackTime = 0.0
		trackYaw = 0.0
		trackPitch = 0.0
		trackYawRate = 0.0
		trackPitchRate = 0.0
		aimErrYaw = 0.0
		aimErrPitch = 0.0
		titanPreferredDist = RandomFloat( BOT_TITAN_RANGE_MIN, BOT_TITAN_RANGE_MAX )
		titanRangeClass = null	// main weapon titanPreferredDist was rolled for (see UpdateTitanPreferredDist)
		upstairsGoal = null		// upper-floor node we're going up to through the building (see TryGoUpstairs)...
		upstairsUntil = 0.0		// ...until then
		nextUpstairsTime = 0.0
		nextWindowCheck = 0.0
		windowExitDir = null	// jumping out a window / off a balcony this way...
		windowExitStart = 0.0
		windowStartZ = 0.0		// height we jumped out from (still up here afterwards = it didn't work)
		windowSpot = null		// the opening we went for
		windowExitUntil = 0.0	// ...until then
		vortexHoldStart = 0.0	// vortex shield held up since...
		vortexHoldUntil = 0.0	// ...until then (0 = not held)
		nextVortexTime = 0.0
		combatWallSeen = false
		nextCombatHop = Time() + RandomFloat( 0.5, 1.5 )
		planDoubleJump = false
		titanCallAt = null
		titanHoldForEnemy = false
		titanReadySince = 0.0	// titan meter full since (see the team balance in UpdateTitanDecisions)...
		titanLead = 0			// ...titans out on our team minus theirs, last counted...
		nextTitanBalanceCheck = 0.0	// ...and when to count again
		visitedGoals = []
		fleeing = false
		fleeUntil = 0.0
		fleeFrom = null
		fleeGoal = null
		fleeDirect = false
		fleeCover = false		// fleeGoal is a spot out of the enemy's sight: wait there (see IsHidingFromFlee)
		nextFleePick = 0.0
		ejected = false
		ejectAt = null			// titan: when to eject, set when it got doomed (see UpdateTitanDecisions)
		rodeoRetreat = false	// titan: backing off a titan fight with a rider on (see UpdateRodeoDefense)
		usedDoubleJump = false
		fleeStartTime = -999.0
		nextTacticalTime = Time() + RandomFloat( 1.0, 3.0 )
		coreReadySince = null		// titan core: when it was first seen ready (see UpdateTitanCore)
		nextCoreTry = 0.0
		coreFails = 0				// presses in a row that didn't start it
		corePressTime = null		// the last press, to check it took
		nextOrdnanceTime = Time() + RandomFloat( 3.0, 8.0 )
		lobPos = null			// where a grenade on its way out of the hand is aimed...
		lobUntil = 0.0			// ...and until when the arc is held
		satchelDetonateAt = null	// an enemy walked onto our satchels: set them off at this time
		evac = null				// epilogue, our team escaping: { pos, board } (see GetEvacGoal)
		nextMeleeTime = 0.0
		meleeMisses = 0
		swatting = false
		meleeBlockedUntil = 0.0
		gunless = false			// Gun Game: no ammo in any weapon (see UpdateMeleeRush)
		meleeRushDist = 0.0		// ...and how far out to run in for the kick (0: the usual)
		nextMeleeLog = 0.0
		nextDashTime = 0.0
		usingAntiTitan = false
		nextWeaponSwitchTime = 0.0
		weaponWanted = null
		weaponSwitchTime = -999.0
		weaponCheckDone = true
		rodeoTarget = null
		rodeoGiveUpTime = 0.0
		rodeoChance = RandomInt( 10, 36 )
		nextRodeoDecisionTime = Time() + RandomFloat( 5.0, 15.0 )
		rideFireToggle = false
		rodeoStartTime = null
		nextRodeoHopTime = 0.0		// no hopping out again before this (see UpdateRodeoDefense)
		rodeoReaction = 0.0
		rideSince = 0.0			// riding an enemy titan since (0 = not riding)
		nextRideSwitchTime = 0.0	// on the titan: next time to ask for the primary again...
		rideSwitchTries = 0		// ...how many times it was asked for this ride...
		rideSwitchForced = false	// ...and whether the holster/deploy push was used
		rideGaveUp = false		// stuck on the launcher up there: jumping off (logged once per ride)
		rodeoFriendly = false	// rodeoTarget is a friendly titan we're hitching a ride on (to get away)
		nextFriendlyRideTime = 0.0
		rideLength = 0.0		// a friendly ride lasts this long
		evacRamp = null			// evac: the ramp position the launch decision was made for...
		evacGroundReach = true	// ...whether it can be boarded from the ground...
		evacFails = 0			// ...jumps that landed back on the ground...
		evacJumped = false		// ...a boarding jump is in the air
		evacViaRoof = false		// evac: climbing up by a roof spot to get to the launch point (see GetEvacLaunchStage)
		evacClimbAhead = false	// evac: the route goes up a wall right ahead (see UpdateEvacClimbAhead)
		evacHolding = false		// evac: at our spot, waiting for the ship
		evacAboard = false		// ...got on (logged)
		evacBestHead = null		// ...the closest the head came to the ramp point on this jump
		evacRunupDone = false	// ...backed off for a run-up already, for this jump
		evacLaunch = null		// launch point for a high ramp: { pos, roof, fails, reached, until }
		nextEvacLaunchSearch = 0.0
		evacRunupUntil = 0.0	// backing off for a run-up until then...
		evacRunupDir = null		// ...this way
		evacOnWall = false		// boarding: wallrunning last tick (a new wallrun gives the double jump back)...
		evacWallSince = 0.0		// ...since then...
		evacWallKicked = false	// ...and already jumped off it
		evacJumpPressed = false	// evac: a boarding jump (or wall kick) pressed this airtime
		evacForceApproachUntil = 0.0	// evac: boarding only from an approach node until then (see BotEvacBoardTick)
		roofLove = 0.3			// 0..1, how much this bot likes rooftops (set by ApplyTemperament)
		patrolElevation = 0.0	// height above the local ground of the current roaming goal
		holdRoam = false		// holding a high spot reached while roaming (no lead needed)
		ordnanceMode = null		// titan ordnance being held: "lock" / "charge" / "tap"...
		ordnanceHoldStart = 0.0
		ordnanceHoldUntil = 0.0	// ...until then (0 = not held)
		ordnanceTarget = null		// what the held / just fired ordnance is locked on (see KeepTitanOrdnanceLock)
		ordnanceLocks = 0.0			// ...with this many locks (a target's fraction)
		ordnanceFireUntil = 0.0		// ...kept until then
		ordnanceClip = -1		// ordnance clip when the press started (a drop = it fired)
		ordnanceVerifyAt = 0.0	// check that the last press fired something at this time
		ordnancePilotSkipUntil = 0.0	// titan ordnance held back from pilots until then (lost roll)
		ordnanceLockWaitSince = 0.0	// Slaved Warheads ready with a target in front of us but no lock since (0 = not waiting)
		ordnanceLockSeen = 0.0	// ...last check that found it so (the lock-on warning follows it)
		lobProfile = null		// ordnance profile of the grenade in lobPos (see GetOrdnanceProfile)
		lobDrop = false			// the grenade in lobPos is dropped at our feet while running (look down, keep facing)
		lobTarget = null		// a straight throw (the knife) follows this target instead of lobPos
		dome = null				// our Deployable Cover dome we're holding in: { pos, start, until, sphere } (see GetCoverHoldMove)
		hologramRollTarget = null	// target the open-with-a-decoy roll was made for (once per target)
		spinCooling = false		// minigun let go short of overheating, waiting for the clip to regenerate
		nextRodeoSmokeTime = 0.0
		fleeingNuke = false
		tacticalClip = -1		// titan tactical charges seen last tick (a drop = it was just used)
		smokePos = null			// where our electric smoke went off...
		smokeUntil = 0.0		// ...and until when it lasts
		shieldWall = null		// our particle wall, while it's up
		nextShieldWallScan = 0.0
		strafeDir = 1.0
		nextStrafeFlip = 0.0
		unstickDash = false		// titan stuck: dash out on the next tick (see TitanStuckResponse)
		titanBackOffUntil = 0.0	// titan stuck mid-fight: hold range instead of charging in until then
		titanDetour = null		// titan gave up on a route: go through here first...
		titanDetourUntil = 0.0	// ...until then
		atWantUntil = 0.0		// keep the anti-titan weapon out until then (see WantsAntiTitanWeapon)
		atAimingTime = -999.0	// last time the anti-titan weapon was locking / charging on a target
		riderSeenTime = -100.0	// titan: last think an enemy was riding us (see UpdateTitanDash)
		chargeStart = 0.0		// charge rifle: when the current charge started...
		chargeClip = -1			// ...and the clip then (a drop = the shot went off)
		titanCharging = false	// arc cannon / railgun: a charged shot at a titan under way (UpdateTitanChargeFiring)...
		titanChargeGoal = 1.0	// ...charged this far before it goes
		smartLocksWanted = -1	// smart pistol: locks to wait for before the next press (-1 = roll again)
		smartLockedTime = -1.0	// smart pistol: when that many locks were first there
		smartLockStart = -1.0	// smart pistol: the script lock has been building since then (-1 = not locking)...
		smartLockTarget = null	// ...on this target
		archerLockTarget = null	// Archer: the titan the sights have been on...
		archerLockStart = -1.0	// ...since then (-1 = not locking)
		archerFireClip = -1		// Archer: the clip at the last locked press...
		archerFireCheckAt = 0.0	// ...checked then to have dropped (0 = nothing to check)
		archerMisses = 0		// Archer: locked presses in a row that fired nothing
		lockWarn = null			// lock-on warning shown to the player being locked onto (see UpdateLockWarning)
		threatIsTitan = false	// the threat being run from is a titan (see FindThreatPosition)
		titanEnemies = []		// enemy titans around a titan fight (see ScanTitanFight)
		targetAimOffset = null	// the part of the target in sight, relative to its origin (riders: head or body over the titan)
		rescueRider = null		// enemy riding a friendly titan near us, being shot off it (see UpdateRiderRescue)...
		rescueTitan = null		// ...the titan it's on...
		rescuePoint = null		// ...the spot to go to for a line on it
		nextRiderScan = 0.0
		nextRescuePointTime = 0.0
		evacStarted = false		// the evac run already began (see BotStartEvac)
		cpPoint = null			// capture point we're taking / holding (see UpdateCapturePoint)...
		cpNextPick = 0.0
		cpBias = null			// ...per-life taste for each point
		cpNear = false			// within BOT_CP_LEASH_DIST of it
		cpOnPoint = false		// touching its trigger
		cpHolding = false		// on it and standing at our spot
		cpSpot = null
		cpSpotUntil = 0.0
		cpWatch = null			// where to look while holding
		cpNextInsideLog = 0.0
		pathRetryAt = 0.0		// no new path search before this once the path ran out (or none was found)...
		pathFailCount = 0		// ...searches in a row that found nothing
		leadAim = null			// this tick's lead, for UpdateLeadLearning...
		leadLast = null			// ...the last tick's aim, clip and target...
		leadShots = []			// ...and the shots still in the air
		pathShort = false		// the path ends at the nearest place to the goal walking gets to (see GetReachableGoal)...
		pathShortSince = 0.0	// ...and we've been at that end since then
		walkable = false		// see IsOnWalkableGround
		nextWalkableCheck = 0.0
		evacApproach = null		// evac: outdoor node to board from, { anchor, pos }, see GetEvacApproach...
		evacApproachRetry = 0.0
		evacWait = null			// evac: no way to the ramp known, wait here meanwhile, see GetEvacWaitPos
		nextEvacWaitSearch = 0.0
		evacApproachFailed = []	// ...nodes we couldn't find a path to a moment ago: { pos, until }
		evacRampVisible = false	// ramp in sight from out in the open (see UpdateEvacApproach)...
		nextEvacLosCheck = 0.0
		evacBoardSince = 0.0	// ...boarding run going since (0 = not boarding)...
		evacBoardBlockedUntil = 0.0	// ...and none until then (one didn't work out)
		navDetour = null		// trapped: through this reachable node first (see StartNavDetour)...
		navDetourUntil = 0.0	// ...until then
		oscSamples = []			// no-progress watch: { pos, goalDist } once a second (see UpdateProgressWatch)...
		oscGoal = null			// ...towards this goal
		nextOscSample = 0.0
		oscLevel = 0			// escalations so far (see BotEscalateTrap)...
		oscLevelTime = -999.0	// ...the last one then
		fightStuckCount = 0		// pinned mid-fight this many times in a row (see UpdateStuck)...
		fightStuckTime = -999.0
		escapeDir = null		// open-space escape: the way we last ran out (see StartOpenEscape)...
		escapeUntil = 0.0		// ...until then (hopping obstacles on the way)
		roofHop = null			// roof-to-roof jump under way: { dir, land, until, startTime, jumped, jumpTime, takeoff, wallSince, kicks, airInput, airInputAt } (see GetRoofRunDir)
		roofRunUntil = 0.0		// just climbed up: stay on the roofs until then (see GetRoofRunDir)
		roofGoal = null			// the roof spot the roaming goal is on (see ChooseRoofSpotGoal)
		flankRoof = null		// the roof spot the flank point is on
		airSteerErr = 0.0		// air control: this jump's steering error (degrees), rolled again now and then...
		nextAirSteerRoll = 0.0	// ...at this time (see GetAirSteerInput)
		roofStageSpot = null	// made it to this roof spot's foot: climbing it now...
		roofStageUntil = 0.0	// ...until then
		nextRoofCheck = 0.0
		roofRunDir = null
		routeKind = null		// utility route to the current destination: "ground" / "high" / null (none planned, see GetRouteGoal)...
		routeStage = "none"		// ...high route stage: "foot" / "climb" / "roofs" / "done"...
		routePurpose = null		// ..."roam" / "hunt" / "objective" it was planned for...
		routeDest = null		// ...the destination it leads to (last tick's)...
		routeEntry = null		// ...and the roof spot climbed to get up (null: we were up already)
		routeStageUntil = 0.0	// this stage gives up then (back to the ground route)
		routeClimbSince = 0.0	// at the foot of the climb since (consecutive ticks only)
		routeRoofsSince = 0.0	// up on the roofs since
		routeRoofsZ = 0.0		// ...and how high up that was
		routeLastUsed = -999.0	// last tick GetRouteGoal ran (a gap = the route is stale)
		routeNoHopSince = 0.0	// on the roof run: at an edge with no landing since (0 = not)
		routeFallbackUntil = 0.0	// a high route just failed: no new one (nor casual climbs) until then
		routeHighFails = 0		// high routes this life that failed at the climb
		aware = {}				// enemy -> { value, time }: how close we are to noticing it (see UpdateAwareness)
		loggedFOTarget = false	// first Frontier Overhaul drone / gunship target of this life logged
		lastAttacker = null		// who last hit us, and when (see BotAI_OnPlayerDamaged)
		lastAttackerTime = -999.0
		droppedTarget = null	// target we last switched away from, and when (quick reaction going back to it)
		droppedTargetTime = -999.0
		engaged = false			// fighting last tick (see the engage hysteresis in BotThinkTick)
		sidearmSwapTime = -999.0	// last time the dry primary was swapped for the sidearm
		dbgInput = null			// last input sent by BotThinkTick (spawn-death diagnostic)
		introPlayingStart = 0.0	// campaign ground intro: when we first thought with the match on...
		introHoldUntil = 0.0	// ...and still standing until then (see UpdateCinematicHold)
		introLookYaw = null		// ...looking around meanwhile: towards this yaw...
		introNextLook = 0.0		// ...a new one then
		retreatSpot = null		// { pos, threat, time, exposed }: cover found while deciding to back off (see FindRetreatSpot)
		tacticDecisions = {}	// press / back off decisions being held: kind -> { back, target, until } (see DecideRetreat)
		tacticPending = null	// ability just pressed for a tactic: { at, kind, topic, option, enemy } (see ConfirmTactic)
		npcThreat = null		// enemy NPCs that are more than fodder: { danger, ent, pos } (see GetNPCThreat)...
		nextNPCThreat = 0.0
		npcStandoff = false		// ...kept back from (true) or pushed in on, decided until npcFightUntil
		npcFightUntil = 0.0
		nextCloakThink = 0.0
		stalkUntil = 0.0		// sneaking up on someone cloaked until then (see IsCloakStalking)
		holoFleeRoll = -1.0		// the retreat (its fleeStartTime) the decoy roll was made for
		snipeFor = null			// target the sniping distance was picked for...
		snipeDist = BOT_SNIPE_DIST_FAR
		snipeClip = -1			// sniper clip last tick (a drop = a shot)...
		snipeShots = 0			// ...shots since the last change of spot
	}

	// Shared so teammates can see who's hunting whom and which way they're going.
	file.brains[ bot ] <- brain
	ApplyTemperament( brain )
	if ( lethality.pilot.flankChanceScale != 1.0 )
		brain.flankChance = ( brain.flankChance * lethality.pilot.flankChanceScale ).tointeger()
	// A captain plays against the human with what the strategist knows about them (mp/_pilotbots_strategist.nut).
	if ( IsBotCaptainBrain( bot ) )
	{
		try { ApplyCaptainPlan( bot, brain ) }
		catch ( e ) { BotReportError( bot, "ApplyCaptainPlan", e ) }
	}

	printt( "BotAI:", bot.GetPlayerName(), "spawned, nav nodes =", NavGetNodeCount(), "lethality =", lethality.level )

	local nextDebugTime = 0.0
	// This runs from the respawn callback, i.e. inside RespawnPlayer. Spawning as a titan (Titan Brawl)
	// the game is mid-way through it: the bot is still a pilot standing in its drop titan, which is its pet
	// titan, and only then becomes the titan (PilotBecomesTitan, then titan.Kill()). A first tick right away
	// lunged into that drop titan to embark, and the engine killed the bot as "crushed" on every respawn.
	// One frame later the spawn is done.
	wait 0
	while ( true )
	{
		try { BotThinkTick( bot, brain ) }
		catch ( e ) { BotReportError( bot, "BotThinkTick", e ) }

		// Spawn-death diagnostic: log the first moments of each life, dumped if the bot dies early.
		if ( BOT_DEBUG_SPAWN_DEATHS )
		{
			try { BotAI_DebugSpawnTrace( bot, brain ) }
			catch ( e ) { BotReportError( bot, "BotAI_DebugSpawnTrace", e ) }
		}

		if ( BOT_DEBUG_HUD && Time() > nextDebugTime )
		{
			nextDebugTime = Time() + 0.5
			try { BotShowDebugHud( bot, brain ) }
			catch ( e ) { BotReportError( bot, "BotShowDebugHud", e ) }
		}
		wait BOT_THINK_INTERVAL
	}
}

function BotThinkTick( bot, brain )
{
	// Campaign intros: riding a scripted drop pod / dropship, or standing through the briefing.
	// Before anything else: a ride starts far out of the map (Demeter's pods in orbit), which the
	// bounds watchdog and the stuck checks below would take for a broken bot and kill.
	local holding = false
	try { holding = UpdateCinematicHold( bot, brain ) }
	catch ( e ) { BotReportError( bot, "UpdateCinematicHold", e ) }
	if ( holding )
		return

	// Being executed (a titan pulling us out of ours, a neck snap): the animation has us, so no input and no
	// decisions. The brain kept thinking through it, saw an enemy with the pilot's health low and pressed the
	// tactical: a Stryder execution ended with the pulled-out pilot using Stim (Hologram with FO).
	local executed = false
	try { executed = BotIsBeingExecuted( bot ) }
	catch ( e ) { BotReportError( bot, "BotIsBeingExecuted", e ) }
	if ( executed )
	{
		if ( !( "pbTestExecuted" in bot.s ) )
		{
			bot.s.pbTestExecuted <- true
			BotTestLog( bot.GetPlayerName() + " is being executed by " + BotTestName( bot.s.meleeExecutionAttacker ) + ": holding still" )
		}
		BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), 0 )
		return
	}
	if ( "pbTestExecuted" in bot.s )
	{
		delete bot.s.pbTestExecuted
		BotTestLog( bot.GetPlayerName() + " execution over, alive " + IsAlive( bot ) + ", invulnerable " + bot.IsInvulnerable() )
	}

	local executing = false
	try { executing = BotUpdateExecuting( bot, brain ) }
	catch ( e ) { BotReportError( bot, "BotUpdateExecuting", e ) }
	if ( executing )
		return

	try { UpdateBoundsWatchdog( bot, brain ) }
	catch ( e ) { BotReportError( bot, "UpdateBoundsWatchdog", e ) }

	local origin = bot.GetOrigin()
	local isTitan = bot.IsTitan()
	// The brain outlives embarking / disembarking: aim numbers follow what we're in right now.
	brain.skill = isTitan ? brain.lethality.titan : brain.lethality.pilot

	// Epilogue: aboard the evac dropship there's nothing left to do.
	if ( IsBotOnEvacDropship( bot ) )
	{
		if ( !brain.evacAboard )
		{
			brain.evacAboard = true
			printt( "BotAI:", bot.GetPlayerName(), "is aboard the evac ship,", format( "%.1f s after it came down,", Time() - file.evacDownAt ), brain.evacFails, "misses" )
		}
		return
	}
	brain.evac = null
	try { brain.evac = GetEvacGoal( bot ) }
	catch ( e ) { BotReportError( bot, "GetEvacGoal", e ) }
	// The moment the evac starts for us, drop everything else (see BotStartEvac).
	local evacNow = brain.evac != null
	if ( evacNow && !brain.evacStarted )
	{
		try { BotStartEvac( bot, brain ) }
		catch ( e ) { BotReportError( bot, "BotStartEvac", e ) }
	}
	brain.evacStarted = evacNow
	// A ramp too high to reach from the ground: go up somewhere next to it first.
	try { UpdateEvacLaunch( bot, brain, isTitan ) }
	catch ( e ) { BotReportError( bot, "UpdateEvacLaunch", e ); brain.evacLaunch = null }
	// Ramp not in sight from out in the open (inside a building next to it): an outdoor spot first.
	// (After BotStartEvac, which starts the approach search over.)
	try { UpdateEvacApproach( bot, brain, isTitan ) }
	catch ( e ) { BotReportError( bot, "UpdateEvacApproach", e ); brain.evacApproach = null }

	// The roofs next to the graph are mapped a few nodes at a time (whichever bot thinks first).
	try { RoofSpotScanStep() }
	catch ( e ) { BotReportError( bot, "RoofSpotScanStep", e ); file.roofScanIndex = 1000000 }

	// A roof hop is only run while travelling (GetRoofRunDir / UpdateParkour): one left over from
	// before a fight or a flee would keep wallruns and gap leaps off.
	// Run out of time: it never got to the jump (the edge out of reach), or it's still not down long
	// after it. Either way not this edge again for a while.
	if ( brain.roofHop != null && Time() > brain.roofHop.until )
	{
		local hop = brain.roofHop
		MarkBadHopSpot( ( hop.jumped && hop.takeoff != null ) ? hop.takeoff : bot.GetOrigin() )
		brain.roofHop = null
	}

	// Friendly titans only by choice (see BOT_HOLD_RODEO_FRIENDLY).
	local holdToRodeo = ( brain.rodeoFriendly && brain.rodeoTarget != null ) ? BOT_HOLD_RODEO_AUTO : BOT_HOLD_RODEO_FRIENDLY
	if ( !( "holdToRodeoState" in bot.s ) )
		bot.s.holdToRodeoState <- holdToRodeo
	else
		bot.s.holdToRodeoState = holdToRodeo

	// Riding a titan: the rodeo has its own small loop.
	if ( !isTitan )
	{
		local ridingSoul = bot.GetTitanSoulBeingRodeoed()
		if ( IsValid( ridingSoul ) )
		{
			// Normally set by BotAI_OnRodeoStarted; this covers a ride that started without it.
			if ( brain.rideSince == 0.0 )
				brain.rideSince = Time()
			try { BotRodeoRideTick( bot, brain, ridingSoul ) }
			catch ( e ) { BotReportError( bot, "RodeoRide", e ) }
			return
		}
		brain.rideSince = 0.0
		brain.rideSwitchTries = 0
		brain.rideSwitchForced = false
		brain.rideGaveUp = false
	}

	// Every stage is guarded: a failing stage is skipped for this tick and reported once,
	// instead of killing the whole think thread (which hands the bot back to the engine's
	// wander-only dev bot logic).
	try { UpdateTarget( bot, brain ) }
	catch ( e ) { BotReportError( bot, "UpdateTarget", e ) }

	// In a titan: a pilot going for a rodeo takes priority over everything else.
	brain.swatting = false
	if ( isTitan )
	{
		try { UpdateRodeoIntercept( bot, brain ) }
		catch ( e ) { BotReportError( bot, "UpdateRodeoIntercept", e ) }
	}
	local hasVisibleTarget = brain.target != null && IsValid( brain.target ) && Time() - brain.targetLastSeenTime < BOT_THINK_INTERVAL * 2

	try { UpdateThreat( bot, brain, isTitan, hasVisibleTarget ) }
	catch ( e ) { BotReportError( bot, "UpdateThreat", e ); brain.fleeing = false }

	try { UpdateTitanDecisions( bot, brain, isTitan, hasVisibleTarget ) }
	catch ( e ) { BotReportError( bot, "UpdateTitanDecisions", e ) }

	if ( isTitan )
	{
		try { UpdateTitanTactical( bot, brain ) }
		catch ( e ) { BotReportError( bot, "UpdateTitanTactical", e ); brain.shieldWall = null }
	}

	// Epilogue: titans can't board, so hop out near the evac point; pilots close to the ship's
	// ramp run and jump straight for it (the node graph doesn't go up there).
	if ( brain.evac != null )
	{
		if ( isTitan )
		{
			try { UpdateEvacDisembark( bot, brain ) }
			catch ( e ) { BotReportError( bot, "UpdateEvacDisembark", e ) }
		}
		// With a launch point, evac.board only stays set once we're standing on it (UpdateEvacLaunch
		// points evac at the launch point, board = false, while we're still on the way there).
		// From the ground only with the ramp in sight from out in the open (see UpdateEvacApproach),
		// and not while a boarding run that didn't work out is blocked.
		else if ( brain.evac.board && Time() >= brain.evacBoardBlockedUntil
			&& ( brain.evacLaunch != null || ( brain.evacRampVisible && Length2D( brain.evac.pos - origin ) < BOT_EVAC_BOARD_DIST ) ) )
		{
			try { BotEvacBoardTick( bot, brain, brain.evac.pos ) }
			catch ( e ) { BotReportError( bot, "EvacBoard", e ) }
			return
		}
	}
	brain.evacBoardSince = 0.0

	// Every now and then, go for a rodeo on a nearby enemy titan instead of shooting it.
	local rodeoTitan = null
	try { rodeoTitan = UpdateRodeoAttempt( bot, brain, isTitan, hasVisibleTarget ) }
	catch ( e ) { BotReportError( bot, "UpdateRodeoAttempt", e ); brain.rodeoTarget = null }
	if ( rodeoTitan != null )
	{
		try { BotRodeoApproachTick( bot, brain, rodeoTitan ) }
		catch ( e ) { BotReportError( bot, "RodeoApproach", e ); brain.rodeoTarget = null }
		return
	}

	// Tactics: break off from crowded fights, hold high points. None of it on the evac run.
	local holding = false
	if ( !isTitan )
	{
		if ( brain.evac == null )
		{
			try { UpdateReposition( bot, brain, hasVisibleTarget ) }
			catch ( e ) { BotReportError( bot, "UpdateReposition", e ); brain.repositionUntil = 0.0 }
			try { UpdateSniperMove( bot, brain, hasVisibleTarget ) }
			catch ( e ) { BotReportError( bot, "UpdateSniperMove", e ) }
			try { holding = !brain.fleeing && IsHoldingVantage( bot, brain, hasVisibleTarget ) }
			catch ( e ) { BotReportError( bot, "IsHoldingVantage", e ); brain.holdUntil = 0.0; brain.holdRoam = false }
		}
	}
	else if ( !brain.swatting && brain.evac == null )
	{
		try { UpdateTitanReposition( bot, brain, hasVisibleTarget ) }
		catch ( e ) { BotReportError( bot, "UpdateTitanReposition", e ); brain.repositionUntil = 0.0 }
	}
	local repositioning = !brain.fleeing && !brain.swatting && Time() < brain.repositionUntil

	// Pilots: perceive, decide, and get this tick's plan (see PilotPlan). A failing plan just
	// leaves the bot on its default behavior for the tick.
	local plan = null
	brain.wantReload = false
	if ( !isTitan )
	{
		try { plan = PilotPlan( bot, brain, hasVisibleTarget ) }
		catch ( e ) { BotReportError( bot, "PilotPlan", e ); plan = null }
	}
	// Cloaked and closing in on a pilot who hasn't seen us: walk up to them, hold fire until close.
	local stalking = false
	try { stalking = !isTitan && IsCloakStalking( bot, brain, hasVisibleTarget ) }
	catch ( e ) { BotReportError( bot, "IsCloakStalking", e ); brain.stalkUntil = 0.0 }
	local disengaged = stalking || repositioning || ( plan != null && plan.disengage ) || ( brain.evac != null && !( IsEvacHolding( brain ) && brain.evacLaunch == null ) )
	local embarking = plan != null && plan.action == "embark"
	local holdFire = stalking || ( plan != null && plan.holdFire )
	local canShoot = hasVisibleTarget && !holdFire

	// Backing off: waiting out of sight, or shooting back on the way there.
	local fleeHiding = false
	local fleeShooting = false
	if ( brain.fleeing && !isTitan )
	{
		try
		{
			fleeHiding = IsHidingFromFlee( bot, brain )
			fleeShooting = ShootsWhileFleeing( bot, brain, hasVisibleTarget )
		}
		catch ( e ) { BotReportError( bot, "Retreat", e ) }
	}

	local moveDir = null
	local navGoal = null	// where we're going this tick...
	local routeGoal = null	// ...and where the route goes for that (a detour point first), for the no-progress watch below
	try
	{
		if ( brain.fleeing && ( brain.fleeDirect || brain.fleeGoal == null ) )
			moveDir = GetDirectFleeDirection( bot, brain )
		else if ( fleeHiding )
			moveDir = null
		else if ( plan != null && plan.holdStill && !brain.fleeing )
			moveDir = null
		else
		{
			navGoal = ( plan != null && plan.goal != null && !brain.fleeing ) ? plan.goal : ChooseGoal( bot, brain, isTitan )
			routeGoal = navGoal
			// Trapped earlier (see BotEscalateTrap): through the detour point first.
			if ( !isTitan )
				routeGoal = ApplyNavDetour( bot, brain, navGoal )
			moveDir = GetPathDirection( bot, brain, routeGoal, isTitan )
		}
	}
	catch ( e )
	{
		BotReportError( bot, "Navigation", e )
		// Fall back to running straight at the target, if any.
		if ( hasVisibleTarget )
			moveDir = brain.target.GetOrigin() - origin
	}

	// Epilogue, on foot, running for the ship: only what's roughly ahead and close is shot at.
	// Turning round to shoot something behind (a titan by the ship, a pilot chasing us) turned the
	// run into a backpedal: no sprint, and the ship left without us.
	local evacRun = !isTitan && brain.evac != null && moveDir != null && Length2D( moveDir ) >= 1.0
	local evacNoShoot = false
	if ( evacRun && hasVisibleTarget )
	{
		try
		{
			local toTarget = brain.target.GetOrigin() - origin
			local offRun = fabs( NormalizeYaw( VectorToAngles( toTarget ).y - VectorToAngles( moveDir ).y ) )
			evacNoShoot = offRun > BOT_EVAC_AIM_CONE || Distance( origin, brain.target.GetOrigin() ) > BOT_EVAC_SHOOT_DIST
				|| IsTitanEntity( brain.target )
		}
		catch ( e ) { BotReportError( bot, "EvacAim", e ); evacNoShoot = true }
	}
	if ( evacNoShoot )
		canShoot = false

	if ( !isTitan )
	{
		try { UpdateCarefulMode( bot, brain ) }
		catch ( e ) { BotReportError( bot, "UpdateCarefulMode", e ); brain.careful = false }
	}

	local pressed = 0
	local buttons = 0
	local forward = 0.0
	local side = 0.0
	// Every forward / side below is worked out relative to this view yaw; the aim turns the view
	// afterwards, and the input is turned with it at the end (see BOT_INPUT_FOLLOWS_AIM).
	local inputYaw = brain.yaw

	// Combat: hold position and strafe inside engage range, otherwise keep moving along the path.
	// While fleeing the bot keeps running, shooting back when cover is a way off (see ShootsWhileFleeing).
	// (A target that went out of sight a moment ago is still fought, see the engage hysteresis below.)
	local recentlySeen = brain.target != null && IsValid( brain.target ) && IsAlive( brain.target )
		&& Time() - brain.targetLastSeenTime < BOT_ENGAGE_LOS_GRACE
	local targetIsTitan = ( hasVisibleTarget || recentlySeen ) && IsTitanEntity( brain.target )

	// On foot: anti-titan weapon out against titans, primary against everything else.
	try { UpdateWeaponChoice( bot, brain, isTitan ) }
	catch ( e ) { BotReportError( bot, "UpdateWeaponChoice", e ) }
	try { UpdateMeleeRush( bot, brain, isTitan, targetIsTitan ) }
	catch ( e ) { BotReportError( bot, "UpdateMeleeRush", e ); brain.gunless = false; brain.meleeRushDist = 0.0 }

	try { UpdateUnderFire( bot, brain ) }
	catch ( e ) { BotReportError( bot, "UpdateUnderFire", e ) }

	// Pilots fight anything in their weapon's effective range instead of running up to it first.
	local engageDist = BOT_TITAN_ENGAGE_DIST
	if ( isTitan )
	{
		// Long-range titan weapons open up from farther out.
		try { engageDist = max( engageDist, UpdateTitanPreferredDist( bot, brain ) + BOT_TITAN_ENGAGE_MARGIN ) }
		catch ( e ) { BotReportError( bot, "UpdateTitanPreferredDist", e ) }
	}
	else
		engageDist = targetIsTitan ? BOT_PILOT_AT_ENGAGE_DIST : GetPilotEngageDist( bot )
	// Nothing to shoot with: keep travelling up to where the run for the kick starts.
	if ( brain.gunless )
		engageDist = min( engageDist, brain.meleeRushDist )
	// While repositioning the bot keeps moving along its route, shooting on the way.
	// Already fighting: the fight goes on a bit farther out, and through a short loss of sight
	// (shooting still needs the target in sight, see canShoot).
	local engageLimit = brain.engaged ? engageDist * BOT_ENGAGE_EXIT_SCALE : engageDist
	local inEngageRange = ( hasVisibleTarget || ( brain.engaged && recentlySeen ) ) && !brain.fleeing && !disengaged
		&& Distance( origin, brain.target.GetOrigin() ) < engageLimit
	brain.engaged = inEngageRange
	brain.combatHold = false

	if ( inEngageRange )
	{
		local targetDist = Distance( origin, brain.target.GetOrigin() )
		// Hand to hand only makes sense pilot vs pilot/grunt or titan vs anything.
		// And never at something well above or below us (a pilot up on a roof): that just
		// pins the bot against the building underneath it.
		// A titan that just got stuck charging in (stairs, a pilot up on a ledge) holds range for a while.
		local canRush = ( isTitan || !targetIsTitan ) && Time() > brain.meleeBlockedUntil
			&& ( brain.swatting || fabs( brain.target.GetOrigin().z - origin.z ) < BOT_MELEE_MAX_HEIGHT_DIFF )
			&& !( isTitan && !brain.swatting && Time() < brain.titanBackOffUntil )
		// Never at a rider (it's up on the titan: shot, not chased), and on foot never at a pilot
		// standing next to an enemy titan, or with one next to us: the kick would land on the titan.
		canRush = canRush && !IsRodeoing( brain.target ) && !IsBotSuicideSpectre( brain.target ) && !IsBotNukeTitan( brain.target )
			&& ( !isTitan || TitanMeleeAllowed( brain, brain.target ) )
			&& ( isTitan || ( !IsNearEnemyTitan( brain, origin, BOT_RUSH_TITAN_CLEARANCE )
				&& !IsNearEnemyTitan( brain, brain.target.GetOrigin(), BOT_RUSH_TITAN_CLEARANCE ) ) )
		if ( canRush && targetDist < ( isTitan ? BOT_TITAN_MELEE_RUSH_DIST : max( BOT_PILOT_MELEE_RUSH_DIST, brain.meleeRushDist ) ) )
		{
			// Close enough to finish it hand to hand: run straight at the target.
			local relative = MoveDirRelativeToView( brain.target.GetOrigin() - origin, brain.yaw )
			forward = relative.forward
			side = relative.side
		}
		else if ( !isTitan )
		{
			// Up close pilots circle the target and run along walls; at range they hold a spot and
			// side-step slowly so the shots land. The aim stays on the target either way.
			local combatMove = GetPilotCombatMove( bot, brain, targetIsTitan )
			// Spread around the target instead of fighting shoulder to shoulder.
			local spacing = GetAllySpacingPush( bot, BOT_COMBAT_SPACING_DIST, BOT_COMBAT_SPACING_STRENGTH )
			if ( spacing != null )
				combatMove = combatMove + spacing
			// Fighting next to our capture point but off it: drift back onto it while shooting.
			local pull = GetCapturePointPull( bot, brain )
			if ( pull != null )
				combatMove = Normalize2D( combatMove ) + pull * BOT_CP_LEASH_PULL
			// Up on a roof: never a step off its edge mid-fight. The other way instead (and the
			// strafe turned round), or stand if that's an edge too.
			local edgeStop = false
			if ( Length2D( combatMove ) > 0.1 && IsBotUpHigh( bot, brain ) && IsGapAhead( bot, combatMove, BOT_ROOF_EDGE_GUARD ) )
			{
				brain.strafeDir = -brain.strafeDir
				brain.nextStrafeFlip = Time() + RandomFloat( BOT_COMBAT_STRAFE_MIN, BOT_COMBAT_STRAFE_MAX )
				combatMove = combatMove * -1.0
				edgeStop = IsGapAhead( bot, combatMove, BOT_ROOF_EDGE_GUARD )
			}
			if ( edgeStop )
			{
				forward = 0.0
				side = 0.0
			}
			else
			{
				local relative = MoveDirRelativeToView( combatMove, brain.yaw )
				local scale = brain.combatHold ? BOT_HOLD_MOVE_SCALE : 1.0
				forward = relative.forward * scale
				side = relative.side * scale
			}
		}
		else
		{
			// Titans circle the target while closing to brawling range, and push in for the kill
			// (drifting back onto our capture point when fighting next to it).
			local titanMove = GetTitanCombatMove( bot, brain )
			local pull = GetCapturePointPull( bot, brain )
			if ( pull != null )
				titanMove = Normalize2D( titanMove ) + pull * BOT_CP_LEASH_PULL
			local relative = MoveDirRelativeToView( titanMove, brain.yaw )
			forward = relative.forward
			side = relative.side
		}
	}
	else if ( moveDir != null )
	{
		local relative = MoveDirRelativeToView( moveDir, brain.yaw )
		forward = relative.forward
		side = relative.side

		// (Wallruns while travelling are planned, see UpdateWallrun below.)

		// Near doors and indoors: stay centered between door frames and corners.
		if ( !isTitan && brain.careful && BotOnFoot( bot ) )
		{
			local nudge = GetWhiskerNudge( bot, moveDir )
			if ( nudge != null )
			{
				local nudgeRelative = MoveDirRelativeToView( nudge, brain.yaw )
				forward = BotClamp( forward + nudgeRelative.forward * BOT_WHISKER_STRENGTH, -1.0, 1.0 )
				side = BotClamp( side + nudgeRelative.side * BOT_WHISKER_STRENGTH, -1.0, 1.0 )
			}
		}

		// Don't travel in a conga line: drift off teammates that are right next to us
		// (but squeeze through doorways in single file).
		if ( !isTitan && !brain.careful )
		{
			local push = GetAllySpacingPush( bot )
			if ( push != null )
			{
				local strength = min( Length2D( push ), 1.0 )
				local pushRelative = MoveDirRelativeToView( push, brain.yaw )
				forward = BotClamp( forward + pushRelative.forward * strength, -1.0, 1.0 )
				side = BotClamp( side + pushRelative.side * strength, -1.0, 1.0 )
			}
		}

		// In the air on a roof hop: the air control steering from GetPathDirection as it is (its
		// strength and its error), not a full push at the landing.
		if ( !isTitan && brain.roofHop != null && brain.roofHop.airInputAt == Time() && brain.roofHop.airInput != null )
		{
			forward = brain.roofHop.airInput.forward
			side = brain.roofHop.airInput.side
		}
	}

	// Backing off after getting stuck twice in a row (see UpdateStuck): overrides the route.
	local unsticking = !isTitan && !inEngageRange && Time() < brain.unstickUntil && brain.unstickDir != null
	if ( unsticking )
	{
		local relative = MoveDirRelativeToView( brain.unstickDir, brain.yaw )
		forward = relative.forward
		side = relative.side
		// Running out into the open (see StartOpenEscape): hop whatever is in the way.
		if ( Time() < brain.escapeUntil && BotOnFoot( bot ) && IsObstacleAhead( bot, brain.unstickDir ) )
			pressed = pressed | BOT_IN_JUMP
	}

	// Climbing a building on the way: overrides the route until up or given up.
	local climbing = false
	if ( !isTitan && !inEngageRange && !unsticking && !brain.fleeing && !embarking )
	{
		try { pressed = pressed | UpdateClimb( bot, brain, moveDir, forward ) }
		catch ( e ) { BotReportError( bot, "UpdateClimb", e ); brain.climbUntil = 0.0 }
		climbing = brain.climbUntil > Time()
		if ( climbing )
		{
			local relative = GetClimbMoveInput( bot, brain )	// (air control towards the edge once in the air)
			forward = relative.forward
			side = relative.side
		}
	}

	// Planned wallruns (see UpdateWallrun): along a wall that takes us where the route goes, up to a
	// ledge or across a gap. Overrides the route until we're off the wall and down again.
	local wallrunning = false
	local directFlee = brain.fleeing && ( brain.fleeDirect || brain.fleeGoal == null )
	// A roof hop is only started while travelling (RoofHopButtons doesn't run in a fight or a direct
	// flee). One already in the air is left to finish: dropped there, the bot lost its double jump
	// and fell short.
	if ( brain.roofHop != null && !brain.roofHop.jumped && ( inEngageRange || directFlee ) )
		brain.roofHop = null
	if ( !isTitan && !inEngageRange && !unsticking && !climbing && !embarking && !directFlee && moveDir != null && brain.roofHop == null )
	{
		try { pressed = pressed | UpdateWallrun( bot, brain, moveDir ) }
		catch ( e ) { BotReportError( bot, "UpdateWallrun", e ); ResetWallrunPlan( bot, brain, "error" ) }
		wallrunning = brain.wrPhase != "none" && brain.wrMoveDir != null
		if ( wallrunning )
		{
			local relative = MoveDirRelativeToView( brain.wrMoveDir, brain.yaw )
			forward = relative.forward
			side = relative.side
		}
	}
	else if ( brain.wrPhase != "none" )
		ResetWallrunPlan( bot, brain, "aborted" )

	// Upstairs and going somewhere far below: out through a window / off the balcony.
	local windowExit = false
	if ( !isTitan && !climbing && !wallrunning && !inEngageRange && !unsticking && !brain.fleeing && !embarking && moveDir != null )
	{
		try { pressed = pressed | UpdateWindowExit( bot, brain ) }
		catch ( e ) { BotReportError( bot, "UpdateWindowExit", e ); brain.windowExitUntil = 0.0 }
		windowExit = brain.windowExitUntil > Time()
		if ( windowExit )
		{
			local relative = MoveDirRelativeToView( brain.windowExitDir, brain.yaw )
			forward = relative.forward
			side = relative.side
		}
	}
	else
		brain.windowExitUntil = 0.0

	// Rodeo attempt from behind: move away from the pilot (the titan dash goes this way too).
	if ( isTitan && brain.evac == null && IsRodeoThreatBehind( bot, brain ) )
	{
		local relative = MoveDirRelativeToView( origin - brain.target.GetOrigin(), brain.yaw )
		forward = relative.forward
		side = relative.side
	}

	// Friendly titans too close: spread out instead of standing in a pile.
	if ( isTitan )
	{
		try
		{
			local push = GetTitanSpacingPush( bot, inEngageRange ? BOT_TITAN_COMBAT_SPACING_DIST : BOT_TITAN_SPACING_DIST )
			if ( push != null )
			{
				local strength = min( Length2D( push ), 1.0 )
				local relative = MoveDirRelativeToView( push, brain.yaw )
				forward = BotClamp( forward + relative.forward * strength, -1.0, 1.0 )
				side = BotClamp( side + relative.side * strength, -1.0, 1.0 )
			}
		}
		catch ( e ) { BotReportError( bot, "TitanSpacing", e ) }

		// Holding ground (in our smoke with a rider on, behind our particle wall) wins over the
		// fight movement and the spacing above; running from a nuke wins over this, and on the evac
		// run nothing holds the titan back from the evac point.
		if ( !brain.fleeingNuke && brain.evac == null )
		{
			local holdMove = null
			try { holdMove = GetTitanHoldMove( bot, brain ) }
			catch ( e ) { BotReportError( bot, "TitanHoldMove", e ); brain.shieldWall = null }
			if ( holdMove != null )
			{
				if ( Length2D( holdMove ) < 1.0 )
				{
					forward = 0.0
					side = 0.0
				}
				else
				{
					local relative = MoveDirRelativeToView( holdMove, brain.yaw )
					local scale = min( Length2D( holdMove ) / 100.0, 1.0 )	// ease in on the spot
					forward = relative.forward * scale
					side = relative.side * scale
				}
			}
		}

		// Stuck (see TitanStuckResponse): step out the way the hull fits, over the fight and the route.
		if ( !brain.fleeingNuke && Time() < brain.unstickUntil && brain.unstickDir != null )
		{
			local relative = MoveDirRelativeToView( brain.unstickDir, brain.yaw )
			forward = relative.forward
			side = relative.side
		}
	}

	// Our Deployable Cover dome is up (or about to be): stay inside it and fight from there. Wins over
	// the fight movement and the route; the aim below is left alone.
	local coverHolding = false
	if ( !isTitan && brain.dome != null )
	{
		local coverMove = null
		try { coverMove = GetCoverHoldMove( bot, brain ) }
		catch ( e ) { BotReportError( bot, "CoverHoldMove", e ); brain.dome = null }
		if ( coverMove != null )
		{
			coverHolding = true
			if ( Length2D( coverMove ) < 1.0 )
			{
				forward = 0.0
				side = 0.0
			}
			else
			{
				local relative = MoveDirRelativeToView( coverMove, brain.yaw )
				local scale = min( Length2D( coverMove ) / 60.0, 1.0 )	// ease in on the spot
				forward = relative.forward * scale
				side = relative.side * scale
			}
		}
	}

	// Target just ducked out of sight: some bots keep firing at where it was for a moment
	// (never with the anti-titan weapon: its few rounds are for the titan itself).
	local suppressing = !hasVisibleTarget && !brain.fleeing && brain.target != null && IsValid( brain.target )
		&& brain.targetLastSeenPos != null && Time() - brain.targetLastSeenTime < brain.suppressTime
		&& !brain.usingAntiTitan
		&& !evacRun							// (the evac run looks where it's going)
		&& !IsRodeoing( brain.target )		// (a rider out of sight is behind a titan: that would hit the titan)

	// Aim at the target when we have one, otherwise look where we are going (always, when fleeing,
	// and on the evac run when the target is off the way to the ship).
	try
	{
		if ( hasVisibleTarget && ( !brain.fleeing || fleeShooting ) && !evacNoShoot )
			AimAtTarget( bot, brain, brain.target )
		else if ( fleeHiding && brain.fleeFrom != null )
			AimAt( brain, bot.EyePosition(), brain.fleeFrom + Vector( 0, 0, 40 ), false )	// watching the way they'd come
		else if ( suppressing )
			AimAt( brain, bot.EyePosition(), brain.targetLastSeenPos + Vector( 0, 0, 40 ), false )
		else if ( inEngageRange && brain.targetLastSeenPos != null )
			AimAt( brain, bot.EyePosition(), brain.targetLastSeenPos + Vector( 0, 0, 40 ), false )	// still fighting it, out of sight for a moment
		else if ( plan != null && plan.lookAt != null )
			AimAt( brain, bot.EyePosition(), plan.lookAt, false )	// behind cover: keep facing the titan, ready to peek
		else if ( !isTitan && !brain.fleeing && brain.evac == null && Time() < brain.alertUntil && brain.alertPos != null )	// (not on the evac run: a hit from a titan by the ship turned the run into a backpedal)
			AimAt( brain, bot.EyePosition(), brain.alertPos + Vector( 0, 0, 40 ), false )
		else if ( holding && brain.holdWatch != null )
			AimAt( brain, bot.EyePosition(), brain.holdWatch, false )
		else if ( wallrunning && brain.wrLookDir != null )
			AimAt( brain, origin, origin + brain.wrLookDir * 200.0, false )
		else if ( climbing && brain.climbLookAt != null )
			AimAt( brain, bot.EyePosition(), brain.climbLookAt, false )	// in the air: eyes on the roof edge, for the automantle
		else if ( climbing )
			AimAt( brain, origin, origin + brain.climbMoveDir * 200.0, false )
		else if ( windowExit )
			AimAt( brain, origin, origin + brain.windowExitDir * 200.0, false )
		else if ( !isTitan && brain.roofHop != null )
			AimAt( brain, origin, brain.roofHop.land, false )	// roof hop: facing the landing, run-up included (no turning round)
		else if ( moveDir != null && !isTitan )
			AimAlongPath( brain, moveDir )
		else if ( moveDir != null )
			AimAt( brain, origin, origin + moveDir, false )
	}
	catch ( e ) { BotReportError( bot, "AimAt", e ) }

	// A grenade being thrown: keep the arc until it has left the hand.
	// A satchel / mine dropped while running: look down at our feet but keep the heading, so the
	// run (moveDir above was made relative to this yaw) isn't turned around.
	if ( !isTitan && brain.lobPos != null && Time() < brain.lobUntil )
	{
		if ( brain.lobDrop )
			AimTowards( brain, brain.yaw, BOT_ORDNANCE_DROP_PITCH )
		else if ( brain.lobTarget != null && IsValid( brain.lobTarget ) && IsAlive( brain.lobTarget ) )
			AimAt( brain, bot.EyePosition(), brain.lobTarget.GetWorldSpaceCenter(), true )	// knife: on the body as it moves
		else
			AimLob( bot, brain, brain.lobPos, brain.lobProfile )
	}

	// The move input was worked out for the view at the start of the tick; the aim has turned since.
	// Turn the input with it so we move where we meant to (a wallrun stays on its wall while the view
	// swings to a target; a turn towards the next waypoint doesn't carry us past it).
	if ( BOT_INPUT_FOLLOWS_AIM && !isTitan )
	{
		local turned = NormalizeYaw( brain.yaw - inputYaw )
		if ( fabs( turned ) > 0.5 )
		{
			local relative = RotateInputForYaw( forward, side, turned )
			forward = relative.forward
			side = relative.side
		}
		inputYaw = brain.yaw
	}

	local fireButtons = 0
	try { fireButtons = UpdateFiring( bot, brain, ( canShoot || suppressing ) && !holdFire ) }
	catch ( e ) { BotReportError( bot, "UpdateFiring", e ) }
	buttons = buttons | fireButtons

	// (No sights on the evac run: aiming down them would stop the sprint.)
	try { buttons = buttons | UpdateAds( bot, brain, isTitan, canShoot && !evacRun ) }
	catch ( e ) { BotReportError( bot, "UpdateAds", e ); brain.wantAds = false }

	// Hiding behind cover: duck.
	if ( plan != null && plan.crouch )
		buttons = buttons | BOT_IN_DUCK

	// Sprint between bursts (firing cancels sprint anyway), but not while aiming down sights.
	if ( !isTitan && forward > 0.5 && !brain.wantAds && ( fireButtons & BOT_IN_ATTACK ) == 0 )
		buttons = buttons | BOT_IN_SPEED

	try { pressed = pressed | UpdateReload( bot, brain, hasVisibleTarget || suppressing ) }
	catch ( e ) { BotReportError( bot, "UpdateReload", e ) }

	try
	{
		if ( coverHolding )
		{
			// Inside our dome: no combat jumps or parkour (they'd carry us out of it).
		}
		else if ( !isTitan && inEngageRange )
			pressed = pressed | UpdateCombatJumps( bot, brain )
		else if ( !isTitan && wallrunning )
		{
			// A planned wallrun does its own jumping (UpdateWallrun).
		}
		else if ( !isTitan && !unsticking && !climbing )
			pressed = pressed | UpdateParkour( bot, brain, moveDir, forward )
		else
			pressed = pressed | UpdateTitanDash( bot, brain, hasVisibleTarget, inEngageRange, forward, side )
	}
	catch ( e ) { BotReportError( bot, "UpdateParkour", e ) }

	try { UpdateMelee( bot, brain, isTitan, canShoot ) }
	catch ( e ) { BotReportError( bot, "UpdateMelee", e ) }

	// After aiming, so a grenade throw can lift the pitch for its arc.
	// Pilots may throw while reloading (a grenade doesn't need the gun loaded); the other reasons
	// to hold fire (flanking unseen, ...) hold the grenade too.
	local canThrow = hasVisibleTarget && ( !holdFire || ( plan != null && plan.action == "reload" ) )
	try { pressed = pressed | UpdateAbilities( bot, brain, isTitan, isTitan ? canShoot : canThrow ) }
	catch ( e ) { BotReportError( bot, "UpdateAbilities", e ) }

	if ( IsFrontierDefense() )
	{
		try { UpdateDefenseCoordination( bot ) }
		catch ( e ) { BotReportError( bot, "UpdateDefenseCoordination", e ); file.fdNextAssign = Time() + 5.0 }
	}
	if ( !isTitan && !hasVisibleTarget )
	{
		try { UpdateDefenseTurret( bot, brain ) }
		catch ( e ) { BotReportError( bot, "UpdateDefenseTurret", e ); brain.fdNextTurretTry = Time() + 30.0 }
	}

	// Titan ordnance is held (multi-target missiles lock on while the button is down), so it goes
	// into the held buttons for BotSetInput below, not into the one-tick presses.
	if ( isTitan )
	{
		try { buttons = buttons | UpdateTitanOrdnance( bot, brain, canShoot ) }
		catch ( e ) { BotReportError( bot, "UpdateTitanOrdnance", e ); brain.ordnanceHoldUntil = 0.0 }
		// Vortex shield: held to catch, let go to throw it all back (also a held button).
		try { buttons = buttons | UpdateTitanVortex( bot, brain, hasVisibleTarget ) }
		catch ( e ) { BotReportError( bot, "UpdateTitanVortex", e ); brain.vortexHoldUntil = 0.0 }
		// The trigger would set off the shield early (its "fire" is the throw): hands off it meanwhile.
		if ( brain.vortexHoldUntil > 0.0 )
			buttons = buttons & ~BOT_IN_ATTACK
	}
	else
	{
		brain.ordnanceHoldUntil = 0.0
		brain.vortexHoldUntil = 0.0
	}

	// After the Archer (UpdateFiring) and the titan ordnance have had their say this tick.
	try { UpdateLockWarning( bot, brain, isTitan ) }
	catch ( e ) { BotReportError( bot, "UpdateLockWarning", e ); ClearLockWarning( brain ) }
	// ...and after the warning: it must not leave the shot without its lock.
	if ( isTitan )
	{
		try { KeepTitanOrdnanceLock( bot, brain ) }
		catch ( e ) { BotReportError( bot, "KeepTitanOrdnanceLock", e ); brain.ordnanceTarget = null }
	}
	else
		brain.ordnanceTarget = null

	if ( !isTitan )
	{
		try { UpdateSatchelDetonation( bot, brain ) }
		catch ( e ) { BotReportError( bot, "UpdateSatchelDetonation", e ); brain.satchelDetonateAt = null }
	}

	// A grenade throw (UpdateAbilities) may have turned the view again since: same as above.
	if ( BOT_INPUT_FOLLOWS_AIM && !isTitan )
	{
		local turned = NormalizeYaw( brain.yaw - inputYaw )
		if ( fabs( turned ) > 0.5 )
		{
			local relative = RotateInputForYaw( forward, side, turned )
			forward = relative.forward
			side = relative.side
		}
	}

	// Nobody walks, jumps or dashes off into the void (open map edges, pits with a kill trigger):
	// pilots die there, and so do titans now (see mp_wargames.nut).
	local preVoidForward = forward
	local preVoidSide = side
	{
		try
		{
			local safe = AvoidVoid( bot, brain, forward, side, pressed )
			forward = safe.forward
			side = safe.side
			pressed = safe.pressed
		}
		catch ( e ) { BotReportError( bot, "AvoidVoid", e ) }
	}

	try { UpdateStuck( bot, brain, moveDir, forward, side, !inEngageRange && !unsticking && !climbing && !wallrunning && !brain.offGraph, inEngageRange ) }
	catch ( e ) { BotReportError( bot, "UpdateStuck", e ) }

	// Not getting any closer to where we're going over several seconds (hopping in a corner,
	// running at the wall of a room the graph doesn't cover): detour or break out (see BotEscalateTrap).
	if ( !isTitan )
	{
		try
		{
			if ( !inEngageRange && moveDir != null )
				UpdateProgressWatch( bot, brain, routeGoal, navGoal )
			else
				brain.oscSamples = []
		}
		catch ( e ) { BotReportError( bot, "UpdateProgressWatch", e ); brain.oscSamples = [] }
	}

	// Hanging on a wall: let go of it (see UpdateWallHang), over everything else.
	if ( !isTitan )
	{
		try
		{
			local hang = UpdateWallHang( bot, brain, inEngageRange, forward, side )
			forward = hang.forward
			side = hang.side
			pressed = pressed | hang.pressed
			buttons = buttons | hang.buttons
		}
		catch ( e ) { BotReportError( bot, "UpdateWallHang", e ); brain.wallHangStart = 0.0 }
	}

	if ( BOT_DEBUG_SPAWN_DEATHS )
		brain.dbgInput = { forward = forward, side = side, pitch = brain.pitch, yaw = brain.yaw, buttons = buttons, pressed = pressed }

	// Debug HUD: this tick's decision state, kept short (see BotShowDebugHud).
	if ( BOT_DEBUG_HUD )
	{
		local flags = ""
		if ( inEngageRange ) flags += " ENG"
		if ( disengaged ) flags += " DIS"
		if ( hasVisibleTarget ) flags += " SEEN"
		if ( plan != null && plan.holdStill ) flags += " HOLD"
		if ( brain.combatHold ) flags += " CHOLD"
		if ( moveDir == null ) flags += " NOMOVE"
		if ( ( preVoidForward != 0.0 || preVoidSide != 0.0 ) && forward == 0.0 && side == 0.0 ) flags += " VOID"
		if ( brain.careful ) flags += " CAREF"
		if ( brain.indoors ) flags += " INDR"
		if ( brain.offGraph ) flags += " OFFG"
		if ( climbing ) flags += " CLIMB"
		if ( wallrunning ) flags += " WR"
		if ( unsticking ) flags += " UNST"
		if ( brain.holdRoam ) flags += " ROAMHOLD"
		if ( brain.cover != null ) flags += " COVER"
		if ( brain.routeKind != null ) flags += " R=" + brain.routeKind + "/" + brain.routeStage
		local tdz = ( brain.target != null && IsValid( brain.target ) ) ? ( brain.target.GetOrigin().z - origin.z ).tointeger() : "-"
		local gd = navGoal != null ? Length2D( navGoal - origin ).tointeger() + "/" + ( navGoal.z - origin.z ).tointeger() : "-"
		local wp = brain.pathIndex < brain.path.len() ? ( brain.path[ brain.pathIndex ].z - origin.z ).tointeger() : "-"
		brain.dbgLine <- "tdz=" + tdz + " plan=" + ( plan != null ? plan.action : "-" ) + " goal=" + gd
			+ " p=" + brain.pathIndex + "/" + brain.path.len() + " wp=" + wp + " pf=" + brain.pathFailCount
			+ " in=" + format( "%.1f,%.1f", preVoidForward.tofloat(), preVoidSide.tofloat() ) + "\n" + flags
	}

	try { UpdateLeadLearning( bot, brain, ( buttons & BOT_IN_ATTACK ) != 0 ) }
	catch ( e ) { BotReportError( bot, "UpdateLeadLearning", e ); brain.leadLast = null; brain.leadShots = [] }

	try
	{
		BotSetInput( bot, forward.tofloat(), side.tofloat(), brain.pitch.tofloat(), brain.yaw.tofloat(), buttons )
		if ( pressed != 0 )
			BotPressButtons( bot, pressed )
	}
	catch ( e ) { BotReportError( bot, "BotSetInput", e ) }
}

// Debug: the bot a human player is looking at (nearest the crosshair within 15 degrees) shows its
// decision state on that player's HUD. Short on purpose: a HUD message much over ~200 characters is
// dropped by the engine without a word (the first version of this showed nothing).
// No bot in the crosshair: the nearest bot instead, so something always shows.
function BotShowDebugHud( bot, brain )
{
	local velocity = bot.GetVelocity()
	local speed = sqrt( velocity.x * velocity.x + velocity.y * velocity.y )
	foreach ( player in GetPlayerArray() )
	{
		if ( player.IsBot() )
			continue
		local eye = player.EyePosition()
		local toBot = bot.GetWorldSpaceCenter() - eye
		local dist = max( toBot.Length(), 1.0 )
		local view = player.GetViewVector()
		local cosAngle = ( toBot.x * view.x + toBot.y * view.y + toBot.z * view.z ) / dist
		// Score: in the crosshair beats anything else; otherwise the nearest.
		local score = cosAngle > 0.966 ? 10.0 + cosAngle : -dist / 100000.0
		local key = "botDebugPick" + player.GetEntIndex()
		if ( key in level && IsValid( level[ key ].bot ) && IsAlive( level[ key ].bot ) && level[ key ].bot != bot
			&& Time() - level[ key ].time < 0.6 && level[ key ].score > score )
			continue
		level[ key ] <- { bot = bot, score = score, time = Time() }

		local text = bot.GetPlayerName() + " vel=" + speed.tointeger() + " z=" + bot.GetOrigin().z.tointeger()
			+ " " + brain.mode + "." + brain.action + ( cosAngle > 0.966 ? "" : " (nearest)" )
		if ( "dbgLine" in brain )
			text += "\n" + brain.dbgLine
		if ( text.len() > 230 )
			text = text.slice( 0, 230 )
		SendHudMessage( player, text, -1, 0.12, 255, 255, 120, 255, 0.0, 0.7, 0.0 )
	}
}

// First error per stage is printed and shown on every human's HUD, so it can be read in-game.
function BotReportError( bot, where, e )
{
	if ( !( "botErrorsReported" in level ) )
		level.botErrorsReported <- {}
	if ( where in level.botErrorsReported )
		return
	level.botErrorsReported[ where ] <- true

	local text = "BotAI error in " + where + ": " + e
	printt( text, "(bot:", IsValid( bot ) ? bot.GetPlayerName() : "?", ")" )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( text )
	foreach ( player in GetPlayerArray() )
	{
		if ( !player.IsBot() )
			SendHudMessage( player, text, -1, 0.25, 255, 80, 80, 255, 0.2, 60.0, 1.0 )
	}
}

//---------------------------------------------------------
// Perception
//---------------------------------------------------------
// Whether the bot has noticed an enemy it has a line on. Called per think for each enemy in sight (not for
// riders on our titan, see UpdateRodeoDefense). Noticing builds up: each think in sight adds to the enemy's
// awareness, faster when it is in the middle of the view, close, running or a titan, slower in the periphery
// and far away; outside the view cone nothing builds up, except for a close enemy we'd hear. It fades when the
// enemy is out of sight. Already fighting it, or being shot by it, is immediate. How fast and how wide depends
// on the lethality level (file.perception).
function UpdateAwareness( bot, brain, enemy, dist, inTitan, now )
{
	if ( enemy == brain.target && now - brain.targetLastSeenTime < BOT_TARGET_MEMORY )
		return true
	if ( enemy == brain.lastAttacker && now - brain.lastAttackerTime < BOT_TARGET_ATTACKER_TIME )
		return true

	local aware = brain.aware
	local entry
	if ( enemy in aware )
	{
		entry = aware[ enemy ]
		entry.value = max( 0.0, entry.value - ( now - entry.time ) / BOT_AWARE_FADE_TIME )
	}
	else
	{
		entry = { value = 0.0, time = now }
		aware[ enemy ] <- entry
	}
	local dt = min( now - entry.time, BOT_THINK_INTERVAL * 3 )	// (a long gap was fading time, not looking time)
	entry.time = now
	if ( entry.value >= 1.0 )
		return true

	// (Clamped: a level without its own row, e.g. a future one, uses the nearest.)
	local per = file.perception[ BotClamp( brain.lethality.level, 0, file.perception.len() - 1 ) ]
	local toEnemy = VectorToAngles( enemy.GetWorldSpaceCenter() - bot.EyePosition() )
	local off = fabs( NormalizeYaw( toEnemy.y - brain.yaw ) )
	// A titan's sensors cover more than a pilot's eyes.
	local fov = inTitan ? min( per.fov + 35.0, 180.0 ) : per.fov

	local rate
	if ( off <= fov * 0.5 )
		rate = 1.0
	else if ( off <= fov )
		rate = 1.0 - ( 1.0 - per.periphery ) * ( off - fov * 0.5 ) / ( fov * 0.5 )
	else if ( dist < per.hearDist )
		rate = per.hearScale		// behind us, but close enough to be heard
	else
		rate = 0.0

	if ( rate > 0.0 )
	{
		if ( dist > BOT_AWARE_FAR_DIST )
			rate *= BOT_AWARE_FAR_SCALE
		if ( IsTitanEntity( enemy ) )
			rate *= BOT_AWARE_TITAN_SCALE
		else if ( enemy.GetVelocity().Length() > BOT_AWARE_FAST_SPEED )
			rate *= BOT_AWARE_FAST_SCALE
		entry.value += dt / per.notice * rate
	}

	// (Old entries are dropped now and then so the table doesn't keep every enemy ever seen.)
	if ( aware.len() > 12 )
	{
		local stale = []
		foreach ( key, val in aware )
		{
			if ( !IsValid( key ) || now - val.time > 10.0 )
				stale.append( key )
		}
		foreach ( key in stale )
			delete aware[ key ]
	}
	return entry.value >= 1.0
}

function UpdateTarget( bot, brain )
{
	local eye = bot.EyePosition()
	local enemyTeam = EnemySide( bot )
	local inTitan = bot.IsTitan()
	local best = null
	local bestScore = BOT_SIGHT_RANGE * 2.0	// above any biased score inside sight range
	local bestPoint = null					// riders, or only the head in sight: the point of it that's in sight
	local headTraces = 0					// head checks used this think (see BOT_SIGHT_HEAD_TRACES)
	local prevTarget = brain.target			// (see the rider override at the end)
	local prevAcquiredTime = brain.targetAcquiredTime
	local prevReactionTime = brain.reactionTime
	local now = Time()
	// On foot: whether titans are worth picking depends on having something that hurts them.
	local atWeapon = inTitan ? null : GetBotUsableAntiTitanWeapon( bot )
	local level = brain.lethality.level
	local smokeTrackTime = level >= 3 ? BOT_SMOKE_TRACK_TIME_MAX : ( level == 2 ? BOT_SMOKE_TRACK_TIME_HIGH : 0.0 )
	local bestSmoked = false

	// Enemy pilots/titans, plus the enemy team's grunts, spectres and auto-titans.
	local candidates = GetEnemyNPCs( enemyTeam, eye, BOT_SIGHT_RADIUS )
	candidates.extend( SideNPCs( "npc_titan", enemyTeam, eye, BOT_SIGHT_RADIUS ) )
	try { candidates.extend( GetEnemyExtraTargets( enemyTeam, eye, BOT_SIGHT_RANGE ) ) }
	catch ( e ) { BotReportError( bot, "GetEnemyExtraTargets", e ) }
	candidates.extend( SidePlayers( enemyTeam ) )
	foreach ( enemy in candidates )
	{
		if ( !IsAlive( enemy ) )
			continue

		local dist = Distance( eye, enemy.GetOrigin() )
		if ( dist >= BOT_SIGHT_RANGE )
			continue
		// A titan still inside its titanfall dome can't be hurt: a titan bot doesn't waste time on it.
		if ( inTitan && IsInBubbleShield( enemy ) )
			continue
		// Running for the evac ship on foot: titans are run past, not fought (or turned to look at).
		if ( !inTitan && brain.evac != null && IsTitanEntity( enemy ) )
			continue
		// The rider on our own back can't be aimed at from the cockpit: chasing it just spins the
		// titan in circles. UpdateRodeoDefense deals with it (smoke, or hop out and shoot it).
		if ( inTitan && enemy.IsPlayer() && enemy.GetTitanSoulBeingRodeoed() == bot.GetTitanSoul() )
			continue
		// Cloaked: not seen past a short range (bots, titans above all, saw cloaked pilots across the map).
		if ( !CanSpotCloaked( bot, brain, enemy, dist, inTitan ) )
			continue
		// Behind electric smoke, or inside it: not seen. Above normal lethality the target we were
		// already shooting is followed into it for a moment (see BOT_SMOKE_TRACK_TIME_HIGH).
		local smoked = IsSmokeBetween( eye, enemy.GetWorldSpaceCenter() )
		if ( smoked )
		{
			if ( enemy != brain.target || smokeTrackTime <= 0.0 )
				continue
			if ( now - brain.targetLastSeenTime > BOT_THINK_INTERVAL * 2 )
				continue
			if ( brain.smokeTrackUntil <= 0.0 )
				brain.smokeTrackUntil = now + smokeTrackTime * RandomFloat( 0.6, 1.0 )
			if ( now > brain.smokeTrackUntil )
				continue
		}
		local score = dist
		if ( inTitan )
		{
			// In a titan, the enemy titans are the fight; grunts only when nothing else is around.
			if ( IsTitanEntity( enemy ) )
				score *= BOT_TITAN_TARGET_BIAS
			else if ( !enemy.IsPlayer() )
				score *= BOT_TITAN_SMALL_TARGET_BIAS
		}
		else if ( IsTitanEntity( enemy ) )
		{
			// On foot, player titans and auto-titans alike: the anti-titan weapon's job, or something
			// to keep away from without one. One still inside its titanfall dome can't be hurt yet.
			score *= atWeapon != null ? BOT_PILOT_AT_TITAN_BIAS : BOT_PILOT_NO_AT_TITAN_BIAS
			if ( IsInBubbleShield( enemy ) )
				score *= 3.0
		}
		// An enemy pilot right on us is fought first, titans or not (the same bias as above, so a
		// titan doesn't win just for being big; see BOT_AT_PILOT_SWAP_DIST).
		else if ( enemy.IsPlayer() && atWeapon != null && dist < BOT_AT_PILOT_SWAP_DIST )
			score *= BOT_PILOT_AT_TITAN_BIAS
		else if ( !enemy.IsPlayer() )
		{
			// Fodder last, but an NPC that fights like a pilot counts like one.
			local danger = GetNPCDanger( enemy )
			if ( danger >= BOT_NPC_DANGER_GUNSHIP )
				score *= BOT_NPC_GUNSHIP_BIAS
			else
				score *= danger >= BOT_NPC_DANGER_TURRET ? BOT_NPC_PILOT_BIAS : BOT_NPC_TARGET_BIAS
		}
		// A suicide spectre running at us: shot before it gets close, on foot or from a titan.
		if ( dist < BOT_SUICIDE_THREAT_DIST && IsBotSuicideSpectre( enemy ) )
			score *= BOT_SUICIDE_TARGET_BIAS
		// Frontier Defense: the squad's assigned titan first, and mortar / nuke titans over the rest.
		if ( brain.fdThreat != null && enemy == brain.fdThreat )
			score *= BOT_FD_ASSIGNED_BIAS
		else if ( IsBotNukeTitan( enemy ) || IsBotMortarTitan( enemy ) )
			score *= BOT_FD_PRIORITY_BIAS
		// A pilot riding a titan is the first thing to shoot (to save a teammate's titan). From a
		// titan a bit less so: the enemy titans are still the fight.
		local riding = IsRodeoing( enemy )
		if ( riding )
			score *= inTitan ? BOT_TITAN_RIDER_BIAS : BOT_RODEO_TARGET_BIAS
		// Captains go for the human players first (1.0 for everyone else).
		if ( enemy.IsPlayer() && !enemy.IsBot() )
			score *= brain.skill.humanTargetBias
		// Stay on the target we're on (two at about the same distance made the bot flip between
		// them, restarting its reaction time each switch), and favor whoever is shooting at us,
		// a pilot looking our way, or one that's nearly dead.
		if ( enemy == brain.target && now - brain.targetLastSeenTime < BOT_TARGET_STICKY_TIME )
			score *= BOT_TARGET_STICKY_BIAS
		if ( enemy == brain.lastAttacker && now - brain.lastAttackerTime < BOT_TARGET_ATTACKER_TIME )
			score *= BOT_TARGET_ATTACKER_BIAS
		if ( enemy.IsPlayer() && !IsTitanEntity( enemy ) )
		{
			if ( IsLookingAt( enemy, bot ) )
				score *= BOT_TARGET_LOOKING_BIAS
			if ( enemy.GetHealth().tofloat() / max( enemy.GetMaxHealth(), 1 ) < BOT_TARGET_WEAK_FRAC )
				score *= BOT_TARGET_WEAK_BIAS
		}
		if ( score >= bestScore )
			continue
		// A rider's body sits behind the titan's hull: the center trace hits the titan and the rider
		// never counted as seen. Its head or body is looked for instead, the titan not counting.
		local seenPoint = null
		if ( riding )
		{
			seenPoint = GetRiderVisiblePoint( bot, eye, enemy )
			if ( seenPoint == null )
				continue
		}
		else
		{
			// Center hidden: the head may still show (up on a roof behind the parapet, over a low
			// wall). Checked for the current target always, for the rest up to a few per think.
			local tryHead = enemy == brain.target || headTraces < BOT_SIGHT_HEAD_TRACES
			local point = GetVisibleTargetPoint( bot, eye, enemy, tryHead )
			if ( point == null )
			{
				if ( tryHead && enemy != brain.target )
					headTraces++
				continue
			}
			// Only the head in sight: aim there (see AimAtTarget), the center would hit the wall.
			local center = enemy.GetWorldSpaceCenter()
			if ( fabs( point.z - center.z ) > 1.0 )
			{
				seenPoint = point
				if ( enemy != brain.target )
					headTraces++
			}
		}

		// In line of sight is not the same as noticed: it takes a moment, and the enemy has to be in front of us.
		if ( !riding && !UpdateAwareness( bot, brain, enemy, dist, inTitan, now ) )
			continue

		best = enemy
		bestScore = score
		bestPoint = seenPoint
		bestSmoked = smoked
	}
	// Out of the smoke (or on someone else): the next time it goes into smoke starts a new track.
	if ( !bestSmoked )
		brain.smokeTrackUntil = 0.0
	brain.inSmokeAim = bestSmoked

	if ( best != null )
	{
		if ( best != brain.target )
		{
			// Going back to a target we switched away from a moment ago: we know where it is.
			local quick = best == brain.droppedTarget && now - brain.droppedTargetTime < BOT_TARGET_REACQUIRE_TIME
			if ( brain.target != null )
			{
				brain.droppedTarget = brain.target
				brain.droppedTargetTime = now
			}
			brain.targetAcquiredTime = now
			brain.reactionTime = RollReactionTime( bot, brain, best ) * ( quick ? BOT_TARGET_REACQUIRE_SCALE : 1.0 )
			if ( !brain.loggedFOTarget && IsFOAirTarget( best ) )
			{
				brain.loggedFOTarget = true
				if ( "PilotBotsLog" in getroottable() )
					PilotBotsLog( "BotAI: " + bot.GetPlayerName() + " targets Frontier Overhaul " + ( ( "combatDrone" in best.s ) ? "combat drone" : "gunship" )
						+ " at " + Distance( bot.GetOrigin(), best.GetOrigin() ).tointeger() + " u" )
			}
		}
		brain.targetAimOffset = bestPoint != null ? bestPoint - best.GetOrigin() : null
		brain.target = best
		brain.targetLastSeenPos = best.GetOrigin()
		brain.targetLastSeenVel = best.GetVelocity()
		brain.targetLastSeenTime = Time()
		// Seen by one, known to the team.
		ReportIntel( IntelKey( bot ), best, best.GetOrigin() )
	}
	else if ( brain.target != null && ( !IsAlive( brain.target ) || Time() - brain.targetLastSeenTime > brain.targetMemory
		|| ( inTitan && IsInBubbleShield( brain.target ) )
		|| ( !inTitan && brain.evac != null && IsTitanEntity( brain.target ) )
		|| ( inTitan && brain.target.IsPlayer() && brain.target.GetTitanSoulBeingRodeoed() == bot.GetTitanSoul() ) ) )
	{
		brain.target = null
		brain.targetLastSeenPos = null
		brain.targetLastSeenVel = null
		brain.targetAimOffset = null
		brain.flankFor = null	// a new engagement can be flanked again
	}

	if ( !inTitan )
	{
		UpdateRiderRescue( bot, brain )
		// Switched away above and handed back to the same rider by the override: still the same
		// target, so its reaction time keeps running (restarted every tick, the bot never fired).
		if ( brain.target == prevTarget )
		{
			brain.targetAcquiredTime = prevAcquiredTime
			brain.reactionTime = prevReactionTime
		}
	}
}

// Hopped out because of a rider (see UpdateRodeoDefense): that rider is the target, ahead of
// anything else. Once in sight it's shot; until then it's kept as a remembered target so the
// bot walks around the titan to get a line on it instead of wandering off.
// True when there is such a rider (it's the target now), false otherwise.
function UpdatePetRiderTarget( bot, brain )
{
	local petTitan = bot.GetPetTitan()
	if ( !IsValid( petTitan ) || !IsAlive( petTitan ) )
		return false
	local petSoul = petTitan.GetTitanSoul()
	local rider = IsValid( petSoul ) ? petSoul.GetRiderEnt() : null
	if ( !IsValid( rider ) || !IsAlive( rider ) || !BotIsEnemy( bot, rider ) || !rider.IsPlayer() )
		return false

	local now = Time()
	if ( brain.target != rider )
	{
		brain.target = rider
		brain.targetAcquiredTime = now
		brain.reactionTime = brain.skill.reaction * RandomFloat( 0.5, 0.9 )
	}
	brain.targetLastSeenPos = rider.GetOrigin()
	brain.targetLastSeenVel = petTitan.GetVelocity()	// the rider moves with the titan

	local seenPoint = GetRiderVisiblePoint( bot, bot.EyePosition(), rider )
	if ( seenPoint != null )
	{
		brain.targetLastSeenTime = now
		brain.targetAimOffset = seenPoint - rider.GetOrigin()
	}
	else
		brain.targetLastSeenTime = now - BOT_THINK_INTERVAL * 3	// known, but not in sight
	return true
}

// The point of a titan rider that is in sight from eye, or null. The head pokes out above the
// hatch even when the body is hidden behind the hull; a trace that ends on the titan itself
// doesn't count (shots there are absorbed by the titan, which may be our own team's).
function GetRiderVisiblePoint( bot, eye, rider )
{
	local soul = rider.GetTitanSoulBeingRodeoed()
	local titan = IsValid( soul ) ? soul.GetTitan() : null
	foreach ( point in [ rider.EyePosition(), rider.GetWorldSpaceCenter() ] )
	{
		local result = TraceLine( eye, point, bot, TRACE_MASK_SHOT, TRACE_COLLISION_GROUP_NONE )
		if ( result.hitEnt == rider || ( IsSightTraceClear( eye, point, result ) && ( !IsValid( titan ) || result.hitEnt != titan ) ) )
			return point
	}
	return null
}

// Nearest enemy pilot riding a titan of our team within BOT_RIDER_HELP_DIST:
// { rider, titan }, or null.
function FindFriendlyTitanRider( bot )
{
	local origin = bot.GetOrigin()
	local best = null
	local bestDist = BOT_RIDER_HELP_DIST
	foreach ( enemy in SidePlayers( EnemySide( bot ) ) )
	{
		if ( !IsAlive( enemy ) || !IsRodeoing( enemy ) )
			continue
		local soul = enemy.GetTitanSoulBeingRodeoed()
		local titan = soul.GetTitan()
		if ( !IsValid( titan ) || !IsAlive( titan ) || BotIsEnemy( bot, titan ) )
			continue
		local dist = Distance( origin, enemy.GetOrigin() )
		if ( dist < bestDist )
		{
			best = { rider = enemy, titan = titan }
			bestDist = dist
		}
	}
	return best
}

// Where to stand for a line on a rider the titan's hull hides: out from the titan on the rider's
// side (behind the titan when the rider is right over its center), BOT_RIDER_ANGLE_DIST away.
function GetRiderAnglePoint( titan, rider )
{
	local titanPos = titan.GetOrigin()
	local out = Normalize2D( rider.GetOrigin() - titanPos )
	if ( Length2D( out ) < 0.5 )
		out = Normalize2D( titan.GetForwardVector() * -1.0 )
	return titanPos + out * BOT_RIDER_ANGLE_DIST
}

// On foot: an enemy riding one of our team's titans is shot off it, whoever's titan it is (the
// titan's own pilot has UpdatePetRiderTarget for its auto-titan, run first). With no line on the
// rider (the hull hides it), it's kept as a remembered target and ChooseAction's "rescue" walks
// the bot round to an angle (rescuePoint). An enemy pilot in sight close by is fought first.
function UpdateRiderRescue( bot, brain )
{
	if ( brain.evac != null || UpdatePetRiderTarget( bot, brain ) )
	{
		brain.rescueRider = null
		brain.rescueTitan = null
		brain.rescuePoint = null
		return
	}

	local now = Time()
	// The rider we're after got off, died, or the titan did.
	if ( brain.rescueRider != null )
	{
		local still = IsValid( brain.rescueRider ) && IsAlive( brain.rescueRider )
			&& IsValid( brain.rescueTitan ) && IsAlive( brain.rescueTitan )
		if ( still )
		{
			local soul = brain.rescueRider.GetTitanSoulBeingRodeoed()
			still = IsValid( soul ) && soul.GetTitan() == brain.rescueTitan
		}
		if ( !still )
		{
			brain.rescueRider = null
			brain.rescueTitan = null
			brain.rescuePoint = null
		}
	}

	if ( now >= brain.nextRiderScan )
	{
		brain.nextRiderScan = now + BOT_RIDER_SCAN_INTERVAL
		local found = FindFriendlyTitanRider( bot )
		if ( found == null )
		{
			brain.rescueRider = null
			brain.rescueTitan = null
			brain.rescuePoint = null
		}
		else if ( found.rider != brain.rescueRider )
		{
			brain.rescueRider = found.rider
			brain.rescueTitan = found.titan
			brain.rescuePoint = null
		}
	}
	if ( brain.rescueRider == null )
		return

	local rider = brain.rescueRider
	local titan = brain.rescueTitan
	if ( brain.rescuePoint == null || now >= brain.nextRescuePointTime )
	{
		brain.rescuePoint = GetRiderAnglePoint( titan, rider )
		brain.nextRescuePointTime = now + BOT_RIDER_ANGLE_REFRESH
	}

	// UpdateTarget already has it in sight this tick.
	local target = brain.target
	if ( target == rider && brain.targetLastSeenTime >= now )
		return
	// An enemy pilot in sight close by would shoot us in the back: that fight comes first.
	if ( target != null && target != rider && IsValid( target ) && target.IsPlayer() && !target.IsTitan()
		&& brain.targetLastSeenTime >= now && Distance( bot.GetOrigin(), target.GetOrigin() ) < BOT_RIDER_KEEP_PILOT_DIST )
		return

	if ( target != rider )
	{
		brain.target = rider
		brain.targetAcquiredTime = now
		brain.reactionTime = RollReactionTime( bot, brain, rider )
	}
	brain.targetLastSeenPos = rider.GetOrigin()
	brain.targetLastSeenVel = titan.GetVelocity()	// the rider moves with the titan
	local seenPoint = GetRiderVisiblePoint( bot, bot.EyePosition(), rider )
	if ( seenPoint != null )
	{
		brain.targetLastSeenTime = now
		brain.targetAimOffset = seenPoint - rider.GetOrigin()
	}
	else
		brain.targetLastSeenTime = now - BOT_THINK_INTERVAL * 3	// known, but not in sight
}

// Enemy grunts and spectres within radius (an int; -1 = whole map).
function GetEnemyNPCs( enemyTeam, origin, radius )
{
	local npcs = SideNPCs( "npc_soldier", enemyTeam, origin, radius )
	npcs.extend( SideNPCs( "npc_spectre", enemyTeam, origin, radius ) )
	return npcs
}

// More things to shoot at, for target picking only (UpdateTarget; the grenade and Frontier Defense uses of
// GetEnemyNPCs are left alone): sentry turrets that can be hurt, and what Frontier Overhaul adds:
// - combat drones: a prop_dynamic with a fake health pool (s.combatDrone, s.fakeHealth), listed by FO in
//   level.combatDronesManagedEntArrayID. Its gun is an invulnerable turret: the drone is what's shot.
// - gunships: an npc_dropship marked s.dogfighter (its guns are invulnerable turrets too).
// FO's NPC pilots are npc_soldier and its NPC titans npc_titan, already in the candidates.
function GetEnemyExtraTargets( enemyTeam, origin, range )
{
	local radius = range.tointeger()
	local targets = []
	foreach ( turret in SideNPCs( "npc_turret_sentry", enemyTeam, origin, radius ) )
	{
		if ( !turret.IsInvulnerable() )
			targets.append( turret )
	}
	foreach ( ship in SideNPCs( "npc_dropship", enemyTeam, origin, radius ) )
	{
		if ( ( "dogfighter" in ship.s ) && !ship.IsInvulnerable() )
			targets.append( ship )
	}
	if ( "combatDronesManagedEntArrayID" in level )
	{
		foreach ( drone in GetScriptManagedEntArray( level.combatDronesManagedEntArrayID ) )
		{
			if ( !IsValid( drone ) || !IsOnSide( drone, enemyTeam ) || !( "fakeHealth" in drone.s ) || drone.s.fakeHealth <= 0 )
				continue
			if ( Distance( origin, drone.GetOrigin() ) < range )
				targets.append( drone )
		}
	}
	return targets
}

// A Frontier Overhaul combat drone or gunship (see GetEnemyExtraTargets).
function IsFOAirTarget( ent )
{
	return IsValid( ent ) && ( ( "combatDrone" in ent.s ) || ( "dogfighter" in ent.s ) )
}

// Frontier Overhaul's drones and gunships shoot with a hidden, invulnerable sentry turret: the one to look at,
// chase and shoot is what carries it. Anything else comes back as it is.
function GetHiddenGunOwner( ent )
{
	if ( !IsValid( ent ) || ent.GetClassname() != "npc_turret_sentry" )
		return ent
	foreach ( key in [ "droneOwner", "gunshipOwner" ] )
	{
		if ( ( key in ent.s ) && IsValid( ent.s[ key ] ) )
			return ent.s[ key ]
	}
	return ent
}

// How dangerous one enemy NPC is to a pilot (BOT_NPC_DANGER_*), before the AI lethality. 0: not counted (titans
// and suicide spectres have their own rules).
function GetNPCDanger( npc )
{
	if ( IsFOAirTarget( npc ) )
		return ( "dogfighter" in npc.s ) ? BOT_NPC_DANGER_GUNSHIP : BOT_NPC_DANGER_DRONE
	switch ( npc.GetClassname() )
	{
		case "npc_soldier":
			if ( ( ( "isPilot" in npc.s ) && npc.s.isPilot ) || ( ( "isGhostPilot" in npc.s ) && npc.s.isGhostPilot ) )
				return BOT_NPC_DANGER_PILOT
			if ( ( "isCaptain" in npc.s ) && npc.s.isCaptain )
				return BOT_NPC_DANGER_CAPTAIN
			return BOT_NPC_DANGER_GRUNT
		case "npc_spectre":
			return IsBotSuicideSpectre( npc ) ? 0.0 : BOT_NPC_DANGER_SPECTRE
		case "npc_turret_sentry":
			// (Attrition turns the map's turrets off: one that is after nobody is no danger.)
			return IsValid( npc.GetEnemy() ) ? BOT_NPC_DANGER_TURRET : 0.0
	}
	return 0.0
}

function GetNPCLethalityScale()
{
	switch ( Riff_AILethality() )
	{
		case eAILethality.High:
			return BOT_NPC_DANGER_HIGH
		case eAILethality.VeryHigh:
			return BOT_NPC_DANGER_VERY_HIGH
	}
	return 1.0
}

// Who an NPC is after, or null.
function GetNPCTarget( npc )
{
	if ( "combatDrone" in npc.s )
		return ( "droneTarget" in npc.s ) ? npc.s.droneTarget : null
	return npc.GetEnemy()
}

// The enemy NPCs with a line on this pilot, when together they are more than fodder: { danger, ent, pos } (the one
// that counts most, and where it is), or null. Looked up every BOT_NPC_DANGER_INTERVAL.
function GetNPCThreat( bot, brain )
{
	local now = Time()
	if ( now < brain.nextNPCThreat )
	{
		local known = brain.npcThreat
		return known != null && IsValid( known.ent ) ? known : null
	}
	brain.nextNPCThreat = now + BOT_NPC_DANGER_INTERVAL
	brain.npcThreat = null
	// (Frontier Defense: holding the harvester against them is the whole job.)
	if ( IsFrontierDefense() || bot.IsTitan() )
		return null

	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()
	local enemyTeam = EnemySide( bot )
	local npcs = GetEnemyExtraTargets( enemyTeam, eye, BOT_NPC_DANGER_AIR_RADIUS )
	npcs.extend( GetEnemyNPCs( enemyTeam, origin, BOT_NPC_DANGER_RADIUS ) )
	local scale = GetNPCLethalityScale()
	local total = 0.0
	local worst = null
	local worstScore = 0.0
	local traces = 0
	foreach ( npc in npcs )
	{
		if ( !IsAlive( npc ) )
			continue
		local danger = GetNPCDanger( npc ) * scale
		if ( danger <= 0.0 )
			continue
		if ( GetNPCTarget( npc ) != bot )
			danger *= BOT_NPC_DANGER_IDLE
		if ( traces >= BOT_NPC_DANGER_TRACES )
			break
		traces++
		if ( !CanSee( bot, eye, npc ) )
			continue
		total += danger
		local score = danger / ( 500.0 + Distance( origin, npc.GetOrigin() ) )
		if ( worst == null || score > worstScore )
		{
			worst = npc
			worstScore = score
		}
	}
	if ( worst != null && total >= BOT_NPC_DANGER_MIN )
		brain.npcThreat = { danger = total, ent = worst, pos = worst.GetOrigin() }
	return brain.npcThreat
}

// Against dangerous NPCs: keep back (weapon range, cover) or push right in on them? By what has worked.
function WantsNPCStandoff( bot, brain, threat )
{
	local now = Time()
	if ( now < brain.npcFightUntil )
		return brain.npcStandoff
	local push = brain.temperament == "aggressive" ? 0.45 : 0.3
	local option = PickTactic( bot, brain, "group", [ "range", "push" ], [ 1.0 - push, push ], threat.ent )
	FollowTactic( bot, "group", option, threat.ent, BOT_TACTIC_FOLLOW )
	brain.npcStandoff = option == "range"
	brain.npcFightUntil = now + BOT_NPC_FIGHT_HOLD
	return brain.npcStandoff
}

// False for a cloaked enemy the bot can't make out: past BOT_CLOAK_SPOT_DIST (less from a titan),
// farther when it's moving fast or has just shot us. Uncloaked enemies are always true.
function CanSpotCloaked( bot, brain, enemy, dist, inTitan )
{
	// (A Frontier Overhaul drone is a prop: it has no cloak, nor the function to ask.)
	if ( !enemy.IsPlayer() && !enemy.IsNPC() )
		return true
	if ( IsTitanEntity( enemy ) || !IsCloaked( enemy ) )
		return true
	local spot = inTitan ? BOT_CLOAK_SPOT_DIST_TITAN : BOT_CLOAK_SPOT_DIST
	// (Not from a cockpit: a cloaked pilot leaping for the hatch always moves fast, and the titan
	// saw and punched every one of them.)
	if ( !inTitan && enemy.GetVelocity().Length() > BOT_CLOAK_MOVING_SPEED )
		spot *= BOT_CLOAK_MOVING_SCALE
	if ( enemy == brain.lastAttacker && Time() - brain.lastAttackerTime < BOT_CLOAK_ATTACKER_TIME )
		spot *= BOT_CLOAK_ATTACKER_SCALE
	return dist < spot
}

// Electric smoke clouds (root table: the ElectricSmokescreen wrapper runs from the weapon's scope).
// A cloud noted from damage is merged into one already known nearby instead of piling up.
::PilotBots_NoteSmoke <- function( pos, lifetime, fromDamage = false )
{
	local now = Time()
	local clouds = ::PilotBots_SmokeClouds
	for ( local i = clouds.len() - 1; i >= 0; i-- )
	{
		if ( clouds[i].until < now )
			clouds.remove( i )
	}
	if ( fromDamage )
	{
		foreach ( cloud in clouds )
		{
			if ( Distance( cloud.pos, pos ) < BOT_SMOKE_CLOUD_RADIUS )
				return
		}
		lifetime = 2.0	// damage keeps coming while it lasts, each hit notes it again
	}
	if ( lifetime == null )
		lifetime = BOT_SMOKE_CLOUD_LIFETIME
	clouds.append( { pos = pos, until = now + lifetime - BOT_SMOKE_CLOUD_FADE } )
}

// True when the line from -> to passes through (or starts/ends in) live electric smoke. The cloud is
// taken as a squashed sphere around where it went off; a target within BOT_SMOKE_SEE_CLOSE is still seen.
function IsSmokeBetween( from, to )
{
	local clouds = ::PilotBots_SmokeClouds
	if ( clouds.len() == 0 )
		return false
	local delta = to - from
	if ( delta.Length() < BOT_SMOKE_SEE_CLOSE )
		return false
	local now = Time()
	local halfHeight = ( BOT_SMOKE_CLOUD_HEIGHT + BOT_SMOKE_CLOUD_BELOW ) * 0.5
	local zScale = BOT_SMOKE_CLOUD_RADIUS / halfHeight
	foreach ( cloud in clouds )
	{
		if ( cloud.until < now )
			continue
		local center = cloud.pos + Vector( 0, 0, BOT_SMOKE_CLOUD_HEIGHT - halfHeight )
		// z stretched so the cloud is a sphere of BOT_SMOKE_CLOUD_RADIUS; closest point of the segment.
		local a = Vector( from.x - center.x, from.y - center.y, ( from.z - center.z ) * zScale )
		local d = Vector( delta.x, delta.y, delta.z * zScale )
		local dd = d.Dot( d )
		local t = dd > 0.001 ? BotClamp( -a.Dot( d ) / dd, 0.0, 1.0 ) : 0.0
		local closest = a + d * t
		if ( closest.Dot( closest ) < BOT_SMOKE_CLOUD_RADIUS * BOT_SMOKE_CLOUD_RADIUS )
			return true
	}
	return false
}

// Every electric smoke goes through ElectricSmokescreen( owner, lifetime, weapon ) (Globalized from
// superbar/smokescreen). Wrapped once per VM; the wrapper notes the cloud and runs the real one.
function InstallSmokeWatch()
{
	if ( !( "PilotBots_SmokeClouds" in getroottable() ) )
		::PilotBots_SmokeClouds <- []
	::PilotBots_SmokeClouds.clear()	// a new map
	if ( !( "ElectricSmokescreen" in getroottable() ) )
	{
		if ( "PilotBots_Log" in getroottable() )
			PilotBots_Log( "ElectricSmokescreen not global: smoke noted from damage only" )
		return
	}
	if ( "PilotBots_Orig_ElectricSmokescreen" in getroottable() )
		return
	::PilotBots_Orig_ElectricSmokescreen <- ElectricSmokescreen
	// Runs as the caller's thread (it waits out the smoke), so the real one is called directly: a
	// native call in between (acall) couldn't be suspended through.
	::ElectricSmokescreen <- function( owner, lifetime = null, weapon = null )
	{
		if ( IsValid( owner ) )
			PilotBots_NoteSmoke( owner.GetOrigin(), lifetime != null ? lifetime.tofloat() : null )
		if ( weapon != null )
			return PilotBots_Orig_ElectricSmokescreen( owner, lifetime, weapon )
		if ( lifetime != null )
			return PilotBots_Orig_ElectricSmokescreen( owner, lifetime )
		return PilotBots_Orig_ElectricSmokescreen( owner )
	}
	if ( "PilotBots_Log" in getroottable() )
		PilotBots_Log( "electric smoke watch installed" )
}

function CanSee( bot, eye, enemy )
{
	local center = enemy.GetWorldSpaceCenter()
	local result = TraceLine( eye, center, bot, TRACE_MASK_SHOT, TRACE_COLLISION_GROUP_NONE )
	return result.hitEnt == enemy || IsSightTraceClear( eye, center, result )
}

// A sight trace that didn't hit the enemy still counts when it stopped (almost) at the point.
// Not by fraction: "99% of the way" was 40 units short at sight range, so an enemy standing just
// behind a wall or a rim (the Runoff canal) counted as in sight, and bots below stood shooting
// at the wall, held in the fight, instead of moving on.
function IsSightTraceClear( from, to, result )
{
	return result.fraction >= 1.0 || ( 1.0 - result.fraction ) * Distance( from, to ) <= BOT_SIGHT_TRACE_SLACK
}

// The point of enemy in sight from eye, or null: its center, else (with tryHead) its head. A pilot
// up on a roof behind the parapet, or ducked behind a low wall, only shows its head: the center
// trace alone called it hidden, so bots below never shot back at it.
function GetVisibleTargetPoint( bot, eye, enemy, tryHead )
{
	local center = enemy.GetWorldSpaceCenter()
	local result = TraceLine( eye, center, bot, TRACE_MASK_SHOT, TRACE_COLLISION_GROUP_NONE )
	if ( result.hitEnt == enemy || IsSightTraceClear( eye, center, result ) )
		return center
	if ( !tryHead )
		return null
	local origin = enemy.GetOrigin()
	local head = enemy.IsPlayer() ? enemy.EyePosition() : origin + ( center - origin ) * BOT_SIGHT_HEAD_SCALE
	result = TraceLine( eye, head, bot, TRACE_MASK_SHOT, TRACE_COLLISION_GROUP_NONE )
	if ( result.hitEnt == enemy || IsSightTraceClear( eye, head, result ) )
		return head
	return null
}

//---------------------------------------------------------
// Titans
//---------------------------------------------------------
function UpdateTitanDecisions( bot, brain, isTitan, hasVisibleTarget )
{
	UpdateOnFootTask( bot, brain, isTitan )

	if ( isTitan )
	{
		brain.titanCallAt = null
		if ( brain.footTask != null && TryLeaveTitanForTask( bot, brain, hasVisibleTarget ) )
			return
		local doomed = false
		try { doomed = bot.GetDoomedState() }
		catch ( e ) {}
		if ( !doomed )
			brain.ejectAt = null
		// Modes without ejecting (Titan Brawl: Riff_ForceTitanExitEnabled Never): TitanEjectPlayer doesn't
		// check the riff itself, only the eject button does, so the bot rides it down.
		else if ( !brain.ejected && !Riff_TitanEjectIsDisabled() )
		{
			local now = Time()
			if ( brain.ejectAt == null )
				brain.ejectAt = now + RandomFloat( BOT_EJECT_DOOMED_DELAY_MIN, BOT_EJECT_DOOMED_DELAY_MAX )
			if ( now >= brain.ejectAt || bot.GetHealth() < bot.GetMaxHealth() * BOT_EJECT_DOOMED_FRAC )
			{
				brain.ejected = true
				printt( "BotAI:", bot.GetPlayerName(), "ejecting from a doomed titan, health", bot.GetHealth(), "of", bot.GetMaxHealth() )
				thread TitanEjectPlayer( bot )
				return
			}
		}
		UpdateRodeoDefense( bot, brain )
		return
	}

	brain.ejected = false
	brain.ejectAt = null
	brain.rodeoRetreat = false
	brain.rodeoStartTime = null

	// Escaping on the evac ship: no climbing back into a titan, no calling one in.
	if ( brain.evac != null )
		return

	local petTitan = bot.GetPetTitan()
	if ( IsAlive( petTitan ) )
	{
		// Don't climb back in while an enemy is still riding it: deal with them first.
		local petSoul = petTitan.GetTitanSoul()
		local rider = IsValid( petSoul ) ? petSoul.GetRiderEnt() : null
		local enemyRider = IsValid( rider ) && BotIsEnemy( bot, rider )
		// (Never the titan we're being spawned into: see the wait at the top of BotThink.)
		if ( bot.isSpawning == petTitan )
			return
		// Not in the middle of another synced action (a rodeo mount, an execution, a hack) or attached to
		// something: the human use button can't start an embark then either, and calling it from there
		// broke the embark half-way (context action already set, the titan's soul gone) and left the bot stuck.
		if ( bot.ContextAction_IsActive() || bot.ContextAction_IsBusy() || IsValid( bot.GetParent() ) )
		{
			if ( Distance( bot.GetOrigin(), petTitan.GetOrigin() ) < BOT_EMBARK_DIST )
				BotTestLog( bot.GetPlayerName() + " next to its titan but busy (context action " + bot.ContextAction_IsActive()
					+ ", busy " + bot.ContextAction_IsBusy() + ", parent " + BotTestName( bot.GetParent() ) + "): no embark" )
			return
		}
		if ( brain.rodeoTarget == petTitan )
		{
			brain.rodeoTarget = null
			brain.rodeoFriendly = false
		}
		if ( !enemyRider && brain.footTask == null && Distance( bot.GetOrigin(), petTitan.GetOrigin() ) < BOT_EMBARK_DIST && PlayerCanEmbarkTitan( bot, petTitan ) )
			PlayerLungesToEmbark( bot, petTitan )
		return
	}

	// Same build timer as humans (IsReplacementTitanAvailable is always true for bots, so it can't gate this).
	if ( !bot.IsTitanReady() )
	{
		brain.titanCallAt = null
		return
	}

	// Meter just filled: pick when this bot will actually drop it.
	local now = Time()
	if ( brain.titanCallAt == null )
	{
		brain.titanCallAt = now + RandomFloat( BOT_TITAN_CALL_DELAY_MIN, BOT_TITAN_CALL_DELAY_MAX )
		brain.titanHoldForEnemy = RandomInt( 4 ) == 0
		brain.titanReadySince = now
		brain.nextTitanBalanceCheck = 0.0
		// A captain drops its titan as soon as it has one (no waiting, no saving it; see BotCaptainThread).
		if ( IsBotCaptainBrain( bot ) )
		{
			brain.titanCallAt = now
			brain.titanHoldForEnemy = false
		}
	}

	// Team balance: a team with fewer titans out than the other calls its own in straight away (no
	// waiting, no saving it for later); a team already well ahead in titans holds its bots' calls for a
	// while. Otherwise the side that got its titans out first keeps stomping the other one.
	if ( now >= brain.nextTitanBalanceCheck )
	{
		brain.nextTitanBalanceCheck = now + BOT_TITAN_BALANCE_CHECK
		brain.titanLead = GetTeamTitanLead( bot )
	}
	if ( brain.titanLead < 0 )
	{
		// Behind: drop the long random wait (a short retry / back-off still applies).
		brain.titanHoldForEnemy = false
		if ( brain.titanCallAt > now + BOT_TITAN_CALL_RETRY )
			brain.titanCallAt = now
	}
	else if ( brain.titanLead >= BOT_TITAN_LEAD_HOLD && now - brain.titanReadySince < BOT_TITAN_LEAD_HOLD_MAX && !IsBotCaptainBrain( bot ) )
		return

	if ( now < brain.titanCallAt )
		return

	// Some bots save the titan for when they spot an enemy, but never forever.
	if ( brain.titanHoldForEnemy && !hasVisibleTarget && now < brain.titanCallAt + BOT_TITAN_HOLD_FOR_ENEMY )
		return

	local enemyTooClose = hasVisibleTarget && Distance( bot.GetOrigin(), brain.target.GetOrigin() ) < BOT_TITAN_CALL_SAFE_DIST
	if ( brain.fleeing || enemyTooClose )
	{
		brain.titanCallAt = Time() + RandomFloat( 3.0, 10.0 )
		brain.titanHoldForEnemy = false
		return
	}

	brain.titanCallAt = Time() + BOT_TITAN_CALL_RETRY	// retried if the call doesn't go through
	brain.titanHoldForEnemy = false
	if ( IsReplacementTitanAvailable( bot ) )
		ClientCommand_ReplacementTitan( bot )
}

// Our titan tactical: a charge spent since last tick (the clip dropped) means it just went off,
// so the electric smoke's spot is remembered. Our particle wall is looked up while it's up.
function UpdateTitanTactical( bot, brain )
{
	local tactical = bot.GetOffhandWeapon( 1 )
	if ( !IsValid( tactical ) )
	{
		brain.shieldWall = null
		return
	}

	local now = Time()
	local name = tactical.GetWeaponClassName()
	local clip = tactical.GetWeaponPrimaryClipCount()
	if ( clip < brain.tacticalClip && name == "mp_titanability_smoke" )
	{
		brain.smokePos = bot.GetOrigin()
		brain.smokeUntil = now + BOT_SMOKE_DURATION
	}
	brain.tacticalClip = clip

	if ( name != "mp_titanability_bubble_shield" )
	{
		brain.shieldWall = null
		return
	}
	if ( IsValid( brain.shieldWall ) || now < brain.nextShieldWallScan )
		return
	brain.nextShieldWallScan = now + BOT_SHIELD_WALL_SCAN_INTERVAL
	brain.shieldWall = FindOwnShieldWall( bot )
}

// The particle wall is a vortex_sphere owned by the titan that put it up (a titan with the wall
// has no vortex shield, so nothing else of ours can match).
function FindOwnShieldWall( bot )
{
	foreach ( ent in GetEntArrayByClass_Expensive( "vortex_sphere" ) )
	{
		if ( IsValid( ent ) && ent.GetOwner() == bot )
			return ent
	}
	return null
}

// Our electric smoke is still going and an enemy pilot is riding us: stay in the smoke, it's what
// kills the rider (dashing or walking out of it just lets them keep shooting).
function IsHoldingInSmoke( bot, brain )
{
	if ( brain.smokePos == null || Time() > brain.smokeUntil )
		return false
	local soul = bot.GetTitanSoul()
	local rider = IsValid( soul ) ? soul.GetRiderEnt() : null
	return IsValid( rider ) && BotIsEnemy( bot, rider )
}

// Where a titan should be moving to hold its ground, or null to move as usual: back into our
// electric smoke while a rider is on, or behind our particle wall while fighting.
// A zero vector means stand still.
function GetTitanHoldMove( bot, brain )
{
	local origin = bot.GetOrigin()

	if ( IsHoldingInSmoke( bot, brain ) )
	{
		local toSmoke = brain.smokePos - origin
		toSmoke = Vector( toSmoke.x, toSmoke.y, 0 )
		return Length2D( toSmoke ) > BOT_SMOKE_STAY_RADIUS ? toSmoke : Vector( 0, 0, 0 )
	}

	// A pilot about to jump on us has to be punched, and a lost fight run from, wall or not.
	local wall = brain.shieldWall
	if ( brain.swatting || brain.fleeing || !IsValid( wall ) || brain.target == null || !IsValid( brain.target ) )
		return null
	local wallPos = wall.GetOrigin()
	if ( Distance( origin, wallPos ) > BOT_SHIELD_WALL_MAX_DIST )
		return null

	// Behind the wall as seen from the target, whichever way the wall faces: the wall stays between
	// us and them. Side-step along it so we're not a still target.
	local fromTarget = wallPos - brain.target.GetOrigin()
	fromTarget = Vector( fromTarget.x, fromTarget.y, 0 )
	local len = Length2D( fromTarget )
	if ( len < 1.0 )
		return null
	fromTarget = fromTarget * ( 1.0 / len )
	local along = Vector( -fromTarget.y, fromTarget.x, 0 )

	if ( Time() > brain.nextStrafeFlip )
	{
		brain.strafeDir = -brain.strafeDir
		brain.nextStrafeFlip = Time() + RandomFloat( 0.8, 1.6 )
	}
	local lateral = BotClamp( ( origin - wallPos ).Dot( along ) + brain.strafeDir * 60.0, -BOT_SHIELD_WALL_STRAFE, BOT_SHIELD_WALL_STRAFE )
	local spot = wallPos + fromTarget * BOT_SHIELD_WALL_COVER_DIST + along * lateral
	local toSpot = spot - origin
	return Vector( toSpot.x, toSpot.y, 0 )
}

// An enemy pilot is riding our titan: electric smoke if we have it charged, otherwise (or once the
// smoke is over and the rider is still on) hop out and shoot the rider off (see UpdatePetRiderTarget).
// No dashing with a rider on: it never shakes one off (see UpdateTitanDash).
function UpdateRodeoDefense( bot, brain )
{
	local soul = bot.GetTitanSoul()
	local rider = IsValid( soul ) ? soul.GetRiderEnt() : null
	if ( !IsValid( rider ) || !BotIsEnemy( bot, rider ) )
	{
		brain.rodeoStartTime = null
		brain.rodeoRetreat = false
		return
	}

	local now = Time()
	local tactical = bot.GetOffhandWeapon( 1 )
	local hasSmoke = IsValid( tactical ) && tactical.GetWeaponClassName() == "mp_titanability_smoke"
		&& tactical.GetWeaponPrimaryClipCount() > 0
	if ( brain.rodeoStartTime == null )
	{
		brain.rodeoStartTime = now
		brain.rodeoReaction = RandomFloat( BOT_RODEO_REACTION_MIN, BOT_RODEO_REACTION_MAX ) * brain.lethality.titan.rodeoReactionScale
			+ ( hasSmoke ? BOT_RODEO_SMOKE_GRACE : 0.0 )
		brain.nextRodeoSmokeTime = now + RandomFloat( 0.2, 0.5 )
		// The rider can be an NPC (spectre rodeos in Frontier Overhaul), which has no player name.
		printt( "BotAI:", bot.GetPlayerName(), "is being rodeoed by", BotAI_DbgEnt( rider ) )
	}

	if ( hasSmoke && now > brain.nextRodeoSmokeTime )
	{
		BotPressButtons( bot, BOT_IN_OFFHAND_TACTICAL )
		brain.nextRodeoSmokeTime = now + BOT_RODEO_SMOKE_RETRY
	}

	// The smoke is up: stay in it and let it work (see GetTitanHoldMove), no hopping out or dashing.
	if ( IsHoldingInSmoke( bot, brain ) )
		return

	if ( now - brain.rodeoStartTime < brain.rodeoReaction )
		return

	// No hopping out in this mode (Titan Brawl): smoke is all there is, the fight goes on.
	if ( Riff_TitanExitIsDisabled() )
		return

	// A captain never leaves its titan for a rider: electric smoke (above) is its only answer, and the fight goes on.
	if ( IsBotCaptainBrain( bot ) )
	{
		if ( !( "rodeoStayLogged" in brain ) || !brain.rodeoStayLogged )
		{
			brain.rodeoStayLogged <- true
			printt( "BotAI:", bot.GetPlayerName(), "is a captain: rider on, staying in the titan" )
			if ( "PilotBotsLog" in getroottable() )
				PilotBotsLog( "BotAI: captain " + bot.GetPlayerName() + " has a rider on, staying in the titan" )
		}
		return
	}

	// Still fighting an enemy titan: hopping out now leaves our pilot on foot in front of it. Win
	// the fight first, or (losing it) back off out of its sight, and only then hop out.
	local fightTitan = FindRodeoFightTitan( bot, brain )
	if ( fightTitan != null )
	{
		// (UpdateTarget already skips the rider on our back, so the fight goes on as usual.)
		if ( !brain.rodeoRetreat && ShouldFinishTitanFight( bot, fightTitan ) )
			return
		if ( !brain.rodeoRetreat )
			printt( "BotAI:", bot.GetPlayerName(), "rider on, backing off from", BotAI_DbgEnt( fightTitan ), "before hopping out" )
		brain.rodeoRetreat = true
		if ( !brain.fleeingNuke && ( !brain.fleeing || brain.fleeUntil - now < 0.5 ) )
			StartFleeing( bot, brain, fightTitan.GetOrigin(), RandomFloat( BOT_RODEO_RETREAT_MIN, BOT_RODEO_RETREAT_MAX ), false )
		return
	}
	if ( brain.rodeoRetreat )
	{
		brain.rodeoRetreat = false
		if ( brain.fleeing && !brain.fleeDirect )
			StopFleeing( brain )
	}

	// Same as the TitanDisembark client command (which isn't globalized), minus the HUD callback.
	// Once per BOT_RODEO_HOP_GAP: a hop out that went wrong (the game failed to make the titan, and we are
	// still in it with the rider on) must not be retried every think. That loop spawned titans until the game crashed.
	if ( now < brain.nextRodeoHopTime )
		return
	if ( PlayerCanDisembarkTitan( bot ) )
	{
		brain.rodeoStartTime = null
		brain.nextRodeoHopTime = now + BOT_RODEO_HOP_GAP
		printt( "BotAI:", bot.GetPlayerName(), "hopping out to shoot the rider" )
		bot.CockpitStartDisembark()
		thread PlayerDisembarksTitan( bot )
	}
	// (No dash while it can't hop out: a dash never shakes a rider off, and a rider jumping off
	// mid-dash gets hit by the moving hull.)
}

// The enemy titan we're still fighting (in sight within BOT_RODEO_FIGHT_DIST, or the titan target
// seen in the last BOT_RODEO_FIGHT_MEMORY), nearest first, or null.
function FindRodeoFightTitan( bot, brain )
{
	local now = Time()
	local target = brain.target
	if ( target != null && IsValid( target ) && IsAlive( target ) && IsTitanEntity( target )
		&& BotIsEnemy( bot, target ) && now - brain.targetLastSeenTime < BOT_RODEO_FIGHT_MEMORY
		&& Distance( bot.GetOrigin(), target.GetOrigin() ) < BOT_RODEO_FIGHT_DIST )
		return target

	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()
	local best = null
	local bestDist = BOT_RODEO_FIGHT_DIST * 1.0
	foreach ( titan in GetEnemyTitansNear( EnemySide( bot ), origin, BOT_RODEO_FIGHT_DIST ) )
	{
		if ( !IsAlive( titan ) )
			continue
		local dist = Distance( origin, titan.GetOrigin() )
		if ( dist < bestDist && CanSee( bot, eye, titan ) )
		{
			best = titan
			bestDist = dist
		}
	}
	return best
}

// Winning (or close to it) against enemyTitan: stay and finish it. A doomed enemy is always
// finished; doomed ourselves we never stay (the eject is coming anyway).
function ShouldFinishTitanFight( bot, enemyTitan )
{
	local ownDoomed = false
	local enemyDoomed = false
	try { ownDoomed = bot.GetDoomedState() }
	catch ( e ) {}
	try { enemyDoomed = enemyTitan.GetDoomedState() }
	catch ( e ) {}
	if ( enemyDoomed )
		return true
	if ( ownDoomed )
		return false
	local ownFrac = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )
	local enemyFrac = enemyTitan.GetHealth().tofloat() / max( enemyTitan.GetMaxHealth(), 1 )
	return enemyFrac <= ownFrac + BOT_RODEO_FIGHT_MARGIN
}

//---------------------------------------------------------
// Rodeo attacks
//---------------------------------------------------------
// Decide (rarely) to jump onto a nearby enemy titan; keep going until it works or stops making sense.
function UpdateRodeoAttempt( bot, brain, isTitan, hasVisibleTarget )
{
	if ( isTitan )
	{
		brain.rodeoTarget = null
		return null
	}

	local now = Time()
	if ( brain.rodeoTarget != null )
	{
		local titan = brain.rodeoTarget
		if ( !IsValid( titan ) || !IsAlive( titan ) || now > brain.rodeoGiveUpTime || brain.evac != null
			|| bot.GetHealth() < bot.GetMaxHealth() * BOT_RODEO_ABORT_HEALTH
			|| !IsValidTitanRodeoTarget( bot, titan ) )
		{
			brain.rodeoTarget = null
			brain.rodeoFriendly = false
			brain.nextRodeoDecisionTime = now + RandomFloat( BOT_RODEO_DECISION_MIN, BOT_RODEO_DECISION_MAX )
			return null
		}
		return titan
	}
	brain.rodeoFriendly = false

	local ride = TryFriendlyRide( bot, brain )
	if ( ride != null )
		return ride

	// Running from the titan itself is no reason not to jump on it instead (a grenade at our feet is).
	local fleeingTitan = brain.fleeing && brain.threatIsTitan && !brain.fleeDirect
	if ( now < brain.nextRodeoDecisionTime || !hasVisibleTarget || ( brain.fleeing && !fleeingTitan ) || brain.evac != null || !IsTitanEntity( brain.target ) )
		return null
	// Riding a nuke titan ends in its blast.
	if ( IsBotNukeTitan( brain.target ) )
		return null
	local dist = Distance( bot.GetOrigin(), brain.target.GetOrigin() )
	if ( dist > BOT_RODEO_MAX_START_DIST )
		return null

	// One roll per window, so most titan encounters stay gunfights. With nothing that hurts the
	// titan (or with it already on top of us) a rodeo is the answer far more often.
	local hasAntiTitan = GetBotUsableAntiTitanWeapon( bot ) != null
	local chance = brain.rodeoChance
	if ( !hasAntiTitan )
		chance += BOT_RODEO_NO_AT_BONUS
	if ( dist < BOT_TITAN_TOO_CLOSE_DIST )
		chance += BOT_RODEO_CLOSE_BONUS
	brain.nextRodeoDecisionTime = now + ( hasAntiTitan ? RandomFloat( BOT_RODEO_DECISION_MIN, BOT_RODEO_DECISION_MAX )
		: RandomFloat( BOT_RODEO_DECISION_NO_AT_MIN, BOT_RODEO_DECISION_NO_AT_MAX ) )
	if ( RandomInt( 100 ) >= chance || bot.GetHealth() < bot.GetMaxHealth() * BOT_RODEO_MIN_HEALTH )
		return null
	if ( !IsValidTitanRodeoTarget( bot, brain.target ) )
		return null

	if ( brain.fleeing )
		StopFleeing( brain )
	brain.rodeoTarget = brain.target
	brain.rodeoGiveUpTime = now + BOT_RODEO_APPROACH_TIMEOUT
	printt( "BotAI:", bot.GetPlayerName(), "going for a rodeo" )
	return brain.rodeoTarget
}

// Running away (not from a grenade) with a friendly titan right there: now and then, climb on it
// and let it carry us out. The only time a bot rides a friendly titan.
function TryFriendlyRide( bot, brain )
{
	local now = Time()
	if ( !brain.fleeing || brain.fleeDirect || brain.evac != null || now < brain.nextFriendlyRideTime )
		return null
	brain.nextFriendlyRideTime = now + BOT_RIDE_DECISION
	if ( RandomInt( 100 ) >= BOT_RIDE_CHANCE )
		return null

	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()
	// Never our own titan: we get in that one (UpdateTitanDecisions). Climbing on it started the rodeo
	// mount while the embark lunge went for the same titan; the embark failed half-way ("Already in the
	// middle of a context action") and the bot was stuck on the hull until it died.
	local petTitan = bot.GetPetTitan()
	foreach ( titan in GetTitansOfTeam( OwnSide( bot ), origin, BOT_RIDE_DIST ) )
	{
		if ( titan == petTitan || !IsAlive( titan ) || !IsValidTitanRodeoTarget( bot, titan ) || !CanSee( bot, eye, titan ) )
			continue
		local doomed = false
		try { doomed = titan.GetDoomedState() }
		catch ( e ) {}
		if ( doomed )
			continue

		StopFleeing( brain )
		brain.rodeoTarget = titan
		brain.rodeoFriendly = true
		brain.rodeoGiveUpTime = now + BOT_RIDE_APPROACH_TIMEOUT
		brain.rideLength = RandomFloat( BOT_RIDE_MIN_TIME, BOT_RIDE_MAX_TIME )
		printt( "BotAI:", bot.GetPlayerName(), "hitching a ride on a friendly titan to get away" )
		return titan
	}
	return null
}

// Sprint at the titan's hatch, jump for it and double jump if still below it. The engine
// attaches us once we're in the air close to the hatch and facing it.
function BotRodeoApproachTick( bot, brain, titan )
{
	// The anti-titan weapon is useless on the titan's back: get the primary out on the way there,
	// so it's already in hand when the ride starts.
	local active = bot.GetActiveWeapon()
	if ( !brain.rodeoFriendly && IsValid( active ) && IsAntiTitanWeapon( active ) && Time() > brain.nextRideSwitchTime )
		BotRequestRideWeapon( bot, brain, GetBotRodeoWeapon( bot ) )

	local origin = bot.GetOrigin()
	local hatch = GetTitanHijackOrigin( titan )
	local toHatch = hatch - origin
	AimAt( brain, bot.EyePosition(), hatch, false )

	local relative = MoveDirRelativeToView( toHatch, brain.yaw )
	local pressed = 0
	if ( bot.IsOnGround() )
	{
		brain.usedDoubleJump = false
		if ( Length2D( toHatch ) < BOT_RODEO_JUMP_DIST )
			pressed = BOT_IN_JUMP
	}
	else if ( !brain.usedDoubleJump && toHatch.z > 30.0 )
	{
		brain.usedDoubleJump = true
		pressed = BOT_IN_JUMP
	}

	BotSetInput( bot, relative.forward.tofloat(), relative.side.tofloat(), brain.pitch.tofloat(), brain.yaw.tofloat(), BOT_IN_SPEED )
	if ( pressed != 0 )
		BotPressButtons( bot, pressed )
}

// On the titan: get the anti-titan weapon away (it doesn't work from up here: the Archer needs
// ADS, the Charge Rifle a charge-and-release, and once empty it just keeps reloading), then keep
// shooting the primary into the hatch (trigger pulsed so semi-autos keep firing too), reload when
// dry, and jump off if it's getting us killed or the switch never goes through.
function BotRodeoRideTick( bot, brain, soul )
{
	brain.rodeoTarget = null
	local now = Time()

	// Epilogue evac: no ride is worth missing the ship. Off the titan (enemy or friendly), now.
	if ( brain.evac != null )
	{
		BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), 0 )
		BotPressButtons( bot, BOT_IN_JUMP )
		return
	}

	local titan = soul.GetTitan()
	if ( IsValid( titan ) && !BotIsEnemy( bot, titan ) )
	{
		BotFriendlyRideTick( bot, brain, titan )
		return
	}
	if ( IsValid( titan ) )
		AimAt( brain, bot.EyePosition(), GetRodeoAimPoint( titan ), false )

	// Not throttled by nextWeaponSwitchTime (UpdateWeaponChoice may have just set it seconds
	// ahead for the launcher): asked again every BOT_RODEO_SWITCH_RETRY until it's out.
	local active = bot.GetActiveWeapon()
	local onAntiTitan = IsValid( active ) && IsAntiTitanWeapon( active )
	// Still climbing on (weapon holstered by PlayerBeginsRodeo, the request from BotAI_OnRodeoStarted
	// comes out on its DeployWeapon): only ask once, no counting, and no holster/deploy of our own
	// that would pull the gun out in the middle of the climb.
	local climbing = brain.rideSince > 0.0 && now - brain.rideSince < BOT_RODEO_CLIMB_TIME
	if ( onAntiTitan && climbing && brain.rideSwitchTries == 0 )
	{
		BotRequestRideWeapon( bot, brain, GetBotRodeoWeapon( bot ) )
	}
	else if ( onAntiTitan && !climbing && now > brain.nextRideSwitchTime )
	{
		local weapon = GetBotRodeoWeapon( bot )
		// A few asks didn't do it: try the other gun every other time.
		if ( brain.rideSwitchTries >= BOT_RODEO_SWITCH_ALT_TRIES && brain.rideSwitchTries % 2 == 1 )
		{
			local primary = GetBotPilotPrimaryWeapon( bot )
			local other = weapon == primary ? GetPilotSideArmWeapon( bot ) : primary
			if ( other != null )
				weapon = other
		}
		// Still nothing: once, holster and redeploy around the request (the engine picks the
		// requested weapon on deploy, like the melee weapon catch does).
		if ( weapon != null && brain.rideSwitchTries >= BOT_RODEO_SWITCH_FORCE_TRIES && !brain.rideSwitchForced )
		{
			brain.rideSwitchForced = true
			printt( "BotAI:", bot.GetPlayerName(), "still has the anti-titan weapon on the titan, holstering to force", weapon.GetWeaponClassName() )
			bot.HolsterWeapon()
			BotRequestRideWeapon( bot, brain, weapon )
			bot.DeployWeapon()
		}
		else
		{
			BotRequestRideWeapon( bot, brain, weapon )
		}
	}

	// Only shoot (and reload) a gun that's out and done deploying: pulling the trigger or reloading
	// the launcher is what kept it in hand before.
	local ready = IsValid( active ) && !onAntiTitan && now - brain.weaponSwitchTime > BOT_WEAPON_DEPLOY_TIME
	local buttons = 0
	local pressed = 0
	if ( ready )
	{
		brain.rideFireToggle = !brain.rideFireToggle
		buttons = brain.rideFireToggle ? BOT_IN_ATTACK : 0
		pressed = UpdateReload( bot, brain, true )
	}

	if ( bot.GetHealth() < bot.GetMaxHealth() * BOT_RODEO_BAIL_HEALTH )
		pressed = pressed | BOT_IN_JUMP

	// Stuck with the launcher up here: we're just a target. Jump off and fight from the ground.
	local stuckOnLauncher = onAntiTitan && brain.rideSince > 0.0 && now - brain.rideSince > BOT_RODEO_SWITCH_GIVE_UP
	if ( stuckOnLauncher )
	{
		if ( !brain.rideGaveUp )
		{
			brain.rideGaveUp = true
			printt( "BotAI:", bot.GetPlayerName(), "couldn't get the anti-titan weapon away on the titan, jumping off" )
		}
		pressed = pressed | BOT_IN_JUMP
	}

	BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), buttons )
	if ( pressed != 0 )
		BotPressButtons( bot, pressed )
}

// Riding a friendly titan out of a fight: the view is free up here, so shoot whatever comes into
// sight, and hop off after a while (or once the titan is doomed) to get back to it on foot.
function BotFriendlyRideTick( bot, brain, titan )
{
	local now = Time()
	try { UpdateTarget( bot, brain ) }
	catch ( e ) { BotReportError( bot, "UpdateTarget", e ) }
	try { UpdateWeaponChoice( bot, brain, false ) }
	catch ( e ) { BotReportError( bot, "UpdateWeaponChoice", e ) }

	local hasVisibleTarget = brain.target != null && IsValid( brain.target ) && now - brain.targetLastSeenTime < BOT_THINK_INTERVAL * 2
	if ( hasVisibleTarget )
		AimAtTarget( bot, brain, brain.target )
	local buttons = 0
	try { buttons = UpdateFiring( bot, brain, hasVisibleTarget ) }
	catch ( e ) { BotReportError( bot, "UpdateFiring", e ) }
	local pressed = UpdateReload( bot, brain, hasVisibleTarget )

	local doomed = false
	try { doomed = titan.GetDoomedState() }
	catch ( e ) {}
	local rideTime = brain.rideLength > 0.0 ? brain.rideLength : BOT_RIDE_MIN_TIME
	if ( doomed || ( brain.rideSince > 0.0 && now - brain.rideSince > rideTime ) )
		pressed = pressed | BOT_IN_JUMP

	BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), buttons )
	if ( pressed != 0 )
		BotPressButtons( bot, pressed )
}

// The gun to ride a titan with: one with the slammer mod if we have it, else the primary while it
// has ammo, else the sidearm (same order as the game's unused ForceWeaponSwitchForRodeo).
function GetBotRodeoWeapon( bot )
{
	local primary = GetBotPilotPrimaryWeapon( bot )
	local sidearm = GetPilotSideArmWeapon( bot )
	foreach ( weapon in [ primary, sidearm ] )
	{
		if ( weapon == null )
			continue
		local slammer = false
		try { slammer = weapon.HasModDefined( "slammer" ) && weapon.HasMod( "slammer" ) }
		catch ( e ) {}
		if ( slammer )
			return weapon
	}
	if ( primary != null && BotWeaponHasAmmo( bot, primary ) )
		return primary
	if ( sidearm != null )
		return sidearm
	return primary
}

// Ask for the riding gun. Bypasses UpdateWeaponChoice's hold time, and is retried on its own
// clock (nextRideSwitchTime) until the anti-titan weapon is gone.
function BotRequestRideWeapon( bot, brain, weapon )
{
	local now = Time()
	brain.nextRideSwitchTime = now + BOT_RODEO_SWITCH_RETRY
	brain.rideSwitchTries++
	if ( weapon == null )
		return
	bot.SetActiveWeapon( weapon.GetWeaponClassName() )
	brain.weaponWanted = weapon
	brain.weaponSwitchTime = now
	brain.weaponCheckDone = false
	brain.nextWeaponSwitchTime = now + BOT_WEAPON_DEPLOY_TIME
}

// Down into the open hatch: GetTitanHijackOrigin is raised to about the rider's own eye height,
// so aiming at it points nowhere. The hatch hitbox sits under the attachment, inside the titan.
function GetRodeoAimPoint( titan )
{
	local hatch = titan.GetAttachmentOrigin( titan.LookupAttachment( "hijack" ) )
	return hatch + ( titan.GetWorldSpaceCenter() - hatch ) * BOT_RODEO_AIM_DEPTH
}

function BotWeaponHasAmmo( bot, weapon )
{
	return bot.GetWeaponAmmoLoaded( weapon ) != 0 || bot.GetWeaponAmmoStockpile( weapon ) != 0
}

//---------------------------------------------------------
// Epilogue evac
//---------------------------------------------------------
function IsBotOnEvacDropship( bot )
{
	return "playersOnDropship" in level && bot in level.playersOnDropship
}

// Our team is the one escaping (see _evac.nut): where to go, or null. Until the dropship has come
// down at the evac point that's the point itself; then it's the ship's ramp, where boarding is
// checked (EvacShipTriggerCheck: the head within the ramp trigger's radius).
function GetEvacGoal( bot )
{
	if ( GetGameState() != eGameState.Epilogue )
		return null
	if ( !( "evacTeam" in level ) || level.evacTeam == null || bot.GetTeam() != level.evacTeam )
		return null
	if ( !( "evacNode" in level ) || !IsValid( level.evacNode ) )
		return null
	try { if ( Flag( "EvacFinished" ) ) return null }
	catch ( e ) {}

	// The ship was there and got shot down: nothing left to run to.
	local ship = "dropship" in level ? level.dropship : null
	if ( ship != null && !IsAlive( ship ) )
		return null

	local nodePos = level.evacNode.GetOrigin()
	local predicted = GetEvacPrediction( level.evacNode )
	local ramp = predicted != null ? predicted.ramp : null
	local leaving = false
	try { leaving = Flag( "EvacShipLeave" ) }
	catch ( e ) {}
	if ( IsAlive( ship ) && "trigger" in ship.s && IsValid( ship.s.trigger ) )
	{
		local shipRamp = ship.s.trigger.GetOrigin()
		// Still flying in: its ramp passes all over the place, so only once it's (almost) where it
		// will hover. The end of its way in settles it if the prediction was off.
		local arrived = false
		try { arrived = Flag( "EvacShipArrive" ) }
		catch ( e ) {}
		local down = Distance( shipRamp, nodePos ) < BOT_EVAC_SHIP_NEAR_NODE
		if ( leaving && Distance( shipRamp, ramp != null ? ramp : nodePos ) > BOT_EVAC_SHIP_GONE_DIST )
			down = false
		else if ( down && !arrived && ramp != null )
			down = Distance( shipRamp, ramp ) < BOT_EVAC_SHIP_DOWN_DIST
		if ( down )
		{
			if ( file.evacDownAt == 0.0 )
			{
				file.evacDownAt = Time()
				printt( "BotAI: evac ship down, ramp", shipRamp, ramp != null ? "predicted " + Distance( shipRamp, ramp ).tointeger() + " off" : "(not predicted)" )
			}
			return { pos = shipRamp, board = true, ramp = shipRamp }
		}
	}
	// The ship has taken off (its ramp is away from the point): too late to get on.
	if ( leaving )
	{
		if ( !file.evacLeft )
		{
			file.evacLeft = true
			LogEvacResult()
		}
		return null
	}
	return { pos = nodePos, board = false, ramp = ramp }
}

// Where the ship's ramp will be while it waits, known from the start of the evac: the ship plays its
// hover animation at the evac point (EvacShipInit), so the same animation on a hidden model there
// gives the ramp. { node, ramp, out } (out = flat direction the ramp sticks out of the ship, or
// null), or null if it can't be told (then the bots wait at the evac point itself, as before).
function GetEvacPrediction( node )
{
	if ( file.evacPrediction == null || file.evacPrediction.node != node )
	{
		file.evacPrediction = { node = node, ramp = null, out = null }
		local dummy = null
		try
		{
			local anim = "cd_dropship_rescue_side_idle"
			if ( "animPackage" in node.s && node.s.animPackage )
				anim = node.s.animPackage.idleAnim
			dummy = CreatePropDynamic( CROW_MODEL, node.GetOrigin(), Vector( 0, node.GetAngles().y, 0 ) )
			dummy.Hide()
			local ramp = dummy.Anim_GetAttachmentAtTime( anim, "RampAttachD", 0.0 ).position + Vector( 0, 0, BOT_EVAC_RAMP_UP )
			local body = dummy.Anim_GetAttachmentAtTime( anim, "ORIGIN", 0.0 ).position
			if ( Distance( ramp, node.GetOrigin() ) < BOT_EVAC_SHIP_NEAR_NODE )
			{
				file.evacPrediction.ramp = ramp
				local out = Normalize2D( ramp - body )
				if ( Length2D( out ) > 0.5 )
					file.evacPrediction.out = out
			}
			printt( "BotAI: evac at", node.GetOrigin(), "- the ramp should be at", ramp, "ship at", body )
		}
		catch ( e ) { printt( "BotAI: can't tell where the evac ramp will be:", e ) }
		if ( IsValid( dummy ) )
			dummy.Destroy()
	}
	return file.evacPrediction.ramp != null ? file.evacPrediction : null
}

// At our spot by the ramp (or on our launch point) with the ship not down yet.
function IsEvacHolding( brain )
{
	return brain.evac != null && "hold" in brain.evac && brain.evac.hold
}

// How the evac went for the bots, once, as the ship leaves.
function LogEvacResult()
{
	local aboard = 0
	local left = 0
	foreach ( bot, brain in file.brains )
	{
		if ( !IsValid( bot ) || !IsAlive( bot ) || bot.GetTeam() != level.evacTeam )
			continue
		if ( IsBotOnEvacDropship( bot ) )
		{
			aboard++
			continue
		}
		left++
		local text = "BotAI: " + bot.GetPlayerName() + " missed the evac:" + ( bot.IsTitan() ? " in a titan," : "" ) + " " + brain.evacFails + " missed jumps"
		if ( brain.evacRamp != null )
			text += format( ", %.0f from the ramp, %.0f below it", Length2D( brain.evacRamp - bot.GetOrigin() ), brain.evacRamp.z - bot.GetOrigin().z )
		text += brain.evacLaunch != null ? ", launch point" + ( brain.evacLaunch.reached ? " reached" : " not reached" )
			: ( brain.evacApproach != null ? ", had an approach node" : ", no approach node" )
		printt( text )
	}
	printt( "BotAI: evac ship leaving:", aboard, "bots aboard,", left, "left behind" )
}

// The evac just started for us: drop whatever the bot was in the middle of (a retreat, cover,
// a reposition or flank, a high point being held or climbed to, a rodeo, a rider hunt) so the
// whole run goes to the ship, and have the tactical ready for the way there.
function BotStartEvac( bot, brain )
{
	printt( "BotAI:", bot.GetPlayerName(), "running for the evac ship" )
	if ( brain.fleeing && !brain.fleeDirect )
		StopFleeing( brain )
	if ( brain.cover != null )
		EndCover( brain, 0.0 )
	brain.repositionUntil = 0.0
	brain.repositionPoint = null
	brain.holdUntil = 0.0
	brain.holdRoam = false
	brain.upstairsGoal = null
	brain.flankPoint = null
	brain.flankUntil = 0.0
	brain.chasePoint = null
	brain.alertUntil = 0.0
	brain.climbUntil = 0.0
	brain.climbIsLedge = false
	brain.windowExitUntil = 0.0
	ResetWallrunPlan( bot, brain, "aborted" )
	brain.rodeoTarget = null
	brain.rodeoFriendly = false
	brain.rescueRider = null
	brain.rescueTitan = null
	brain.rescuePoint = null
	brain.path = []
	brain.pathIndex = 0
	brain.nextRepathTime = 0.0
	brain.pathRetryAt = 0.0
	brain.nextTacticalTime = min( brain.nextTacticalTime, Time() )
	// Trap handling from before the evac starts over (see BotEscalateTrap), and so does boarding.
	brain.navDetour = null
	brain.oscSamples = []
	brain.oscLevel = 0
	brain.roofHop = null
	brain.roofRunUntil = 0.0
	if ( BOT_UTILITY_ROUTES )
		ClearRoute( brain )		// (a high route's climb shouldn't hold the roof spot through the evac)
	brain.evacApproach = null
	brain.evacApproachRetry = Time() + RandomFloat( 0.0, 0.5 )	// (not every bot searching on the same tick)
	brain.evacApproachFailed = []
	brain.evacHolding = false
	brain.evacViaRoof = false
	brain.roofStageSpot = null
	brain.evacAboard = false
	brain.evacRampVisible = false
	brain.evacBoardSince = 0.0
	brain.evacBoardBlockedUntil = 0.0
}

// Jobs a titan can't do: setting up a sentry turret (Frontier Defense, handed out between waves) and
// taking a capture point (titans don't count on it). The bot gets out for the job (TryLeaveTitanForTask),
// stays out until it's done (FindEmbarkTitan and the pet titan walk-up wait for footTask to clear), then
// climbs back in. Gives up after BOT_FOOT_MAX_TIME and leaves the job alone for BOT_FOOT_BLOCK_TIME.
function UpdateOnFootTask( bot, brain, isTitan )
{
	local now = Time()
	local task = null
	if ( IsAlive( bot ) && brain.evac == null && now >= brain.footBlockUntil && GetGameState() == eGameState.Playing )
		task = GetOnFootTask( bot, brain, isTitan )

	if ( task != brain.footTask )
	{
		brain.footTask = task
		brain.footSince = now
	}
	else if ( task != null && now - brain.footSince > BOT_FOOT_MAX_TIME )
	{
		brain.footTask = null
		brain.footBlockUntil = now + BOT_FOOT_BLOCK_TIME
	}
}

function GetOnFootTask( bot, brain, isTitan )
{
	if ( Riff_TitanExitIsDisabled() )
		return null
	// A captain only leaves its titan doomed (eject) or with a rider on (UpdateRodeoDefense).
	if ( isTitan && IsBotCaptainBrain( bot ) )
		return null

	if ( IsFrontierDefense() )
	{
		if ( "PilotBots_PlaceSentryTurret" in getroottable() && "sentryTurretCount" in bot.s && bot.s.sentryTurretCount > 0 )
			return "turret"
		return null
	}

	local point = brain.cpPoint
	if ( point == null || !IsValid( point ) || !IsCapturePointMode() )
		return null
	if ( !CapturePointNeedsUs( bot, point ) )
		return null
	local reach = isTitan ? BOT_CP_TITAN_EXIT_DIST : BOT_CP_FOOT_DIST
	return Distance( bot.GetOrigin(), point.GetOrigin() ) < reach ? "capture" : null
}

// The point isn't ours, or enemies are standing on it.
function CapturePointNeedsUs( bot, point )
{
	local team = bot.GetTeam()
	if ( point.GetTeam() != team )
		return true
	foreach ( player, time in point.s.teamPlayersTouching[ GetOtherTeam( team ) ] )
	{
		if ( IsAlive( player ) )
			return true
	}
	return false
}

// A captain (see _pilotbots_botmanager.nut): stays in its titan unless doomed or ridden.
function IsBotCaptainBrain( bot )
{
	return "botCaptain" in bot.s
}

// The strategist's plan for a captain, applied once per life: its temperament (with what comes with it,
// see ApplyTemperament), fighting range and flank chance. Any choice the plan leaves null stays the bot's own.
function ApplyCaptainPlan( bot, brain )
{
	local log = ( "PilotBotsLog" in getroottable() )
	if ( !( "PilotBots_CaptainPlan" in getroottable() ) )
	{
		if ( log )
			PilotBotsLog( "captain " + bot.GetPlayerName() + ": no strategist (learning off), plays without memory" )
		return
	}
	local plan = PilotBots_CaptainPlan( bot )
	if ( plan == null )
	{
		if ( log )
			PilotBotsLog( "captain " + bot.GetPlayerName() + ": no enemy human, plays without memory" )
		return
	}
	local before = brain.temperament + ", range x" + brain.rangeFactor + ", flank " + brain.flankChance
	if ( plan.temperament != null && plan.temperament != brain.temperament )
	{
		brain.temperament = plan.temperament
		ApplyTemperament( brain )
	}
	if ( plan.rangeFactor != null )
		brain.rangeFactor = plan.rangeFactor
	if ( plan.flankChance != null )
		brain.flankChance = plan.flankChance
	if ( log )
		PilotBotsLog( "captain " + bot.GetPlayerName() + " spawned with the memory of " + plan.name + ": now "
			+ brain.temperament + ", range x" + brain.rangeFactor + ", flank " + brain.flankChance + " (was " + before + ")" )
}

// Titan side of UpdateOnFootTask. True when the bot started getting out.
function TryLeaveTitanForTask( bot, brain, hasVisibleTarget )
{
	local now = Time()
	if ( now < brain.footExitRetry )
		return false
	brain.footExitRetry = now + 1.0
	if ( hasVisibleTarget && brain.target != null && IsValid( brain.target ) && Distance( bot.GetOrigin(), brain.target.GetOrigin() ) < BOT_FOOT_ENEMY_DIST )
		return false
	if ( IsValid( bot.GetTitanSoul() ) && IsValid( bot.GetTitanSoul().GetRiderEnt() ) )
		return false
	if ( !PlayerCanDisembarkTitan( bot ) )
		return false
	printt( "BotAI:", bot.GetPlayerName(), "leaving the titan to", brain.footTask == "turret" ? "set up a sentry turret" : "take a capture point" )
	bot.CockpitStartDisembark()
	thread PlayerDisembarksTitan( bot )
	return true
}

// In a titan near the evac point: get out and go the rest of the way on foot.
function UpdateEvacDisembark( bot, brain )
{
	if ( brain.evac == null || IsBotCaptainBrain( bot ) )
		return
	if ( Distance( bot.GetOrigin(), brain.evac.pos ) > BOT_EVAC_TITAN_EXIT_DIST )
		return
	if ( !PlayerCanDisembarkTitan( bot ) )
		return
	printt( "BotAI:", bot.GetPlayerName(), "leaving the titan to make the evac" )
	bot.CockpitStartDisembark()
	thread PlayerDisembarksTitan( bot )
}

// Boarding a ramp that's too high to reach from the ground (or after missing it from the ground a
// few times): pick a launch point next to the ship (a node or a roof at the right height with a
// clear jump line), and point brain.evac at it, with climbing on, until we're standing on it.
// From there brain.evac is the ramp again and BotEvacBoardTick does the jump. Launch points that
// don't work out are dropped for the whole team.
function UpdateEvacLaunch( bot, brain, isTitan )
{
	brain.evacViaRoof = false
	if ( brain.evac == null || brain.evac.ramp == null || isTitan )
	{
		brain.evacRamp = null
		brain.evacLaunch = null
		brain.evacFails = 0
		brain.evacJumped = false
		brain.evacGroundReach = true
		brain.evacRunupUntil = 0.0
		return
	}

	local now = Time()
	local board = brain.evac.board	// (false: the ship is on its way, `ramp` is where its ramp will be)
	local ramp = brain.evac.ramp
	// New ramp (or not quite where it was expected): judge it again.
	if ( brain.evacRamp == null || Distance( ramp, brain.evacRamp ) > BOT_EVAC_RAMP_MOVED )
	{
		brain.evacRamp = ramp
		brain.evacLaunch = null
		brain.evacFails = 0
		brain.nextEvacLaunchSearch = 0.0
		brain.evacWait = null
		brain.nextEvacWaitSearch = 0.0
		// Somewhere next to it on the graph to jump from is what counts. (The height of the ground
		// under our own feet said "too high" to every bot still on its way from a lower street.)
		brain.evacGroundReach = GetEvacSpots( bot, ramp ).len() > 0 || IsEvacRampReachableFromGround( bot, ramp )
		if ( !brain.evacGroundReach )
			printt( "BotAI:", bot.GetPlayerName(), "evac ramp is too high to reach from the ground, looking for a launch point" )
	}
	if ( brain.evacGroundReach && brain.evacFails < BOT_EVAC_GROUND_TRIES )
		return

	local launch = brain.evacLaunch
	if ( launch != null && ( launch.fails >= BOT_EVAC_LAUNCH_TRIES || ( !launch.reached && now > launch.until ) ) )
	{
		printt( "BotAI:", bot.GetPlayerName(), "dropping an evac launch point", launch.fails >= BOT_EVAC_LAUNCH_TRIES ? "(missed the ramp from it)" : "(couldn't get up there)" )
		AddBadEvacLaunch( launch.pos )
		brain.evacLaunch = null
		launch = null
	}
	if ( launch == null )
	{
		if ( now >= brain.nextEvacLaunchSearch )
		{
			brain.nextEvacLaunchSearch = now + BOT_EVAC_LAUNCH_SEARCH_RETRY
			launch = FindEvacLaunchPoint( bot, ramp )
			brain.evacLaunch = launch
		}
		// Nothing found: keep trying run-ups from the ground until the next search. With the ramp out
		// of reach from there, wait at the nearest place level with it instead: heading for the evac
		// point itself, up in the air, took bots off the edge.
		if ( launch == null )
		{
			if ( !brain.evacGroundReach )
			{
				local waitPos = GetEvacWaitPos( bot, brain, ramp )
				if ( waitPos != null )
					brain.evac = { pos = waitPos, board = false, approach = true, ramp = ramp, hold = Distance( waitPos, bot.GetOrigin() ) < BOT_EVAC_HOLD_LEASH }
			}
			return
		}
		printt( "BotAI:", bot.GetPlayerName(), "heading for an evac launch point", launch.ledge ? "(ledge)" : ( launch.roof ? "(roof)" : "(node)" ),
			Length2D( ramp - launch.pos ).tointeger(), "from the ramp,",
			( ramp.z - launch.pos.z ).tointeger(), "below the ramp" )
	}

	local origin = bot.GetOrigin()
	local launchFlat = Length2D( launch.pos - origin )
	// Still far off (the search runs as soon as the ship is down, wherever we are): the time to get
	// up there only starts counting close by, or a far bot would drop a good spot for the whole team.
	// (Nor while there is still time to try another way up, before the ship comes.)
	if ( !launch.reached && ( launchFlat > BOT_EVAC_LAUNCH_TIMER_DIST || ( !board && launch.via != null ) ) )
		launch.until = now + BOT_EVAC_LAUNCH_REACH_TIME
	else if ( board && !launch.reached )
		launch.until = min( launch.until, now + BOT_EVAC_LAUNCH_REACH_SHIP )
	// (A real floor: IsOnGround is true on a wallrun too, and a wallrun below the launch point on the
	// way to the ramp isn't a landing.)
	if ( IsBotOnFloor( bot ) )
	{
		if ( !launch.reached && launchFlat < ( launch.ledge ? BOT_EVAC_LEDGE_REACHED : BOT_EVAC_LAUNCH_REACHED ) && fabs( launch.pos.z - origin.z ) < 48.0 )
		{
			launch.reached = true
		}
		else if ( launch.reached && ( origin.z < launch.pos.z - BOT_EVAC_LAUNCH_LOST_DROP || launchFlat > BOT_EVAC_LAUNCH_MAX_GAP * 1.5 ) )
		{
			// Fell (or jumped) off and landed well below it, or wandered off away from it: go back up.
			// A boarding jump that ends down here is a miss from this launch point (counted here:
			// BotEvacBoardTick doesn't run again until we're back up).
			if ( brain.evacJumped )
			{
				brain.evacFails++
				launch.fails++
				printt( "BotAI:", bot.GetPlayerName(), "missed the evac ramp from a launch point (" + launch.fails + ")" )
			}
			launch.reached = false
			launch.until = now + BOT_EVAC_LAUNCH_REACH_TIME
		}
	}
	if ( !launch.reached )
	{
		// (A jump marked before we were up here isn't a miss from this launch point.)
		brain.evacJumped = false
		local stage = GetEvacLaunchStage( bot, brain, launch )
		brain.evac = { pos = stage, board = false, ramp = ramp }
		// (On the way to the foot of a climb no other walls are climbed.)
		if ( launch.via == null || Distance( stage, launch.via.base ) > 1.0 )
			brain.evac.climb <- true
	}
	// Up there with the ship still on its way: wait for it here.
	else if ( !board )
		brain.evac = { pos = launch.pos, board = false, ramp = ramp, hold = launchFlat < ( launch.ledge ? BOT_EVAC_LEDGE_REACHED + 16.0 : BOT_EVAC_HOLD_DIST ) }
}

// Where to head for a launch point right now. If the graph has a route up there, straight for it (see
// EvacFindPath). Most roofs aren't on the graph: then up a wall that can be climbed onto that roof,
// or one next to it, foot first (GetRoofSpotStage), and across the roofs from there.
function GetEvacLaunchStage( bot, brain, launch )
{
	local origin = bot.GetOrigin()
	// A ledge: to its graph node first (the edge itself can be closer to a node down below), then
	// across the floor from there.
	if ( launch.ledge )
	{
		local onLevel = fabs( origin.z - launch.pos.z ) < 96.0
			&& Distance2D( origin, launch.pos ) < Distance2D( launch.node, launch.pos ) + 100.0
		return onLevel ? launch.pos : launch.node
	}
	if ( origin.z > launch.pos.z - BOT_EVAC_ROOF_BELOW )
		return launch.pos
	local now = Time()
	// That way up didn't work out: the next one.
	if ( launch.via != null && now < launch.via.badUntil )
	{
		launch.via = null
		launch.viaNext = 0.0
	}
	if ( launch.direct == null )
		launch.direct = HasEvacRouteTo( bot, launch.pos )
	if ( launch.via == null && !launch.direct && now >= launch.viaNext )
	{
		launch.viaNext = now + 1.0
		launch.via = FindEvacRoofSpot( bot, launch.pos )
		if ( launch.via != null )
			printt( "BotAI:", bot.GetPlayerName(), "getting up to the evac roof by a wall", launch.via.height.tointeger(), "high at", launch.via.base, "-",
				Distance2D( launch.via.pos, launch.pos ).tointeger(), "from the launch point" )
		else
			printt( "BotAI:", bot.GetPlayerName(), "no way up to the evac launch point found" )
	}
	if ( launch.via == null || origin.z > launch.via.pos.z - 48.0 )
		return launch.pos
	brain.evacViaRoof = true
	return GetRoofSpotStage( bot, brain, launch.via )
}

// The ways up onto the roof pos is on, found from the roof itself: out from pos to its edge in every
// direction, and down from there to what's below, if a climb from that gets up here. (The spots of
// RoofSpotScanStep start from the street only; the way up is often from a platform or a lower roof.)
// Kept per roof. Same entries as file.roofSpots.
function GetEvacRoofClimbs( bot, pos )
{
	foreach ( known in file.evacRoofClimbs )
	{
		if ( Distance( known.pos, pos ) < 64.0 )
			return known.spots
	}
	local spots = []
	file.evacRoofClimbs.append( { pos = pos, spots = spots } )
	for ( local i = 0; i < BOT_EVAC_EDGE_DIRS; i++ )
	{
		local yaw = 2.0 * PI * i / BOT_EVAC_EDGE_DIRS
		local dir = Vector( cos( yaw ), sin( yaw ), 0 )
		local floor = pos
		local edge = 0.0
		for ( local dist = BOT_EVAC_EDGE_STEP; dist <= BOT_EVAC_EDGE_MAX; dist += BOT_EVAC_EDGE_STEP )
		{
			local top = Vector( pos.x + dir.x * dist, pos.y + dir.y * dist, floor.z + 64.0 )
			local down = TraceLine( top, top - Vector( 0, 0, 112.0 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
			if ( down.startSolid )
				break			// (a wall up here: no edge this way)
			if ( down.fraction >= 1.0 )
			{
				edge = dist
				break
			}
			floor = down.endPos
		}
		if ( edge == 0.0 )
			continue
		// What's below, past the edge.
		local out = Vector( pos.x + dir.x * ( edge + BOT_EVAC_EDGE_OUT ), pos.y + dir.y * ( edge + BOT_EVAC_EDGE_OUT ), floor.z + 40.0 )
		local below = TraceLine( out, out - Vector( 0, 0, BOT_CLIMB_REACH + 40.0 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( below.startSolid || below.fraction >= 1.0 || below.surfaceNormal.z < 0.7 )
			continue
		local base = below.endPos
		local height = floor.z - base.z
		if ( height < BOT_CLIMB_MIN_HEIGHT || height > BOT_CLIMB_REACH )
			continue
		// A wall to go up, not open air under an overhanging roof.
		local chest = base + Vector( 0, 0, 40 )
		if ( HasClearLine( bot, chest, chest - dir * 200.0 ) )
			continue
		local inset = max( edge - 100.0, 0.0 )
		spots.append( { pos = Vector( pos.x + dir.x * inset, pos.y + dir.y * inset, floor.z ), base = base, dir = dir * -1.0, height = height, badUntil = 0.0 } )
	}
	printt( "BotAI:", spots.len(), "climbs onto the evac roof at", pos )
	return spots
}

// Does a route on the graph end at pos itself (not on the street under it)?
function HasEvacRouteTo( bot, pos )
{
	local start = FindVisibleStartNode( bot, bot.GetOrigin() )
	if ( start == null )
		start = bot.GetOrigin()
	local flat = EvacFindPath( start, pos )
	local count = flat.len()
	if ( count < 3 )
		return false
	local end = Vector( flat[ count - 3 ], flat[ count - 2 ], flat[ count - 1 ] )
	return Distance2D( end, pos ) < 300.0 && fabs( end.z - pos.z ) < BOT_EVAC_ROOF_BELOW
}

// The best climb onto the roof pos is on (see GetEvacRoofClimbs), or onto one a hop away from it (see
// RoofSpotScanStep), with a route to its foot, or null.
function FindEvacRoofSpot( bot, pos )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local candidates = []	// { spot, cost }
	foreach ( spot in GetEvacRoofClimbs( bot, pos ) )
	{
		// (Up to BOT_CLIMB_MAX_HEIGHT it's a plain jump, over that a wallrun: less sure.)
		if ( now >= spot.badUntil )
			candidates.append( { spot = spot, cost = Distance2D( spot.pos, pos ) + Distance2D( spot.base, origin ) * 0.5
				+ spot.height * 2.0 + ( spot.height > BOT_CLIMB_MAX_HEIGHT ? 300.0 : 0.0 ) } )
	}
	foreach ( spot in file.roofSpots )
	{
		if ( now < spot.badUntil )
			continue
		local up = pos.z - spot.pos.z
		if ( up > BOT_EVAC_ROOF_BELOW || -up > BOT_EVAC_ROOF_ABOVE )
			continue
		local flat = Distance2D( spot.pos, pos )
		if ( flat > BOT_EVAC_ROOF_FLAT )
			continue
		local cost = flat * 2.0 + Distance2D( spot.base, origin ) * 0.5 + spot.height * 2.0 + 300.0
		if ( !HasClearLine( bot, spot.pos + Vector( 0, 0, 72 ), pos + Vector( 0, 0, 72 ) ) )
			cost += 600.0
		candidates.append( { spot = spot, cost = cost } )
	}
	for ( local check = 0; check < BOT_EVAC_VIA_CHECKS && candidates.len() > 0; check++ )
	{
		local bestIndex = 0
		for ( local i = 1; i < candidates.len(); i++ )
		{
			if ( candidates[ i ].cost < candidates[ bestIndex ].cost )
				bestIndex = i
		}
		local spot = candidates[ bestIndex ].spot
		candidates.remove( bestIndex )
		if ( HasEvacRouteTo( bot, spot.base ) )
			return spot
		spot.badUntil = now + 15.0		// (no route to its foot: the others first)
	}
	return null
}

// Boarding from the ground only starts with the ramp in sight from out in the open: a bot inside a
// building next to the ship used to "board" by running and jumping at the wall between. Until it's
// in sight, brain.evac (recomputed every tick by GetEvacGoal / UpdateEvacLaunch) is pointed at an
// outdoor node next to the ship with a clear line to the ramp (see GetEvacApproach); standing on
// that node counts as in sight. A launch point (UpdateEvacLaunch) has its own way up.
function UpdateEvacApproach( bot, brain, isTitan )
{
	if ( brain.evac == null || isTitan )
	{
		brain.evacApproach = null
		brain.evacRampVisible = false
		return
	}
	// On the way to a launch point, or standing on one (BotEvacBoardTick jumps from there).
	if ( "climb" in brain.evac && brain.evac.climb )
		return
	if ( brain.evacLaunch != null )
		return
	// Ship not down yet: wait at a spot to board from, next to where its ramp will be, so that all
	// that's left when it comes is the jump. Not knowing where that is, at the evac point itself.
	local board = brain.evac.board
	if ( !board )
		brain.evacRampVisible = false
	if ( brain.evac.ramp == null )
		return

	local now = Time()
	local origin = bot.GetOrigin()
	local anchor = brain.evac.ramp
	// (Not judged again during a boarding run: a few steps off the approach node the line can be
	// cut, and that sent the bot back to the node and on again, forever. A run that doesn't get
	// on is ended by the watchdog in BotEvacBoardTick.)
	if ( board && now >= brain.nextEvacLosCheck && brain.evacBoardSince == 0.0 )
	{
		brain.nextEvacLosCheck = now + BOT_EVAC_LOS_INTERVAL
		local eye = bot.EyePosition()
		local approach = brain.evacApproach
		local onApproach = approach != null && approach.pos != null && Distance( approach.anchor, anchor ) < BOT_EVAC_RAMP_MOVED
			&& Length2D( approach.pos - origin ) < BOT_EVAC_APPROACH_REACHED && fabs( approach.pos.z - origin.z ) < 64.0
		// (After a boarding run from out here went nowhere, only from an approach node for a while:
		// the brush-only line check can't see the hull, rails or props that blocked it.)
		brain.evacRampVisible = Length2D( anchor - origin ) < BOT_EVAC_BOARD_DIST
			&& ( onApproach || ( now >= brain.evacForceApproachUntil && HasClearLine( bot, eye, anchor ) && HasClearLine( bot, eye, eye + Vector( 0, 0, 120 ) ) ) )
	}
	if ( brain.evacRampVisible && now >= brain.evacBoardBlockedUntil )
		return

	local approachPos = GetEvacApproach( bot, brain, anchor )
	if ( approachPos == null )
		return		// none: on to the ramp the usual way (boarding still waits for it to be in sight)
	brain.evac = { pos = approachPos, board = false, approach = true, ramp = anchor, hold = false }
	if ( board )
	{
		brain.evacHolding = false
		return
	}
	local spotDist = Length2D( approachPos - origin )
	brain.evacHolding = fabs( approachPos.z - origin.z ) < 96.0 && spotDist < ( brain.evacHolding ? BOT_EVAC_HOLD_LEASH : BOT_EVAC_HOLD_DIST )
	brain.evac.hold = brain.evacHolding
}

// Graph nodes next to the ramp to jump for it from: within BOT_EVAC_APPROACH_MAX_FLAT of it, low
// enough under it for a jump + double jump, not under a roof, with a clear line from head height to
// the ramp. Looked for once per ramp, for every bot. [ { pos, score } ]
function GetEvacSpots( bot, ramp )
{
	if ( file.evacSpots != null && Distance( file.evacSpots.ramp, ramp ) < BOT_EVAC_RAMP_MOVED )
		return file.evacSpots.spots
	local spots = []
	file.evacSpots = { ramp = ramp, spots = spots }
	local nav = GetNavCache()
	// Nodes on the ship's open (ramp) side score higher: a run-up from behind ends against the hull.
	// (A bonus, not a filter: the open side can be a wall or a drop on some maps.)
	local out = GetEvacRampOut( ramp )
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( ramp.x + dx * BOT_NAV_CELL, ramp.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local flat = Length2D( ramp - pos )
				if ( flat < BOT_EVAC_APPROACH_MIN_FLAT || flat > BOT_EVAC_APPROACH_MAX_FLAT )
					continue
				// (Head-relative: what a jump + double jump from standing there can reach.)
				local rise = ramp.z - ( pos.z + BOT_EVAC_HEAD_HEIGHT )
				if ( rise > BOT_EVAC_HEAD_REACH )
					continue
				if ( IsNodeIndoor( nav, index ) || !HasClearLine( bot, pos + Vector( 0, 0, BOT_EVAC_HEAD_HEIGHT ), ramp ) )
					continue
				local score = -flat - fabs( rise ) * 0.5
				if ( flat < BOT_EVAC_UNDER_FLAT )
					score -= BOT_EVAC_UNDER_COST
				if ( out != null )
					score += Normalize2D( pos - ramp ).Dot( out ) * BOT_EVAC_APPROACH_SIDE_BONUS
				spots.append( { pos = pos, score = score } )
			}
		}
	}
	printt( "BotAI:", spots.len(), "spots to board the evac ship from the ground" )
	return spots
}

// Our spot next to the ramp to board from (see GetEvacSpots): one we can find a path to, with fewer
// teammates already waiting there. The one found is kept for this ramp (until it's marked bad, see
// BotEscalateTrap); the search is throttled. Position or null.
function GetEvacApproach( bot, brain, anchor )
{
	local cached = brain.evacApproach
	if ( cached != null && cached.pos != null && Distance( cached.anchor, anchor ) < BOT_EVAC_RAMP_MOVED && !IsPilotBadNode( cached.pos ) )
		return cached.pos
	local now = Time()
	if ( now < brain.evacApproachRetry )
		return null
	brain.evacApproachRetry = now + BOT_EVAC_APPROACH_RETRY
	brain.evacApproach = null

	// Nodes we found no path to a moment ago are skipped for a while.
	for ( local i = brain.evacApproachFailed.len() - 1; i >= 0; i-- )
	{
		if ( now > brain.evacApproachFailed[ i ].until )
			brain.evacApproachFailed.remove( i )
	}

	// Spots teammates already took.
	local taken = []
	foreach ( other, otherBrain in file.brains )
	{
		if ( other != bot && IsValid( other ) && IsAlive( other ) && other.GetTeam() == bot.GetTeam()
			&& otherBrain.evacApproach != null && otherBrain.evacApproach.pos != null )
			taken.append( otherBrain.evacApproach.pos )
	}
	local candidates = []	// { pos, score }
	local unreachable = 0
	foreach ( spot in GetEvacSpots( bot, anchor ) )
	{
		if ( IsPilotBadNode( spot.pos ) || IsBadEvacLaunch( spot.pos ) )
			continue
		local failed = false
		foreach ( bad in brain.evacApproachFailed )
		{
			if ( Distance( bad.pos, spot.pos ) < 1.0 )
			{
				failed = true
				break
			}
		}
		if ( failed )
		{
			unreachable++
			continue
		}
		local score = spot.score
		foreach ( pos in taken )
		{
			if ( Distance( pos, spot.pos ) < BOT_EVAC_CLAIM_RADIUS )
				score -= BOT_EVAC_CLAIM_COST
		}
		candidates.append( { pos = spot.pos, score = score } )
	}
	// None of them can be walked to (all up on a roof): a launch point, with climbing, then.
	if ( candidates.len() == 0 && unreachable > 0 )
		brain.evacGroundReach = false

	// Best first, only a few path-checked.
	local start = null
	local pathChecks = 0
	for ( local check = 0; check < BOT_EVAC_APPROACH_CHECKS && candidates.len() > 0; check++ )
	{
		local bestIndex = 0
		for ( local i = 1; i < candidates.len(); i++ )
		{
			if ( candidates[ i ].score > candidates[ bestIndex ].score )
				bestIndex = i
		}
		local spot = candidates[ bestIndex ]
		candidates.remove( bestIndex )
		if ( pathChecks >= BOT_EVAC_APPROACH_PATHS )
			break
		pathChecks++
		if ( start == null )
		{
			start = FindVisibleStartNode( bot, bot.GetOrigin() )
			if ( start == null )
				start = bot.GetOrigin()
		}
		if ( EvacFindPath( start, spot.pos ).len() < 3 )
		{
			brain.evacApproachFailed.append( { pos = spot.pos, until = now + 10.0 } )
			continue
		}
		brain.evacApproach = { anchor = anchor, pos = spot.pos }
		printt( "BotAI:", bot.GetPlayerName(), "heading for a spot to board the evac ship from,", Length2D( anchor - spot.pos ).tointeger(), "from the ramp,", ( anchor.z - spot.pos.z ).tointeger(), "below it" )
		return spot.pos
	}
	return null
}

// Is the ground under the ramp close enough below it to board from there with a jump + double jump?
// Measured from the lower of that ground and our own feet: with the ship over a roof, the roof under
// the ramp is close but the street we're on isn't (that read as reachable and nothing climbed).
function IsEvacRampReachableFromGround( bot, ramp )
{
	local down = TraceLine( ramp, ramp - Vector( 0, 0, BOT_EVAC_GROUND_PROBE ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( down.startSolid || down.fraction >= 1.0 )
		return false
	return ramp.z - min( down.endPos.z, bot.GetOrigin().z ) <= BOT_EVAC_GROUND_REACH
}

// Speed (flat, towards the ramp) a jump taken here needs to bring the head within boarding distance
// of the ramp point. `flat` = distance to it, `below` = how far it is above the standing head. A
// jump rises 80 in 0.46 s, the double jump near its top another 80 (only used when it's needed).
// 0 = straight up from here is enough.
function GetEvacJumpSpeed( flat, below )
{
	local top = below > 75.0 ? 160.0 : 80.0
	local time = below > 75.0 ? 0.92 : 0.46
	local reach = 80.0		// flat distance from the ramp point that still counts, level with it
	if ( below <= top )
		time += sqrt( 2.0 * ( top - below ) / 750.0 )		// (until we're back down level with it)
	else
	{
		local over = below - top
		reach = over < 100.0 ? min( reach, sqrt( 100.0 * 100.0 - over * over ) ) : 0.0
	}
	return max( flat - reach, 0.0 ) / time
}

function AddBadEvacLaunch( pos )
{
	file.evacBadLaunches.append( pos )
	if ( file.evacBadLaunches.len() > 64 )
		file.evacBadLaunches.remove( 0 )
}

function IsBadEvacLaunch( pos )
{
	foreach ( spot in file.evacBadLaunches )
	{
		if ( Distance( spot, pos ) < BOT_EVAC_BAD_LAUNCH_RADIUS )
			return true
	}
	return false
}

// Score of a spot to jump for the ramp from (higher is better), or null if it can't work: too
// close or too far, the ramp too high above the head (or too far below it), or a dropped spot.
// out = flat direction the ramp sticks out of the ship; spots on that side are easier.
function ScoreEvacLaunchSpot( ramp, out, pos )
{
	local flat = Length2D( ramp - pos )
	if ( flat < BOT_EVAC_LAUNCH_MIN_GAP || flat > BOT_EVAC_LAUNCH_MAX_GAP )
		return null
	local rise = ramp.z - ( pos.z + BOT_EVAC_HEAD_HEIGHT )
	if ( rise > BOT_EVAC_LAUNCH_MAX_RISE || -rise > BOT_EVAC_LAUNCH_MAX_DROP )
		return null
	if ( IsBadEvacLaunch( pos ) )
		return null
	return -flat * 0.5 - max( rise, 0.0 ) * 2.0 + Normalize2D( pos - ramp ).Dot( out ) * BOT_EVAC_LAUNCH_SIDE_BONUS
}

// Launch point for a high ramp: graph nodes in the cells around it, plus roofs found by probing
// down in a ring around it. The best few are checked for a clear line from head height to the
// ramp. Returns { pos, roof, fails, reached, until } or null.
function FindEvacLaunchPoint( bot, ramp )
{
	// Spots on the ramp's open side score higher (see ScoreEvacLaunchSpot); unknown: no preference.
	local out = GetEvacRampOut( ramp )
	if ( out == null )
		out = Vector( 0, 0, 0 )

	local candidates = []
	local nav = GetNavCache()
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( ramp.x + dx * BOT_NAV_CELL, ramp.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local score = ScoreEvacLaunchSpot( ramp, out, pos )
				if ( score != null )
					candidates.append( { pos = pos, roof = false, score = score } )
			}
		}
	}

	// Roofs and ledges the graph doesn't cover: probe down from above the ramp's height, keeping
	// only walkable tops with standing room.
	local probeDepth = BOT_EVAC_LAUNCH_MAX_DROP + BOT_EVAC_LAUNCH_MAX_RISE + BOT_EVAC_HEAD_HEIGHT
	for ( local i = 0; i < BOT_EVAC_ROOF_DIRS; i++ )
	{
		local yaw = 2.0 * PI * i / BOT_EVAC_ROOF_DIRS
		local dir = Vector( cos( yaw ), sin( yaw ), 0 )
		foreach ( radius in [ 200.0, 340.0 ] )
		{
			local top = ramp + dir * radius + Vector( 0, 0, BOT_EVAC_LAUNCH_MAX_DROP )
			local down = TraceLine( top, top - Vector( 0, 0, probeDepth ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
			if ( down.fraction >= 1.0 || down.startSolid || down.surfaceNormal.z < 0.7 )
				continue
			if ( !HasClearLine( bot, down.endPos + Vector( 0, 0, 8 ), down.endPos + Vector( 0, 0, 80 ) ) )
				continue
			local score = ScoreEvacLaunchSpot( ramp, out, down.endPos )
			if ( score != null )
				candidates.append( { pos = down.endPos, roof = true, score = score } )
		}
	}

	// Ledges further out, to run off.
	local now = Time()
	foreach ( ledge in GetEvacLedges( bot, ramp ).spots )
	{
		local flat = Length2D( ramp - ledge.pos )
		local below = ramp.z - ( ledge.pos.z + BOT_EVAC_HEAD_HEIGHT )
		if ( now < ledge.badUntil || below > BOT_EVAC_LAUNCH_MAX_RISE || -below > BOT_EVAC_LAUNCH_MAX_DROP
			|| GetEvacLeapSpeed( flat, below ) > BOT_EVAC_LEDGE_SPEED || IsBadEvacLaunch( ledge.pos ) )
			continue
		local score = -flat * 0.5 - max( below, 0.0 ) * 2.0 + Normalize2D( ledge.pos - ramp ).Dot( out ) * BOT_EVAC_LAUNCH_SIDE_BONUS + BOT_EVAC_LEDGE_BONUS
		candidates.append( { pos = ledge.pos, roof = true, score = score, ledge = ledge } )
	}

	// Best first, only a few traced.
	for ( local check = 0; check < BOT_EVAC_LAUNCH_CHECKS && candidates.len() > 0; check++ )
	{
		local bestIndex = 0
		for ( local i = 1; i < candidates.len(); i++ )
		{
			if ( candidates[ i ].score > candidates[ bestIndex ].score )
				bestIndex = i
		}
		local spot = candidates[ bestIndex ]
		candidates.remove( bestIndex )
		// (Not a spot pilots got trapped going for, nor a node under a roof: the jump needs the open air.)
		if ( IsPilotBadNode( spot.pos ) || ( !spot.roof && IsUnderRoof( spot.pos ) ) )
			continue
		if ( !HasClearLine( bot, spot.pos + Vector( 0, 0, BOT_EVAC_HEAD_HEIGHT ), ramp ) )
			continue
		// (A ledge is only worth it on foot: walked to its node, and from there to the edge.)
		local onLedge = "ledge" in spot
		if ( onLedge && !HasEvacRouteTo( bot, spot.ledge.node ) )
		{
			spot.ledge.badUntil = now + 5.0
			continue
		}
		return { pos = spot.pos, roof = spot.roof, ledge = onLedge, node = onLedge ? spot.ledge.node : null, fails = 0, reached = false, until = now + BOT_EVAC_LAUNCH_REACH_TIME,
			via = null, viaNext = 0.0, direct = onLedge ? true : null }
	}
	return null
}

// Speed (flat) a jump off a ledge needs to bring the head within boarding distance of the ramp, with
// the double jump kept for its top (or for when it has come down level with the ramp). Compare
// GetEvacJumpSpeed, which only counts on the double jump when the height needs it.
function GetEvacLeapSpeed( flat, below )
{
	if ( below > 160.0 )
		return GetEvacJumpSpeed( flat, below )
	return max( flat - 80.0, 0.0 ) / ( 0.92 + sqrt( 2.0 * ( 160.0 - below ) / 750.0 ) )
}

// Ledges level with the ramp but further out than the usual launch points: from the graph nodes up
// there, across the floor towards the ramp, to the edge (nodes sit well back from it). Looked for once
// per ramp, for every bot. spots = { pos, node, badUntil }; waits = the nodes themselves, nearest first.
function GetEvacLedges( bot, ramp )
{
	if ( file.evacLedges != null && Distance( file.evacLedges.ramp, ramp ) < BOT_EVAC_RAMP_MOVED )
		return file.evacLedges
	local result = { ramp = ramp, spots = [], waits = [] }
	file.evacLedges = result
	local nav = GetNavCache()
	local nodes = []	// { pos, dist }
	for ( local dx = -2; dx <= 2; dx++ )
	{
		for ( local dy = -2; dy <= 2; dy++ )
		{
			local key = NavCellKey( ramp.x + dx * BOT_NAV_CELL, ramp.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local flat = Length2D( ramp - pos )
				local below = ramp.z - ( pos.z + BOT_EVAC_HEAD_HEIGHT )
				if ( flat >= BOT_EVAC_LEDGE_NEAR && flat <= BOT_EVAC_LEDGE_FAR && below <= BOT_EVAC_LAUNCH_MAX_RISE && -below <= BOT_EVAC_LAUNCH_MAX_DROP )
					nodes.append( { pos = pos, dist = flat } )
			}
		}
	}
	nodes.sort( SortByDist )

	foreach ( node in nodes )
	{
		if ( result.waits.len() >= BOT_EVAC_LEDGE_NODES )
			break
		local close = false
		foreach ( other in result.waits )
		{
			if ( Distance( other, node.pos ) < BOT_EVAC_LEDGE_APART )
				close = true
		}
		if ( close )
			continue
		result.waits.append( node.pos )

		local dir = Normalize2D( ramp - node.pos )
		local floor = node.pos
		for ( local dist = BOT_EVAC_LEDGE_STEP; dist <= node.dist - BOT_EVAC_LEDGE_STOP; dist += BOT_EVAC_LEDGE_STEP )
		{
			local top = Vector( node.pos.x + dir.x * dist, node.pos.y + dir.y * dist, floor.z + 40.0 )
			// (A wall or a rail on the way: no further. That may still be close enough.)
			if ( !HasClearLine( bot, floor + Vector( 0, 0, 40 ), top ) )
				break
			local down = TraceLine( top, top - Vector( 0, 0, 40.0 + BOT_GAP_DROP ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
			if ( down.startSolid || down.fraction >= 1.0 || down.surfaceNormal.z < 0.7 )
				break
			floor = down.endPos
		}
		local known = false
		foreach ( spot in result.spots )
		{
			if ( Distance( spot.pos, floor ) < 48.0 )
				known = true
		}
		if ( !known )
			result.spots.append( { pos = floor, node = node.pos, badUntil = 0.0 } )
	}
	local best = null
	foreach ( spot in result.spots )
	{
		if ( best == null || Length2D( ramp - spot.pos ) < Length2D( ramp - best ) )
			best = spot.pos
	}
	printt( "BotAI:", nodes.len(), "nodes level with the evac ramp,", result.spots.len(), "ledges,",
		best != null ? "the closest " + Length2D( ramp - best ).tointeger() + " from it and " + ( ramp.z - best.z ).tointeger() + " below it at " + BotAI_DbgVec( best ) : "none" )
	return result
}

// Where to wait with no way to the ramp known: the nearest place level with it that we can walk to,
// or null (none).
function GetEvacWaitPos( bot, brain, ramp )
{
	if ( brain.evacWait != null || Time() < brain.nextEvacWaitSearch )
		return brain.evacWait
	brain.nextEvacWaitSearch = Time() + 2.0
	local checks = 0
	foreach ( pos in GetEvacLedges( bot, ramp ).waits )
	{
		if ( IsPilotBadNode( pos ) )
			continue
		if ( checks >= BOT_EVAC_WAIT_CHECKS )
			break
		checks++
		if ( !HasEvacRouteTo( bot, pos ) )
			continue
		brain.evacWait = pos
		break
	}
	return brain.evacWait
}

// Log: how a bot of the fleeing team died on its way to the ship.
function BotAI_LogEvacDeath( player, damageInfo )
{
	try
	{
		if ( !( player in file.brains ) || GetGameState() != eGameState.Epilogue )
			return
		local brain = file.brains[ player ]
		if ( brain.evac == null )
			return
		local text = "BotAI: " + player.GetPlayerName() + " died on the evac run at " + BotAI_DbgVec( player.GetOrigin() )
			+ format( ", speed %.0f down %.0f", Length2D( player.GetVelocity() ), -player.GetVelocity().z )
		if ( brain.evacRamp != null )
			text += format( ", %.0f from the ramp, %.0f below it", Length2D( brain.evacRamp - player.GetOrigin() ), brain.evacRamp.z - player.GetOrigin().z )
		text += ", going for " + BotAI_DbgVec( brain.evac.pos ) + ( brain.evacLaunch != null ? " (launch point" + ( brain.evacLaunch.reached ? ", reached)" : ")" ) : ( brain.evacWait != null ? " (waiting)" : "" ) )
		if ( brain.evacJumped )
			text += ", jumping for the ship"
		printt( text )
	}
	catch ( e )
	{
		printt( "BotAI: evac death log failed:", e )
	}
}

// Flat direction the ramp sticks out of the ship (its open side), or null.
function GetEvacRampOut( ramp )
{
	// (Known before the ship is there, and not off while it's still turning in.)
	if ( file.evacPrediction != null && file.evacPrediction.out != null )
		return file.evacPrediction.out
	local ship = "dropship" in level ? level.dropship : null
	if ( !IsValid( ship ) )
		return null
	local out = Normalize2D( ramp - ship.GetOrigin() )
	return Length2D( out ) > 0.5 ? out : null
}

// Nearest graph node within `radius` (flat) of pos and close to it in height, or null.
function FindNodeNear( nav, pos, radius )
{
	local best = null
	local bestDist = radius
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( pos.x + dx * BOT_NAV_CELL, pos.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local nodePos = nav.positions[ index ]
				if ( fabs( nodePos.z - pos.z ) > 80.0 )
					continue
				local dist = Length2D( nodePos - pos )
				if ( dist < bestDist )
				{
					bestDist = dist
					best = nodePos
				}
			}
		}
	}
	return best
}

// Where boarding is measured from (EvacShipTriggerCheck: the HeadFocus attachment).
function GetBotHeadPos( bot )
{
	local index = bot.LookupAttachment( "HeadFocus" )
	if ( index > 0 )
		return bot.GetAttachmentOrigin( index )
	return bot.GetOrigin() + Vector( 0, 0, BOT_EVAC_HEAD_HEIGHT )
}

// On the ground and not on a wall (IsOnGround alone is also true on a wallrun). Any floor counts:
// the dropship's, a prop's, a roof edge under part of the hull.
function IsBotOnFloor( bot )
{
	return bot.IsOnGround() && !bot.IsWallRunning()
}

// Which way to back off for a run-up: straight away from the ramp, or (right under it) out the
// ship's open side.
function GetEvacRunupDir( origin, ramp )
{
	local away = origin - ramp
	if ( Length2D( away ) >= 16.0 )
		return Normalize2D( away )
	local ship = "dropship" in level ? level.dropship : null
	if ( IsValid( ship ) )
		return Normalize2D( ramp - ship.GetOrigin() )
	return Vector( 1, 0, 0 )
}

// Last stretch to the ramp (from the ground or from a launch point), with nothing but real pilot
// moves: sprint at it, jump when close (or at the launch point's edge), steer the jump in the air
// (air control, see GetAirSteerInput) and double jump near the top of the jump while the head is
// still under the ramp point. A wallrun on the way (a building wall next to the ship) gives the
// double jump back: kick off the wall towards the ramp for more height, then double jump again.
// It only jumps with the speed the jump needs (see GetEvacJumpSpeed). Landing on a
// floor again without boarding counts as a miss (a wallrun doesn't), see also UpdateEvacLaunch.
// `below` = how far the ramp is above the head (standing head height while on the floor).
function BotEvacBoardTick( bot, brain, ramp )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local toRamp = ramp - origin
	local flat = Length2D( toRamp )
	local launch = brain.evacLaunch
	local below = ramp.z - ( origin.z + BOT_EVAC_HEAD_HEIGHT )
	// (IsOnGround is true on a wallrun too: only a real floor counts as landed.)
	local onFloor = IsBotOnFloor( bot )
	local onWall = bot.IsWallRunning()

	// Boarding from the ground for a while without getting on (a wall or a rail in the way that the
	// line check missed): stop for a moment and come in from another approach node.
	if ( brain.evacBoardSince == 0.0 )
		brain.evacBoardSince = now
	else if ( launch == null && now - brain.evacBoardSince > BOT_EVAC_BOARD_MAX_TIME && onFloor )
	{
		printt( "BotAI:", bot.GetPlayerName(), "can't board the evac ship from here, trying another approach" )
		brain.evacBoardBlockedUntil = now + BOT_EVAC_BOARD_BLOCK
		brain.evacBoardSince = 0.0
		if ( brain.evacApproach != null && brain.evacApproach.pos != null )
			MarkPilotBadNode( brain.evacApproach.pos )
		else
			brain.evacForceApproachUntil = now + BOT_EVAC_FORCE_APPROACH_TIME	// (judged in sight from here: not again from here for a while)
		brain.evacApproach = null
		brain.evacApproachRetry = 0.0
		brain.evacRampVisible = false
		brain.evacRunupUntil = 0.0
		brain.evacJumped = false
		brain.nextRepathTime = 0.0
		return
	}

	AimAt( brain, bot.EyePosition(), ramp, false )

	local moveDir = toRamp
	local pressed = 0
	if ( onFloor )
	{
		if ( brain.evacJumped )
		{
			brain.evacJumped = false
			brain.evacFails++
			if ( launch != null )
				launch.fails++
			printt( "BotAI:", bot.GetPlayerName(), "missed the evac ramp", launch != null ? "from a launch point" : "from the ground", "(" + brain.evacFails + "),",
				"head got within", brain.evacBestHead != null ? brain.evacBestHead.tointeger() : -1, "of it (120 needed)" )
			brain.evacRunupDone = false
		}
		brain.evacBestHead = null
		// Landing gives the double jump back.
		brain.usedDoubleJump = false
		brain.evacOnWall = false
		brain.evacJumpPressed = false

		if ( now < brain.evacRunupUntil && brain.evacRunupDir != null )
		{
			// Backing off for the run-up, but never off an edge.
			if ( IsGapAhead( bot, brain.evacRunupDir ) )
				brain.evacRunupUntil = 0.0
			else
				moveDir = brain.evacRunupDir
		}
		else
		{
			// Jump once we're fast enough to get there: a bot that waited right here for the ship starts
			// from a standstill, and a jump from that goes nowhere. (The closer, the less it takes.)
			local onLedge = launch != null && launch.ledge
			local jumpDist = launch != null ? BOT_EVAC_LAUNCH_JUMP_DIST : BOT_EVAC_GROUND_JUMP_DIST
			local vel = bot.GetVelocity()
			local along = flat > 1.0 ? ( vel.x * toRamp.x + vel.y * toRamp.y ) / flat : 0.0
			local fastEnough = along >= ( onLedge ? GetEvacLeapSpeed( flat, below ) : GetEvacJumpSpeed( flat, below ) ) * BOT_EVAC_JUMP_SPEED
			local atEdge = launch != null && IsGapAhead( bot, toRamp, onLedge ? BOT_EVAC_LEDGE_AHEAD : BOT_GAP_CHECK_AHEAD )
			if ( atEdge && !fastEnough && !brain.evacRunupDone && !IsGapAhead( bot, GetEvacRunupDir( origin, ramp ) ) )
			{
				// At the launch point's edge without the speed: back off once for a run-up.
				brain.evacRunupDone = true
				brain.evacRunupDir = GetEvacRunupDir( origin, ramp )
				brain.evacRunupUntil = now + BOT_EVAC_RUNUP_TIME
				moveDir = brain.evacRunupDir
			}
			else if ( below > -BOT_EVAC_HEAD_MARGIN && ( atEdge || ( flat < jumpDist && fastEnough ) ) )
				pressed = BOT_IN_JUMP
		}
		// Sprinting run-up on the floor (the jump keeps that speed).
		local runRelative = MoveDirRelativeToView( moveDir, brain.yaw )
		BotSetInput( bot, runRelative.forward.tofloat(), runRelative.side.tofloat(), brain.pitch.tofloat(), brain.yaw.tofloat(), BOT_IN_SPEED )
		if ( pressed != 0 )
		{
			BotPressButtons( bot, pressed )
			brain.evacJumpPressed = true
		}
		return
	}

	// Off the floor after a boarding jump = a jump for the ramp (counted as a miss once we land on a
	// floor again; a wallrun on the way isn't a landing). Just stepping off a curb or a step isn't.
	if ( brain.evacJumpPressed )
		brain.evacJumped = true
	local headDist = Distance( GetBotHeadPos( bot ), ramp )
	if ( brain.evacBestHead == null || headDist < brain.evacBestHead )
		brain.evacBestHead = headDist

	if ( onWall )
	{
		// Touching the wall gives the double jump back (once, as the wallrun starts).
		if ( !brain.evacOnWall )
		{
			brain.evacOnWall = true
			brain.evacWallSince = now
			brain.evacWallKicked = false
			brain.usedDoubleJump = false
		}
		// After a moment on the wall (so the wallrun has caught), jump off it with the input towards
		// the ramp: the kick goes up and out, and the double jump is still there for the top of it.
		// Only while the ramp isn't well below us (then letting go and falling in is enough).
		local wallHead = GetBotHeadPos( bot )
		if ( !brain.evacWallKicked && now - brain.evacWallSince >= BOT_EVAC_WALL_KICK_DELAY && ramp.z > wallHead.z - BOT_EVAC_HEAD_MARGIN )
		{
			brain.evacWallKicked = true
			brain.evacJumpPressed = true
			pressed = BOT_IN_JUMP
			printt( "BotAI:", bot.GetPlayerName(), "kicking off a wall for the evac ramp,", ( ramp.z - wallHead.z ).tointeger(), "below it,",
				Length2D( ramp - wallHead ).tointeger(), "away" )
		}
		local wallRelative = MoveDirRelativeToView( toRamp, brain.yaw )
		BotSetInput( bot, wallRelative.forward.tofloat(), wallRelative.side.tofloat(), brain.pitch.tofloat(), brain.yaw.tofloat(), BOT_IN_SPEED )
		if ( pressed != 0 )
			BotPressButtons( bot, pressed )
		return
	}
	brain.evacOnWall = false

	// In the air: one double jump per airtime (given back by a wallrun), near the top of the jump
	// (or already falling) while the head is still under the ramp point: that's where the second
	// fixed rise adds the most height.
	local head = GetBotHeadPos( bot )
	// (Only on top of a real jump or kick: walking off a ledge, the first tick already has vz ~0.)
	if ( brain.evacJumpPressed && !brain.usedDoubleJump && head.z < ramp.z && bot.GetVelocity().z < BOT_EVAC_DOUBLE_JUMP_VZ )
	{
		brain.usedDoubleJump = true
		pressed = BOT_IN_JUMP
	}
	// Air control towards the ramp point, with this bot's skill at it (GetAirSteerInput also eases
	// off once we're carried far enough, so we don't sail past it).
	local steer = GetAirSteerInput( bot, brain, ramp )
	BotSetInput( bot, steer.forward.tofloat(), steer.side.tofloat(), brain.pitch.tofloat(), brain.yaw.tofloat(), BOT_IN_SPEED )
	if ( pressed != 0 )
		BotPressButtons( bot, pressed )
}

//---------------------------------------------------------
// Sides
//---------------------------------------------------------
// Who a bot fights. With two teams a side is just the team number and everything goes through the engine's
// own team lists, as always. Free For All leaves its players on the IMC and the Militia although all of them
// are enemies, and Fireteam / Wingman FFA have four and eight teams: there GetOtherTeam() names one wrong
// team, so a side is { foeOf = bot } or { allyOf = bot } and the lists are filtered with BotIsEnemy.
function EnemySide( bot )
{
	return file.sidesMode == BOT_SIDES_TEAMS ? GetOtherTeam( bot.GetTeam() ) : { foeOf = bot }
}

// (A bot is on its own side.)
function OwnSide( bot )
{
	return file.sidesMode == BOT_SIDES_TEAMS ? bot.GetTeam() : { allyOf = bot }
}

function BotIsEnemy( bot, ent )
{
	return PilotBots_AreEnemies( bot, ent )
}

function IsOnSide( ent, side )
{
	if ( typeof side != "table" )
		return ent.GetTeam() == side
	// (Nobody's: a turret not taken yet, someone still joining.)
	if ( ent.GetTeam() == TEAM_UNASSIGNED )
		return false
	return ( "foeOf" in side ) ? BotIsEnemy( side.foeOf, ent ) : !BotIsEnemy( side.allyOf, ent )
}

function FilterSide( ents, side )
{
	local result = []
	foreach ( ent in ents )
	{
		if ( IsValid( ent ) && IsOnSide( ent, side ) )
			result.append( ent )
	}
	return result
}

function SidePlayers( side )
{
	return typeof side == "table" ? FilterSide( GetPlayerArray(), side ) : GetPlayerArrayOfTeam( side )
}

// (Team -1: every team. The radius must be an int, -1 = whole map.)
function SideNPCs( className, side, origin, radius )
{
	if ( typeof side != "table" )
		return GetNPCArrayEx( className, side, origin, radius )
	return FilterSide( GetNPCArrayEx( className, -1, origin, radius ), side )
}

function SideProjectiles( className, side, origin, radius )
{
	if ( typeof side != "table" )
		return GetProjectileArrayEx( className, side, origin, radius )
	return FilterSide( GetProjectileArrayEx( className, -1, origin, radius ), side )
}

// Whose leads a bot shares (file.intel): its team's, or with no teams nobody's but its own.
function IntelKey( bot )
{
	return file.sidesMode == BOT_SIDES_FFA ? bot : bot.GetTeam()
}

//---------------------------------------------------------
// Threats
//---------------------------------------------------------
function UpdateThreat( bot, brain, isTitan, hasVisibleTarget )
{
	local origin = bot.GetOrigin()
	local enemyTeam = EnemySide( bot )

	// In a titan, an enemy nuclear ejection nearby beats everything: run straight out of the blast
	// (the titan dash kicks in as the run starts, see UpdateTitanDash).
	brain.fleeingNuke = false
	// (Pilots too in Frontier Defense: the nuke titans' blast is meant for whoever is around the harvester.)
	if ( isTitan || IsFrontierDefense() )
	{
		local nuke = FindNukeThreat( bot )
		if ( nuke != null )
		{
			if ( !brain.fleeing )
				printt( "BotAI:", bot.GetPlayerName(), "running from a nuclear ejection" )
			StartFleeing( bot, brain, nuke.pos, nuke.until - Time() + 0.5, true )
			brain.fleeingNuke = true
			return
		}
	}

	// Live grenade nearby: short dash straight away from it, no pathing.
	if ( !isTitan )
	{
		// The radius argument of the Get*ArrayEx natives must be an integer.
		local grenades = SideProjectiles( "npc_grenade_frag", enemyTeam, origin, BOT_GRENADE_DANGER_RADIUS )
		if ( grenades.len() > 0 )
		{
			// On the evac run only a quick hop aside, then straight back on the way to the ship.
			local dodge = brain.evac != null ? RandomFloat( BOT_EVAC_GRENADE_DODGE_MIN, BOT_EVAC_GRENADE_DODGE_MAX ) : RandomFloat( 1.0, 1.5 )
			StartFleeing( bot, brain, grenades[0].GetOrigin(), dodge, true )
			return
		}
	}

	// Escaping on the evac ship: getting there is the way out, not running somewhere else. A
	// retreat begun before the evac (from a titan, hurt) is dropped right away instead of being
	// run to the end; only a grenade dodge runs its course.
	if ( brain.evac != null )
	{
		if ( brain.fleeing && ( !brain.fleeDirect || Time() >= brain.fleeUntil ) )
			StopFleeing( brain )
		return
	}

	if ( brain.fleeing )
	{
		// The fight turned while backing off (they looked away, ran dry or got hurt): back into it.
		if ( !isTitan && hasVisibleTarget && !brain.fleeDirect && !brain.threatIsTitan && !IsCloaked( bot )
			&& Time() - brain.fleeStartTime > BOT_DUEL_TURN_AFTER && GetDuelChance( bot, brain, brain.target ) >= BOT_DUEL_TURNED )
		{
			local hold = { back = false, target = brain.target, until = Time() + BOT_TACTIC_HOLD }
			brain.tacticDecisions[ "hurt" ] <- hold
			brain.tacticDecisions[ "crowd" ] <- hold
			StopFleeing( brain )
			return
		}
		// They came after us to where we hid: on to the next spot, away from where they are now.
		if ( hasVisibleTarget && Time() >= brain.nextFleePick && IsHidingFromFlee( bot, brain ) )
		{
			brain.fleeFrom = brain.target.GetOrigin()
			PickRetreatGoal( bot, brain, brain.fleeFrom )
		}
		if ( Time() < brain.fleeUntil )
			return
		if ( WantsMoreRecovery( bot, brain, isTitan, hasVisibleTarget ) )
		{
			brain.fleeUntil = Time() + 1.0
			return
		}
		StopFleeing( brain )
	}

	// Our titan is out and can be climbed into: that is the answer to titans and to being hurt,
	// not running away from it (see ChooseAction).
	if ( !isTitan && brain.embarkTitan != null )
		return

	local threatPos = FindThreatPosition( bot, brain, isTitan, hasVisibleTarget, enemyTeam )
	if ( threatPos == null )
		return

	// Badly hurt: run for longer, to cover inside a building, until health comes back.
	local hurt = !isTitan && bot.GetHealth() < bot.GetMaxHealth() * BOT_PILOT_FLEE_HEALTH
	local duration = hurt ? RandomFloat( 5.0, 9.0 ) : RandomFloat( 2.5, 5.0 )
	// A titan too close while we can hurt it: only get some room, then turn and shoot again
	// (nothing gets shot while running away).
	if ( !isTitan && brain.threatIsTitan && GetBotUsableAntiTitanWeapon( bot ) != null )
		duration = RandomFloat( BOT_TITAN_FLEE_MIN, BOT_TITAN_FLEE_MAX )
	StartFleeing( bot, brain, threatPos, duration, false )
}

// Where the danger to run from is, or null. Leaves brain.threatIsTitan set when it's a titan.
function FindThreatPosition( bot, brain, isTitan, hasVisibleTarget, enemyTeam )
{
	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()
	brain.threatIsTitan = false

	// On foot vs an enemy titan (player or auto-titan): fight it with the anti-titan weapon from range,
	// but back off if it gets close enough to stomp us, or if we have nothing (loaded) that hurts it.
	if ( !isTitan && brain.rodeoTarget == null )
	{
		local hasAntiTitan = GetBotUsableAntiTitanWeapon( bot ) != null
		foreach ( titan in GetEnemyTitansNear( enemyTeam, origin, BOT_FLEE_TITAN_DIST ) )
		{
			if ( !CanSee( bot, eye, titan ) )
				continue
			if ( !hasAntiTitan || Distance( origin, titan.GetOrigin() ) < BOT_TITAN_TOO_CLOSE_DIST )
			{
				brain.threatIsTitan = true
				return titan.GetOrigin()
			}
		}
	}

	// Losing to a group of NPCs, or to ones as good as a pilot (in sight or shooting from where we aren't
	// looking). With a pilot in sight that fight decides, below.
	if ( !isTitan && file.retreatOdds > 0.0 && !brain.cpOnPoint && !( hasVisibleTarget && brain.target.IsPlayer() ) )
	{
		local health = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )
		local npcs = health < BOT_TACTIC_HURT_HEALTH ? GetNPCThreat( bot, brain ) : null
		if ( npcs != null && DecideRetreat( bot, brain, "npc", health < brain.fleeHealth, npcs.ent ) )
			return npcs.pos
	}

	if ( !hasVisibleTarget )
		return null

	if ( isTitan )
		return FindTitanThreatPosition( bot, brain, enemyTeam )

	// A few grunts and spectres are fodder for a pilot, never a reason to run (more than that: above). Against a pilot, back out
	// when hurt enough for this temperament's nerve (aggressive: nearly dead and losing badly;
	// cautious: below about half health, whatever the enemy's health). Both that and holding on when merely
	// losing are leanings: what has been working in this mode decides (see DecideRetreat).
	local ownFrac = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )
	if ( brain.target.IsPlayer() )
	{
		local targetFrac = brain.target.GetHealth().tofloat() / max( brain.target.GetMaxHealth(), 1 )
		local wantsOut = ownFrac < brain.fleeHealth && targetFrac > ownFrac + brain.fleeMargin
		if ( ( wantsOut || ( ownFrac < BOT_TACTIC_HURT_HEALTH && targetFrac > ownFrac ) )
			&& DecideRetreat( bot, brain, "hurt", wantsOut ) )
			return brain.target.GetOrigin()
	}

	// Outnumbered by enemy pilots: back away from the middle of the group.
	local ffa = file.sidesMode == BOT_SIDES_FFA
	local enemyCount = 0
	local enemyCenter = Vector( 0, 0, 0 )
	foreach ( enemy in SidePlayers( enemyTeam ) )
	{
		local dist = IsAlive( enemy ) ? Distance( origin, enemy.GetOrigin() ) : 0.0
		if ( !IsAlive( enemy ) || dist > BOT_OUTNUMBER_DIST )
			continue
		// With no teams they fight each other too: only the ones turned on us count.
		if ( ffa && enemy != brain.target && !IsLookingAt( enemy, bot ) )
			continue
		if ( !CanSpotCloaked( bot, brain, enemy, dist, isTitan ) || !CanSee( bot, eye, enemy ) )
			continue
		enemyCount++
		enemyCenter = enemyCenter + enemy.GetOrigin()
	}
	local seenCount = enemyCount

	local allyCount = 0
	foreach ( ally in SidePlayers( OwnSide( bot ) ) )
	{
		if ( ally != bot && IsAlive( ally ) && Distance( origin, ally.GetOrigin() ) < BOT_OUTNUMBER_DIST )
			allyCount++
	}

	// (With no teams nobody ever has an ally: one enemy alone is a duel, not a crowd.)
	local margin = ffa ? max( 2, brain.outnumberMargin ) : brain.outnumberMargin
	local crowded = enemyCount >= allyCount + margin
	if ( seenCount > 0 && ( crowded || ( file.retreatOdds > 0.0 && enemyCount >= allyCount + 2 ) )
		&& DecideRetreat( bot, brain, "crowd", crowded ) )
		return enemyCenter * ( 1.0 / seenCount )

	return null
}

// Modes where staying alive counts for more than the next trade: no team to cover a death (or a small one),
// one life per round, or titans that can't be ejected from. Bots there are readier to back off, and stay
// away until they have recovered. (Mode names, not constants: see BotManagerEnabledForMode.)
function IsBotSurvivalMode()
{
	switch ( GameRules.GetGameMode() )
	{
		case "ps":
		case "lf":
		case "ffa":
		case "gg":
		case "bce":
		case "wffa":
		case "fireteam":
		case "tffa":
		case "tffa_turbo":
		case "ttdm":
		case "ttdm_turbo":
		case "ttdm_auto":
			return true
	}
	return false
}

// How much a bot goes by the learned record: the easiest ones hardly, high lethality fully.
function GetTacticInfluence( brain )
{
	switch ( brain.lethality.level )
	{
		case 0:
			return 0.25
		case 1:
			return 0.6
		case 2:
			return 0.85
	}
	return 1.0
}

// One of options, by the odds given and what has worked (mp/_pilotbots_tactics.nut; just the odds without it).
function PickTactic( bot, brain, topic, options, weights, enemy )
{
	if ( "PilotBots_TacticPick" in getroottable() )
	{
		try { return PilotBots_TacticPick( topic, options, weights, GetTacticInfluence( brain ), enemy ) }
		catch ( e ) { BotReportError( bot, "PilotBots_TacticPick", e ) }
	}
	local total = 0.0
	foreach ( weight in weights )
		total += weight
	local roll = RandomFloat( 0.0, total )
	foreach ( i, weight in weights )
	{
		roll -= weight
		if ( roll <= 0.0 && weight > 0.0 )
			return options[i]
	}
	return options[0]
}

// The bot went with option: its outcome is noted for the next time.
function FollowTactic( bot, topic, option, enemy, duration )
{
	if ( !( "PilotBots_TacticBegin" in getroottable() ) )
		return
	try { PilotBots_TacticBegin( bot, topic, option, enemy, duration ) }
	catch ( e ) { BotReportError( bot, "PilotBots_TacticBegin", e ) }
}

// -1..1, how deadly a spot has been for bots on this map (0 = unknown).
function GetSpotRisk( pos )
{
	if ( !( "PilotBots_TacticSpotRisk" in getroottable() ) )
		return 0.0
	try { return PilotBots_TacticSpotRisk( pos ) }
	catch ( e ) {}
	return 0.0
}

function TacticRange( dist )
{
	return dist < 500.0 ? "near" : ( dist < 1500.0 ? "mid" : "far" )
}

// In a fight that is going badly (kind: "hurt" / "crowd" / "titan" / "npc"): true to back off, false to press on.
// leaning: this bot's temperament says to back off. The answer is kept for a few seconds, so a bot that
// decided to fight it out does. enemy: who it's about, the bot's target if left out.
function DecideRetreat( bot, brain, kind, leaning, enemy = null )
{
	local now = Time()
	local target = enemy != null ? enemy : brain.target
	local duel = kind == "hurt" || kind == "crowd"
	// Hurt isn't losing: a fight that can still be won is fought, whatever the temperament says.
	if ( duel && GetDuelChance( bot, brain, target ) >= BOT_DUEL_WINNABLE )
		return false
	if ( kind in brain.tacticDecisions )
	{
		local held = brain.tacticDecisions[ kind ]
		// (A group of NPCs is one fight, whichever of them is in front.)
		if ( ( held.target == target || kind == "npc" ) && now < held.until )
			return held.back
	}
	// Just came out of a retreat: no running in circles, unless it's the bot's nature to.
	if ( !leaning && now - brain.fleeStartTime < BOT_TACTIC_RETREAT_GAP )
		return false

	// Nowhere to go but the open, with a pilot aiming at our back: fight on. Not noted as a choice, there was none.
	if ( duel && !CanReachRetreat( bot, brain, target ) )
	{
		brain.tacticDecisions[ kind ] <- { back = false, target = target, until = now + BOT_TACTIC_HOLD * 0.5 }
		return false
	}

	local back = leaning ? 0.9 : file.retreatOdds
	// (Numbered: backing off on foot changed during 3.1.0's tests, and the record from before doesn't count. "4":
	// only asked in fights that are being lost, with cover at hand that can be reached mostly out of sight.)
	local topic = kind + ( kind == "titan" ? "_" : ( duel ? "4_" : "2_" ) ) + TacticRange( Distance( bot.GetOrigin(), target.GetOrigin() ) )
	local option = PickTactic( bot, brain, topic, [ "press", "back" ], [ 1.0 - back, back ], target )
	FollowTactic( bot, topic, option, target, BOT_TACTIC_FOLLOW )
	brain.tacticDecisions[ kind ] <- { back = option == "back", target = target, until = now + BOT_TACTIC_HOLD }
	return option == "back"
}

// 0..1, roughly how likely this pilot is to win the duel with enemy: both healths, who is aiming at whom, who has
// a loaded weapon, and who else is in it. 0 against a titan.
function GetDuelChance( bot, brain, enemy )
{
	if ( !IsValid( enemy ) || !IsAlive( enemy ) || !enemy.IsPlayer() || IsTitanEntity( enemy ) || bot.IsTitan() )
		return 0.0

	local own = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )
	local theirs = enemy.GetHealth().tofloat() / max( enemy.GetMaxHealth(), 1 )
	local chance = own / max( own + theirs, 0.01 )

	if ( !IsLookingAt( enemy, bot ) )
		chance += 0.2		// the first shots are free
	if ( IsWeaponUnready( enemy ) )
		chance += 0.15
	if ( IsWeaponUnready( bot ) )
		chance -= 0.25

	// Others in it: enemies aiming at us, and team mates on the same enemy.
	local eye = bot.EyePosition()
	foreach ( other in SidePlayers( EnemySide( bot ) ) )
	{
		if ( other == enemy || !IsAlive( other ) || Distance( eye, other.GetOrigin() ) > BOT_OUTNUMBER_DIST || !IsLookingAt( other, bot ) )
			continue
		if ( CanSpotCloaked( bot, brain, other, Distance( eye, other.GetOrigin() ), false ) && CanSee( bot, eye, other ) )
			chance -= other.IsTitan() ? 0.4 : 0.2
	}
	if ( file.sidesMode != BOT_SIDES_FFA )
	{
		local help = 0.0
		foreach ( ally in SidePlayers( OwnSide( bot ) ) )
		{
			if ( ally != bot && IsAlive( ally ) && Distance( ally.GetOrigin(), enemy.GetOrigin() ) < BOT_OUTNUMBER_DIST && IsLookingAt( ally, enemy )
				&& CanSee( ally, ally.EyePosition(), enemy ) )
				help += 0.1
		}
		chance += min( help, 0.2 )
	}
	return max( 0.0, min( 1.0, chance ) )
}

// Reloading, or nothing left in the clip.
function IsWeaponUnready( player )
{
	local weapon = player.GetActiveWeapon()
	if ( !IsValid( weapon ) )
		return true
	return weapon.IsReloading() || ( GetWeaponClipSize( weapon ) > 0 && weapon.GetWeaponPrimaryClipCount() <= 0 )
}

// Can this pilot get out of enemy's sight without a long run in front of their gun?
function CanReachRetreat( bot, brain, enemy )
{
	local origin = bot.GetOrigin()
	if ( Distance( origin, enemy.GetOrigin() ) > BOT_RETREAT_SHOOT_DIST )
		return true
	// (What gets a hurt pilot killed is the stretch in the enemy's sight, not how far the cover is.)
	if ( FindRetreatSpot( bot, brain, enemy.GetOrigin() ) == null )
		return false
	return brain.retreatSpot.exposed <= BOT_RETREAT_EXPOSED_MAX || !IsLookingAt( enemy, bot )
}

// Got away (not in Frontier Defense), nobody in sight, but not fit to fight yet (pilots heal, titan shields come
// back): stay hidden a little longer.
function WantsMoreRecovery( bot, brain, isTitan, hasVisibleTarget )
{
	local now = Time()
	if ( file.retreatOdds <= 0.0 || brain.fleeDirect || hasVisibleTarget || now < brain.underFireUntil
		|| now - brain.fleeStartTime > file.recoverMax )
		return false
	if ( !isTitan )
		return bot.GetHealth() < bot.GetMaxHealth() * BOT_RECOVER_HEALTH
	local soul = bot.GetTitanSoul()
	if ( !IsValid( soul ) || soul.GetShieldHealthMax() <= 0 )
		return false
	return soul.GetShieldHealth() < soul.GetShieldHealthMax() * BOT_RECOVER_SHIELD
}

// A titan's health and shield together, over its full health.
function GetTitanStrength( titan )
{
	local total = titan.GetHealth().tofloat()
	local soul = titan.GetTitanSoul()
	if ( IsValid( soul ) )
		total += soul.GetShieldHealth()
	return total / max( titan.GetMaxHealth(), 1 )
}

// Titans don't back off from pilots, grunts or their own damage (health doesn't come back;
// they eject when it's over). Only a clear titan-count disadvantage makes them give ground, and in the
// versus modes a titan duel being lost: the shield does come back (see DecideRetreat).
function FindTitanThreatPosition( bot, brain, enemyTeam )
{
	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()

	if ( file.retreatOdds > 0.0 && !brain.swatting && IsTitanEntity( brain.target ) )
	{
		local own = GetTitanStrength( bot )
		if ( own < BOT_TACTIC_TITAN_HURT && GetTitanStrength( brain.target ) > own + 0.1 && DecideRetreat( bot, brain, "titan", false ) )
			return brain.target.GetOrigin()
	}

	local enemyCount = 0
	local enemyCenter = Vector( 0, 0, 0 )
	foreach ( titan in GetTitansOfTeam( enemyTeam, origin, BOT_TITAN_OUTNUMBER_RADIUS ) )
	{
		if ( !IsAlive( titan ) || !CanSee( bot, eye, titan ) )
			continue
		// (No teams: the ones busy with each other don't count.)
		if ( file.sidesMode == BOT_SIDES_FFA && titan != brain.target && !IsLookingAt( titan, bot ) )
			continue
		enemyCount++
		enemyCenter = enemyCenter + titan.GetOrigin()
	}

	// Ourselves included.
	local allyCount = GetTitansOfTeam( OwnSide( bot ), origin, BOT_TITAN_OUTNUMBER_RADIUS ).len()
	if ( enemyCount > 0 && enemyCount >= allyCount + brain.lethality.titan.outnumberMargin )
		return enemyCenter * ( 1.0 / enemyCount )

	return null
}

// An enemy nuclear ejection close enough to hurt, or null. Expired ones are dropped here.
function FindNukeThreat( bot )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local team = bot.GetTeam()
	for ( local i = file.nukes.len() - 1; i >= 0; i-- )
	{
		local nuke = file.nukes[ i ]
		if ( now > nuke.until )
		{
			file.nukes.remove( i )
			continue
		}
		// The blast only hurts the other team (with no teams, everyone but whose titan it was).
		local hurtsUs = file.sidesMode == BOT_SIDES_FFA ? !( "owner" in nuke ) || nuke.owner != bot : nuke.team != team
		if ( hurtsUs && Distance( origin, nuke.pos ) < BOT_NUKE_DANGER_RADIUS )
			return nuke
	}
	return null
}

function GetEnemyTitansNear( enemyTeam, origin, radius )
{
	local titans = SideNPCs( "npc_titan", enemyTeam, origin, BOT_FLEE_TITAN_RADIUS )
	foreach ( player in SidePlayers( enemyTeam ) )
	{
		if ( IsAlive( player ) && player.IsTitan() && Distance( origin, player.GetOrigin() ) < radius )
			titans.append( player )
	}
	return titans
}

function StartFleeing( bot, brain, threatPos, duration, direct )
{
	if ( !brain.fleeing )
		brain.fleeStartTime = Time()
	brain.fleeing = true
	brain.fleeUntil = Time() + duration
	brain.fleeFrom = threatPos
	brain.fleeDirect = direct
	if ( direct )
	{
		brain.fleeGoal = null
		brain.fleeCover = false
		brain.nextRepathTime = 0.0
		return
	}
	PickRetreatGoal( bot, brain, threatPos )
	// The tactical ability is there for this: no waiting for the next time to think about it.
	if ( !bot.IsTitan() )
		brain.nextTacticalTime = min( brain.nextTacticalTime, Time() - 0.01 )
}

// Where to back off to. On foot, the nearest spot the enemies in sight can't see: every second in the open with
// our back to them is the dangerous part. None around (or in a titan): somewhere far, as ChooseFleeGoal finds it.
function PickRetreatGoal( bot, brain, threatPos )
{
	brain.nextFleePick = Time() + BOT_RETREAT_REPICK
	brain.nextRepathTime = 0.0
	brain.fleeCover = false
	if ( !bot.IsTitan() )
	{
		local spot = FindRetreatSpot( bot, brain, threatPos )
		if ( spot != null )
		{
			brain.fleeGoal = spot
			brain.fleeCover = true
			return
		}
	}
	brain.fleeGoal = ChooseFleeGoal( bot, threatPos )
}

// The nearest spot on foot out of sight of threatPos and the other enemies in view, or null.
function FindRetreatSpot( bot, brain, threatPos )
{
	// (Just looked for while deciding.)
	local last = brain.retreatSpot
	if ( last != null && last.time == Time() && Distance( last.threat, threatPos ) < 50.0 )
		return last.pos

	local extra = []
	local eye = bot.EyePosition()
	foreach ( enemy in SidePlayers( EnemySide( bot ) ) )
	{
		if ( extra.len() >= 3 )
			break
		if ( IsAlive( enemy ) && Distance( eye, enemy.GetOrigin() ) < BOT_RETREAT_SHOOT_DIST && Distance( enemy.GetOrigin(), threatPos ) > 50.0
			&& CanSpotCloaked( bot, brain, enemy, Distance( eye, enemy.GetOrigin() ), false ) && CanSee( bot, eye, enemy ) )
			extra.append( enemy.GetOrigin() )
	}
	local spot = FindCoverSpot( bot, threatPos, { extra = extra, needPeek = false, minThreatDist = 200.0
		maxRadius = BOT_RETREAT_COVER_DIST, eyeHeight = brain.threatIsTitan ? 180.0 : 56.0, retreat = true } )
	local pos = spot != null ? spot.pos : null
	brain.retreatSpot = { pos = pos, threat = threatPos, time = Time(), exposed = spot != null ? spot.exposed : 0.0 }
	return pos
}

// How much of the straight way from one spot to another is in sight of eye (up to the whole distance).
function GetExposedRun( bot, from, to, eye )
{
	local length = Distance( from, to )
	local steps = max( 1, min( BOT_RETREAT_EXPOSED_STEPS, ( length / BOT_RETREAT_EXPOSED_STEP ).tointeger() ) )
	local seen = 0
	// (Midpoints of equal stretches: the end is known to be hidden.)
	for ( local i = 0; i < steps; i++ )
	{
		local point = from + ( to - from ) * ( ( i + 0.5 ) / steps )
		if ( HasClearLine( bot, eye, point + Vector( 0, 0, 50 ) ) )
			seen++
	}
	return length * seen / steps
}

// Made it to the spot out of sight we were backing off to.
function IsHidingFromFlee( bot, brain )
{
	return brain.fleeing && !brain.fleeDirect && brain.fleeCover && brain.fleeGoal != null
		&& Distance2D( bot.GetOrigin(), brain.fleeGoal ) < BOT_RETREAT_REACHED
}

// Backing off with the enemy in sight and cover not at hand: facing them and shooting on the way (the feet keep
// going where they were going, see BOT_INPUT_FOLLOWS_AIM). Not cloaked, that would give us away.
function ShootsWhileFleeing( bot, brain, hasVisibleTarget )
{
	if ( !hasVisibleTarget || brain.fleeDirect || brain.fleeGoal == null || bot.IsTitan() || IsCloaked( bot )
		|| IsTitanEntity( brain.target ) || brain.wrPhase != "none" || brain.roofHop != null )
		return false
	if ( IsHidingFromFlee( bot, brain ) )
		return true
	local weapon = bot.GetActiveWeapon()
	if ( !IsValid( weapon ) || weapon.IsReloading() || ( GetWeaponClipSize( weapon ) > 0 && weapon.GetWeaponPrimaryClipCount() <= 0 ) )
		return false
	local origin = bot.GetOrigin()
	return Distance( origin, brain.target.GetOrigin() ) < BOT_RETREAT_SHOOT_DIST
		&& !( brain.fleeCover && Distance2D( origin, brain.fleeGoal ) < BOT_RETREAT_SPRINT_DIST )
}

function StopFleeing( brain )
{
	brain.fleeing = false
	brain.fleeFrom = null
	brain.fleeGoal = null
	brain.fleeCover = false
	brain.threatIsTitan = false
	brain.path = []
	brain.pathIndex = 0
	brain.nextRepathTime = 0.0
}

// Somewhere to run to: farther from the threat than we are now, preferably inside a building
// (roof overhead) and out of the threat's line of sight.
function ChooseFleeGoal( bot, threatPos )
{
	local nodeCount = NavGetNodeCount()
	if ( nodeCount == 0 )
		return null

	local origin = bot.GetOrigin()
	local isTitan = bot.IsTitan()
	local currentDist = Distance( origin, threatPos )
	local threatEye = threatPos + Vector( 0, 0, 48 )
	local best = null
	local bestScore = -1.0e9
	for ( local i = 0; i < BOT_FLEE_CANDIDATES; i++ )
	{
		local pos = GetNodeVector( RandomInt( nodeCount ) )
		local travel = Distance( origin, pos )
		if ( travel < BOT_FLEE_MIN_TRAVEL || travel > BOT_FLEE_MAX_TRAVEL )
			continue
		// Titans don't run back to where one of them got stuck.
		if ( isTitan && IsTitanBadSpot( pos ) )
			continue

		local threatDist = Distance( pos, threatPos )
		// Titans don't fit indoors: a roof just means a spot they'll get stuck trying to reach.
		local indoors = !isTitan && IsUnderRoof( pos )
		local hidden = TraceLine( threatEye, pos + Vector( 0, 0, 48 ), null, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0

		// Getting closer is only fine if it puts a roof and a wall between us.
		if ( threatDist <= currentDist && !( indoors && hidden ) )
			continue

		local score = threatDist
		if ( indoors )
			score += BOT_FLEE_INDOOR_BONUS
		if ( hidden )
			score += BOT_FLEE_HIDDEN_BONUS
		// Not into a place where bots keep dying.
		score -= GetSpotRisk( pos ) * BOT_SPOT_RISK_WEIGHT

		if ( score > bestScore )
		{
			best = pos
			bestScore = score
		}
	}
	return best
}

function IsUnderRoof( pos )
{
	local start = pos + Vector( 0, 0, 32 )
	return TraceLine( start, start + Vector( 0, 0, BOT_ROOF_CHECK_HEIGHT ), null, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0
}

function GetDirectFleeDirection( bot, brain )
{
	local away = bot.GetOrigin() - brain.fleeFrom
	local dir = Vector( away.x, away.y, 0 )
	if ( Length2D( dir ) < 1.0 )
	{
		// Standing on top of it: just run backwards from where we're facing.
		local facing = bot.GetForwardVector()
		dir = Vector( -facing.x, -facing.y, 0 )
	}
	return dir * ( 200.0 / max( Length2D( dir ), 1.0 ) )
}

//---------------------------------------------------------
// Navigation
//---------------------------------------------------------
function ChooseGoal( bot, brain, isTitan )
{
	if ( brain.fleeing )
		return brain.fleeGoal

	// Epilogue: everything else waits, head for the evac ship.
	if ( brain.evac != null )
		return brain.evac.pos

	// Breaking off from a brawl to come back from a new angle.
	if ( Time() < brain.repositionUntil && brain.repositionPoint != null )
		return brain.repositionPoint

	// A titan that gave up on a route (see TitanStuckResponse): around through the detour point first.
	if ( isTitan && brain.titanDetour != null )
	{
		if ( Time() < brain.titanDetourUntil && Distance2D( bot.GetOrigin(), brain.titanDetour ) > BOT_FLANK_REACHED )
			return brain.titanDetour
		brain.titanDetour = null
	}

	// Capture point: close to ours, stay on it (no chasing or roaming off it); farther out we
	// head there once nothing more pressing is going on (below).
	local objective = null
	try { objective = GetObjectivePoint( bot, brain ) }
	catch ( e ) { BotReportError( bot, "GetObjectivePoint", e ) }
	if ( objective != null && brain.cpNear )
		return brain.cpHolding ? null : objective

	// Up on a roof and the target just dropped out of sight below: hold the height a moment (it
	// tends to come back into view) instead of jumping down after it.
	if ( !isTitan && brain.targetLastSeenPos != null && Time() - brain.targetLastSeenTime < BOT_ROOF_LOST_HOLD
		&& brain.targetLastSeenPos.z < bot.GetOrigin().z - BOT_ELEVATED_TARGET_HEIGHT && IsBotUpHigh( bot, brain ) )
		return null

	if ( brain.targetLastSeenPos != null )
	{
		if ( !isTitan && brain.temperament == "aggressive" )
		{
			// Straight after it, to where it is heading rather than where it was.
			local lost = Time() - brain.targetLastSeenTime
			if ( lost > 0.3 && brain.targetLastSeenVel != null )
			{
				local velocity = brain.targetLastSeenVel
				return brain.targetLastSeenPos + Vector( velocity.x, velocity.y, 0 ) * min( lost, BOT_CHASE_LEAD_TIME )
			}
		}
		else if ( !isTitan )
		{
			local chase = GetChasePoint( bot, brain )
			if ( chase != null )
				return chase
		}
		return brain.targetLastSeenPos
	}

	// Shot at by someone we can't see: go that way.
	if ( !isTitan && Time() < brain.alertUntil && brain.alertPos != null )
		return brain.alertPos

	// Holding a high point: stay put (not with a capture point to get to).
	if ( !isTitan && Time() < brain.holdUntil && objective == null )
		return null

	// Going up through a building (see TryGoUpstairs): once up there, watch the streets below.
	if ( !isTitan && brain.upstairsGoal != null )
	{
		local toGoal = brain.upstairsGoal - bot.GetOrigin()
		if ( Time() > brain.upstairsUntil )
		{
			brain.upstairsGoal = null
		}
		else if ( Length2D( toGoal ) < BOT_STAIRS_REACHED && fabs( toGoal.z ) < 64.0 )
		{
			brain.upstairsGoal = null
			brain.holdRoam = true
			brain.holdUntil = Time() + RandomFloat( BOT_STAIRS_HOLD_MIN, BOT_STAIRS_HOLD_MAX )
			brain.nextHoldLook = 0.0
			printt( "BotAI:", bot.GetPlayerName(), "made it upstairs, watching from above" )
			return null
		}
		else
			return brain.upstairsGoal
	}

	if ( !isTitan && brain.footTask == null )
	{
		local petTitan = bot.GetPetTitan()
		if ( IsAlive( petTitan ) )
			return petTitan.GetOrigin()
	}

	if ( objective != null )
		return BOT_UTILITY_ROUTES && !isTitan ? GetRouteGoal( bot, brain, objective, "objective" ) : objective

	// Frontier Defense: no roaming or hunting leads, the waves come for the harvester.
	if ( IsFrontierDefense() )
	{
		local defense = null
		try { defense = GetDefenseGoal( bot, brain, isTitan ) }
		catch ( e ) { BotReportError( bot, "GetDefenseGoal", e ) }
		return defense
	}

	// Hunt: head for where an enemy was last reported (not where it really is), usually through
	// a route point that fits the bot's style. Some bots roam for a bit after spawning instead.
	// Titans skip the roaming and flanking: they go straight for the fight.
	if ( isTitan || Time() > brain.roamUntil )
	{
		local prey = ChoosePrey( bot, brain )
		if ( prey != null )
		{
			if ( isTitan )
				return prey.GetOrigin()

			local lead = GetIntel( IntelKey( bot ), prey )
			if ( lead != null )
			{
				// (Or as close as walking gets to it, for a while: up on a roof with no way up.)
				local stuckBelow = brain.pathShort && brain.pathShortSince > 0.0 && Time() - brain.pathShortSince > BOT_REACH_END_WAIT
					&& brain.climbUntil == 0.0
				if ( Distance( bot.GetOrigin(), lead.pos ) > BOT_INTEL_CLEAR_DIST && !stuckBelow )
				{
					local flank = GetFlankPoint( bot, brain, prey, lead.pos )
					// Coming at it from a roof: its foot first, then up (see GetRoofSpotStage).
					if ( flank != null && brain.flankRoof != null )
						return GetRoofSpotStage( bot, brain, brain.flankRoof )
					local huntGoal = flank != null ? flank : lead.pos
					// (Utility routes: the same destination, by the ground or across the roofs.)
					if ( BOT_UTILITY_ROUTES )
						return GetRouteGoal( bot, brain, huntGoal, "hunt", lead.pos )
					return huntGoal
				}
				// Got there and nobody's around: the lead went cold.
				ClearIntel( IntelKey( bot ), prey )
				brain.prey = null
				brain.pathShort = false
				brain.pathShortSince = 0.0
			}
		}
	}

	// A captain with no lead: where the player it hunts likes to be (see PilotBots_CaptainHuntGoal), not a roam.
	if ( IsBotCaptainBrain( bot ) && ( "PilotBots_CaptainHuntGoal" in getroottable() ) )
	{
		local hunt = null
		try { hunt = PilotBots_CaptainHuntGoal( bot ) }
		catch ( e ) { BotReportError( bot, "PilotBots_CaptainHuntGoal", e ) }
		if ( hunt != null )
			return BOT_UTILITY_ROUTES && !isTitan ? GetRouteGoal( bot, brain, hunt, "hunt", hunt ) : hunt
	}

	// No leads: roam the map, and fight whoever turns up.
	local hasNav = NavGetNodeCount() > 0
	local patrolReached = brain.patrolGoal != null && Distance( bot.GetOrigin(), brain.patrolGoal ) < BOT_PILOT_NODE_REACHED * 2
	// Running across the roofs towards the goal (off the graph): roof lovers aren't pulled back
	// down to a new goal just because the time ran out.
	// (Nor while staying up on the roofs after a climb, see roofRunUntil.)
	local patrolExpired = Time() > brain.patrolUntil && !( !isTitan && brain.offGraph && brain.roofLove >= 0.5 )
		&& !( !isTitan && Time() < brain.roofRunUntil )
		&& !( BOT_UTILITY_ROUTES && !isTitan && brain.routeKind == "high" && brain.routeStage == "climb" )	// (nor mid-climb on a high route)
	if ( brain.patrolGoal == null || patrolExpired || patrolReached )
	{
		if ( brain.patrolGoal != null )
		{
			RememberVisited( brain, brain.patrolGoal )
			// Made it onto a roof spot: stay up on the roofs a while (the next goal is mostly the
			// next roof over), and usually stop to watch the streets first.
			if ( !isTitan && patrolReached && brain.roofGoal != null )
			{
				brain.roofGoal = null
				brain.roofStageSpot = null
				brain.roofRunUntil = max( brain.roofRunUntil, Time() + RandomFloat( BOT_ROOF_RUN_MIN, BOT_ROOF_RUN_MAX ) )
				if ( RandomInt( 100 ) < BOT_ROOF_SPOT_HOLD_CHANCE + 40 * brain.roofLove + brain.lethality.pilot.roofHoldChanceAdd )
				{
					brain.holdRoam = true
					brain.holdUntil = Time() + RandomFloat( BOT_ROOF_SPOT_HOLD_MIN, BOT_ROOF_SPOT_HOLD_MAX ) * brain.lethality.pilot.roofHoldTimeScale
					brain.nextHoldLook = 0.0
					brain.patrolGoal = null
					brain.patrolElevation = 0.0
					return null
				}
			}
			// Made it up to a high roaming goal: roof lovers stop there a moment and look around
			// (see IsHoldingVantage, no lead needed for this one).
			if ( !isTitan && patrolReached && brain.patrolElevation >= BOT_VANTAGE_MIN_ELEVATION
				&& RandomInt( 100 ) < BOT_ROOF_HOLD_CHANCE * brain.roofLove + brain.lethality.pilot.roofHoldChanceAdd )
			{
				brain.holdRoam = true
				brain.holdUntil = Time() + RandomFloat( BOT_ROOF_HOLD_MIN, BOT_ROOF_HOLD_MAX ) * brain.lethality.pilot.roofHoldTimeScale
				brain.nextHoldLook = 0.0
				brain.patrolGoal = null
				brain.patrolElevation = 0.0
				return null
			}
		}

		if ( hasNav )
		{
			brain.patrolGoal = ChooseExploreGoal( bot, brain )
			brain.patrolUntil = Time() + RandomFloat( BOT_PATROL_TIME * 0.5, BOT_PATROL_TIME * 1.35 )
		}
		else
		{
			// No node graph on this map: run straight at the enemy (stuck detection hops and re-picks).
			brain.patrolGoal = ChooseHuntGoal( bot )
			brain.patrolElevation = 0.0
			if ( brain.patrolGoal == null )
				brain.patrolGoal = GetRandomRoamPoint( bot )
			brain.patrolUntil = Time() + RandomFloat( 5.0, 10.0 )
		}
	}
	// A roof spot: its foot first, then up (see GetRoofSpotStage).
	if ( !isTitan && brain.roofGoal != null && brain.patrolGoal != null )
		return GetRoofSpotStage( bot, brain, brain.roofGoal )
	// Utility routes: the roaming goal by the ground or across the roofs (null: holding up there).
	if ( BOT_UTILITY_ROUTES && !isTitan && hasNav && brain.patrolGoal != null )
		return GetRouteGoal( bot, brain, brain.patrolGoal, "roam" )
	return brain.patrolGoal
}

// Mostly the nearest enemy, sometimes a random one so bots spread out; switch every so often.
function ChoosePrey( bot, brain )
{
	// In a titan, the nearest enemy titan anywhere on the map comes first.
	if ( bot.IsTitan() )
	{
		local titanPrey = FindNearestEnemyTitan( bot )
		if ( titanPrey != null )
		{
			if ( brain.prey != titanPrey )
			{
				brain.prey = titanPrey
				brain.preyUntil = Time() + RandomFloat( BOT_PREY_MIN_TIME, BOT_PREY_MAX_TIME )
			}
			return titanPrey
		}
	}

	// Pilots only hunt enemies the team has a lead on (see ReportIntel); no lead = no prey,
	// and the bot roams instead.
	local leads = GetTeamIntel( bot )
	if ( brain.prey != null && IsValid( brain.prey ) && IsAlive( brain.prey ) && Time() < brain.preyUntil && brain.prey in leads )
		return brain.prey

	// Closest lead wins, but pilots count as closer than grunts/spectres, and every teammate
	// already hunting an enemy makes it look farther away, so the team splits up between leads.
	local origin = bot.GetOrigin()
	local claims = GetPreyClaims( bot )
	local best = null
	local bestScore = 0.0
	foreach ( enemy, lead in leads )
	{
		if ( !IsValid( enemy ) || !IsAlive( enemy ) )
			continue
		local score = Distance( origin, lead.pos )
		if ( !enemy.IsPlayer() )
			score *= BOT_PREY_NPC_WEIGHT
		if ( enemy in claims )
			score *= 1.0 + BOT_PREY_CLAIM_PENALTY * claims[ enemy ]
		score *= RandomFloat( 1.0 - BOT_PREY_RANDOMNESS, 1.0 + BOT_PREY_RANDOMNESS )
		if ( best == null || score < bestScore )
		{
			best = enemy
			bestScore = score
		}
	}

	brain.prey = best
	brain.preyUntil = Time() + RandomFloat( BOT_PREY_MIN_TIME, BOT_PREY_MAX_TIME )
	return best
}

//---------------------------------------------------------
// Map knowledge
//---------------------------------------------------------
function ReportIntel( team, enemy, pos )
{
	if ( !( team in file.intel ) )
		file.intel[ team ] <- {}
	file.intel[ team ][ enemy ] <- { pos = pos, time = Time() }
}

function ClearIntel( team, enemy )
{
	if ( team in file.intel && enemy in file.intel[ team ] )
		delete file.intel[ team ][ enemy ]
}

function GetIntel( team, enemy )
{
	if ( !( team in file.intel ) || !( enemy in file.intel[ team ] ) )
		return null
	local lead = file.intel[ team ][ enemy ]
	return Time() - lead.time < BOT_INTEL_MEMORY ? lead : null
}

// The team's live leads (stale and dead ones dropped). Also where the radar-like ping happens:
// every so often one random enemy pilot's rough position becomes known, which keeps the match
// moving when nobody has seen anyone for a while.
function GetTeamIntel( bot )
{
	local team = IntelKey( bot )
	if ( !( team in file.intel ) )
		file.intel[ team ] <- {}
	local leads = file.intel[ team ]

	local now = Time()
	if ( !( team in file.nextIntelPing ) )
		file.nextIntelPing[ team ] <- now + RandomFloat( BOT_INTEL_PING_MIN * 0.5, BOT_INTEL_PING_MAX * 0.5 )
	if ( now > file.nextIntelPing[ team ] )
	{
		file.nextIntelPing[ team ] = now + RandomFloat( BOT_INTEL_PING_MIN, BOT_INTEL_PING_MAX )
		// Live Fire's rounds are short and nobody comes back: the last ones alive have to find each other.
		if ( GameRules.GetGameMode() == "lf" )
			file.nextIntelPing[ team ] = now + RandomFloat( BOT_INTEL_PING_MIN, BOT_INTEL_PING_MAX ) * BOT_INTEL_PING_LF_SCALE
		local enemies = []
		foreach ( enemy in SidePlayers( EnemySide( bot ) ) )
		{
			if ( IsAlive( enemy ) )
				enemies.append( enemy )
		}
		if ( enemies.len() > 0 )
		{
			local enemy = enemies[ RandomInt( enemies.len() ) ]
			local spread = Vector( RandomFloat( -1, 1 ), RandomFloat( -1, 1 ), 0 ) * BOT_INTEL_PING_SPREAD
			ReportIntel( team, enemy, enemy.GetOrigin() + spread )
		}
	}

	local stale = []
	foreach ( enemy, lead in leads )
	{
		if ( !IsValid( enemy ) || !IsAlive( enemy ) || now - lead.time > BOT_INTEL_MEMORY )
			stale.append( enemy )
	}
	foreach ( enemy in stale )
		delete leads[ enemy ]
	return leads
}

// Living teammate bots (not this one) and their brains.
function GetTeammateBrains( bot )
{
	local result = []
	if ( file.sidesMode == BOT_SIDES_FFA )
		return result
	foreach ( other, otherBrain in file.brains )
	{
		if ( other != bot && IsValid( other ) && IsAlive( other ) && !BotIsEnemy( bot, other ) )
			result.append( { bot = other, brain = otherBrain } )
	}
	return result
}

// Enemy -> how many teammate bots are currently hunting it.
function GetPreyClaims( bot )
{
	local claims = {}
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		local prey = mate.brain.prey
		if ( prey == null || !IsValid( prey ) )
			continue
		if ( prey in claims )
			claims[ prey ]++
		else
			claims[ prey ] <- 1
	}
	return claims
}

// Teammates near us going for the same prey, and which flank side they took (sum of -1/0/1).
function GetCrowdOnPrey( bot, prey )
{
	local origin = bot.GetOrigin()
	local crowd = { count = 0, sideSum = 0.0 }
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		if ( mate.brain.prey != prey || Distance( origin, mate.bot.GetOrigin() ) > BOT_CROWD_DIST )
			continue
		crowd.count++
		crowd.sideSum += mate.brain.flankSide
	}
	return crowd
}

// Pilots drift away from teammates closer than radius (null if none): right next to us while
// travelling, a bit wider in a gunfight so the team surrounds a target instead of piling up.
function GetAllySpacingPush( bot, radius = BOT_ALLY_SPACING_DIST, strength = BOT_ALLY_SPACING_STRENGTH )
{
	local origin = bot.GetOrigin()
	local push = Vector( 0, 0, 0 )
	local found = false
	foreach ( ally in SidePlayers( OwnSide( bot ) ) )
	{
		if ( ally == bot || !IsAlive( ally ) || ally.IsTitan() )
			continue
		local away = origin - ally.GetOrigin()
		local dist = Length2D( away )
		if ( dist >= radius )
			continue
		if ( dist < 1.0 )
		{
			away = bot.GetRightVector()
			dist = 1.0
		}
		push = push + Vector( away.x / dist, away.y / dist, 0 ) * ( 1.0 - dist / radius )
		found = true
	}
	return found ? push * strength : null
}

function FindNearestEnemyTitan( bot )
{
	local origin = bot.GetOrigin()
	local nearest = null
	local nearestDist = 0.0
	foreach ( titan in GetTitansOfTeam( EnemySide( bot ), origin, -1 ) )
	{
		if ( !IsAlive( titan ) )
			continue
		local dist = Distance( origin, titan.GetOrigin() )
		if ( nearest == null || dist < nearestDist )
		{
			nearest = titan
			nearestDist = dist
		}
	}
	return nearest
}

// A node off to one side of the straight line to the prey, visited on the way there.
// Decided once per prey; dropped once reached, on timeout, or when the prey is close anyway.
function GetFlankPoint( bot, brain, prey, preyPos, minDist = BOT_FLANK_MIN_DIST )
{
	local origin = bot.GetOrigin()

	if ( brain.flankFor != prey )
	{
		brain.flankFor = prey
		brain.flankPoint = null
		brain.flankRoof = null
		brain.flankSide = 0.0
		local dist = Distance( origin, preyPos )

		// Teammates nearby already heading for this prey: always take a different route, on the
		// side fewer of them took. The first one there goes straight; the next ones go around.
		// Only "direct" bots may go straight, and only while nobody else is taking that line.
		local crowd = GetCrowdOnPrey( bot, prey )
		local flank = brain.routeStyle != "direct" || crowd.count > 0 || RandomInt( 100 ) < brain.flankChance
		if ( dist > minDist && flank && NavGetNodeCount() > 0 )
		{
			// Flankers and crowded routes commit to a side (the one fewer teammates took);
			// high/indoor bots take whichever side has the better high ground or cover.
			local side = 0.0
			if ( crowd.sideSum > 0.0 )
				side = -1.0
			else if ( crowd.sideSum < 0.0 )
				side = 1.0
			else if ( brain.routeStyle == "flank" || brain.routeStyle == "direct" )
				side = RandomInt( 2 ) == 0 ? -1.0 : 1.0

			// Pilots, by taste: come at it from a roof overlooking it (see PickRoofSpot).
			// (Utility routes: no roll, the route to the flank point decides on the roofs, see GetRouteGoal.)
			local roof = null
			if ( !BOT_UTILITY_ROUTES && !bot.IsTitan() && brain.evac == null
				&& RandomFloat( 0.0, 1.0 ) < ( brain.routeStyle == "high" ? 1.0 : max( brain.roofLove, 0.3 ) ) * BOT_ROOF_SPOT_FLANK_CHANCE
					* brain.lethality.pilot.roofSpotChanceScale )
				roof = PickRoofSpot( bot, brain, "flank", preyPos )
			local point = roof != null ? { pos = roof.pos, elevation = roof.height } : ChooseRoutePoint( bot, brain, preyPos, side )
			brain.flankRoof = roof
			if ( point != null )
			{
				brain.flankPoint = point.pos
				brain.flankElevation = point.elevation
				local lateral = ( point.pos - origin ).Dot( Vector( -( preyPos - origin ).y, ( preyPos - origin ).x, 0 ) )
				brain.flankSide = lateral >= 0.0 ? 1.0 : -1.0
				brain.flankUntil = Time() + BOT_FLANK_TIMEOUT
			}
		}
	}

	if ( brain.flankPoint == null )
		return null

	// Elevated points count as reached only when actually up there, not standing underneath.
	local toPoint = brain.flankPoint - origin
	local reached = brain.flankElevation >= BOT_VANTAGE_MIN_ELEVATION
		? ( Length2D( toPoint ) < 150.0 && fabs( toPoint.z ) < 72.0 )
		: Distance( origin, brain.flankPoint ) < BOT_FLANK_REACHED
	if ( reached && ( brain.routeStyle == "high" || brain.flankRoof != null ) && brain.flankElevation >= BOT_VANTAGE_MIN_ELEVATION )
		StartVantageHold( brain )
	if ( reached && brain.flankRoof != null )
		brain.roofRunUntil = max( brain.roofRunUntil, Time() + RandomFloat( BOT_ROOF_RUN_MIN, BOT_ROOF_RUN_MAX ) )

	if ( reached || Time() > brain.flankUntil
		|| Distance( origin, preyPos ) < Distance( brain.flankPoint, preyPos ) )
	{
		brain.flankPoint = null
		brain.flankRoof = null
		brain.roofStageSpot = null
		brain.flankSide = 0.0
		brain.flankElevation = 0.0
		return null
	}
	return brain.flankPoint
}

//---------------------------------------------------------
// Tactics
//---------------------------------------------------------
//---------------------------------------------------------
// Pilot brain: Perceive -> Decide -> ExecuteAction
//---------------------------------------------------------
// One tick of the pilot's thinking. Returns the plan for this tick: which action the bot is
// in and what it changes (a goal to walk to, whether to leave the usual combat movement, hold
// still, hold fire, crouch). BotThinkTick applies the plan on top of its movement, aiming and
// shooting; the retreat itself is still driven by UpdateThreat / StartFleeing.
function PilotPlan( bot, brain, hasVisibleTarget )
{
	local p = Perceive( bot, brain, hasVisibleTarget )
	local d = Decide( bot, brain, p )
	return ExecuteAction( bot, brain, p, d )
}

// --- Perception: enemy, objective, danger -------------------------------------------------
function Perceive( bot, brain, hasVisibleTarget )
{
	local now = Time()
	brain.embarkTitan = FindEmbarkTitan( bot )
	ScanTitanFight( bot, brain )
	local weapon = bot.GetActiveWeapon()
	local clipSize = IsValid( weapon ) ? GetWeaponClipSize( weapon ) : 0
	local clipLeft = clipSize > 1 && !brain.gunless ? weapon.GetWeaponPrimaryClipCount().tofloat() / clipSize : 1.0
	local enemy = hasVisibleTarget ? brain.target : null

	return {
		// enemy
		hasEnemy = hasVisibleTarget
		enemyDist = hasVisibleTarget ? Distance( bot.GetOrigin(), enemy.GetOrigin() ) : 99999.0
		enemyIsPilot = hasVisibleTarget && enemy.IsPlayer() && !enemy.IsTitan()
		enemyLooking = hasVisibleTarget && IsLookingAt( enemy, bot )
		// went out of sight a moment ago (and is still remembered)
		enemyLost = !hasVisibleTarget && brain.target != null && IsValid( brain.target ) && brain.targetLastSeenPos != null
		engageDist = GetPilotEngageDist( bot )
		// objective: a place worth going to apart from hunting (capture points), and whether we're
		// close to it / on it (see GetCapturePointGoal)
		objective = GetObjectivePoint( bot, brain )
		objectiveNear = brain.cpNear
		onObjective = brain.cpOnPoint
		alerted = now < brain.alertUntil
		// our own titan, called and on the map, that we can get into
		embarkTitan = brain.embarkTitan
		// danger
		titanFight = brain.titanFight
		titanThreats = brain.titanThreats
		titanEnemies = brain.titanEnemies
		health = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )
		underFire = now < brain.underFireUntil
		clipFrac = clipLeft
		fleeing = brain.fleeing
	}
}

// Is ent facing target (within about 28 degrees, sideways only)?
function IsLookingAt( ent, target )
{
	local toTarget = target.GetOrigin() - ent.GetOrigin()
	local dist = Length2D( toTarget )
	local view = ent.GetForwardVector()
	local viewLength = Length2D( view )
	if ( dist < 1.0 || viewLength < 0.01 )
		return false
	return ( view.x * toTarget.x + view.y * toTarget.y ) / ( dist * viewLength ) > 0.88
}

// Our own titan, if it has been called, is on the map and can be climbed into: alive, not
// ejecting or doomed, nobody from the other team riding it, not absurdly far away. Else null.
function FindEmbarkTitan( bot )
{
	if ( bot in file.brains && ( file.brains[ bot ].evac != null || file.brains[ bot ].footTask != null ) )
		return null
	local pet = bot.GetPetTitan()
	if ( !IsAlive( pet ) )
		return null
	local soul = pet.GetTitanSoul()
	if ( !IsValid( soul ) || soul.IsEjecting() )
		return null
	local rider = soul.GetRiderEnt()
	if ( IsValid( rider ) && BotIsEnemy( bot, rider ) )
		return null
	if ( Distance( bot.GetOrigin(), pet.GetOrigin() ) > BOT_EMBARK_MAX_DIST )
		return null
	try { if ( pet.GetDoomedState() ) return null }
	catch ( e ) {}
	return pet
}

// Out-of-world watchdog. A bot that ends up far outside the area the node graph covers (fallen
// out of the map, thrown past the sky limit, a bad position) is a bot the engine has to keep
// networking at coordinates it was never meant to encode; every player that observes it then
// receives that entity state. Such a bot is killed (so it respawns) and the console says so.
// Campaign intros (see _cinematic.nut). True while the bot must do nothing this tick:
// - In a cinematic slot (drop pod, dropship ride) or a scripted ride (SpawnPlayerIntoRide): the
//   animation carries it and lets go on landing.
// - On the ground for the briefing (Barker on Angel City, Airbase): stand and look around like the
//   humans next to us, through the prematch and while the intro flag lasts (at most BOT_INTRO_FLAG_MAX into the match), then a few seconds more, or until
//   someone shoots us.
function UpdateCinematicHold( bot, brain )
{
	// Riding in a dropship to the drop (Frontier Defense wave respawns, classic intros): the animation
	// moves us. No input, and no stuck/bounds checks either.
	if ( ( bot.GetCinematicEventFlags() & ( CE_FLAG_WAVE_SPAWNING | CE_FLAG_CLASSIC_MP_SPAWNING ) ) != 0
		&& IsValid( bot.GetParent() ) && !IsValid( bot.GetTitanSoulBeingRodeoed() ) )
	{
		local angles = bot.EyeAngles()
		brain.pitch = angles.x
		brain.yaw = angles.y
		BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), 0 )
		return true
	}

	if ( !GetCinematicMode() )
		return false

	local state = GetGameState()
	local flagged = ( bot.GetCinematicEventFlags() & CE_FLAG_INTRO ) != 0
	// (A rodeo parents us too, but never with the intro flag.)
	local riding = ( "cinematicSlot" in bot.s && bot.s.cinematicSlot != null ) || ( flagged && bot.GetParent() != null )
	if ( riding )
	{
		local angles = bot.EyeAngles()
		brain.pitch = angles.x
		brain.yaw = angles.y
		BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), 0 )
		return true
	}

	if ( !flagged && state > eGameState.Prematch )
		return false
	local now = Time()
	if ( now - brain.lastAttackerTime < 3.0 )
		return false
	if ( state > eGameState.Playing )
		return false
	if ( state == eGameState.Playing )
	{
		// Still in the intro (Barker talking on Angel City): stay with it, up to a point. Then a few
		// more seconds looking around before heading out.
		if ( brain.introPlayingStart == 0.0 )
			brain.introPlayingStart = now
		if ( brain.introHoldUntil == 0.0 && ( !flagged || now - brain.introPlayingStart > BOT_INTRO_FLAG_MAX ) )
			brain.introHoldUntil = now + RandomFloat( BOT_INTRO_SETTLE_MIN, BOT_INTRO_SETTLE_MAX )
		if ( brain.introHoldUntil != 0.0 && now > brain.introHoldUntil )
			return false
	}

	// The intro hides the weapon (DisableWeaponViewModel, meant for a human's own screen); a bot has no
	// screen, and without it everyone saw it standing in the aiming pose with empty hands. Gun in hand.
	if ( !( "introWeaponShown" in brain ) )
	{
		brain.introWeaponShown <- true
		bot.EnableWeaponViewModel()
		local active = bot.GetActiveWeapon()
		if ( active == null )
			bot.DeployWeapon()
		if ( "PilotBots_Log" in getroottable() )
			PilotBots_Log( "intro hold: " + bot.GetPlayerName() + " weapon " + ( active ? active.GetClassname() : "none" ) + ", " + bot.GetMainWeapons().len() + " main weapons" )
	}

	// Looking around: a new direction every few seconds, turned to at a calm pace.
	if ( brain.introLookYaw == null || now > brain.introNextLook )
	{
		brain.introLookYaw = NormalizeYaw( brain.yaw + RandomFloat( -BOT_INTRO_LOOK_RANGE, BOT_INTRO_LOOK_RANGE ) )
		brain.introNextLook = now + RandomFloat( BOT_INTRO_LOOK_TIME_MIN, BOT_INTRO_LOOK_TIME_MAX )
	}
	local turn = NormalizeYaw( brain.introLookYaw - brain.yaw )
	brain.yaw = NormalizeYaw( brain.yaw + BotClamp( turn, -BOT_INTRO_TURN_STEP, BOT_INTRO_TURN_STEP ) )
	brain.pitch = brain.pitch * 0.8
	BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), 0 )
	return true
}

function UpdateBoundsWatchdog( bot, brain )
{
	local now = Time()
	if ( now < brain.nextBoundsCheck )
		return
	brain.nextBoundsCheck = now + BOT_BOUNDS_CHECK_INTERVAL
	// Aboard the evac ship, which flies off the map with everyone on it.
	if ( IsBotOnEvacDropship( bot ) )
		return

	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return

	local origin = bot.GetOrigin()
	local bad = origin.x != origin.x || origin.y != origin.y || origin.z != origin.z	// NaN
	if ( !bad )
	{
		bad = origin.z < nav.minZ - BOT_BOUNDS_BELOW || origin.z > nav.maxZ + BOT_BOUNDS_ABOVE
			|| origin.x < nav.minX - BOT_BOUNDS_MARGIN_XY || origin.x > nav.maxX + BOT_BOUNDS_MARGIN_XY
			|| origin.y < nav.minY - BOT_BOUNDS_MARGIN_XY || origin.y > nav.maxY + BOT_BOUNDS_MARGIN_XY
	}
	if ( !bad )
		return

	// Not teleported back: a bot popping across the map in front of anyone watching it is itself a
	// state the engine has to network oddly. Killing it sends it through the normal respawn.
	printt( "BotAI:", bot.GetPlayerName(), "was out of the world at", origin, "- killing it so it respawns" )
	bot.TakeDamage( bot.GetMaxHealth() + 1000, null, null, { forceKill = true, damageSourceId = eDamageSourceId.suicide } )
}

// Is there a titan fight around the pilot (a friendly and an enemy titan close to each other,
// both near us)? Throttled; leaves brain.titanFight, brain.titanThreats (the positions of
// every titan involved) and brain.titanEnemies (the living enemy titans around us).
function ScanTitanFight( bot, brain )
{
	local now = Time()
	if ( now < brain.nextTitanScan )
		return
	brain.nextTitanScan = now + BOT_TITAN_SCAN_INTERVAL

	local origin = bot.GetOrigin()
	local enemies = GetTitansOfTeam( EnemySide( bot ), origin, BOT_TITAN_FIGHT_RADIUS )
	local allies = GetTitansOfTeam( OwnSide( bot ), origin, BOT_TITAN_FIGHT_RADIUS )

	local fight = false
	foreach ( enemy in enemies )
	{
		if ( !IsAlive( enemy ) )
			continue
		foreach ( ally in allies )
		{
			if ( IsAlive( ally ) && Distance( enemy.GetOrigin(), ally.GetOrigin() ) < BOT_TITAN_FIGHT_PAIR_DIST )
			{
				fight = true
				break
			}
		}
		if ( fight )
			break
	}

	brain.titanFight = fight
	brain.titanThreats = []
	brain.titanEnemies = []
	foreach ( enemy in enemies )
	{
		if ( IsAlive( enemy ) )
			brain.titanEnemies.append( enemy )
	}
	if ( !fight )
		return
	foreach ( titan in enemies )
	{
		if ( IsAlive( titan ) )
			brain.titanThreats.append( titan.GetOrigin() )
	}
	foreach ( titan in allies )
	{
		if ( IsAlive( titan ) )
			brain.titanThreats.append( titan.GetOrigin() )
	}
}

// Capture / defend points: where the objective wants us to be, or null (no objective in this mode).
// Only Capture Point for now. Leaves brain.cpNear / cpOnPoint / cpHolding for the callers.
//---------------------------------------------------------
// Frontier Defense (coop)
//---------------------------------------------------------
function IsFrontierDefense()
{
	return GameRules.GetGameMode() == COOPERATIVE && "TowerDefenseGenLocation" in level
		&& level.TowerDefenseGenLocation.origin != null
}

function GetHarvesterPos()
{
	if ( "TowerDefenseGenerator" in level && IsValid( level.TowerDefenseGenerator ) )
		return level.TowerDefenseGenerator.GetOrigin()
	return level.TowerDefenseGenLocation.origin
}

// Where a bot goes in Frontier Defense. A squad assigned by UpdateDefenseCoordination (mortar and nuke
// titans) goes after its titan. Otherwise the nearest wave enemy, leaning towards the ones closer to the
// harvester and spread between the bots: out to meet them, not waiting at the harvester. With nothing to
// fight: patrols along the waves' routes. The fighting itself is the usual combat code.
function GetDefenseGoal( bot, brain, isTitan )
{
	local now = Time()
	local harvester = GetHarvesterPos()
	local assigned = bot in file.fdAssign ? file.fdAssign[ bot ] : null
	if ( IsValid( assigned ) && IsAlive( assigned ) )
		brain.fdThreat = assigned
	else if ( now > brain.fdNextPick || ( brain.fdThreat != null && !IsAlive( brain.fdThreat ) ) )
	{
		brain.fdNextPick = now + BOT_FD_PICK_INTERVAL
		brain.fdThreat = ChooseDefenseThreat( bot, harvester, isTitan )
	}
	if ( brain.fdThreat != null && IsValid( brain.fdThreat ) && IsAlive( brain.fdThreat ) )
	{
		brain.fdGuardSpot = null
		local pos = brain.fdThreat.GetOrigin()
		// The whole squad sees the waves on the minimap.
		ReportIntel( bot.GetTeam(), brain.fdThreat, pos )
		return pos
	}
	brain.fdThreat = null

	// A sentry turret to set up: to its spot first (UpdateDefenseTurret places it there).
	if ( !isTitan && brain.fdTurretSpot != null && "sentryTurretCount" in bot.s && bot.s.sentryTurretCount > 0 )
		return brain.fdTurretSpot

	// Patrol: at the spot, look around a moment; then (or when it takes too long) the next one.
	if ( now < brain.fdHoldUntil )
		return null
	if ( brain.fdGuardSpot != null && Distance2D( bot.GetOrigin(), brain.fdGuardSpot ) < BOT_FLANK_REACHED )
	{
		brain.fdGuardSpot = null
		brain.fdHoldUntil = now + RandomFloat( BOT_FD_PATROL_HOLD_MIN, BOT_FD_PATROL_HOLD_MAX )
		brain.holdUntil = brain.fdHoldUntil
		brain.holdRoam = true
		brain.nextHoldLook = 0.0
		return null
	}
	if ( brain.fdGuardSpot == null || now > brain.fdGuardUntil )
	{
		brain.fdGuardSpot = PickDefensePatrolSpot( bot, brain, harvester )
		brain.fdGuardUntil = now + BOT_FD_PATROL_TIME
	}
	return brain.fdGuardSpot
}

function ChooseDefenseThreat( bot, harvester, isTitan )
{
	local enemyTeam = GetOtherTeam( bot.GetTeam() )
	local origin = bot.GetOrigin()
	local atWeapon = isTitan ? null : GetBotUsableAntiTitanWeapon( bot )
	local claims = {}
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		local threat = mate.brain.fdThreat
		if ( threat == null || !IsValid( threat ) )
			continue
		if ( threat in claims )
			claims[ threat ]++
		else
			claims[ threat ] <- 1
	}

	local best = null
	local bestScore = 0.0
	foreach ( enemy in GetDefenseEnemies( enemyTeam ) )
	{
		local score = Distance( enemy.GetOrigin(), origin ) + Distance( enemy.GetOrigin(), harvester ) * BOT_FD_HARVESTER_WEIGHT
		if ( !isTitan && atWeapon == null && IsTitanEntity( enemy ) )
			score *= BOT_FD_TITAN_ON_FOOT
		if ( enemy in claims )
			score *= 1.0 + BOT_FD_CLAIM_PENALTY * claims[ enemy ]
		if ( best == null || score < bestScore )
		{
			best = enemy
			bestScore = score
		}
	}
	return best
}

function GetDefenseEnemies( enemyTeam )
{
	local origin = GetHarvesterPos()
	local all = GetEnemyNPCs( enemyTeam, origin, -1 )
	all.extend( GetNPCArrayEx( "npc_titan", enemyTeam, origin, -1 ) )
	local enemies = []
	foreach ( enemy in all )
	{
		if ( IsAlive( enemy ) )
			enemies.append( enemy )
	}
	return enemies
}

function IsBotNukeTitan( ent )
{
	return IsValid( ent ) && ent.IsNPC() && ent.GetClassname() == "npc_titan" && IsNukeTitan( ent )
}

function IsBotMortarTitan( ent )
{
	return IsValid( ent ) && ent.IsNPC() && ent.GetClassname() == "npc_titan" && IsMortarTitan( ent )
}

// Team-wide, at most every BOT_FD_ASSIGN_INTERVAL (whichever bot thinks first does it for everyone):
// - nuke titans: squads to kill them on the way in, the closest to the harvester first (bigger squad when
//   one is near); once doomed it's about to go off, so it's noted as a nuke to run from (file.nukes);
// - mortar titans: a squad each, they shell the harvester from far out and nobody meets them on the way;
// - the cheapest bots for each (in a titan, then with an anti-titan weapon, then by distance), and at
//   least one bot left for the rest of the wave unless a nuke titan is close.
function UpdateDefenseCoordination( bot )
{
	local now = Time()
	if ( now < file.fdNextAssign )
		return
	file.fdNextAssign = now + BOT_FD_ASSIGN_INTERVAL

	local team = bot.GetTeam()
	local harvester = GetHarvesterPos()

	// Wave and harvester state (for the defenders from BOT_FD_DEFEND_FROM_WAVE on).
	local wave = "TDCurrWave" in level.nv && level.nv.TDCurrWave != null ? level.nv.TDCurrWave : 0
	if ( wave != file.fdWave )
	{
		file.fdWave = wave
		if ( "PilotBots_Log" in getroottable() )
			PilotBots_Log( "Frontier Defense: wave " + wave + ( wave >= BOT_FD_DEFEND_FROM_WAVE ? ", harvester defenders on" : "" ) )
	}
	local hp = 0.0
	if ( "TDGeneratorHealth" in level.nv && level.nv.TDGeneratorHealth != null )
		hp += level.nv.TDGeneratorHealth
	if ( "TDGeneratorShieldHealth" in level.nv && level.nv.TDGeneratorShieldHealth != null )
		hp += level.nv.TDGeneratorShieldHealth
	if ( file.fdHarvesterHp >= 0.0 && hp < file.fdHarvesterHp - 1.0 )
		file.fdAttackedUntil = now + BOT_FD_ATTACKED_TIME
	file.fdHarvesterHp = hp

	local nukes = []
	local mortars = []
	foreach ( enemy in GetNPCArrayEx( "npc_titan", GetOtherTeam( team ), harvester, -1 ) )
	{
		if ( !IsAlive( enemy ) )
			continue
		if ( IsNukeTitan( enemy ) )
		{
			local doomed = false
			try { doomed = enemy.GetDoomedState() }
			catch ( e ) {}
			if ( doomed )
				NoteDoomedNukeTitan( enemy )
			nukes.append( { titan = enemy, dist = Distance( enemy.GetOrigin(), harvester ) } )
		}
		else if ( IsMortarTitan( enemy ) )
			mortars.append( { titan = enemy, dist = Distance( enemy.GetOrigin(), harvester ) } )
	}
	nukes.sort( SortByDist )
	mortars.sort( SortByDist )

	local free = []
	foreach ( other, otherBrain in file.brains )
	{
		if ( IsValid( other ) && IsAlive( other ) && other.GetTeam() == team )
			free.append( other )
	}
	file.fdAssign = {}
	local urgent = nukes.len() > 0 && nukes[0].dist < BOT_FD_NUKE_URGENT_DIST
	local budget = urgent ? free.len() : max( free.len() - 1, 0 )

	local jobs = []
	foreach ( n in nukes )
	{
		if ( n.dist < BOT_FD_NUKE_URGENT_DIST )
			jobs.append( { titan = n.titan, squad = BOT_FD_NUKE_URGENT_SQUAD, defend = false } )
	}
	// From BOT_FD_DEFEND_FROM_WAVE: enemies at the harvester (or it being hit) get defenders, the bots
	// nearest the harvester, right after a nuke titan about to reach it.
	if ( wave >= BOT_FD_DEFEND_FROM_WAVE )
	{
		local atHarvester = []
		foreach ( enemy in GetDefenseEnemies( GetOtherTeam( team ) ) )
		{
			if ( IsBotNukeTitan( enemy ) || IsBotMortarTitan( enemy ) )
				continue
			local dist = Distance( enemy.GetOrigin(), harvester )
			if ( dist < BOT_FD_DEFEND_RADIUS )
				atHarvester.append( { titan = enemy, dist = dist } )
		}
		atHarvester.sort( SortByDist )
		if ( atHarvester.len() > 0 || now < file.fdAttackedUntil )
		{
			local wanted = min( 1 + atHarvester.len() / BOT_FD_DEFEND_PER_ENEMY, BOT_FD_DEFEND_MAX )
			for ( local i = 0; i < wanted && i < atHarvester.len(); i++ )
				jobs.append( { titan = atHarvester[ i ].titan, squad = 1, defend = true } )
		}
	}
	foreach ( n in nukes )
	{
		if ( n.dist >= BOT_FD_NUKE_URGENT_DIST )
			jobs.append( { titan = n.titan, squad = BOT_FD_NUKE_SQUAD, defend = false } )
	}
	foreach ( m in mortars )
		jobs.append( { titan = m.titan, squad = BOT_FD_MORTAR_SQUAD, defend = false } )

	foreach ( job in jobs )
	{
		for ( local i = 0; i < job.squad && budget > 0 && free.len() > 0; i++ )
		{
			local pick = null
			local pickCost = 0.0
			foreach ( candidate in free )
			{
				local cost = Distance( candidate.GetOrigin(), job.titan.GetOrigin() )
				if ( job.defend )
					cost += Distance( candidate.GetOrigin(), harvester )	// (whoever is nearest the harvester)
				else if ( candidate.IsTitan() )
					cost *= BOT_FD_SQUAD_TITAN_COST
				else
					cost *= GetBotUsableAntiTitanWeapon( candidate ) != null ? BOT_FD_SQUAD_AT_COST : BOT_FD_SQUAD_NO_AT_COST
				if ( pick == null || cost < pickCost )
				{
					pick = candidate
					pickCost = cost
				}
			}
			ArrayRemove( free, pick )
			file.fdAssign[ pick ] <- job.titan
			budget--
		}
	}
}

function SortByDist( a, b )
{
	if ( a.dist < b.dist )
		return -1
	return a.dist > b.dist ? 1 : 0
}

// A doomed nuke titan ejects into a nuclear blast any moment (AutoTitan_NuclearPayload_DamageCallback):
// added to file.nukes, so bots run from it like from a player's nuclear ejection (UpdateThreat).
function NoteDoomedNukeTitan( titan )
{
	local until = Time() + BOT_FD_NUKE_DOOMED_TIME
	foreach ( nuke in file.nukes )
	{
		if ( "titan" in nuke && nuke.titan == titan )
		{
			nuke.pos = titan.GetOrigin()
			nuke.until = until
			return
		}
	}
	file.nukes.append( { pos = titan.GetOrigin(), team = titan.GetTeam(), until = until, titan = titan } )
}

// A spot along one of the waves' routes (TowerDefense_AddRoute: from where they come in to the
// harvester), on the route the fewest teammates patrol; a ring around the harvester without routes.
function PickDefensePatrolSpot( bot, brain, harvester )
{
	local nav = NavGetNodeCount() > 0 ? GetNavCache() : null
	local routes = "TowerDefenseRoutes" in level ? level.TowerDefenseRoutes : {}
	if ( routes.len() > 0 )
	{
		local used = {}
		foreach ( mate in GetTeammateBrains( bot ) )
		{
			local alias = mate.brain.fdPatrolRoute
			if ( alias != null )
				used[ alias ] <- ( alias in used ? used[ alias ] : 0 ) + 1
		}
		local best = []
		local bestUse = 1000
		foreach ( alias, route in routes )
		{
			local use = alias in used ? used[ alias ] : 0
			if ( alias == brain.fdPatrolRoute )
				use++		// a change of route when another is as free
			if ( use < bestUse )
			{
				best = []
				bestUse = use
			}
			if ( use == bestUse )
				best.append( alias )
		}
		local alias = best[ RandomInt( best.len() ) ]
		brain.fdPatrolRoute = alias
		for ( local i = 0; i < 4; i++ )
		{
			local spot = GetRoutePoint( routes[ alias ], RandomFloat( BOT_FD_PATROL_FRAC_MIN, BOT_FD_PATROL_FRAC_MAX ) )
			if ( nav == null )
				return spot
			local node = FindNodeNear( nav, spot, BOT_NAV_CELL )
			if ( node != null )
				return node
		}
	}

	brain.fdPatrolRoute = null
	for ( local i = 0; i < 6; i++ )
	{
		local yaw = RandomFloat( 0.0, 2.0 * PI )
		local dist = RandomFloat( BOT_FD_GUARD_MIN, BOT_FD_GUARD_MAX )
		local spot = harvester + Vector( cos( yaw ) * dist, sin( yaw ) * dist, 0 )
		if ( nav == null )
			return spot
		local node = FindNodeNear( nav, spot, BOT_NAV_CELL )
		if ( node != null )
			return node
	}
	return harvester
}

// The point at fraction t (0..1) of a route's length, walking its points in order.
function GetRoutePoint( route, t )
{
	local total = 0.0
	for ( local i = 1; i < route.len(); i++ )
		total += Distance( route[ i - 1 ], route[ i ] )
	local left = total * t
	for ( local i = 1; i < route.len(); i++ )
	{
		local leg = Distance( route[ i - 1 ], route[ i ] )
		if ( left <= leg && leg > 0.0 )
			return route[ i - 1 ] + ( route[ i ] - route[ i - 1 ] ) * ( left / leg )
		left -= leg
	}
	return route[ route.len() - 1 ]
}

// Sentry turrets handed out between waves (GiveSentryTurret: player.s.sentryTurretCount). The bot picks
// a spot first (PickTurretSpot: outdoors, open all around, overlooking the waves' routes; set up in a
// building or a corridor they covered nothing), walks there (GetDefenseGoal) and sets it up facing the
// routes. The placement goes through PilotBots_PlaceSentryTurret in sv_pilotbots.nut, as the HUD's
// placement command would. Without a nav graph: where it stands, facing out from the harvester.
function UpdateDefenseTurret( bot, brain )
{
	local now = Time()
	if ( !( "sentryTurretCount" in bot.s ) || bot.s.sentryTurretCount <= 0 )
	{
		brain.fdTurretSpot = null
		return
	}
	if ( now < brain.fdNextTurretTry )
		return
	brain.fdNextTurretTry = now + 0.5
	if ( !IsFrontierDefense() || !( "PilotBots_PlaceSentryTurret" in getroottable() ) )
		return

	if ( brain.fdTurretSpot == null || now > brain.fdTurretUntil )
	{
		local pick = PickTurretSpot( bot, brain )
		if ( pick == null )
		{
			brain.fdNextTurretTry = now + 5.0
			if ( NavGetNodeCount() == 0 )
				PlaceTurretHere( bot )
			return
		}
		brain.fdTurretSpot = pick.pos
		brain.fdTurretYaw = pick.yaw
		brain.fdTurretUntil = now + BOT_FD_TURRET_GIVE_UP
		return
	}

	local toSpot = brain.fdTurretSpot - bot.GetOrigin()
	if ( !bot.IsOnGround() || Length2D( toSpot ) > BOT_FD_TURRET_REACHED || fabs( toSpot.z ) > 64.0 )
		return
	local ground = TraceLine( brain.fdTurretSpot + Vector( 0, 0, 40 ), brain.fdTurretSpot - Vector( 0, 0, 120 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	local placed = ground.fraction < 1.0 && ground.fraction > 0.0
		&& PilotBots_PlaceSentryTurret( bot, ground.endPos, Vector( 0, brain.fdTurretYaw, 0 ) )
	if ( placed && "PilotBots_Log" in getroottable() )
		PilotBots_Log( "sentry turret: " + bot.GetPlayerName() + format( " set one up at %.0f %.0f %.0f", ground.endPos.x, ground.endPos.y, ground.endPos.z ) )
	brain.fdTurretSpot = null
}

// The best of BOT_FD_TURRET_CANDIDATES nav nodes BOT_FD_TURRET_MIN_DIST..BOT_FD_TURRET_DIST from the
// harvester: { pos, yaw } or null. Indoors (a roof overhead) is out; then open sight all around, route
// points in sight (where the waves walk) and a bit of height win. Not next to a turret already up or
// another bot's spot.
function PickTurretSpot( bot, brain )
{
	if ( NavGetNodeCount() == 0 )
		return null
	local nav = GetNavCache()
	local harvester = GetHarvesterPos()
	local team = bot.GetTeam()

	local candidates = []
	local reach = ( BOT_FD_TURRET_DIST / BOT_NAV_CELL ).tointeger() + 1
	for ( local dx = -reach; dx <= reach; dx++ )
	{
		for ( local dy = -reach; dy <= reach; dy++ )
		{
			local key = NavCellKey( harvester.x + dx * BOT_NAV_CELL, harvester.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local dist = Distance( nav.positions[ index ], harvester )
				if ( dist >= BOT_FD_TURRET_MIN_DIST && dist <= BOT_FD_TURRET_DIST )
					candidates.append( index )
			}
		}
	}
	if ( candidates.len() == 0 )
		return null

	// Route points the turret should see: a few along each of the waves' routes.
	local watch = []
	if ( "TowerDefenseRoutes" in level )
	{
		foreach ( alias, route in level.TowerDefenseRoutes )
		{
			foreach ( t in [ 0.3, 0.55, 0.8 ] )
				watch.append( GetRoutePoint( route, t ) + Vector( 0, 0, 48 ) )
		}
	}
	local taken = []
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		if ( mate.brain.fdTurretSpot != null )
			taken.append( mate.brain.fdTurretSpot )
	}

	local best = null
	local bestScore = -1.0
	for ( local n = 0; n < BOT_FD_TURRET_CANDIDATES && candidates.len() > 0; n++ )
	{
		local pick = RandomInt( candidates.len() )
		local index = candidates[ pick ]
		candidates.remove( pick )
		local pos = nav.positions[ index ]
		if ( IsNodeIndoor( nav, index ) )
			continue
		if ( GetNPCArrayEx( "npc_turret_sentry", team, pos, BOT_FD_TURRET_SPACING ).len() > 0 )
			continue
		local crowded = false
		foreach ( other in taken )
		{
			if ( Distance( other, pos ) < BOT_FD_TURRET_SPACING )
				crowded = true
		}
		if ( crowded )
			continue

		local eye = pos + Vector( 0, 0, 56 )
		local open = 0.0
		for ( local i = 0; i < 12; i++ )
		{
			local yaw = i * 30.0 * PI / 180.0
			local dir = Vector( cos( yaw ), sin( yaw ), 0 )
			open += TraceLine( eye, eye + dir * BOT_FD_TURRET_VIEW_DIST, null, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction
		}
		open /= 12.0

		local seen = 0
		local look = Vector( 0, 0, 0 )
		foreach ( point in watch )
		{
			if ( Distance( eye, point ) > BOT_FD_TURRET_ROUTE_DIST )
				continue
			if ( TraceLine( eye, point, null, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 0.98 )
				continue
			seen++
			look = look + Normalize2D( point - eye )
		}
		local covered = watch.len() > 0 ? seen.tofloat() / watch.len() : 0.0
		local height = BotClamp( ( pos.z - harvester.z ) / 300.0, 0.0, 1.0 )
		local score = open * 2.0 + covered * 3.0 + height * 0.5
		if ( score > bestScore )
		{
			bestScore = score
			// Facing the route points it covers, else away from the harvester.
			local face = Length2D( look ) > 0.1 ? look : pos - harvester
			best = { pos = pos, yaw = VectorToAngles( Vector( face.x, face.y, 0 ) ).y, open = open, seen = seen }
		}
	}
	if ( best != null && "PilotBots_Log" in getroottable() )
		PilotBots_Log( "sentry turret: " + bot.GetPlayerName() + format( " picked %.0f %.0f %.0f (open %.2f, %d route points in sight)", best.pos.x, best.pos.y, best.pos.z, best.open, best.seen ) )
	return best
}

// No nav graph to pick from: where the bot stands near the harvester, facing out.
function PlaceTurretHere( bot )
{
	local harvester = GetHarvesterPos()
	local origin = bot.GetOrigin()
	if ( !bot.IsOnGround() || Distance( origin, harvester ) > BOT_FD_TURRET_DIST || IsUnderRoof( origin ) )
		return
	local out = Normalize2D( origin - harvester )
	if ( Length2D( out ) < 0.5 )
		return
	local spot = origin + out * 64.0
	local ground = TraceLine( spot + Vector( 0, 0, 40 ), spot - Vector( 0, 0, 120 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( ground.fraction >= 1.0 || ground.fraction <= 0.0 )
		return
	if ( GetNPCArrayEx( "npc_turret_sentry", bot.GetTeam(), ground.endPos, BOT_FD_TURRET_SPACING ).len() > 0 )
		return
	if ( PilotBots_PlaceSentryTurret( bot, ground.endPos, Vector( 0, VectorToAngles( out ).y, 0 ) ) && "PilotBots_Log" in getroottable() )
		PilotBots_Log( "sentry turret: " + bot.GetPlayerName() + " set one up where it stood" )
}

function GetObjectivePoint( bot, brain )
{
	local hardpoint = UpdateCapturePoint( bot, brain )
	if ( hardpoint == null )
		return null
	// A titan standing on a point it only holds sits in the way in (they're narrow, and the whole team
	// walks through): it keeps its distance and goes about its fight instead.
	if ( bot.IsTitan() && !CapturePointNeedsUs( bot, hardpoint ) && Distance( bot.GetOrigin(), hardpoint.GetOrigin() ) < BOT_CP_TITAN_CLEAR_DIST )
	{
		brain.cpNear = false
		brain.cpOnPoint = false
		brain.cpHolding = false
		return null
	}
	return GetCapturePointGoal( bot, brain, hardpoint )
}

function IsCapturePointMode()
{
	return GameRules.GetGameMode() == CAPTURE_POINT && "hardpoints" in level && level.hardpoints.len() > 0
}

// The point this bot goes for, picked again every few seconds: one being taken from us first,
// then neutral and enemy ones; quiet ones we hold aren't guarded (null when all are ours: the bot
// hunts as usual). Nearer is better, and every teammate already going there (or a human standing
// on it) makes it worth less.
function UpdateCapturePoint( bot, brain )
{
	if ( !IsCapturePointMode() || GetGameState() != eGameState.Playing )
	{
		brain.cpPoint = null
		brain.cpNear = false
		brain.cpOnPoint = false
		brain.cpHolding = false
		return null
	}
	local now = Time()
	if ( brain.cpPoint != null && !IsValid( brain.cpPoint ) )
	{
		brain.cpPoint = null
		brain.cpNextPick = 0.0
	}
	if ( now < brain.cpNextPick )
		return brain.cpPoint
	brain.cpNextPick = now + RandomFloat( BOT_CP_PICK_MIN, BOT_CP_PICK_MAX )

	local hardpoints = level.hardpoints
	if ( brain.cpBias == null || brain.cpBias.len() != hardpoints.len() )
	{
		brain.cpBias = []
		foreach ( hardpoint in hardpoints )
			brain.cpBias.append( RandomFloat( 0.0, BOT_CP_BIAS_MAX ) )
	}

	local team = bot.GetTeam()
	local enemyTeam = GetOtherTeam( team )
	local origin = bot.GetOrigin()

	local crowd = {}
	foreach ( hardpoint in hardpoints )
	{
		crowd[ hardpoint ] <- 0
		foreach ( player, time in hardpoint.s.teamPlayersTouching[ team ] )
		{
			if ( IsAlive( player ) && !player.IsBot() )
				crowd[ hardpoint ]++
		}
	}
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		local point = mate.brain.cpPoint
		if ( point != null && point in crowd )
			crowd[ point ]++
	}

	local best = null
	local bestScore = -99999.0
	local bestRole = ""
	foreach ( index, hardpoint in hardpoints )
	{
		if ( !IsValid( hardpoint ) )
			continue
		local owner = hardpoint.GetTeam()
		local score = 0.0
		local role = ""
		if ( owner == team )
		{
			local enemiesOn = 0
			foreach ( player, time in hardpoint.s.teamPlayersTouching[ enemyTeam ] )
			{
				if ( IsAlive( player ) )
					enemiesOn++
			}
			// Ours and quiet: not a goal (nobody stays behind to guard it).
			local losing = enemiesOn > 0
				|| ( hardpoint.GetHardpointState() == CAPTURE_POINT_STATE_CAPPING && hardpoint.s.lastCappingTeam == enemyTeam )
			if ( !losing )
				continue
			score = BOT_CP_SCORE_THREATENED
			role = "save"
		}
		else
		{
			score = owner == enemyTeam ? BOT_CP_SCORE_ENEMY : BOT_CP_SCORE_NEUTRAL
			role = owner == enemyTeam ? "take" : "grab"
		}
		score -= Distance( origin, hardpoint.GetOrigin() ) * BOT_CP_DIST_PENALTY
		score -= crowd[ hardpoint ] * BOT_CP_CROWD_PENALTY
		score += brain.cpBias[ index ]
		if ( hardpoint == brain.cpPoint )
			score += BOT_CP_STICK_BONUS
		if ( score > bestScore )
		{
			bestScore = score
			best = hardpoint
			bestRole = role
		}
	}

	if ( best != brain.cpPoint )
	{
		if ( best != null )
			printt( "BotAI:", bot.GetPlayerName(), "->", bestRole, "point", best.GetHardpointID() )
		else
			printt( "BotAI:", bot.GetPlayerName(), "-> every point is ours, hunting" )
		brain.cpSpot = null
		brain.nextRepathTime = 0.0
	}
	brain.cpPoint = best
	if ( best == null )
	{
		brain.cpNear = false
		brain.cpOnPoint = false
		brain.cpHolding = false
	}
	return best
}

// Where to go for the point: its middle until we're on it, then spots around inside it, standing
// at each for a moment (brain.cpHolding) looking out for whoever comes to take it.
function GetCapturePointGoal( bot, brain, hardpoint )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local center = hardpoint.GetOrigin()
	brain.cpNear = Distance( origin, center ) < BOT_CP_LEASH_DIST
	brain.cpOnPoint = bot in hardpoint.s.teamPlayersTouching[ bot.GetTeam() ]
	brain.cpHolding = false

	if ( !brain.cpOnPoint )
	{
		brain.cpSpot = null
		return center
	}

	// Learn the zone from where bots actually stood on it: those are spots inside the trigger.
	if ( now > brain.cpNextInsideLog && bot.IsOnGround() )
	{
		brain.cpNextInsideLog = now + 1.0
		RememberCapturePointInside( hardpoint, origin )
	}

	if ( brain.cpSpot == null || now > brain.cpSpotUntil )
	{
		brain.cpSpot = PickCapturePointSpot( bot, hardpoint )
		brain.cpSpotUntil = now + RandomFloat( BOT_CP_SPOT_TIME_MIN, BOT_CP_SPOT_TIME_MAX )
		local fromCenter = brain.cpSpot - center
		local away = null
		if ( Length2D( fromCenter ) >= 16.0 )
			away = Normalize2D( fromCenter )
		else
		{
			local yaw = RandomFloat( -PI, PI )
			away = Vector( cos( yaw ), sin( yaw ), 0 )
		}
		brain.cpWatch = brain.cpSpot + away * 1000.0 + Vector( 0, 0, 50 )
	}
	brain.cpHolding = Distance2D( origin, brain.cpSpot ) < BOT_CP_SPOT_REACHED
	return brain.cpSpot
}

function RememberCapturePointInside( hardpoint, pos )
{
	if ( !( hardpoint in file.cpInside ) )
		file.cpInside[ hardpoint ] <- []
	local inside = file.cpInside[ hardpoint ]
	foreach ( known in inside )
	{
		if ( Distance( known, pos ) < BOT_CP_INSIDE_SPACING )
			return
	}
	inside.append( pos )
	if ( inside.len() > BOT_CP_INSIDE_MAX )
		inside.remove( 0 )
}

// A spot on the point: one where a bot already stood inside the trigger, or failing that one on
// the floor around the middle that we can walk to in a straight line.
function PickCapturePointSpot( bot, hardpoint )
{
	local origin = bot.GetOrigin()
	local waist = Vector( 0, 0, 36 )
	if ( hardpoint in file.cpInside && file.cpInside[ hardpoint ].len() >= 4 )
	{
		local inside = file.cpInside[ hardpoint ]
		for ( local i = 0; i < 4; i++ )
		{
			local spot = inside[ RandomInt( inside.len() ) ]
			if ( Distance2D( spot, origin ) > BOT_CP_SPOT_REACHED && HasClearLine( bot, origin + waist, spot + waist ) )
				return spot
		}
	}

	local center = hardpoint.GetOrigin()
	for ( local i = 0; i < 6; i++ )
	{
		local yaw = RandomFloat( -PI, PI )
		local dist = RandomFloat( 0.3, 1.0 ) * BOT_CP_HOLD_RADIUS
		local spot = center + Vector( cos( yaw ) * dist, sin( yaw ) * dist, 0 )
		local down = TraceLine( spot + Vector( 0, 0, 64 ), spot - Vector( 0, 0, 128 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( down.startSolid || down.fraction >= 1.0 )
			continue
		local floor = down.endPos
		if ( HasClearLine( bot, origin + waist, floor + waist ) )
			return floor
	}
	return origin
}

// Fighting near our point but off it: the way back onto it (unit length), else null.
function GetCapturePointPull( bot, brain )
{
	if ( brain.cpPoint == null || !IsValid( brain.cpPoint ) || !brain.cpNear || brain.cpOnPoint
		|| GetGameState() != eGameState.Playing )
		return null
	local toPoint = brain.cpPoint.GetOrigin() - bot.GetOrigin()
	if ( Length2D( toPoint ) < 1.0 )
		return null
	return Normalize2D( toPoint )
}

// --- Decision ----------------------------------------------------------------------------
function Decide( bot, brain, p )
{
	local now = Time()
	local desired = ChooseAction( bot, brain, p )
	local current = brain.action

	// Keep the current action for a moment so the bot doesn't flip between two every tick;
	// a retreat always goes through, and so does going for a rider on a titan (a flank held
	// the trigger meanwhile).
	local forRider = desired.action == "rescue" || ( p.hasEnemy && IsRodeoing( brain.target ) )
	if ( desired.action != current && desired.action != "retreat" && desired.action != "evac" && !forRider && now - brain.actionSince < BOT_ACTION_MIN_TIME
		&& IsActionValid( brain, p, current ) )
		return { mode = brain.mode, action = current }

	if ( desired.action != current )
	{
		brain.action = desired.action
		brain.mode = desired.mode
		brain.actionSince = now
	}
	return desired
}

function IsActionValid( brain, p, action )
{
	switch ( action )
	{
		case "attack":
		case "reload":
			return p.hasEnemy
		case "cover":
			return brain.cover != null
		case "embark":
			return brain.embarkTitan != null
		case "flank":
			return brain.flankPoint != null && Time() < brain.flankUntil
		case "reposition":
			return Time() < brain.repositionUntil
		case "retreat":
			return brain.fleeing
		case "evac":
			return brain.evac != null
		case "rescue":
			return brain.rescueRider != null
	}
	return true
}

// The rules. Danger first, then what this temperament does about the enemy it sees, then what it
// does about one it lost, then going about its business.
//   mode "combat":   attack, flank, reload
//   mode "navigate": move, chase, capture
//   mode "survive":  cover, retreat, reposition
function ChooseAction( bot, brain, p )
{
	local now = Time()
	local temperament = brain.temperament

	// A grenade at our feet beats everything.
	if ( p.fleeing && brain.fleeDirect )
	{
		if ( brain.cover != null )
			EndCover( brain, BOT_COVER_COOLDOWN )
		return { mode = "survive", action = "retreat" }
	}

	// Epilogue, our team escaping: to the evac ship, shooting on the way but never stopping to fight.
	if ( brain.evac != null )
	{
		if ( brain.cover != null )
			EndCover( brain, 0.0 )
		return { mode = "navigate", action = "evac" }
	}

	// Our titan is out and we can get into it: that comes before fighting, hiding or running (a pilot
	// fights from inside a titan for as long as it can). A retreat from a titan that was only
	// triggered by UpdateThreat is dropped; UpdateThreat won't start another while this holds.
	if ( p.embarkTitan != null )
	{
		if ( brain.cover != null )
			EndCover( brain, 0.0 )
		if ( brain.fleeing )
			StopFleeing( brain )
		return { mode = "navigate", action = "embark" }
	}

	// Danger that UpdateThreat already turned into a retreat (titan, hurt / outnumbered by this
	// temperament's own limits, see FindThreatPosition).
	if ( p.fleeing )
	{
		if ( brain.cover != null )
			EndCover( brain, BOT_COVER_COOLDOWN )
		return { mode = "survive", action = "retreat" }
	}

	// An enemy riding a titan (a teammate's, see UpdateRiderRescue): in sight, shoot it off now,
	// from wherever we are (no cover, no flanking with the trigger held); out of sight behind the
	// hull, go round the titan for a line on it.
	if ( p.hasEnemy && IsRodeoing( brain.target ) )
	{
		if ( brain.cover != null )
			EndCover( brain, 0.0 )
		return { mode = "combat", action = "attack" }
	}
	if ( brain.rescueRider != null && !p.hasEnemy )
	{
		if ( brain.cover != null )
			EndCover( brain, 0.0 )
		return { mode = "combat", action = "rescue" }
	}

	// In cover: the cover routine owns the bot until the episode ends.
	if ( brain.cover != null )
		return { mode = "survive", action = "cover" }

	// Titans fighting around us: out of the crossfire and behind cover, unless an enemy pilot is
	// right on us.
	if ( p.titanFight && now >= brain.nextCoverTime
		&& !( p.hasEnemy && p.enemyIsPilot && p.enemyDist < BOT_TITAN_COVER_PILOT_DIST ) )
	{
		if ( TryStartTitanCover( bot, brain, p ) )
			return { mode = "survive", action = "cover" }
	}

	// Leaving a crowded fight for a new angle.
	if ( now < brain.repositionUntil )
		return { mode = "survive", action = "reposition" }

	if ( p.hasEnemy )
	{
		// Grunts, spectres and titans: the same fight for every temperament. NPCs that are more than fodder
		// (see GetNPCThreat) are fought from cover, unless the bot goes for pushing in.
		if ( !p.enemyIsPilot )
		{
			local npcs = p.onObjective || IsTitanEntity( brain.target ) ? null : GetNPCThreat( bot, brain )
			if ( npcs != null && WantsNPCStandoff( bot, brain, npcs ) )
			{
				if ( now >= brain.nextCoverTime && ( p.underFire || p.health < BOT_NPC_COVER_HEALTH ) && TryStartCover( bot, brain, npcs.pos ) )
				{
					brain.cover.cooldown = BOT_NPC_COVER_COOLDOWN
					return { mode = "survive", action = "cover" }
				}
				if ( p.clipFrac < BOT_RELOAD_FRAC && p.enemyDist > BOT_RELOAD_MIN_ENEMY_DIST )
					return { mode = "combat", action = "reload" }
			}
			return { mode = "combat", action = "attack" }
		}

		local enemyPos = brain.target.GetOrigin()

		// Nothing to shoot with: straight at them (no reload, cover or way round helps).
		if ( brain.gunless )
			return { mode = "combat", action = "attack" }

		// Standing on a capture point: fight from it (cover, a new angle or a way round would all
		// leave the point to them).
		if ( p.onObjective )
		{
			// (falls through to the fight below)
		}
		else if ( temperament == "cautious" )
		{
			// Enemy close: look for cover, or failing that change the angle, before fighting.
			if ( now >= brain.nextCoverTime && p.enemyDist < p.engageDist )
			{
				if ( TryStartCover( bot, brain, enemyPos ) )
					return { mode = "survive", action = "cover" }
				if ( now >= brain.nextRepositionTime && RandomInt( 100 ) < BOT_COVER_FAIL_REPOSITION && StartReposition( bot, brain, enemyPos ) )
					return { mode = "survive", action = "reposition" }
			}
		}
		else if ( temperament == "flanker" )
		{
			// Hurt and being shot: take cover. Otherwise don't open up: go around and arrive from the
			// side. Under fire or with the enemy close, fight it out (GetFlankPoint hands back null
			// once we are in position, too).
			if ( p.health < 0.5 && p.underFire && now >= brain.nextCoverTime && TryStartCover( bot, brain, enemyPos ) )
				return { mode = "survive", action = "cover" }
			// (Not with the enemy looking right at us: walking off without shooting just gets us shot.)
			if ( !p.underFire && !p.enemyLooking && p.enemyDist > BOT_FLANKER_MIN_DIST
				&& GetFlankPoint( bot, brain, brain.target, enemyPos, BOT_FLANKER_MIN_DIST ) != null )
				return { mode = "combat", action = "flank" }
		}

		// Clip nearly empty with the enemy not yet on top of us: reload while still moving.
		if ( p.clipFrac < BOT_RELOAD_FRAC && p.enemyDist > BOT_RELOAD_MIN_ENEMY_DIST )
			return { mode = "combat", action = "reload" }
		return { mode = "combat", action = "attack" }
	}

	// Near our capture point: back onto it instead of going after an enemy that got away.
	if ( p.enemyLost && p.objective != null && p.objectiveNear )
		return { mode = "navigate", action = "capture" }

	if ( p.enemyLost )
	{
		// Lost it: cautious bots take a new angle, flankers finish the way round, aggressive
		// bots run after it (ChooseGoal sends them where it was heading). Up on a roof with it lost
		// below, no new angle (down off the roof) for a moment: ChooseGoal holds the height.
		local lostBelow = now - brain.targetLastSeenTime < BOT_ROOF_LOST_HOLD
			&& brain.targetLastSeenPos.z < bot.GetOrigin().z - BOT_ELEVATED_TARGET_HEIGHT && IsBotUpHigh( bot, brain )
		if ( temperament == "cautious" && !lostBelow && now >= brain.nextRepositionTime && StartReposition( bot, brain, brain.targetLastSeenPos ) )
			return { mode = "survive", action = "reposition" }
		if ( temperament == "flanker" && brain.flankPoint != null && now < brain.flankUntil )
			return { mode = "combat", action = "flank" }
		return { mode = "navigate", action = "chase" }
	}

	if ( p.objective != null )
		return { mode = "navigate", action = "capture" }
	return { mode = "navigate", action = "move" }
}

// --- Actions: what each one changes in this tick's plan ------------------------------------
function ExecuteAction( bot, brain, p, d )
{
	local plan = {
		mode = d.mode
		action = d.action
		goal = null			// walk here instead of the usual goal
		disengage = false	// no combat movement (circling / holding): move along the goal instead
		holdStill = false	// stand still
		holdFire = false	// don't shoot, throw or aim down sights
		crouch = false
		lookAt = null		// face this point when there's nothing to shoot (behind titan cover)
	}
	switch ( d.action )
	{
		case "reload":
			brain.wantReload = true
			plan.holdFire = true
			break

		case "retreat":
			// Out of sight: down, and a full clip for when they come round the corner.
			if ( IsHidingFromFlee( bot, brain ) && !p.hasEnemy )
			{
				plan.crouch = true
				brain.wantReload = true
			}
			break

		case "flank":
			plan.goal = brain.flankRoof != null ? GetRoofSpotStage( bot, brain, brain.flankRoof ) : brain.flankPoint
			plan.disengage = true
			plan.holdFire = true
			break

		case "cover":
			if ( brain.cover != null )
				CoverTick( bot, brain, p, plan )
			break

		case "embark":
			// Run to the titan (UpdateTitanDecisions climbs in once we are close enough),
			// shooting whatever is in the way.
			plan.goal = p.embarkTitan.GetOrigin()
			plan.disengage = true
			break

		case "reposition":
			plan.disengage = true
			break

		case "capture":
			// On the point at our spot: stand there watching the way in (unless shot at from somewhere,
			// then the alert look turns us that way).
			plan.goal = p.objective
			if ( brain.cpHolding )
			{
				plan.holdStill = true
				if ( Time() >= brain.alertUntil )
					plan.lookAt = brain.cpWatch
			}
			break

		case "evac":
			// Kept for a moment by Decide even after the evac went away (see IsActionValid).
			if ( brain.evac != null )
				plan.goal = brain.evac.pos
			// Waiting for the ship at our spot: stand there, and fight whoever shows up (up on a launch
			// point only shoot, a step off it costs the climb).
			plan.holdStill = IsEvacHolding( brain )
			plan.disengage = !plan.holdStill || brain.evacLaunch != null
			break

		case "rescue":
			// Round the titan to where the rider shows over the hull (see UpdateRiderRescue).
			// Kept for a moment by Decide after the rider is gone: then the usual goal.
			plan.goal = brain.rescuePoint
			break
	}
	return plan
}

// --- Cover --------------------------------------------------------------------------------
// A cover episode: go to the spot, hide (ducked, reloading), peek to shoot, go back, hide again,
// until it times out, the enemy finds the spot, or the bot has to retreat.
// opts (optional) turns this into a titan-crossfire cover: { extra = other threat positions,
// needPeek, minThreatDist, maxRadius, eyeHeight }. Without a peek spot the bot just hides.
function TryStartCover( bot, brain, threatPos, opts = null )
{
	local now = Time()
	local spot = FindCoverSpot( bot, threatPos, opts )
	if ( spot == null )
	{
		brain.nextCoverTime = now + BOT_COVER_FAIL_COOLDOWN
		return false
	}
	local titanCover = opts != null
	brain.cover = {
		pos = spot.pos
		peek = spot.peek
		canPeek = !titanCover || opts.needPeek
		titanCover = titanCover
		phase = "go"
		phaseStart = now
		until = 0.0
		expire = now + ( titanCover ? BOT_TITAN_COVER_MAX_TIME : BOT_COVER_MAX_TIME )
		threatEnt = null	// titan cover: the enemy titan we hide from and peek at
		peekArrived = 0.0	// titan cover: when we got onto the peek spot (0 = not yet this peek)
		peekClip = -1		// titan cover: anti-titan clip when the peek started (a drop = we got a shot off)
		peekShot = false	// titan cover: shot fired this peek, duck back
		cooldown = BOT_COVER_COOLDOWN	// before the next cover, once this one is over
	}
	return true
}

// Cover out of the line of fire of the titans fighting around us (p.titanThreats). Pilots with a
// loaded anti-titan weapon and enough health look for a spot they can peek out of to shoot the
// nearest enemy titan; if there is none (or they can't) they just hide.
function TryStartTitanCover( bot, brain, p )
{
	local origin = bot.GetOrigin()
	// The nearest enemy titan is the one to hide from and peek at.
	local threatEnt = null
	local primary = null
	local primaryDist = 0.0
	foreach ( titan in p.titanEnemies )
	{
		if ( !IsValid( titan ) || !IsAlive( titan ) )
			continue
		local dist = Distance( origin, titan.GetOrigin() )
		if ( primary == null || dist < primaryDist )
		{
			threatEnt = titan
			primary = titan.GetOrigin()
			primaryDist = dist
		}
	}
	if ( primary == null )
	{
		foreach ( pos in p.titanThreats )
		{
			local dist = Distance( origin, pos )
			if ( primary == null || dist < primaryDist )
			{
				primary = pos
				primaryDist = dist
			}
		}
	}
	if ( primary == null )
		return false

	local canPeek = p.health > BOT_TITAN_PEEK_MIN_HEALTH && GetBotUsableAntiTitanWeapon( bot ) != null
	local opts = {
		extra = p.titanThreats
		needPeek = canPeek
		minThreatDist = BOT_TITAN_COVER_MIN_DIST
		maxRadius = BOT_TITAN_COVER_MAX_DIST
		eyeHeight = BOT_TITAN_COVER_EYE_HEIGHT
	}
	local started = TryStartCover( bot, brain, primary, opts )
	if ( !started && canPeek )
	{
		opts.needPeek = false
		started = TryStartCover( bot, brain, primary, opts )
	}
	if ( started )
		brain.cover.threatEnt = threatEnt
	return started
}

function EndCover( brain, cooldown )
{
	brain.cover = null
	brain.nextCoverTime = Time() + cooldown
}

function CoverTick( bot, brain, p, plan )
{
	local c = brain.cover
	local now = Time()
	local origin = bot.GetOrigin()

	if ( now > c.expire )
	{
		EndCover( brain, c.cooldown )
		return
	}
	// The titan fight moved away before we even got there.
	if ( c.titanCover && !p.titanFight && c.phase == "go" )
	{
		EndCover( brain, 1.0 )
		return
	}

	plan.disengage = true
	// Titan cover: keep facing the titan from behind cover, so a peek starts already lined up.
	if ( c.titanCover && c.phase != "go" && c.threatEnt != null && IsValid( c.threatEnt ) && IsAlive( c.threatEnt ) )
		plan.lookAt = c.threatEnt.GetWorldSpaceCenter()

	switch ( c.phase )
	{
		case "go":
			plan.goal = c.pos
			if ( Distance2D( origin, c.pos ) < BOT_COVER_REACHED )
			{
				c.phase = "hide"
				c.phaseStart = now
				if ( c.titanCover )
				{
					local hideScale = brain.temperament == "cautious" ? 1.5 : 1.0
					c.until = now + RandomFloat( BOT_TITAN_HIDE_MIN, BOT_TITAN_HIDE_MAX ) * hideScale
				}
				else
					c.until = now + RandomFloat( BOT_COVER_HIDE_MIN, BOT_COVER_HIDE_MAX )
			}
			break

		case "hide":
			plan.holdStill = true
			plan.crouch = true
			brain.wantReload = true
			if ( c.titanCover )
			{
				// Out of the crossfire: stay until the fight moves on; if something hits us here,
				// look for another spot.
				if ( !p.titanFight && now - c.phaseStart > 1.5 )
				{
					EndCover( brain, 1.0 )
					break
				}
				if ( p.underFire && now - c.phaseStart > 0.3 )
				{
					EndCover( brain, 0.3 )
					break
				}
			}
			// Seen while hiding: the spot is no good any more.
			else if ( p.hasEnemy && now - c.phaseStart > 0.5 )
			{
				EndCover( brain, c.cooldown * 0.5 )
				break
			}
			if ( now > c.until )
			{
				if ( !c.canPeek )
				{
					c.until = now + 1.0	// just hiding: keep waiting
					break
				}
				c.phase = "peek"
				c.phaseStart = now
				if ( c.titanCover )
				{
					// The real length is set on arrival (see below); this only caps the whole peek.
					c.until = now + BOT_TITAN_PEEK_HARD_MAX
					c.peekArrived = 0.0
					c.peekShot = false
					local weapon = bot.GetActiveWeapon()
					c.peekClip = ( IsValid( weapon ) && IsAntiTitanWeapon( weapon ) ) ? weapon.GetWeaponPrimaryClipCount() : -1
				}
				else
					c.until = now + RandomFloat( BOT_COVER_PEEK_MIN, BOT_COVER_PEEK_MAX )
			}
			break

		case "peek":
			plan.goal = c.peek
			if ( Distance2D( origin, c.peek ) < BOT_COVER_REACHED )
			{
				plan.holdStill = true
				if ( c.titanCover && c.peekArrived == 0.0 )
				{
					c.peekArrived = now
					c.until = min( c.until, now + RandomFloat( BOT_TITAN_PEEK_MIN, BOT_TITAN_PEEK_MAX ) )
				}
			}
			if ( c.titanCover )
				UpdateTitanPeek( bot, brain, c, now )
			if ( now > c.until )
			{
				c.phase = "go"
				c.phaseStart = now
			}
			break
	}
}

// Peeking out at a titan: stay out while the anti-titan weapon is locking or charging (up to the
// hard cap), and duck back right after a shot went off (the clip dropped).
function UpdateTitanPeek( bot, brain, c, now )
{
	if ( c.peekShot )
		return
	local weapon = bot.GetActiveWeapon()
	if ( IsValid( weapon ) && IsAntiTitanWeapon( weapon ) )
	{
		local clip = weapon.GetWeaponPrimaryClipCount()
		if ( c.peekClip >= 0 && clip < c.peekClip )
		{
			c.peekShot = true
			c.until = min( c.until, now + 0.4 )
			return
		}
		c.peekClip = clip
	}
	else
		c.peekClip = -1	// not the anti-titan weapon (yet): nothing to compare against
	if ( now - brain.atAimingTime < 0.3 )
		c.until = min( max( c.until, now + 0.5 ), c.phaseStart + BOT_TITAN_PEEK_HARD_MAX )
}

// A graph node near the bot that the threat can't see (standing or ducked), not closer to the
// threat than we are, with a peek spot a step to the side that can see it. { pos, peek } or null.
// opts (see TryStartCover) adds more threats the spot must be hidden from, a minimum distance
// from all of them, a bigger search radius, and makes the peek spot optional.
function FindCoverSpot( bot, threatPos, opts = null )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return null

	local needPeek = opts == null || opts.needPeek
	local minThreatDist = opts != null ? opts.minThreatDist : 0.0
	local maxRadius = opts != null ? opts.maxRadius : BOT_COVER_MAX_DIST
	// Where the threat looks from: a pilot's eyes, or a titan's cockpit high above them.
	local eyeHeight = ( opts != null && "eyeHeight" in opts ) ? opts.eyeHeight : 56.0
	// Backing off hurt (see FindRetreatSpot): the way there counts too, and how deadly the place has been.
	local retreat = opts != null && "retreat" in opts
	local threats = [ threatPos ]
	if ( opts != null )
	{
		foreach ( other in opts.extra )
			threats.append( other )
	}

	local origin = bot.GetOrigin()
	local threatEye = threatPos + Vector( 0, 0, eyeHeight )
	local toThreat = threatPos - origin
	local toThreatLength = max( Length2D( toThreat ), 1.0 )
	local side = Vector( -toThreat.y / toThreatLength, toThreat.x / toThreatLength, 0 )
	local ownThreatDist = Distance( origin, threatPos )

	local spots = []
	for ( local i = 0; i < BOT_COVER_SAMPLES; i++ )
	{
		local yaw = RandomFloat( -PI, PI )
		local radius = RandomFloat( BOT_COVER_MIN_DIST, maxRadius )
		spots.append( origin + Vector( cos( yaw ) * radius, sin( yaw ) * radius, 0 ) )
	}

	local mates = GetTeammateBrains( bot )
	local best = null
	local bestScore = 0.0
	foreach ( index in SampleNodesAt( nav, spots ) )
	{
		local pos = nav.positions[ index ]
		if ( fabs( pos.z - origin.z ) > 120.0 || Distance( pos, threatPos ) < ownThreatDist - 200.0 )
			continue

		// Hidden from every threat, standing and ducked, and not right next to any of them.
		local exposed = false
		foreach ( threat in threats )
		{
			if ( Distance( pos, threat ) < minThreatDist )
			{
				exposed = true
				break
			}
			local eye = threat + Vector( 0, 0, eyeHeight )
			if ( HasClearLine( bot, eye, pos + Vector( 0, 0, 60 ) ) || HasClearLine( bot, eye, pos + Vector( 0, 0, 24 ) ) )
			{
				exposed = true
				break
			}
		}
		if ( exposed )
			continue

		local peek = pos
		if ( needPeek )
		{
			peek = null
			foreach ( dirSign in [ 1.0, -1.0 ] )
			{
				local candidate = pos + side * ( BOT_COVER_PEEK_OFFSET * dirSign )
				if ( HasClearLine( bot, threatEye, candidate + Vector( 0, 0, 56 ) )
					&& HasClearLine( bot, pos + Vector( 0, 0, 36 ), candidate + Vector( 0, 0, 36 ) ) )
				{
					peek = candidate
					break
				}
			}
			if ( peek == null )
				continue
		}

		local score = -Distance( origin, pos ) + RandomFloat( 0.0, retreat ? 60.0 : 200.0 )
		local exposedRun = 0.0
		if ( retreat )
		{
			exposedRun = GetExposedRun( bot, origin, pos, threatEye )
			score -= exposedRun * BOT_RETREAT_EXPOSED_COST + GetSpotRisk( pos ) * BOT_SPOT_RISK_WEIGHT * 0.5
		}
		foreach ( mate in mates )
		{
			if ( mate.brain.cover != null && Distance( mate.brain.cover.pos, pos ) < BOT_COVER_MATE_DIST )
				score -= 600.0
		}
		if ( best == null || score > bestScore )
		{
			best = { pos = pos, peek = peek, exposed = exposedRun }
			bestScore = score
		}
	}
	return best
}

// Temperament for a new life, steering the team towards a mix (temperaments teammates already
// have get rarer).
function ChooseTemperament( bot, lethality )
{
	local weights = { aggressive = 40, cautious = 25, flanker = lethality.pilot.flankerWeight }
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		local temperament = mate.brain.temperament
		if ( temperament in weights )
			weights[ temperament ] = max( 6, weights[ temperament ] - 8 )
	}
	local total = 0
	foreach ( weight in weights )
		total += weight
	local roll = RandomInt( total )
	foreach ( temperament, weight in weights )
	{
		if ( roll < weight )
			return temperament
		roll -= weight
	}
	return "aggressive"
}

// The numbers behind each temperament; the route follows the temperament.
//   fleeHealth      - retreat from a pilot duel below this health fraction...
//   fleeMargin      - ...if the enemy has this much more health than us (negative = regardless)
//   outnumberMargin - retreat when visible enemy pilots outnumber nearby allies by this many
//   repositionChance- percent chance to leave a crowded fight for a new angle
//   targetMemory    - seconds to keep after an enemy that went out of sight
//   roofLove        - 0..1, how much the bot takes to rooftops: climbing chances (WantsClimb),
//                     high roaming goals and holds there, height of route points. "high" route
//                     bots love roofs, indoor ones hardly; flankers and direct ones in between.
function ApplyTemperament( brain )
{
	switch ( brain.temperament )
	{
		case "cautious":
			brain.routeStyle = RandomInt( 2 ) == 0 ? "indoor" : "high"
			brain.roofLove = brain.routeStyle == "high" ? RandomFloat( 0.8, 1.0 ) : RandomFloat( 0.1, 0.3 )
			brain.fleeHealth = RandomFloat( 0.40, 0.50 )
			brain.fleeMargin = -1.0
			brain.outnumberMargin = 1
			brain.repositionChance = 50
			brain.targetMemory = BOT_TARGET_MEMORY
			break

		case "flanker":
			brain.routeStyle = "flank"
			brain.roofLove = RandomFloat( 0.4, 0.7 )
			brain.fleeHealth = RandomFloat( 0.20, 0.30 )
			brain.fleeMargin = 0.1
			brain.outnumberMargin = 2
			brain.repositionChance = 60
			brain.targetMemory = BOT_TARGET_MEMORY + 1.0
			break

		default:	// aggressive
			brain.routeStyle = RandomInt( 2 ) == 0 ? "direct" : "high"
			brain.roofLove = brain.routeStyle == "high" ? RandomFloat( 0.8, 1.0 ) : RandomFloat( 0.3, 0.6 )
			brain.fleeHealth = RandomFloat( 0.10, 0.20 )
			brain.fleeMargin = 0.25
			brain.outnumberMargin = 3
			brain.repositionChance = 0
			brain.targetMemory = BOT_TARGET_MEMORY * 2.0
			break
	}

	// Bot lethality: low bots stay off the rooftop routes, very high ones take to the roofs more.
	local lethality = brain.lethality.pilot
	if ( !lethality.allowHighRoute && brain.routeStyle == "high" )
	{
		// roofLove re-rolled as for the route taken instead
		if ( brain.temperament == "cautious" )
		{
			brain.routeStyle = "indoor"
			brain.roofLove = RandomFloat( 0.1, 0.3 )
		}
		else
		{
			brain.routeStyle = "direct"
			brain.roofLove = RandomFloat( 0.3, 0.6 )
		}
	}
	if ( lethality.roofLoveScale != 1.0 || lethality.roofLoveAdd != 0.0 )
		brain.roofLove = BotClamp( brain.roofLove * lethality.roofLoveScale + lethality.roofLoveAdd, 0.0, 1.0 )
}

function NavCellKey( x, y )
{
	return ( floor( x / BOT_NAV_CELL ).tointeger() + 1000 ) * 10000 + ( floor( y / BOT_NAV_CELL ).tointeger() + 1000 )
}

// All node positions in a grid, plus each node's height above the lowest node around it
// (upper floors, walkways, roofs the graph reaches). Built once per map.
function GetNavCache()
{
	if ( file.nav != null )
		return file.nav

	// minX.. maxZ: bounding box of the whole graph, for the out-of-world watchdog.
	// cellMinZ: lowest node in each cell (the local ground, see GetLocalGroundZ).
	// centerX / centerY: average node position, the middle of the map for low lethality roaming.
	local nav = { positions = [], cells = {}, elevation = [], indoor = {}, cellMinZ = {}
		minX = 1.0e9, minY = 1.0e9, minZ = 1.0e9, maxX = -1.0e9, maxY = -1.0e9, maxZ = -1.0e9
		centerX = 0.0, centerY = 0.0
		reachFrom = null, reach = {}, reachNear = {} }		// see IsNodeReachable, GetReachableGoal
	local count = NavGetNodeCount()
	local cellMinZ = nav.cellMinZ
	for ( local i = 0; i < count; i++ )
	{
		local pos = GetNodeVector( i )
		nav.positions.append( pos )
		nav.centerX += pos.x
		nav.centerY += pos.y
		nav.minX = min( nav.minX, pos.x )
		nav.minY = min( nav.minY, pos.y )
		nav.minZ = min( nav.minZ, pos.z )
		nav.maxX = max( nav.maxX, pos.x )
		nav.maxY = max( nav.maxY, pos.y )
		nav.maxZ = max( nav.maxZ, pos.z )
		local key = NavCellKey( pos.x, pos.y )
		if ( key in nav.cells )
		{
			nav.cells[ key ].append( i )
			if ( pos.z < cellMinZ[ key ] )
				cellMinZ[ key ] = pos.z
		}
		else
		{
			nav.cells[ key ] <- [ i ]
			cellMinZ[ key ] <- pos.z
		}
	}
	if ( count > 0 )
	{
		nav.centerX /= count
		nav.centerY /= count
	}

	foreach ( pos in nav.positions )
	{
		local ground = pos.z
		for ( local dx = -1; dx <= 1; dx++ )
		{
			for ( local dy = -1; dy <= 1; dy++ )
			{
				local key = NavCellKey( pos.x + dx * BOT_NAV_CELL, pos.y + dy * BOT_NAV_CELL )
				if ( key in cellMinZ && cellMinZ[ key ] < ground )
					ground = cellMinZ[ key ]
			}
		}
		nav.elevation.append( pos.z - ground )
	}

	printt( "BotAI: node cache built,", count, "nodes" )
	file.nav = nav
	return nav
}

// A node in the main walkable area of the map: of a few random ones, the one with the most routes
// to and from the others. Picked once per map.
function GetReachFrom( nav )
{
	if ( nav.reachFrom != null )
		return nav.reachFrom
	local count = nav.positions.len()
	local sample = []
	local score = []
	for ( local i = 0; i < BOT_REACH_SAMPLE; i++ )
	{
		sample.append( nav.positions[ RandomInt( count ) ] )
		score.append( 0 )
	}
	for ( local a = 0; a < BOT_REACH_SAMPLE; a++ )
	{
		for ( local b = 0; b < BOT_REACH_SAMPLE; b++ )
		{
			if ( a != b && PilotFindPath( sample[ a ], sample[ b ] ).len() > 0 )
			{
				score[ a ]++
				score[ b ]++
			}
		}
	}
	local best = 0
	for ( local i = 1; i < BOT_REACH_SAMPLE; i++ )
	{
		if ( score[ i ] > score[ best ] )
			best = i
	}
	nav.reachFrom = sample[ best ]
	printt( "BotAI: main walkable area found around", nav.reachFrom, "score", score[ best ] )
	return nav.reachFrom
}

// Does a walking route lead to this node? Many roofs have nodes only NPCs dropped up there use: a
// bot sent to one found no path and ran straight at it, into whatever was in between. Remembered
// per node (the graph doesn't change).
function IsNodeReachable( nav, index )
{
	if ( !( index in nav.reach ) )
		nav.reach[ index ] <- PilotFindPath( GetReachFrom( nav ), nav.positions[ index ] ).len() > 0
	return nav.reach[ index ]
}

// The nearest place to goal that a walking route leads to, or null when that's goal itself (or
// nothing around it can be reached).
function GetReachableGoal( goal )
{
	local nav = GetNavCache()
	local nearest = null
	local nearestDist = 0.0
	local list = []		// { index, cost }
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( goal.x + dx * BOT_NAV_CELL, goal.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local dist = Distance( goal, pos )
				if ( nearest == null || dist < nearestDist )
				{
					nearest = index
					nearestDist = dist
				}
				list.append( { index = index, cost = Distance2D( goal, pos ) + fabs( pos.z - goal.z ) * 0.3 } )
			}
		}
	}
	if ( nearest == null || IsNodeReachable( nav, nearest ) )
		return null
	if ( !( nearest in nav.reachNear ) )
	{
		local found = -1
		for ( local check = 0; check < BOT_REACH_NEAR_CHECKS && list.len() > 0; check++ )
		{
			local bestIndex = 0
			for ( local i = 1; i < list.len(); i++ )
			{
				if ( list[ i ].cost < list[ bestIndex ].cost )
					bestIndex = i
			}
			local index = list[ bestIndex ].index
			list.remove( bestIndex )
			if ( IsNodeReachable( nav, index ) )
			{
				found = index
				break
			}
		}
		nav.reachNear[ nearest ] <- found
	}
	local near = nav.reachNear[ nearest ]
	return near >= 0 ? nav.positions[ near ] : null
}

// Standing on ground the walking routes cover (a reachable node in sight next to us, at our
// height), however high above the valley next to it: a hill or a spawn plateau isn't a roof.
function IsOnWalkableGround( bot, brain )
{
	local now = Time()
	if ( now < brain.nextWalkableCheck )
		return brain.walkable
	brain.nextWalkableCheck = now + BOT_WALKABLE_CHECK
	brain.walkable = false
	local nav = GetNavCache()
	local origin = bot.GetOrigin()
	local waist = Vector( 0, 0, 36 )
	local checks = 0
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( origin.x + dx * BOT_WALKABLE_RADIUS, origin.y + dy * BOT_WALKABLE_RADIUS )
			// (Steps shorter than a cell: the same cell can come up again, only the first time counts.)
			if ( ( dx != 0 && key == NavCellKey( origin.x, origin.y + dy * BOT_WALKABLE_RADIUS ) )
				|| ( dy != 0 && key == NavCellKey( origin.x + dx * BOT_WALKABLE_RADIUS, origin.y ) ) )
				continue
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				if ( fabs( pos.z - origin.z ) > BOT_WALKABLE_MAX_DZ || Distance2D( origin, pos ) > BOT_WALKABLE_RADIUS )
					continue
				if ( !IsNodeReachable( nav, index ) )
					continue
				if ( HasClearLine( bot, origin + waist, pos + waist ) )
				{
					brain.walkable = true
					return true
				}
				checks++
				if ( checks >= BOT_START_NODE_CHECKS )
					return false
			}
		}
	}
	return false
}

function IsNodeIndoor( nav, index )
{
	if ( !( index in nav.indoor ) )
		nav.indoor[ index ] <- IsUnderRoof( nav.positions[ index ] )
	return nav.indoor[ index ]
}

// A few random nodes from the grid cell around each spot.
function SampleNodesAt( nav, spots )
{
	local result = []
	foreach ( spot in spots )
	{
		local key = NavCellKey( spot.x, spot.y )
		if ( !( key in nav.cells ) )
			continue
		local cell = nav.cells[ key ]
		for ( local n = 0; n < BOT_TACTIC_NODES_PER_CELL && n < cell.len(); n++ )
			result.append( cell[ RandomInt( cell.len() ) ] )
	}
	return result
}

// Best node for this bot's route style among the candidates: elevated for "high", covered for
// "indoor", wide for flankers; never a teammate's waypoint, never a huge detour from `from` to `to`.
// Returns { pos, elevation } or null.
function ScoreTacticalNodes( bot, brain, nav, candidates, from, to, side )
{
	local direct = Distance( from, to )
	local toTarget = to - from
	local length = max( Length2D( toTarget ), 1.0 )
	local perp = Vector( -toTarget.y / length, toTarget.x / length, 0 )
	local mates = GetTeammateBrains( bot )
	// Titans can't use roofs or interiors: they just look for a good angle.
	local isTitan = bot.IsTitan()
	local style = isTitan ? "flank" : brain.routeStyle

	local best = null
	local bestScore = 0.0
	foreach ( index in candidates )
	{
		local pos = nav.positions[ index ]
		// Nothing up high (walkways, stairs up to them) or where a titan just got stuck.
		if ( isTitan && ( nav.elevation[ index ] > BOT_TITAN_MAX_NODE_ELEVATION || IsTitanBadSpot( pos ) ) )
			continue
		local detour = Distance( from, pos ) + Distance( pos, to ) - direct
		if ( detour > direct * BOT_TACTIC_MAX_DETOUR + 600.0 )
			continue

		local score = -detour * 0.3 + RandomFloat( 0.0, 300.0 )
		local lateral = ( pos - from ).Dot( perp )
		if ( side != 0.0 )
			score += lateral * side * ( style == "flank" ? 0.6 : 0.25 )

		if ( style == "high" )
			score += min( nav.elevation[ index ], BOT_HIGH_ELEVATION_MAX ) * BOT_HIGH_ELEVATION_BONUS
		else if ( !isTitan )	// other pilots like height too, as much as their roofLove says
			score += min( nav.elevation[ index ], BOT_HIGH_ELEVATION_MAX ) * BOT_HIGH_ELEVATION_BONUS * brain.roofLove * BOT_ROOF_ROUTE_SCALE
		// Pilots: spots a wallrun gets us up to, by taste.
		if ( !isTitan && nav.elevation[ index ] >= BOT_CLIMB_MIN_HEIGHT && nav.elevation[ index ] <= BOT_CLIMB_WALLRUN_MAX_HEIGHT )
			score += BOT_WR_REACH_BONUS * brain.wallLove * WallrunStyleFactor( brain )

		foreach ( mate in mates )
		{
			local matePoint = mate.brain.flankPoint != null ? mate.brain.flankPoint : mate.brain.repositionPoint
			if ( matePoint != null && Distance( matePoint, pos ) < BOT_TEAMMATE_POINT_DIST )
				score -= 900.0
			if ( Distance( mate.bot.GetOrigin(), pos ) < BOT_TEAMMATE_POINT_DIST * 0.6 )
				score -= 400.0
		}

		if ( best == null || score > bestScore )
		{
			best = index
			bestScore = score
		}
	}

	// Covered routes: only the best few get the (traced) roof check.
	if ( style == "indoor" && candidates.len() > 0 )
	{
		local indoorBest = null
		local tries = 0
		foreach ( index in candidates )
		{
			if ( tries++ >= 6 )
				break
			local pos = nav.positions[ index ]
			if ( Distance( from, pos ) + Distance( pos, to ) - direct > direct * BOT_TACTIC_MAX_DETOUR + 600.0 )
				continue
			if ( IsNodeIndoor( nav, index ) )
			{
				indoorBest = index
				break
			}
		}
		if ( indoorBest != null )
			best = indoorBest
	}

	if ( best == null )
		return null
	return { pos = nav.positions[ best ], elevation = nav.elevation[ best ] }
}

// A waypoint on the way to the prey, off the straight line on `side` (0 = either), fitting the style.
function ChooseRoutePoint( bot, brain, preyPos, side )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return null

	local origin = bot.GetOrigin()
	local toPrey = preyPos - origin
	local dist = Distance( origin, preyPos )
	local length = max( Length2D( toPrey ), 1.0 )
	local perp = Vector( -toPrey.y / length, toPrey.x / length, 0 )
	local lateralMax = min( dist * 0.6, 2000.0 )

	local spots = []
	for ( local i = 0; i < BOT_TACTIC_SAMPLES; i++ )
	{
		local lateral = RandomFloat( 0.15, 1.0 ) * lateralMax
		local lateralSide = side != 0.0 ? side : ( RandomInt( 2 ) == 0 ? -1.0 : 1.0 )
		if ( brain.routeStyle != "flank" && RandomInt( 3 ) == 0 )
			lateral *= 0.3	// non-flankers also consider routes close to the direct line
		spots.append( origin + toPrey * RandomFloat( 0.2, 0.75 ) + perp * ( lateral * lateralSide ) )
	}
	return ScoreTacticalNodes( bot, brain, nav, SampleNodesAt( nav, spots ), origin, preyPos, side )
}

// Somewhere around the enemy, at an angle from where we are now (or above it), to come back
// into a crowded fight from a new direction.
// (Snipers ask for their own distance and a smaller step aside, see UpdateSniperMove.)
function ChooseRepositionPoint( bot, brain, enemyPos, radiusMin = BOT_REPOSITION_RADIUS_MIN, radiusMax = BOT_REPOSITION_RADIUS_MAX, yawMin = 0.8, yawMax = 1.8 )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return null

	local origin = bot.GetOrigin()
	local fromEnemy = origin - enemyPos
	local baseYaw = atan2( fromEnemy.y, fromEnemy.x )
	local side = RandomInt( 2 ) == 0 ? -1.0 : 1.0
	local spots = []
	for ( local i = 0; i < BOT_TACTIC_SAMPLES; i++ )
	{
		local yaw = baseYaw + side * RandomFloat( yawMin, yawMax )
		local radius = RandomFloat( radiusMin, radiusMax )
		spots.append( enemyPos + Vector( cos( yaw ) * radius, sin( yaw ) * radius, 0 ) )
	}
	// Scored as a route from here to the enemy: elevated / covered / wide as the style wants.
	return ScoreTacticalNodes( bot, brain, nav, SampleNodesAt( nav, spots ), origin, enemyPos, 0.0 )
}

// Target ducked out of sight and teammates are after it too: instead of everyone running to the
// same last-seen spot, go around through a point on the side away from them. Decided once per
// lost target; null = just go to the last-seen spot.
function GetChasePoint( bot, brain )
{
	local target = brain.target
	if ( target == null || !IsValid( target ) || Time() - brain.targetLastSeenTime < 0.3 )
		return null

	if ( brain.chaseFor != target || brain.chaseSeenTime != brain.targetLastSeenTime )
	{
		brain.chaseFor = target
		brain.chaseSeenTime = brain.targetLastSeenTime
		brain.chasePoint = null

		local origin = bot.GetOrigin()
		local lastSeen = brain.targetLastSeenPos
		if ( Distance( origin, lastSeen ) < BOT_CHASE_SPREAD_MIN_DIST )
			return null

		// Which side of our line to the target are the teammates chasing it on?
		local toTarget = lastSeen - origin
		local perp = Vector( -toTarget.y, toTarget.x, 0 )
		local mateSide = 0.0
		local mates = 0
		foreach ( mate in GetTeammateBrains( bot ) )
		{
			if ( mate.brain.target != target || Distance( mate.bot.GetOrigin(), lastSeen ) > BOT_CROWD_DIST * 1.5 )
				continue
			mates++
			mateSide += ( mate.bot.GetOrigin() - origin ).Dot( perp ) >= 0.0 ? 1.0 : -1.0
		}
		if ( mates == 0 )
			return null

		local side = mateSide > 0.0 ? -1.0 : ( mateSide < 0.0 ? 1.0 : ( RandomInt( 2 ) == 0 ? -1.0 : 1.0 ) )
		local point = ChooseRoutePoint( bot, brain, lastSeen, side )
		if ( point != null )
			brain.chasePoint = point.pos
	}

	if ( brain.chasePoint != null && Distance( bot.GetOrigin(), brain.chasePoint ) < BOT_FLANK_REACHED )
		brain.chasePoint = null
	return brain.chasePoint
}

// Crowded fight: sometimes break off and come back from a new angle. A brawl is several enemy
// pilots in sight with a teammate around, or any enemy pilot with teammates bunched up on us.
function UpdateReposition( bot, brain, hasVisibleTarget )
{
	local now = Time()
	if ( now < brain.repositionUntil )
	{
		if ( brain.repositionPoint == null || Distance( bot.GetOrigin(), brain.repositionPoint ) < BOT_FLANK_REACHED )
			brain.repositionUntil = 0.0
		return
	}
	// (A rider on a titan is shot off where it is, not walked away from; nor is a capture point we're on.)
	if ( brain.repositionChance <= 0 || brain.cpOnPoint || !hasVisibleTarget || !brain.target.IsPlayer() || IsTitanEntity( brain.target )
		|| IsRodeoing( brain.target ) || now < brain.nextBrawlCheck || now < brain.nextRepositionTime )
		return
	brain.nextBrawlCheck = now + BOT_BRAWL_CHECK_INTERVAL

	if ( bot.GetHealth() < bot.GetMaxHealth() * 0.5 )
		return

	// A close duel is fought out, not walked away from.
	local origin = bot.GetOrigin()
	if ( Distance( origin, brain.target.GetOrigin() ) < BOT_DUEL_DIST )
		return

	local eye = bot.EyePosition()
	local enemies = 0
	foreach ( enemy in SidePlayers( EnemySide( bot ) ) )
	{
		if ( !IsAlive( enemy ) || enemy.IsTitan() )
			continue
		local dist = Distance( origin, enemy.GetOrigin() )
		if ( dist < BOT_BRAWL_RADIUS && CanSpotCloaked( bot, brain, enemy, dist, bot.IsTitan() ) && CanSee( bot, eye, enemy ) )
			enemies++
	}
	local allies = 0
	local alliesClose = 0
	foreach ( ally in SidePlayers( OwnSide( bot ) ) )
	{
		if ( ally == bot || !IsAlive( ally ) || ally.IsTitan() )
			continue
		local dist = Distance( origin, ally.GetOrigin() )
		if ( dist < BOT_BRAWL_RADIUS * 0.6 )
			allies++
		if ( dist < BOT_BUNCHED_DIST )
			alliesClose++
	}
	local brawl = ( enemies >= BOT_BRAWL_ENEMY_COUNT && allies >= BOT_BRAWL_ALLY_COUNT )
		|| ( enemies >= 1 && alliesClose >= BOT_BUNCHED_ALLY_COUNT )
	if ( !brawl || RandomInt( 100 ) >= brain.repositionChance )
		return

	StartReposition( bot, brain, brain.target.GetOrigin() )
}

// Head for a point around enemyPos at a new angle (from above, for high-style bots), for a while.
// False if no such point was found.
function StartReposition( bot, brain, enemyPos, point = null )
{
	local now = Time()
	if ( point == null )
		point = ChooseRepositionPoint( bot, brain, enemyPos )
	if ( point == null )
		return false
	brain.repositionPoint = point.pos
	brain.repositionUntil = now + BOT_REPOSITION_TIME
	brain.nextRepositionTime = now + BOT_REPOSITION_COOLDOWN
	brain.nextRepathTime = 0.0
	if ( brain.routeStyle == "high" && point.elevation >= BOT_VANTAGE_MIN_ELEVATION )
		brain.flankElevation = point.elevation
	return true
}

function IsBotSniperWeapon( weapon )
{
	if ( !IsValid( weapon ) )
		return false
	local weaponClass = weapon.GetWeaponClassName()
	return weaponClass == BOT_SNIPER_CLASS || weaponClass == BOT_DMR_CLASS
}

// How far from its target a sniper wants to be, picked once per target by what has worked.
function GetSnipeDist( bot, brain )
{
	if ( brain.target != null && brain.snipeFor != brain.target )
	{
		brain.snipeFor = brain.target
		local option = PickTactic( bot, brain, "snipe", [ "mid", "far", "long" ], [ 0.35, 0.4, 0.25 ], brain.target )
		brain.snipeDist = option == "mid" ? BOT_SNIPE_DIST_MID : ( option == "far" ? BOT_SNIPE_DIST_FAR : BOT_SNIPE_DIST_LONG )
		FollowTactic( bot, "snipe", option, brain.target, BOT_TACTIC_FOLLOW * 1.5 )
	}
	return brain.snipeDist
}

// A shot gives a sniper's spot away: stay on it or shoot the next one from somewhere else at about the same
// distance, by what has worked.
function UpdateSniperMove( bot, brain, hasVisibleTarget )
{
	local weapon = bot.GetActiveWeapon()
	if ( !IsBotSniperWeapon( weapon ) )
	{
		brain.snipeClip = -1
		return
	}
	local clip = weapon.GetWeaponPrimaryClipCount()
	if ( brain.snipeClip >= 0 && clip < brain.snipeClip )
		brain.snipeShots += brain.snipeClip - clip
	brain.snipeClip = clip

	local needed = weapon.GetWeaponClassName() == BOT_SNIPER_CLASS ? 1 : BOT_SNIPE_MOVE_SHOTS_DMR
	local now = Time()
	if ( brain.snipeShots < needed || now < brain.nextRepositionTime || now < brain.repositionUntil
		|| brain.fleeing || brain.cpOnPoint || brain.cover != null || !hasVisibleTarget
		|| !brain.target.IsPlayer() || IsTitanEntity( brain.target ) )
		return
	brain.snipeShots = 0
	local enemyPos = brain.target.GetOrigin()
	if ( Distance( bot.GetOrigin(), enemyPos ) < BOT_SNIPE_MOVE_MIN_DIST )
		return
	local option = PickTactic( bot, brain, "snipemove", [ "stay", "move" ], [ 0.55, 0.45 ], brain.target )
	if ( option == "move" )
	{
		local point = ChooseRepositionPoint( bot, brain, enemyPos, brain.snipeDist * 0.8, brain.snipeDist * 1.2, 0.25, 0.8 )
		if ( point == null || !StartReposition( bot, brain, enemyPos, point ) )
			return
	}
	FollowTactic( bot, "snipemove", option, brain.target, BOT_TACTIC_FOLLOW )
}

// Overwatch: hold an elevated point for a while, watching the area where the prey was last
// reported. Ends early when we get shot, when the lead goes stale or is close by, or when a
// fight starts (the combat code takes over).
// A roof reached while roaming (brain.holdRoam, see ChooseGoal) is held without a lead: the bot
// looks around the streets below instead.
function IsHoldingVantage( bot, brain, hasVisibleTarget )
{
	// A capture point to take or hold comes before watching from a roof.
	if ( Time() > brain.holdUntil || brain.cpPoint != null )
	{
		brain.holdUntil = 0.0
		brain.holdRoam = false
		return false
	}
	local lead = ( brain.prey != null && IsValid( brain.prey ) ) ? GetIntel( IntelKey( bot ), brain.prey ) : null
	// (Up on a roof, the prey coming close is the point of being up there, not a reason to leave.)
	local leadClose = lead != null && Distance( bot.GetOrigin(), lead.pos ) < BOT_VANTAGE_BREAK_DIST && !IsBotUpHigh( bot, brain )
	if ( Time() < brain.underFireUntil || leadClose || ( lead == null && !brain.holdRoam ) )
	{
		brain.holdUntil = 0.0
		brain.holdRoam = false
		return false
	}
	// Look around that area, not at a fixed point.
	if ( Time() > brain.nextHoldLook )
	{
		brain.nextHoldLook = Time() + RandomFloat( 1.0, 2.5 )
		if ( lead != null )
		{
			brain.holdWatch = lead.pos + Vector( RandomFloat( -400, 400 ), RandomFloat( -400, 400 ), 40 )
		}
		else
		{
			local yaw = RandomFloat( -PI, PI )
			brain.holdWatch = bot.EyePosition() + Vector( cos( yaw ) * 1200.0, sin( yaw ) * 1200.0, -150.0 )
		}
	}
	return !hasVisibleTarget
}

// Height of a walkable roof just behind a wall in direction dir, or null. The probe comes down
// onto the top from above, past the wall face, with clear air on our side of it.
// preferWallrun: a jump would do, but run up the wall anyway if there's room (a retry, see
// UpdateClimb). The result's `chain` is set for a roof only an alley chain reaches (a facing wall
// behind us to kick over to and back).
function FindClimbableRoof( bot, dir, preferWallrun = false )
{
	local origin = bot.GetOrigin()
	local chest = origin + Vector( 0, 0, 40 )
	local wall = TraceLine( chest, chest + dir * BOT_CLIMB_WALL_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( wall.fraction >= 1.0 )
		return null
	local wallDist = BOT_CLIMB_WALL_DIST * wall.fraction
	local wallPoint = chest + dir * wallDist
	if ( IsBadClimbSpot( wallPoint ) )
		return null

	// Clear air straight up in front of the wall: overhanging eaves, balconies and walls that
	// lean out over us leave no way up, however good the top looks.
	// Checked across the pilot's width (center and both shoulders), not just one thin line.
	// (From above the highest roof taken, the chain's: probing from just over a 340-400 roof, any
	// lip or parapet on it blocked the probe.)
	local probeHeight = BOT_CLIMB_CHAIN_MAX_HEIGHT + 72.0
	local right = Vector( dir.y, -dir.x, 0 )
	local column = origin + dir * max( wallDist - 24.0, 0.0 )
	if ( !IsColumnClear( bot, column, right, probeHeight ) )
		return null

	local above = origin + Vector( 0, 0, probeHeight )
	local nearTop = FindRoofSurface( bot, above, dir, wallDist + 56.0, probeHeight )
	if ( nearTop == null )
		return null
	local height = nearTop.z - origin.z
	if ( height < BOT_CLIMB_MIN_HEIGHT || height > BOT_CLIMB_CHAIN_MAX_HEIGHT )
		return null

	// A real roof goes on past the edge at the same height; a lip, a ledge or the top of a
	// slanted panel doesn't.
	local farTop = FindRoofSurface( bot, above, dir, wallDist + 150.0, probeHeight )
	if ( farTop == null || fabs( farTop.z - nearTop.z ) > 32.0 )
		return null

	// Low enough to jump straight up to the edge.
	if ( height <= BOT_CLIMB_MAX_HEIGHT && !preferWallrun )
		return { z = nearTop.z, wall = wallPoint, along = null, alt = null, face = dir, chain = false }

	// Higher: needs a wallrun up the face first, so there must be room to run along the wall
	// on one side, with clear air above that stretch too. Along the face itself (its normal), not
	// along the probe direction, which can be well off it.
	local face = fabs( wall.surfaceNormal.z ) < 0.3 ? Normalize2D( wall.surfaceNormal ) * -1.0 : dir
	local faceRight = Vector( face.y, -face.x, 0 )

	// Past what one wall gets us up to: only in an alley, with a wall facing this one close behind
	// us (low and high, so it's a real wall to run on, not a fence) to kick over to and back from.
	local chain = height > BOT_CLIMB_WALLRUN_MAX_HEIGHT
	if ( chain && !HasFacingWallBehind( bot, column, face, height ) )
		return null
	local runStart = chest + dir * max( wallDist - 40.0, 0.0 )
	local sides = []
	foreach ( side in [ faceRight, faceRight * -1.0 ] )
	{
		if ( !HasClearLine( bot, runStart, runStart + side * BOT_CLIMB_WALLRUN_LENGTH ) )
			continue
		local runColumn = column + side * ( BOT_CLIMB_WALLRUN_LENGTH * 0.6 )
		if ( !IsColumnClear( bot, runColumn, faceRight, probeHeight ) )
			continue
		// The wall must actually continue along that stretch to run on.
		local alongWall = runStart + side * ( BOT_CLIMB_WALLRUN_LENGTH * 0.6 )
		if ( HasClearLine( bot, alongWall, alongWall + face * 80.0 ) )
			continue
		sides.append( side )
	}
	if ( sides.len() == 0 )
	{
		// (Only asked to prefer the wallrun, and a jump does reach it: jump then.)
		if ( height <= BOT_CLIMB_MAX_HEIGHT )
			return { z = nearTop.z, wall = wallPoint, along = null, alt = null, face = dir, chain = false }
		return null
	}
	// Both sides work: the other one is the second try if the first fails (see UpdateClimb).
	return { z = nearTop.z, wall = wallPoint, along = sides[0], alt = sides.len() > 1 ? sides[1] : null, face = face, chain = chain }
}

// A wall facing `face` (the wall we climb) behind us within BOT_CLIMB_CHAIN_GAP of the column in
// front of it, at chest height and again up near the top: an alley wall to kick over to.
function HasFacingWallBehind( bot, column, face, height )
{
	foreach ( up in [ 60.0, max( height - 120.0, 100.0 ) ] )
	{
		local start = column + Vector( 0, 0, up )
		local hit = TraceLine( start, start - face * BOT_CLIMB_CHAIN_GAP, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( hit.fraction >= 1.0 || hit.startSolid || hit.fraction * BOT_CLIMB_CHAIN_GAP < 60.0 )
			return false
		// (Its normal points back at our wall.)
		if ( fabs( hit.surfaceNormal.z ) > 0.3 || Dot2D( Normalize2D( hit.surfaceNormal ), face ) < 0.85 )
			return false
	}
	return true
}

// Clear air from waist height up to `height` above base, across the pilot's width.
function IsColumnClear( bot, base, right, height )
{
	foreach ( offset in [ Vector( 0, 0, 0 ), right * BOT_WHISKER_OFFSET, right * -BOT_WHISKER_OFFSET ] )
	{
		local point = base + offset
		if ( !HasClearLine( bot, point + Vector( 0, 0, 40 ), point + Vector( 0, 0, height ) ) )
			return false
	}
	return true
}

// Walkable surface below the point `ahead` units along dir at the probe height, with standing
// room on it; null if there is none (or the air on the way there is blocked).
function FindRoofSurface( bot, above, dir, ahead, probeHeight )
{
	local probe = above + dir * ahead
	if ( TraceLine( above, probe, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0 )
		return null
	local down = TraceLine( probe, probe - Vector( 0, 0, probeHeight + 32.0 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( down.fraction >= 1.0 || down.startSolid || down.surfaceNormal.z < 0.7 )
		return null
	if ( TraceLine( down.endPos + Vector( 0, 0, 8 ), down.endPos + Vector( 0, 0, 80 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0 )
		return null
	return down.endPos
}

// Walls a bot already failed to climb, shared by the whole team so nobody else tries them.
// (For a while: a miss from a roof edge is often bad luck, and with every one marked for good the
// edges that qualified ran out over a match.)
function IsBadClimbSpot( pos )
{
	local now = Time()
	foreach ( spot in file.badClimbSpots )
	{
		if ( now < spot.until && Distance( spot.pos, pos ) < BOT_BAD_CLIMB_RADIUS )
			return true
	}
	return false
}

function MarkBadClimbSpot( pos )
{
	file.badClimbSpots.append( { pos = pos, until = Time() + BOT_BAD_CLIMB_TIME } )
	if ( file.badClimbSpots.len() > 64 )
		file.badClimbSpots.remove( 0 )
}

// Roof edges a hop from didn't work out: their own list, closer around the takeoff (one miss on a
// small roof used to rule the whole roof out, and the walls below it for climbing).
function IsBadHopSpot( pos )
{
	local now = Time()
	foreach ( spot in file.badHopSpots )
	{
		if ( now < spot.until && Distance( spot.pos, pos ) < BOT_BAD_HOP_RADIUS )
			return true
	}
	return false
}

function MarkBadHopSpot( pos )
{
	file.badHopSpots.append( { pos = pos, until = Time() + BOT_BAD_CLIMB_TIME } )
	if ( file.badHopSpots.len() > 64 )
		file.badHopSpots.remove( 0 )
}

// Climbing a building, the way a player does it. Direct (low roof): sprint at the wall, jump
// when close, double jump near the top and keep pushing forward so the mantle takes us over
// the edge. Wallrun (higher roof): come in at an angle so we land on the wall running along it,
// ride it up for a moment, kick off towards the roof, then double jump onto the edge.
// Looks for chances while travelling; high-style bots take them, others as often as their
// roofLove says (see WantsClimb), and every bot on its way to an evac launch point.
// Returns buttons to press; brain.climbUntil > now while a climb is on, and
// brain.climbMoveDir is the direction to move in.
function UpdateClimb( bot, brain, moveDir, forward )
{
	local now = Time()
	local origin = bot.GetOrigin()

	if ( brain.climbUntil > 0.0 )
	{
		// (IsOnGround can be true on a wall: on foot = on the ground and not wallrunning.)
		local wallRunning = bot.IsWallRunning()
		local onFoot = bot.IsOnGround() && !wallRunning
		local onTop = onFoot && origin.z >= brain.climbTopZ - 24.0
		// No height gained a while after the first jump, or never got to jump at all: this wall
		// can't be climbed, give up early. (Counted from the jump: the run-up takes its time.)
		local noProgress = ( brain.climbJumpTime > 0.0 && now - brain.climbJumpTime > BOT_CLIMB_PROGRESS_TIME && origin.z - brain.climbStartZ < 40.0 )
			|| ( brain.climbJumpTime == 0.0 && now - brain.climbStart > BOT_CLIMB_APPROACH_TIME )
		if ( onTop || noProgress || now > brain.climbUntil )
		{
			local wasLedge = brain.climbIsLedge
			brain.climbIsLedge = false
			brain.climbUntil = 0.0
			brain.climbAirTarget = null
			brain.climbLookAt = null
			brain.nextRepathTime = 0.0
			if ( wasLedge )
			{
				// A ledge on the way: no fuss either way, just don't try that one again.
				if ( !onTop )
					MarkBadClimbSpot( brain.climbWall )
				brain.nextLedgeCheck = now + ( onTop ? BOT_LEDGE_CHECK_INTERVAL : 1.0 )
				return 0
			}
			if ( onTop )
			{
				printt( "BotAI:", bot.GetPlayerName(), "climbed onto a roof", brain.climbAlong != null ? "(wallrun)" : "(jump)" )
				// Roof lovers stay up a while: across the roofs (see GetRoofRunDir), not straight back down.
				if ( brain.evac == null && brain.roofLove >= 0.5 )
					brain.roofRunUntil = now + RandomFloat( BOT_ROOF_RUN_MIN, BOT_ROOF_RUN_MAX ) * brain.roofLove
			}
			else if ( brain.climbAlong != null && brain.climbAltAlong != null && brain.climbTries < 1 )
			{
				// A wallrun climb that didn't work one way: run up the face the other way first.
				brain.climbAlong = brain.climbAltAlong
				brain.climbAltAlong = null
				brain.climbTries++
				brain.climbStart = now
				brain.climbStartZ = origin.z
				brain.climbJumpTime = 0.0
				brain.climbKicked = false
				brain.climbRecatch = false
				brain.climbRecatchLeft = BOT_CLIMB_RECATCH_MAX
				brain.climbWallrunStart = 0.0
				brain.climbUntil = now + BOT_CLIMB_TIMEOUT
				printt( "BotAI:", bot.GetPlayerName(), "retrying the climb from the other side" )
				return 0
			}
			else if ( IsClimbingToRoofSpot( bot, brain ) && !brain.roofClimbRetried )
			{
				// At a roof spot's foot (see GetRoofSpotStage): one more go before the spot is given
				// up, and the wall isn't marked bad yet. A jump climb that failed comes back as a
				// wallrun up the face (FindClimbableRoof's preferWallrun), which reaches higher.
				brain.roofClimbRetried = true
				brain.climbForceWallrun = brain.climbAlong == null
				brain.nextClimbCheck = now + 0.5
				printt( "BotAI:", bot.GetPlayerName(), "climb to a roof spot failed, trying once more", brain.climbForceWallrun ? "(wallrun)" : "" )
				return 0
			}
			else
			{
				MarkBadClimbSpot( brain.climbWall )
				printt( "BotAI:", bot.GetPlayerName(), "couldn't climb, marking the spot" )
				// The retry at a roof spot's foot failed too: give the spot up now (GetRoofSpotStage),
				// not after standing at the wall for the rest of the stage time.
				if ( IsClimbingToRoofSpot( bot, brain ) )
					brain.roofStageUntil = now
				// Can't get up the outside: go in and take the stairs.
				TryGoUpstairs( bot, brain, brain.climbWall )
			}
			brain.nextClimbCheck = now + BOT_CLIMB_RETRY
			return 0
		}

		local chest = origin + Vector( 0, 0, 40 )
		local vel = bot.GetVelocity()
		// (Only the airborne phases below steer for the edge and look at it; on foot and on the wall
		// we move by climbMoveDir and look along it.)
		brain.climbAirTarget = null
		brain.climbLookAt = null

		// Wallrun climb, on a wall (checked first: IsOnGround can be true up there too).
		if ( brain.climbAlong != null && wallRunning )
		{
			brain.usedDoubleJump = false	// touching the wall gives the double jump back
			// Just kicked off: still leaving the wall, another press now would be a second wall jump.
			if ( brain.climbKicked && now - brain.climbKickTime < 0.2 )
				return 0
			// Caught a wall again after a kick (the facing one in an alley, or back on ours): a new run.
			if ( brain.climbKicked )
			{
				if ( brain.climbRecatch )
					printt( "BotAI:", bot.GetPlayerName(), "climb: back on the wall,", ( brain.climbTopZ - origin.z ).tointeger(), "below the edge" )
				// (Back on our wall, higher: real progress, time for the next kick.)
				if ( brain.climbRecatch )
					brain.climbUntil = max( brain.climbUntil, now + 1.5 )
				brain.climbKicked = false
				brain.climbRecatch = false
				brain.climbWallrunStart = 0.0
			}
			// Which wall: ours (the roof's face, into climbDir) or the facing one across the alley.
			local onFacing = FindRunWallNormal( bot, [ brain.climbDir ] ) == null && FindRunWallNormal( bot, [ brain.climbDir * -1.0 ] ) != null
			if ( brain.climbWallrunStart == 0.0 )
			{
				brain.climbWallrunStart = now
				brain.climbToFacing = false
				// Every facing-wall touch is real progress up the alley: time for the way back over.
				if ( onFacing )
					brain.climbUntil = max( brain.climbUntil, now + 1.5 )
			}
			local ride = now - brain.climbWallrunStart
			local peak = ( ride > BOT_CLIMB_WALLRUN_MIN_TIME && vel.z < 40.0 ) || ride > BOT_CLIMB_WALLRUN_TIME

			if ( onFacing )
			{
				// Across the alley: run along it leaning into it, then kick straight back over to
				// our wall, a bit higher up (the touch there gives the double jump back again).
				brain.climbMoveDir = Normalize2D( brain.climbAlong - brain.climbDir * 0.5 )
				if ( !peak )
					return 0
				brain.climbKicked = true
				brain.climbKickTime = now
				brain.climbMoveDir = Normalize2D( brain.climbDir + brain.climbAlong * 0.4 )
				return BOT_IN_JUMP
			}

			// On our wall: keep running along the face, leaning into it.
			brain.climbMoveDir = brain.climbAlong + brain.climbDir * 0.5
			if ( !peak )
				return 0
			// Peak of the run (stopped rising after a moment on the wall, or ridden long enough).
			// Too far below the edge for a kick and a double jump, and a wall facing ours close
			// behind: kick over to that one first (no double jump on the way, its touch gives it back
			// anyway), up it and back. Otherwise kick off up and towards the roof.
			brain.climbKicked = true
			brain.climbKickTime = now
			local need = brain.climbTopZ - origin.z
			if ( need > BOT_CLIMB_KICK_REACH && brain.climbChainLeft > 0 && HasFacingWallBehind( bot, origin, brain.climbDir, 160.0 ) )
			{
				brain.climbChainLeft--
				brain.climbToFacing = true
				brain.climbMoveDir = Normalize2D( brain.climbDir * -0.8 + brain.climbAlong * 0.6 )
				printt( "BotAI:", bot.GetPlayerName(), "climb: kicking over to the facing wall,", need.tointeger(), "still to go" )
				return BOT_IN_JUMP
			}
			// Still too far below the edge for a kick and a double jump to reach it: the double jump
			// goes back in onto this same wall, higher up, instead of being spent short of the edge.
			// The touch is a new wallrun, which gives the double jump back for the next kick.
			brain.climbRecatch = need > BOT_CLIMB_KICK_REACH && brain.climbRecatchLeft > 0
			if ( brain.climbRecatch )
			{
				brain.climbRecatchLeft--
				printt( "BotAI:", bot.GetPlayerName(), "climb: kick + double jump back onto the wall,", need.tointeger(), "still to go" )
			}
			brain.climbMoveDir = Normalize2D( brain.climbAlong * 0.4 + brain.climbDir )
			return BOT_IN_JUMP
		}

		if ( onFoot )
		{
			brain.usedDoubleJump = false
			brain.climbKicked = false
			brain.climbRecatch = false
			brain.climbToFacing = false
			brain.climbWallrunStart = 0.0
			local jump = false
			if ( brain.climbAlong != null )
			{
				// Wallrun climb: come in at the face at an angle and jump from the right distance
				// to land on it running. Too close to it for that: back off along it for a run-up.
				// (Once backing off, back off twice as far, so the run in has room to build up speed;
				// once running in, carry on to the jump: it comes before we're at the face.)
				local lateral = Dot2D( brain.climbWall - chest, brain.climbDir )
				local backingOff = Dot2D( brain.climbMoveDir, brain.climbDir ) < 0.0
				local runningIn = !backingOff && Dot2D( bot.GetVelocity(), brain.climbDir ) > 60.0
				local jumpDist = WallrunJumpDist( bot, brain.climbDir )
				if ( brain.climbJumpTime == 0.0 && !runningIn && lateral < ( backingOff ? BOT_CLIMB_RUNUP_MIN * 2.0 : BOT_CLIMB_RUNUP_MIN ) )
					brain.climbMoveDir = Normalize2D( brain.climbAlong - brain.climbDir * 0.7 )
				else
				{
					local angle = ( lateral > BOT_WR_FAR_LATERAL ? 40.0 : 30.0 ) * ( PI / 180.0 )
					brain.climbMoveDir = brain.climbAlong * cos( angle ) + brain.climbDir * sin( angle )
					jump = lateral <= jumpDist
				}
			}
			else
				jump = !HasClearLine( bot, chest, chest + brain.climbDir * 170.0 )
			if ( !jump )
				return 0
			// (Pressed a moment ago and still on the ground by the next think: the press hasn't lifted
			// us yet. Another one now would land just after takeoff as the double jump.)
			if ( now - brain.climbLastJump < 0.3 )
				return 0
			if ( brain.climbJumpTime == 0.0 )
			{
				brain.climbJumpTime = now
				brain.climbUntil = max( brain.climbUntil, now + BOT_CLIMB_TIMEOUT - 1.0 )
			}
			brain.climbLastJump = now
			return BOT_IN_JUMP
		}

		// Direct climb: in the air, steer for the edge (air control, corrected on the way: see
		// GetAirSteerInput) with the eyes on it for the automantle, and double jump near the top
		// of the first jump while the edge is still above our feet.
		if ( brain.climbAlong == null )
		{
			SetClimbAirAim( bot, brain )
			// Ended up on the wall instead (touched the face running): no press here, on a wall it'd
			// be a wall jump straight away from the roof. Ride it; the automantle or the timeout ends it.
			if ( bot.IsWallRunning() )
				return 0
			// (Only on top of our jump: stepping off a curb on the run in, the first tick in the air
			// already has vz <= 0.)
			if ( brain.climbLastJump > 0.0 && now - brain.climbLastJump > 0.2
				&& !brain.usedDoubleJump && vel.z < 120.0 && origin.z < brain.climbTopZ )
			{
				brain.usedDoubleJump = true
				return BOT_IN_JUMP
			}
			return 0
		}

		// Wallrun climb, in the air.
		if ( brain.climbKicked )
		{
			// Kicked over to the facing wall: fly straight at it (no steering for the edge, no double
			// jump: the touch over there gives it back). Not on it by now: missed it, go for the edge.
			if ( brain.climbToFacing )
			{
				if ( now - brain.climbKickTime < 0.6 )
					return 0
				brain.climbToFacing = false
			}
			// Kicked off with the edge still out of reach: the double jump straight back in at the
			// wall (and along it, so the touch is a run, not a stop) as soon as the kick has carried us
			// clear of it, looking along the face. No steering for the edge in between.
			if ( brain.climbRecatch )
			{
				brain.climbMoveDir = Normalize2D( brain.climbDir + brain.climbAlong * 0.6 )
				local lookDir = Normalize2D( brain.climbAlong + brain.climbDir * 0.5 )
				local look = origin + lookDir * 200.0
				brain.climbLookAt = Vector( look.x, look.y, origin.z + 120.0 )
				if ( !brain.usedDoubleJump && now - brain.climbKickTime > BOT_CLIMB_RECATCH_DELAY )
				{
					brain.usedDoubleJump = true
					return BOT_IN_JUMP
				}
				// Never got back onto it: on for the edge with what's left.
				if ( now - brain.climbKickTime < BOT_CLIMB_RECATCH_TIME )
					return 0
				brain.climbRecatch = false
			}
			// Off our wall (the jump off it gave the double jump back): steer back in for the edge
			// and double jump at the top of the kick while the edge is still above our feet, so
			// the automantle catches it.
			brain.climbMoveDir = brain.climbDir
			SetClimbAirAim( bot, brain )
			if ( !brain.usedDoubleJump && vel.z < BOT_CLIMB_DOUBLE_VZ && origin.z < brain.climbTopZ )
			{
				brain.usedDoubleJump = true
				printt( "BotAI:", bot.GetPlayerName(), "climb: wall kick + double jump for the edge,", ( brain.climbTopZ - origin.z ).tointeger(), "above" )
				return BOT_IN_JUMP
			}
		}
		return 0
	}

	// Running along a wall with a ledge up beside it that the route / target is on (or that a planned
	// wallrun went up the wall for): kick off onto it.
	if ( bot.IsWallRunning() && now >= brain.nextWallLedgeCheck )
	{
		brain.nextWallLedgeCheck = now + BOT_LEDGE_WALLRUN_CHECK
		if ( ( WantsHigherGround( bot, brain ) || brain.wrReason == "up" ) && TryStartWallrunLedge( bot, brain ) )
			return 0
	}

	// A ledge right ahead and the way on (route, chased target) is up there: mantle onto it.
	if ( now >= brain.nextLedgeCheck && moveDir != null && forward > 0.5 && ( !brain.careful || brain.evacClimbAhead || brain.evacViaRoof ) && BotOnFoot( bot ) )
	{
		brain.nextLedgeCheck = now + BOT_LEDGE_CHECK_INTERVAL
		if ( WantsHigherGround( bot, brain ) && TryStartLedgeMantle( bot, brain, Normalize2D( moveDir ) ) )
			return 0
	}

	// On the way to an evac launch point (see UpdateEvacLaunch), or repositioning to a point up
	// high, every climb is taken, checked twice as often.
	local evacClimb = ( brain.evac != null && "climb" in brain.evac && brain.evac.climb ) || IsRepositioningUp( bot, brain )
		|| IsClimbingToRoofSpot( bot, brain ) || brain.evacClimbAhead
	// (Up on the roofs, more climbs only while staying up there, see roofRunUntil.)
	if ( now < brain.nextClimbCheck || moveDir == null || forward < 0.7 || ( brain.careful && !brain.evacClimbAhead && !brain.evacViaRoof ) || !BotOnFoot( bot )
		|| ( brain.offGraph && now >= brain.roofRunUntil ) )
		return 0
	brain.nextClimbCheck = now + ( evacClimb ? BOT_CLIMB_CHECK_INTERVAL * 0.5 : BOT_CLIMB_CHECK_INTERVAL )
	// On the evac run roofs are only climbed for a launch point (evac.climb), never for the view.
	if ( !evacClimb && brain.evac != null )
		return 0
	if ( !evacClimb && !WantsClimb( brain ) )
		return 0

	local length = max( Length2D( moveDir ), 1.0 )
	local ahead = Vector( moveDir.x / length, moveDir.y / length, 0 )
	local right = Vector( ahead.y, -ahead.x, 0 )
	// Only roofs that lie the way we're going (straight ahead or slightly off): a climb that
	// takes us sideways off the route is a detour that rarely pays off.
	local dirs = [ ahead, ( ahead * 0.92 + right * 0.38 ), ( ahead * 0.92 - right * 0.38 ) ]
	foreach ( dir in dirs )
	{
		// (A retry at a roof spot's foot after a failed jump climb runs up the wall instead.)
		local top = FindClimbableRoof( bot, dir, brain.climbForceWallrun && IsClimbingToRoofSpot( bot, brain ) )
		if ( top == null )
			continue
		brain.climbForceWallrun = false
		// Wallrun climbs work off the wall face itself (straight into it), not the probe direction.
		brain.climbDir = ( top.face != null && top.along != null ) ? top.face : dir
		brain.climbAlong = top.along
		brain.climbAltAlong = top.alt
		brain.climbTries = 0
		brain.climbJumpTime = 0.0
		// Wallrun climbs come in at an angle so we land on the wall running along it.
		brain.climbMoveDir = top.along != null ? brain.climbDir * 0.5 + top.along * 0.87 : dir
		brain.climbKicked = false
		brain.climbToFacing = false
		// Too high for one wall: kicks over to the facing wall and back are planned (an alley found
		// by FindClimbableRoof); otherwise one is still allowed if the run ends up short of the edge.
		brain.climbChainLeft = top.chain ? BOT_CLIMB_CHAIN_WALLS : 1
		brain.climbRecatchLeft = BOT_CLIMB_RECATCH_MAX
		brain.climbRecatch = false
		if ( top.chain )
			printt( "BotAI:", bot.GetPlayerName(), "climb: alley wall chain for a roof", ( top.z - origin.z ).tointeger(), "up" )
		brain.climbWallrunStart = 0.0
		brain.climbTopZ = top.z
		brain.climbWall = top.wall
		brain.climbStart = now
		brain.climbStartZ = origin.z
		brain.climbUntil = now + BOT_CLIMB_TIMEOUT
		brain.climbIsLedge = false
		return 0
	}

	// A wall ahead with no climbable roof on it: sometimes go in and up the stairs instead.
	if ( !evacClimb && RandomInt( 100 ) < BOT_STAIRS_CHANCE )
	{
		local chest = origin + Vector( 0, 0, 40 )
		local wall = TraceLine( chest, chest + ahead * BOT_CLIMB_WALL_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( wall.fraction < 1.0 )
			TryGoUpstairs( bot, brain, wall.endPos )
	}
	return 0
}

// In the air on a climb: steer for a point just past the edge in front of us (on the roof, so the
// steering doesn't stop short of it) and look up at the roof over the edge. The automantle only
// catches an edge we're facing and moving towards.
function SetClimbAirAim( bot, brain )
{
	local origin = bot.GetOrigin()
	// The face straight in front of us, wherever along it the wallrun took us.
	local toFace = max( Dot2D( brain.climbWall - origin, brain.climbDir ), 0.0 )
	local edge = origin + brain.climbDir * ( toFace + BOT_CLIMB_EDGE_INSET )
	brain.climbAirTarget = Vector( edge.x, edge.y, brain.climbTopZ )
	// (Further in and a bit above the roof: right at the lip would mean looking almost straight
	// up from close under it.)
	local look = origin + brain.climbDir * ( toFace + 120.0 )
	brain.climbLookAt = Vector( look.x, look.y, brain.climbTopZ + 32.0 )
}

// This tick's move input on a climb, { forward, side } relative to brain.yaw: in the air (see
// SetClimbAirAim) air control towards the edge, with this bot's airControl / airSteerError, so a
// jump can be corrected on the way; otherwise straight along climbMoveDir.
function GetClimbMoveInput( bot, brain )
{
	// (No brake: the edge target is past the wall, which stops us; see GetAirSteerInput.)
	if ( brain.climbAirTarget != null && !BotOnFoot( bot ) && !bot.IsWallRunning() )
		return GetAirSteerInput( bot, brain, brain.climbAirTarget, false )
	return MoveDirRelativeToView( brain.climbMoveDir, brain.yaw )
}

// Is the way on above us? The next waypoint of the route, a nearby goal up high (a reposition or
// flank point on a ledge, a roof), or the target we're chasing.
function WantsHigherGround( bot, brain )
{
	local origin = bot.GetOrigin()
	local z = origin.z
	if ( brain.pathIndex < brain.path.len() && brain.path[ brain.pathIndex ].z - z > BOT_LEDGE_UP_DIST )
		return true
	if ( brain.pathGoal != null && brain.pathGoal.z - z > BOT_LEDGE_UP_DIST && Length2D( brain.pathGoal - origin ) < BOT_LEDGE_GOAL_DIST )
		return true
	if ( IsRepositioningUp( bot, brain ) || IsClimbingToRoofSpot( bot, brain ) )
		return true
	return brain.target != null && IsValid( brain.target ) && brain.targetLastSeenPos != null
		&& brain.targetLastSeenPos.z - z > BOT_LEDGE_UP_DIST
}

// Repositioning (a new angle on a fight) to a point above us: every way up on the route is taken.
function IsRepositioningUp( bot, brain )
{
	// Running for the evac ship: any reposition left over from before doesn't count.
	if ( brain.evac != null )
		return false
	return Time() < brain.repositionUntil && brain.repositionPoint != null
		&& brain.repositionPoint.z - bot.GetOrigin().z > BOT_LEDGE_UP_DIST
}

// A ledge in direction dir we can get onto with a jump, a double jump and the mantle: a face close
// ahead, a walkable top with standing room within BOT_CLIMB_MAX_HEIGHT, and clear air above us on
// the way up. Starts it as a short direct climb (UpdateClimb runs it). True if started.
function TryStartLedgeMantle( bot, brain, dir )
{
	if ( dir == null || Length2D( dir ) < 0.5 || brain.climbUntil > 0.0 )
		return false
	local origin = bot.GetOrigin()
	local knee = origin + Vector( 0, 0, 20 )
	local face = TraceLine( knee, knee + dir * BOT_LEDGE_WALL_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( face.fraction >= 1.0 || face.startSolid )
		return false
	local faceDist = BOT_LEDGE_WALL_DIST * face.fraction
	local facePoint = knee + dir * faceDist
	if ( IsBadClimbSpot( facePoint ) )
		return false

	local probeHeight = BOT_CLIMB_MAX_HEIGHT + 72.0
	local right = Vector( dir.y, -dir.x, 0 )
	if ( !IsColumnClear( bot, origin + dir * max( faceDist - 24.0, 0.0 ), right, probeHeight ) )
		return false
	local top = FindRoofSurface( bot, origin + Vector( 0, 0, probeHeight ), dir, faceDist + 40.0, probeHeight )
	if ( top == null )
		return false
	local height = top.z - origin.z
	if ( height < BOT_LEDGE_MIN_HEIGHT || height > BOT_CLIMB_MAX_HEIGHT )
		return false
	if ( IsVoidAt( bot, top ) )
		return false

	StartLedgeClimb( bot, brain, dir, null, top.z, facePoint )
	return true
}

// Wallrunning: a top up beside the wall (the side the wall is on) within reach. Kick off the wall
// towards it next tick, then double jump and mantle (UpdateClimb's wallrun climb). True if started.
function TryStartWallrunLedge( bot, brain )
{
	if ( brain.climbUntil > 0.0 )
		return false
	local origin = bot.GetOrigin()
	local along = Normalize2D( bot.GetVelocity() )
	if ( Length2D( along ) < 0.5 )
		return false
	local right = Vector( along.y, -along.x, 0 )
	local chest = origin + Vector( 0, 0, 40 )
	foreach ( side in [ right, right * -1.0 ] )
	{
		local wall = TraceLine( chest, chest + side * 64.0, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( wall.fraction >= 1.0 )
			continue
		local probeHeight = BOT_LEDGE_WALLRUN_REACH + 72.0
		local top = FindRoofSurface( bot, origin + Vector( 0, 0, probeHeight ), side, 64.0 * wall.fraction + 48.0, probeHeight )
		if ( top == null || top.z - origin.z < BOT_LEDGE_MIN_HEIGHT || top.z - origin.z > BOT_LEDGE_WALLRUN_REACH || IsVoidAt( bot, top ) )
			continue
		StartLedgeClimb( bot, brain, side, along, top.z, chest + side * ( 64.0 * wall.fraction ) )
		// Already on the wall: kick off on the next tick.
		brain.climbWallrunStart = Time() - BOT_CLIMB_WALLRUN_TIME
		return true
	}
	return false
}

function StartLedgeClimb( bot, brain, dir, along, topZ, wallPoint )
{
	local now = Time()
	brain.climbDir = dir
	brain.climbAlong = along
	brain.climbMoveDir = along != null ? along + dir * 0.5 : dir
	brain.climbKicked = false
	brain.climbWallrunStart = 0.0
	brain.climbTopZ = topZ
	brain.climbWall = wallPoint
	brain.climbStart = now
	brain.climbStartZ = bot.GetOrigin().z
	brain.climbUntil = now + BOT_LEDGE_TIMEOUT
	brain.climbIsLedge = true
	brain.climbJumpTime = now	// (a ledge is right there: no run-up, the progress check runs from now)
	brain.climbAltAlong = null
	brain.climbToFacing = false
	brain.climbChainLeft = 0	// (a ledge is within one kick: no alley chain)
}

// Up through the building next to `near`: the best upper-floor / roof node around it (high above
// us, close to the wall) becomes the goal, and the node graph takes us there by the stairs inside.
// True if one was found.
function TryGoUpstairs( bot, brain, near )
{
	local now = Time()
	// (Never on the evac run: the ship is the only place to go.)
	if ( near == null || brain.upstairsGoal != null || now < brain.nextUpstairsTime || brain.evac != null )
		return false
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return false

	local origin = bot.GetOrigin()
	local best = null
	local bestScore = 0.0
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( near.x + dx * BOT_NAV_CELL, near.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				if ( pos.z - origin.z < BOT_STAIRS_MIN_RISE || nav.elevation[ index ] < BOT_VANTAGE_MIN_ELEVATION )
					continue
				local flat = Length2D( pos - near )
				if ( flat > BOT_STAIRS_SEARCH_RADIUS )
					continue
				local score = nav.elevation[ index ] * 0.5 - flat
				if ( ( best == null || score > bestScore ) && IsNodeReachable( nav, index ) )	// (no stairs up to the others)
				{
					best = pos
					bestScore = score
				}
			}
		}
	}
	brain.nextUpstairsTime = now + BOT_STAIRS_COOLDOWN
	if ( best == null )
		return false

	brain.upstairsGoal = best
	brain.upstairsUntil = now + BOT_STAIRS_TIMEOUT
	brain.nextRepathTime = 0.0
	printt( "BotAI:", bot.GetPlayerName(), "going inside to take the stairs up" )
	return true
}

// Upstairs, heading somewhere well below and far away: if there's an opening that way (a window,
// a balcony, a roof edge) with floor some way down beyond it, run and jump out of it rather than
// walk back down the stairs. Returns buttons to press; brain.windowExitUntil > now while it's on.
function UpdateWindowExit( bot, brain )
{
	local now = Time()
	local origin = bot.GetOrigin()
	if ( brain.windowExitUntil > 0.0 )
	{
		// Landed (or ran out of time): back to the route from down here.
		if ( now > brain.windowExitUntil || ( BotOnFoot( bot ) && now - brain.windowExitStart > 0.4 ) )
		{
			brain.windowExitUntil = 0.0
			brain.nextRepathTime = 0.0
			// Still on the same floor: the way out didn't take us (a frame, glass, bars). Nobody tries
			// that opening again, and this bot leaves windows alone for a while and takes the stairs.
			if ( origin.z > brain.windowStartZ - BOT_WINDOW_MIN_DROP * 0.5 )
			{
				MarkBadClimbSpot( brain.windowSpot )
				brain.nextWindowCheck = now + BOT_WINDOW_FAIL_COOLDOWN
				printt( "BotAI:", bot.GetPlayerName(), "couldn't get out that way, marking it" )
			}
		}
		return 0
	}

	if ( now < brain.nextWindowCheck || !BotOnFoot( bot ) || brain.pathGoal == null )
		return 0
	brain.nextWindowCheck = now + BOT_WINDOW_CHECK_INTERVAL
	local toGoal = brain.pathGoal - origin
	local flat = Length2D( toGoal )
	if ( flat < BOT_WINDOW_MIN_GOAL_DIST || toGoal.z > -BOT_WINDOW_MIN_GOAL_DROP )
		return 0

	local dir = Vector( toGoal.x / flat, toGoal.y / flat, 0 )
	local right = Vector( dir.y, -dir.x, 0 )
	foreach ( probeDir in [ dir, ( dir * 0.85 + right * 0.53 ), ( dir * 0.85 - right * 0.53 ) ] )
	{
		local d = Normalize2D( probeDir )
		local spot = origin + d * ( BOT_WINDOW_AHEAD * 0.5 )
		if ( IsBadClimbSpot( spot ) )
			continue
		// The whole body has to fit through, at the height of the jump over the sill, against
		// everything a player bumps into (glass, bars, window frames and props, not just brushes).
		local lift = origin + Vector( 0, 0, BOT_WINDOW_JUMP_LIFT )
		local body = TraceHull( lift, lift + d * BOT_WINDOW_AHEAD, bot.GetPlayerMins(), bot.GetPlayerMaxs(), bot, TRACE_MASK_PLAYERSOLID, TRACE_COLLISION_GROUP_PLAYER )
		if ( body.startSolid || body.fraction < 1.0 )
			continue
		local beyond = origin + d * BOT_WINDOW_AHEAD + Vector( 0, 0, 16 )
		local land = TraceLine( beyond, beyond - Vector( 0, 0, BOT_WINDOW_MAX_DROP ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( land.fraction >= 1.0 || land.startSolid || land.surfaceNormal.z < 0.7 )
			continue
		if ( origin.z - land.endPos.z < BOT_WINDOW_MIN_DROP )
			continue

		brain.windowExitDir = d
		brain.windowStartZ = origin.z
		brain.windowSpot = spot
		brain.windowExitStart = now
		brain.windowExitUntil = now + BOT_WINDOW_EXIT_TIME
		printt( "BotAI:", bot.GetPlayerName(), "jumping out", origin.z - land.endPos.z, "units down" )
		return BOT_IN_JUMP
	}
	return 0
}

// Take this climb chance? Always for high-style bots, otherwise more often the more the bot
// likes rooftops.
function WantsClimb( brain )
{
	// Utility routes: on the way to a high route's climb, every climb is taken; just back from a
	// failed one, none (the route said ground).
	if ( BOT_UTILITY_ROUTES )
	{
		if ( brain.routeKind == "high" && brain.routeStage == "foot" && Time() - brain.routeLastUsed <= BOT_ROUTE_STALE_TIME )
			return true
		if ( brain.routeKind == "ground" && Time() < brain.routeFallbackUntil )
			return false
	}
	if ( brain.routeStyle == "high" )
		return true
	return RandomInt( 100 ) < BOT_CLIMB_CHANCE_OTHERS + brain.roofLove * BOT_CLIMB_CHANCE_ROOF_LOVE
}

function HasClearLine( bot, from, to )
{
	return TraceLine( from, to, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction >= 1.0
}

// Doorway centering: one ray along each side of the body towards the waypoint. If only one
// side would scrape something (a door frame, a corner), steer away from that side. World-space
// push, or null.
function GetWhiskerNudge( bot, moveDir )
{
	local length = Length2D( moveDir )
	if ( length < 1.0 )
		return null
	local dir = Vector( moveDir.x / length, moveDir.y / length, 0 )
	local right = Vector( dir.y, -dir.x, 0 )
	local start = bot.GetOrigin() + Vector( 0, 0, 36 )
	local reach = dir * min( length, BOT_WHISKER_LENGTH )
	local rightBlocked = !HasClearLine( bot, start + right * BOT_WHISKER_OFFSET, start + right * BOT_WHISKER_OFFSET + reach )
	local leftBlocked = !HasClearLine( bot, start - right * BOT_WHISKER_OFFSET, start - right * BOT_WHISKER_OFFSET + reach )
	if ( rightBlocked == leftBlocked )
		return null
	return right * ( rightBlocked ? -BOT_WHISKER_STRENGTH : BOT_WHISKER_STRENGTH )
}

// Gap ahead (roof edge, ledge over a drop) while running: true if there's no floor within
// BOT_GAP_DROP `ahead` units on in the direction of travel.
function IsGapAhead( bot, dir, ahead = BOT_GAP_CHECK_AHEAD )
{
	local length = Length2D( dir )
	if ( length < 1.0 )
		return false
	local start = bot.GetOrigin() + Vector( dir.x / length, dir.y / length, 0 ) * ahead + Vector( 0, 0, 16 )
	if ( TraceLine( start, start - Vector( 0, 0, BOT_GAP_DROP + 16.0 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0 )
		return false
	return !IsGroundRisingTo( bot, start, 0.0 )		// (a steep slope up, not a gap)
}

// Height of the local ground around pos: the lowest graph node in the cells around it, or null
// with no nodes around.
function GetLocalGroundZ( pos )
{
	local nav = GetNavCache()
	local ground = null
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( pos.x + dx * BOT_NAV_CELL, pos.y + dy * BOT_NAV_CELL )
			if ( key in nav.cellMinZ && ( ground == null || nav.cellMinZ[ key ] < ground ) )
				ground = nav.cellMinZ[ key ]
		}
	}
	return ground
}

// Somewhere to land across a gap in flat direction dir: probed down at steps out to
// BOT_ROOF_HOP_MAX, the first floor found must be a roof (well above the local ground, not the
// street), not too high or too far for its height, with floor beyond the edge, standing room and
// nothing in the way at jump height. { pos, dist } or null.
function FindRoofLanding( bot, origin, dir )
{
	local nav = GetNavCache()
	local top = origin.z + BOT_ROOF_HOP_MAX_RISE + 48.0
	local bottom = origin.z - BOT_ROOF_HOP_MAX_DROP
	for ( local d = BOT_ROOF_HOP_MIN; d <= BOT_ROOF_HOP_MAX; d += BOT_ROOF_HOP_STEP )
	{
		local p = origin + dir * d
		local probe = Vector( p.x, p.y, top )
		local down = TraceLine( probe, Vector( p.x, p.y, bottom ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( down.startSolid )
			return null		// a wall higher than we can reach
		if ( down.fraction >= 1.0 || down.surfaceNormal.z < 0.7 )
			continue
		local land = down.endPos
		local rise = land.z - origin.z
		// The first floor across decides: too high, or too far for how high it is (a real jump comes
		// down onto a higher roof sooner, so it reaches less far across).
		if ( rise > BOT_ROOF_HOP_MAX_RISE || d > BOT_ROOF_HOP_MAX - max( rise, 0.0 ) * BOT_ROOF_HOP_RISE_COST )
			return null
		local ground = GetLocalGroundZ( land )
		if ( ground != null && land.z - ground < BOT_ROOF_MIN_ELEVATION * 0.5 )
			continue	// the street (or a low ledge): no use jumping down there
		if ( land.z < nav.minZ - BOT_VOID_MARGIN )
			return null
		// Floor on past the edge we'd land on, and standing room.
		local inner = land + dir * 48.0 + Vector( 0, 0, 32 )
		if ( TraceLine( inner, inner - Vector( 0, 0, 96 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction >= 1.0 )
			continue
		if ( !HasClearLine( bot, land + Vector( 0, 0, 8 ), land + Vector( 0, 0, 80 ) ) )
			continue
		// Nothing in the way at the height of the jump (the arc goes up first, then down onto it).
		local jumpZ = max( land.z, origin.z ) + 72.0
		if ( !HasClearLine( bot, Vector( origin.x, origin.y, jumpZ ), Vector( land.x, land.y, jumpZ ) ) )
			return null
		return { pos = land + dir * 32.0, dist = d }
	}
	return null
}

// Up off the graph, running straight at the goal across the roofs (see GetPathDirection): the
// direction to run in. A roof edge in the way is jumped only with a landing found on the other side
// (straight on or a bit off to the side), and a hop is only worth it if it gets us closer to the
// goal (RoofHopButtons does the jumping). No landing: roof lovers that just climbed up (roofRunUntil)
// run along the edge for a while; otherwise straight on (off the edge, the old way).
function GetRoofRunDir( bot, brain, goal )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local toGoal = goal - origin
	local hop = brain.roofHop
	if ( hop != null )
	{
		if ( now > hop.until )
		{
			// Never got to the jump from here: not this edge again for a while.
			if ( !hop.jumped )
				MarkBadHopSpot( origin )
			brain.roofHop = null
		}
		else
			return hop.land - origin	// sprinting straight at the edge (no backing off for a run-up: that cost the sprint)
	}

	if ( now < brain.nextRoofCheck )
		return brain.roofRunDir != null ? brain.roofRunDir : toGoal
	brain.nextRoofCheck = now + BOT_ROOF_CHECK_INTERVAL
	brain.roofRunDir = toGoal
	local d = Normalize2D( toGoal )
	if ( IsBadHopSpot( origin ) )
		return toGoal

	// Edges straight on and off to the side alike (an edge at an angle to the goal is jumped too).
	local baseYaw = atan2( d.y, d.x )
	local anyEdge = false	// (straight on: only then is running along the edge instead worth it)
	foreach ( offset in [ 0.0, 25.0, -25.0, 50.0, -50.0 ] )
	{
		local yaw = baseYaw + offset * ( PI / 180.0 )
		local dir = Vector( cos( yaw ), sin( yaw ), 0 )
		if ( !IsRoofEdgeNear( bot, origin, dir ) )
			continue
		if ( offset == 0.0 )
			anyEdge = true
		local land = FindRoofLanding( bot, origin, dir )
		if ( land == null )
			continue
		if ( Length2D( toGoal ) - Length2D( goal - land.pos ) < BOT_ROOF_HOP_MIN_PROGRESS )
			continue
		printt( "BotAI:", bot.GetPlayerName(), "jumping across to the next roof,", land.dist.tointeger(), "out" )
		brain.roofHop = { dir = dir, land = land.pos, until = now + BOT_ROOF_HOP_TIMEOUT, startTime = now,
			jumped = false, jumpTime = 0.0, takeoff = null,			// (set by TakeOffRoofHop)
			wallSince = 0.0, kicks = 0, kickAt = -999.0,			// wallruns on the way (see RoofHopButtons)
			airInput = null, airInputAt = -1.0 }					// air control steering this tick (see GetPathDirection)
		if ( BOT_UTILITY_ROUTES )
			brain.routeNoHopSince = 0.0
		return land.pos - origin
	}
	if ( !anyEdge )
	{
		if ( BOT_UTILITY_ROUTES )
			brain.routeNoHopSince = 0.0
		return toGoal
	}

	// High route across the roofs (see GetRouteGoal): an edge with no roof to hop to for a while
	// means the roofs ran out this way. Drop down (no run along the edge) and take the ground route
	// to the same goal.
	if ( BOT_UTILITY_ROUTES && brain.routeKind == "high" && brain.routeStage == "roofs" )
	{
		if ( brain.routeNoHopSince == 0.0 )
			brain.routeNoHopSince = now
		else if ( now - brain.routeNoHopSince > BOT_ROUTE_EDGE_SEARCH_TIME )
		{
			RouteFallbackToGround( bot, brain, "no roof to hop to", false )
			brain.roofRunUntil = 0.0
		}
	}

	// Nowhere to land: roof lovers stay up a while longer, running along the edge (our strafe side first).
	if ( now < brain.roofRunUntil && brain.evac == null )
	{
		foreach ( side in [ brain.strafeDir, -brain.strafeDir ] )
		{
			local yaw = baseYaw + side * 0.5 * PI
			local dir = Vector( cos( yaw ), sin( yaw ), 0 )
			if ( !IsGapAhead( bot, dir, 160.0 ) )
			{
				brain.roofRunDir = dir * 200.0
				return brain.roofRunDir
			}
		}
	}
	brain.roofRunUntil = 0.0
	return toGoal
}

// A roof hop (see GetRoofRunDir), from UpdateParkour: the jump a player makes, nothing pushes the
// bot. Sprinting at the edge, jump once it's close (or right at a lip in front of it, so the lip
// doesn't stop the run, or once stopped against one). In the air the move input steers for the
// landing (air control, see GetPathDirection), and the double jump goes in near the top of the arc
// while the landing is still ahead or above. A wall touched on the way is a wallrun, which gives the
// double jump back: kick off it (the steering turns the kick towards the landing) and double jump
// again. Down on a floor again: landed, or a miss that keeps bots off this takeoff for a while.
function RoofHopButtons( bot, brain )
{
	local hop = brain.roofHop
	local now = Time()
	local origin = bot.GetOrigin()
	if ( BotOnFoot( bot ) )
	{
		if ( hop.jumped )
		{
			if ( now - hop.jumpTime >= BOT_ROOF_HOP_MIN_AIR )
				EndRoofHop( bot, brain, origin )
			return 0	// (or still taking off: the jump hasn't lifted us yet)
		}
		local lip = IsObstacleAhead( bot, hop.dir ) && IsRoofEdgeNear( bot, origin, hop.dir )
		local blocked = now - hop.startTime > BOT_ROOF_HOP_BLOCKED_TIME && Length2D( bot.GetVelocity() ) < 60.0
		if ( !lip && !blocked && !IsRoofEdgeNear( bot, origin, hop.dir, BOT_ROOF_HOP_LAUNCH_DIST ) )
			return 0
		TakeOffRoofHop( brain, origin, false )
		return BOT_IN_JUMP
	}

	local wallRunning = bot.IsWallRunning()
	if ( !hop.jumped )
	{
		// Off the edge before the jump (ran off it, or onto a wall beside it): the jump from here
		// instead. In the air that's the double jump; on a wall it's a kick, the double jump stays.
		TakeOffRoofHop( brain, origin, !wallRunning )
		return BOT_IN_JUMP
	}

	if ( wallRunning )
	{
		// Touching the wall gives the double jump back. Kick off once the wallrun has caught (a
		// press on the first touch can be lost), a couple of times at most.
		brain.usedDoubleJump = false
		if ( hop.wallSince == 0.0 )
			hop.wallSince = now
		// (Not again right after a kick: IsWallRunning lags a think or two leaving the wall, and a
		// second press then was a second wall jump.)
		else if ( now - hop.wallSince >= BOT_ROOF_HOP_WALL_KICK && hop.kicks < BOT_ROOF_HOP_MAX_KICKS && now - hop.kickAt > 0.5 )
		{
			hop.wallSince = 0.0
			hop.kickAt = now
			hop.kicks++
			printt( "BotAI:", bot.GetPlayerName(), "kicked off a wall mid roof hop, double jump back" )
			return BOT_IN_JUMP
		}
		return 0
	}
	hop.wallSince = 0.0

	// Double jump near the top of the arc (the second rise replaces what's left of the first), while
	// the landing is still ahead of us or above our feet; past it and below, falling onto it is enough.
	if ( !brain.usedDoubleJump && bot.GetVelocity().z < BOT_ROOF_HOP_DOUBLE_VZ && now - hop.jumpTime > 0.15 )
	{
		local toLand = hop.land - origin
		if ( Dot2D( toLand, hop.dir ) > 32.0 || toLand.z > -16.0 )
		{
			brain.usedDoubleJump = true
			return BOT_IN_JUMP
		}
	}
	return 0
}

// The jump off the edge (RoofHopButtons, or AvoidVoid at the edge of a pit): the hop is in the air
// from now on, the double jump still to come unless this press is it (`doubleUsed`).
function TakeOffRoofHop( brain, origin, doubleUsed )
{
	local hop = brain.roofHop
	hop.jumped = true
	hop.jumpTime = Time()
	hop.takeoff = origin
	hop.until = hop.jumpTime + BOT_ROOF_HOP_FLIGHT_MAX
	brain.usedDoubleJump = doubleUsed
	brain.planGapDouble = false		// (the ordinary gap leap's double jump isn't ours)
}

// Down on a floor after the hop: made it if that's the landing's roof, near where we aimed; a miss
// (the street, short of the far lip) keeps bots off this takeoff for a while.
function EndRoofHop( bot, brain, origin )
{
	local hop = brain.roofHop
	brain.roofHop = null
	brain.nextRepathTime = 0.0
	brain.usedDoubleJump = false
	if ( origin.z > hop.land.z - 48.0 && Length2D( hop.land - origin ) < BOT_ROOF_HOP_LANDED_DIST )
		return
	printt( "BotAI:", bot.GetPlayerName(), "missed the roof hop" )
	MarkBadHopSpot( hop.takeoff )
}

// A roof edge (a drop of more than BOT_GAP_DROP) in flat direction dir, looked for at a few
// distances out to `reach` and probed from BOT_ROOF_EDGE_PROBE_UP so a low lip along the edge
// doesn't hide it (IsGapAhead's probe started inside the lip and never saw the drop).
function IsRoofEdgeNear( bot, origin, dir, reach = 146.0 )	// (default: a bit past BOT_ROOF_EDGE_AHEAD)
{
	foreach ( frac in [ 0.33, 0.66, 1.0 ] )
	{
		local start = origin + dir * ( reach * frac ) + Vector( 0, 0, BOT_ROOF_EDGE_PROBE_UP )
		local down = TraceLine( start, start - Vector( 0, 0, BOT_GAP_DROP + BOT_ROOF_EDGE_PROBE_UP ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( down.startSolid )
			return false	// a wall that way, not an edge
		if ( down.fraction >= 1.0 )
			return true
	}
	return false
}

function StartVantageHold( brain )
{
	brain.holdUntil = Time() + RandomFloat( BOT_VANTAGE_HOLD_MIN, BOT_VANTAGE_HOLD_MAX ) * brain.lethality.pilot.roofHoldTimeScale
	brain.holdRoam = false		// a lead-based hold: ends when the lead does
	brain.nextHoldLook = 0.0
	printt( "BotAI: holding a high point" )
}


function GetRandomRoamPoint( bot )
{
	local yaw = RandomFloat( -PI, PI )
	return bot.GetOrigin() + Vector( cos( yaw ) * BOT_NO_NAV_ROAM_DIST, sin( yaw ) * BOT_NO_NAV_ROAM_DIST, 0 )
}

// Roam the whole map with no lead on anyone: prefer far nodes we haven't been to lately and
// that no teammate is already heading for, so the team sweeps the map and runs into enemies.
// Elevated spots score higher for every bot, by its roofLove (fully for high-style bots), with a
// flat bonus for real vantage heights; indoor-style bots like covered ones. Records the chosen
// goal's height in brain.patrolElevation (see the roof hold in ChooseGoal).
function ChooseExploreGoal( bot, brain )
{
	// Pilots: often a roof (no nodes up there, see PickRoofSpot), by taste; up on the roofs
	// already, mostly the next roof over.
	// (Utility routes: no roll, the route to the goal decides on the roofs, see GetRouteGoal.)
	brain.roofGoal = null
	if ( !BOT_UTILITY_ROUTES && !bot.IsTitan() && brain.evac == null && file.roofSpots.len() > 0 )
	{
		local chance = brain.routeStyle == "high" ? 1.0 : max( brain.roofLove, 0.35 )
		if ( IsBotUpHigh( bot, brain ) )
			chance = max( chance, 0.8 )
		if ( RandomFloat( 0.0, 1.0 ) < chance * BOT_ROOF_SPOT_CHANCE * brain.lethality.pilot.roofSpotChanceScale )
		{
			local spot = PickRoofSpot( bot, brain, "roam" )
			if ( spot != null )
			{
				brain.roofGoal = spot
				brain.patrolElevation = spot.height
				return spot.pos
			}
		}
	}

	local nav = GetNavCache()
	local nodeCount = nav.positions.len()
	local origin = bot.GetOrigin()
	local mates = GetTeammateBrains( bot )
	local best = null
	local bestScore = -1.0e9	// scores only go negative with a center bias (low lethality)
	local bestElevation = 0.0
	local heightWeight = brain.routeStyle == "high" ? 1.0 : brain.roofLove
	local centerBias = bot.IsTitan() ? 0.0 : brain.lethality.pilot.centerBias
	local sniper = !bot.IsTitan() && IsBotSniperWeapon( GetBotPilotPrimaryWeapon( bot ) )
	local candidates = BOT_EXPLORE_CANDIDATES + ( brain.roofLove >= 0.5 ? BOT_ROOF_EXTRA_CANDIDATES : 0 )
	for ( local i = 0; i < candidates; i++ )
	{
		local index = RandomInt( nodeCount )
		local pos = nav.positions[ index ]
		local score = min( Distance( origin, pos ), BOT_EXPLORE_FAR_DIST )
		if ( WasVisited( brain, pos ) )
			score *= 0.2
		foreach ( mate in mates )
		{
			if ( mate.brain.patrolGoal != null && Distance( mate.brain.patrolGoal, pos ) < BOT_EXPLORE_MATE_DIST )
				score *= 0.4
		}
		local elevation = nav.elevation[ index ]
		score += min( elevation, BOT_HIGH_ELEVATION_MAX ) * BOT_HIGH_ELEVATION_BONUS * heightWeight
		if ( elevation >= BOT_VANTAGE_MIN_ELEVATION )
			score += BOT_ROOF_GOAL_BONUS * brain.roofLove
		// Snipers: high spots, and the ones bots have been killing from. In the versus modes everyone
		// keeps off the places where bots keep dying.
		if ( sniper && elevation >= BOT_VANTAGE_MIN_ELEVATION )
			score += BOT_SNIPE_PERCH_BONUS
		if ( sniper || file.retreatOdds > 0.0 )
			score -= GetSpotRisk( pos ) * BOT_SPOT_RISK_WEIGHT
		// Pilots: up where a wallrun (or a wallrun climb) gets us, worth going for, by taste.
		if ( !bot.IsTitan() && elevation >= BOT_CLIMB_MIN_HEIGHT && elevation <= BOT_CLIMB_WALLRUN_MAX_HEIGHT )
			score += BOT_WR_REACH_BONUS * brain.wallLove * WallrunStyleFactor( brain )
		if ( brain.routeStyle == "indoor" && i < 3 && IsNodeIndoor( nav, index ) )
			score += BOT_INDOOR_ROUTE_BONUS
		// Low lethality: stay around the middle of the map.
		if ( centerBias > 0.0 )
			score -= min( Distance2D( pos, Vector( nav.centerX, nav.centerY, pos.z ) ), BOT_EXPLORE_FAR_DIST ) * centerBias
		score += RandomFloat( 0.0, 800.0 )

		if ( score > bestScore )
		{
			// Only places a pilot can walk to (the roofs without a way up are for the climbs, see
			// PickRouteEntry).
			if ( !bot.IsTitan() && !IsNodeReachable( nav, index ) )
				continue
			best = pos
			bestScore = score
			bestElevation = elevation
		}
	}
	// (None of them could be reached: any other place that can.)
	for ( local i = 0; best == null && i < 20; i++ )
	{
		local index = RandomInt( nodeCount )
		if ( i < 19 && !IsNodeReachable( nav, index ) )
			continue
		best = nav.positions[ index ]
		bestElevation = nav.elevation[ index ]
	}
	brain.patrolElevation = bestElevation
	return best
}

//---------------------------------------------------------
// Roof spots
//---------------------------------------------------------
// Most roofs have no nodes of their own, so no roaming or flank goal ever lands on one. Here the
// roofs next to the graph are found from street-level nodes: a wall close by with a walkable roof
// behind it, low enough to climb (see FindClimbableRoof), with open sky above. Each spot keeps the
// node it was found from (its foot): a bot goes there first, then climbs straight at the roof.
function RoofSpotScanStep()
{
	local now = Time()
	if ( now < file.roofScanNext )
		return
	file.roofScanNext = now + BOT_ROOF_SCAN_INTERVAL
	if ( NavGetNodeCount() == 0 )
		return
	local nav = GetNavCache()
	local count = nav.positions.len()
	if ( file.roofScanIndex >= count || file.roofSpots.len() >= BOT_ROOF_SPOT_MAX )
		return
	local scanned = 0
	while ( scanned < BOT_ROOF_SCAN_NODES && file.roofScanIndex < count )
	{
		local index = file.roofScanIndex
		file.roofScanIndex++
		if ( nav.elevation[ index ] > BOT_ROOF_SCAN_MAX_ELEV )
			continue
		scanned++
		ScanRoofsAroundNode( nav.positions[ index ], index )
	}
	if ( file.roofScanIndex >= count )
		printt( "BotAI: roof scan done,", file.roofSpots.len(), "roof spots" )
}

function ScanRoofsAroundNode( base, index )
{
	// (Only roofs a real climb gets up to: a wallrun up the face, a kick and a double jump. The
	// alley chain isn't counted: whether there's a facing wall depends on where we climb from.)
	local probeHeight = BOT_CLIMB_REACH + 72.0
	local chest = base + Vector( 0, 0, 40 )
	local above = base + Vector( 0, 0, probeHeight )
	// A ceiling over the node (indoors): nothing to climb from here.
	if ( TraceLine( chest, above, null, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0 )
		return
	// Four directions, turned a little from node to node so walls at any angle get found.
	local yaw0 = ( index % 4 ) * ( PI / 8.0 )
	for ( local k = 0; k < 4; k++ )
	{
		local yaw = yaw0 + k * ( PI * 0.5 )
		local dir = Vector( cos( yaw ), sin( yaw ), 0 )
		local wall = TraceLine( chest, chest + dir * BOT_CLIMB_WALL_DIST, null, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( wall.fraction >= 1.0 || wall.startSolid || fabs( wall.surfaceNormal.z ) > 0.3 )
			continue
		local wallDist = BOT_CLIMB_WALL_DIST * wall.fraction
		local nearTop = FindRoofSurface( null, above, dir, wallDist + 56.0, probeHeight )
		if ( nearTop == null )
			continue
		local height = nearTop.z - base.z
		if ( height < BOT_CLIMB_MIN_HEIGHT || height > BOT_CLIMB_REACH )
			continue
		// A real roof that goes on at the same height, out in the open (not a balcony or a ledge).
		local farTop = FindRoofSurface( null, above, dir, wallDist + BOT_ROOF_SPOT_INSET, probeHeight )
		if ( farTop == null || fabs( farTop.z - nearTop.z ) > 32.0 || IsUnderRoof( farTop ) )
			continue
		if ( IsRoofSpotNear( farTop, BOT_ROOF_SPOT_MIN_GAP ) )
			continue
		AddRoofSpot( { pos = farTop, base = base, dir = dir, height = height, badUntil = 0.0 } )
		if ( file.roofSpots.len() >= BOT_ROOF_SPOT_MAX )
			return
	}
}

function AddRoofSpot( spot )
{
	local key = NavCellKey( spot.pos.x, spot.pos.y )
	if ( !( key in file.roofSpotCells ) )
		file.roofSpotCells[ key ] <- []
	file.roofSpotCells[ key ].append( file.roofSpots.len() )
	file.roofSpots.append( spot )
}

// Roof spots within radius (2D) of pos, from the grid cells around it.
function GetRoofSpotsNear( pos, radius )
{
	local result = []
	local cells = floor( radius / BOT_NAV_CELL ).tointeger() + 1
	for ( local dx = -cells; dx <= cells; dx++ )
	{
		for ( local dy = -cells; dy <= cells; dy++ )
		{
			local key = NavCellKey( pos.x + dx * BOT_NAV_CELL, pos.y + dy * BOT_NAV_CELL )
			if ( !( key in file.roofSpotCells ) )
				continue
			foreach ( i in file.roofSpotCells[ key ] )
			{
				if ( Distance2D( pos, file.roofSpots[ i ].pos ) < radius )
					result.append( file.roofSpots[ i ] )
			}
		}
	}
	return result
}

function IsRoofSpotNear( pos, radius )
{
	foreach ( spot in GetRoofSpotsNear( pos, radius ) )
	{
		if ( fabs( spot.pos.z - pos.z ) < 96.0 )
			return true
	}
	return false
}

// Up on the roofs (or anything well above the local street level) right now.
// (A roof run left over after dropping back to the street is over: it kept counting the bot as up
// high down there for the rest of it.)
function IsBotUpHigh( bot, brain )
{
	if ( brain.offGraph )
		return true
	local origin = bot.GetOrigin()
	local ground = GetLocalGroundZ( origin )
	if ( Time() < brain.roofRunUntil )
	{
		if ( ground == null || origin.z - ground > 48.0 || !BotOnFoot( bot ) )
			return true
		brain.roofRunUntil = 0.0
	}
	return ground != null && origin.z - ground > BOT_VANTAGE_MIN_ELEVATION
}

// A roof spot to go for. "roam": far ones we haven't been to (already up there: the next roof
// over, for a roof-to-roof run); "flank": one overlooking the prey, nearer to it than we are.
// Spots a teammate is already going for score much lower.
function PickRoofSpot( bot, brain, mode, preyPos = null )
{
	if ( file.roofSpots.len() == 0 )
		return null
	local now = Time()
	local origin = bot.GetOrigin()
	local up = mode == "roam" && IsBotUpHigh( bot, brain )
	local candidates = null
	if ( mode == "flank" )
		candidates = GetRoofSpotsNear( preyPos, BOT_ROOF_SPOT_FLANK_MAX )
	else if ( up )
		candidates = GetRoofSpotsNear( origin, BOT_ROOF_SPOT_HOP_MAX )
	else
	{
		candidates = []
		for ( local i = 0; i < BOT_ROOF_SPOT_CANDIDATES; i++ )
			candidates.append( file.roofSpots[ RandomInt( file.roofSpots.len() ) ] )
	}

	local mates = GetTeammateBrains( bot )
	local preyDist = preyPos != null ? Distance( origin, preyPos ) : 0.0
	local best = null
	local bestScore = -1.0e9
	foreach ( spot in candidates )
	{
		if ( now < spot.badUntil )
			continue
		local dist = Distance( origin, spot.pos )
		if ( dist < 300.0 )
			continue
		local score = 0.0
		if ( mode == "flank" )
		{
			local toPrey = Distance( spot.pos, preyPos )
			if ( toPrey < BOT_ROOF_SPOT_FLANK_MIN || toPrey >= preyDist )
				continue
			score = -dist - toPrey * 0.5
		}
		else
		{
			if ( up && fabs( spot.pos.z - origin.z ) > BOT_ROOF_SPOT_HOP_DZ )
				continue
			score = min( dist, BOT_EXPLORE_FAR_DIST )
			if ( WasVisited( brain, spot.pos ) )
				score *= 0.2
		}
		foreach ( mate in mates )
		{
			if ( mate.brain.roofGoal == spot || mate.brain.flankRoof == spot )
				score -= 1500.0
		}
		score += RandomFloat( 0.0, 600.0 )
		if ( score > bestScore )
		{
			best = spot
			bestScore = score
		}
	}
	return best
}

// Where to head for a roof spot right now: its foot first (the node it was found from, right
// under the climb), then straight at the roof, which makes UpdateClimb take the climb (see
// IsClimbingToRoofSpot). Already up on the roofs: straight there, across them.
function GetRoofSpotStage( bot, brain, spot )
{
	local origin = bot.GetOrigin()
	local now = Time()
	// (On the evac run the foot is often up high itself: still the foot first.)
	if ( origin.z > spot.pos.z - 48.0 || ( !brain.evacViaRoof && IsBotUpHigh( bot, brain ) ) )
		return spot.pos

	if ( brain.roofStageSpot == spot )
	{
		if ( now < brain.roofStageUntil )
			return spot.pos
		// Climbing didn't get us up there: nobody tries this one for a while.
		printt( "BotAI:", bot.GetPlayerName(), "couldn't get up to a roof spot, giving it up" )
		spot.badUntil = now + BOT_ROOF_SPOT_BAD_TIME
		brain.roofStageSpot = null
		// (A high route's climb: back to the ground route to the same goal, see GetRouteGoal.)
		if ( BOT_UTILITY_ROUTES && brain.routeEntry == spot )
			RouteFallbackToGround( bot, brain, "couldn't get up", true )
		DropRoofSpot( brain, spot )
		return spot.base
	}

	local toBase = spot.base - origin
	if ( Length2D( toBase ) < BOT_ROOF_BASE_REACHED && fabs( toBase.z ) < 72.0 )
	{
		brain.roofStageSpot = spot
		// (A high route's climb gets less time: the ground route is there to fall back on.)
		brain.roofStageUntil = now + ( BOT_UTILITY_ROUTES && brain.routeEntry == spot ? BOT_ROUTE_CLIMB_MAX_TIME : BOT_ROOF_CLIMB_STAGE_TIME )
		if ( brain.evacViaRoof )
			brain.roofStageUntil = now + BOT_EVAC_CLIMB_STAGE_TIME
		// A failed climb here gets one retry (see UpdateClimb), the wallrun way if a jump didn't do it.
		brain.roofClimbRetried = false
		brain.climbForceWallrun = false
		brain.nextClimbCheck = 0.0
		brain.nextLedgeCheck = 0.0
		return spot.pos
	}
	return spot.base
}

function DropRoofSpot( brain, spot )
{
	if ( brain.roofGoal == spot )
	{
		brain.roofGoal = null
		brain.patrolGoal = null
	}
	if ( brain.flankRoof == spot )
	{
		brain.flankRoof = null
		brain.flankPoint = null
	}
}

// At a roof spot's foot and on the way up to it: every climb is taken (see UpdateClimb).
function IsClimbingToRoofSpot( bot, brain )
{
	if ( ( brain.evac != null && !brain.evacViaRoof ) || brain.roofStageSpot == null || Time() >= brain.roofStageUntil )
		return false
	return brain.roofStageSpot.pos.z - bot.GetOrigin().z > 48.0
}

//---------------------------------------------------------
// Utility routes (see BOT_UTILITY_ROUTES)
//---------------------------------------------------------
// The destination is already chosen (ChooseGoal); this picks how to get there. GROUND: the path
// graph, the goal is dest itself. HIGH: to the foot of a roof spot near us (spot.base), up it
// (spot.pos, UpdateClimb takes the climb, see IsClimbingToRoofSpot), then straight at dest across
// the roofs off the graph (GetPathDirection -> GetRoofRunDir). Whatever goes wrong on the high route
// falls back to the ground route to the same dest. Never changes the destination itself: returns
// dest, spot.base, spot.pos, or null (a roaming bot stopping to watch from the roofs it got to).
function GetRouteGoal( bot, brain, dest, purpose, preyPos = null )
{
	if ( dest == null || bot.IsTitan() || brain.evac != null || NavGetNodeCount() == 0 )
		return dest
	local now = Time()
	local gap = now - brain.routeLastUsed
	brain.routeLastUsed = now
	// Not asked for a while (fighting, fleeing...): whatever was planned is out of date.
	// (ClearRoute also lets go of the roof spot we were climbing to.)
	if ( gap > BOT_ROUTE_STALE_TIME )
		ClearRoute( brain )
	else if ( gap > 0.5 && brain.routeStage == "climb" )
		brain.routeClimbSince = now		// (the no-climb check only counts ticks in a row at the foot)
	local moved = brain.routeDest == null || Distance2D( dest, brain.routeDest ) > BOT_ROUTE_DEST_MOVE
	// Never re-planned halfway up or out on the roofs: the route there keeps going to the new dest.
	local midway = brain.routeKind == "high" && ( brain.routeStage == "climb" || brain.routeStage == "roofs" )
	if ( brain.routeKind == null || ( ( moved || purpose != brain.routePurpose ) && !midway ) )
		PlanRoute( bot, brain, dest, purpose, preyPos )
	brain.routeDest = dest
	if ( brain.routeKind != "high" )
		return dest
	return GetHighRouteGoal( bot, brain, dest, purpose, preyPos )
}

function ClearRoute( brain )
{
	if ( brain.routeEntry != null && brain.roofStageSpot == brain.routeEntry )
		brain.roofStageSpot = null
	brain.routeKind = null
	brain.routeStage = "none"
	brain.routePurpose = null
	brain.routeDest = null
	brain.routeEntry = null
	brain.routeNoHopSince = 0.0
}

// Scores the ground route and (if there is one) the high route to dest, and takes the better.
// Traces only happen here (IsBotUpHigh), i.e. on a re-plan, not every tick.
function PlanRoute( bot, brain, dest, purpose, preyPos )
{
	local now = Time()
	local origin = bot.GetOrigin()
	ClearRoute( brain )
	brain.routeKind = "ground"
	brain.routePurpose = purpose
	brain.routeDest = dest
	local dist = Distance2D( origin, dest )
	// (Indoor bots stay on ground routes: IsBotUpHigh would count an upper floor as up high.)
	// (Nor is a hill or a spawn plateau above the valley a roof: straight at the goal from there runs into the slopes.)
	local up = !brain.indoors && IsBotUpHigh( bot, brain ) && !IsOnWalkableGround( bot, brain )
	local entry = null
	if ( !up && dist >= BOT_ROUTE_HIGH_MIN_DIST && now >= brain.routeFallbackUntil )
		entry = PickRouteEntry( bot, brain, dest )
	// No high route to weigh: already up but nearly there, or no roof spot to climb on the way.
	if ( !( ( up && dist > BOT_ROUTE_HIGH_ARRIVE_DIST ) || entry != null ) )
		return
	local team = CountTeamRoutes( bot, brain, dest, purpose == "hunt" ? brain.prey : null )
	local groundTime = max( dist * BOT_ROUTE_GROUND_WIND / BOT_ROUTE_RUN_SPEED, 1.0 )
	local ground = ScoreGroundRoute( team )
	local high = ScoreHighRoute( bot, brain, dest, purpose, preyPos, entry, team, groundTime )
	printt( "BotAI:", bot.GetPlayerName(), purpose, "route: ground", ground, "high", high, up ? "(already up)" : "" )
	if ( high <= ground )
		return	// (ties go to the ground)
	brain.routeKind = "high"
	brain.routeEntry = entry
	if ( entry == null )
		StartRouteRoofs( bot, brain, dest )
	else
	{
		brain.routeStage = "foot"
		// Twice the estimated walk to the foot, plus some slack.
		brain.routeStageUntil = now + Distance2D( origin, entry.base ) * BOT_ROUTE_GROUND_WIND / BOT_ROUTE_RUN_SPEED * 2.0 + BOT_ROUTE_FOOT_SLACK
	}
}

// The roof spot to climb for a high route to dest: its foot close to us and about at our height,
// the roof bringing us well closer to dest, for the least detour (teammates' spots cost more).
function PickRouteEntry( bot, brain, dest )
{
	if ( file.roofSpots.len() == 0 )
		return null
	local now = Time()
	local origin = bot.GetOrigin()
	local direct = Distance2D( origin, dest )
	local maxDetour = max( BOT_ROUTE_MAX_DETOUR, direct * 0.35 )
	local mates = GetTeammateBrains( bot )
	local best = null
	local bestCost = 0.0
	foreach ( spot in GetRoofSpotsNear( origin, BOT_ROUTE_ENTRY_RADIUS ) )
	{
		if ( now < spot.badUntil || fabs( spot.base.z - origin.z ) > BOT_ROUTE_ENTRY_MAX_DZ )
			continue
		local toDest = Distance2D( spot.pos, dest )
		if ( toDest > direct - BOT_ROUTE_ENTRY_MIN_GAIN )
			continue
		local detour = Distance2D( origin, spot.base ) + toDest - direct
		if ( detour > maxDetour )
			continue
		local cost = detour + RandomFloat( 0.0, 250.0 )
		foreach ( mate in mates )
		{
			local mb = mate.brain
			if ( mb.routeEntry == spot || mb.roofGoal == spot || mb.flankRoof == spot )
				cost += BOT_ROUTE_ENTRY_MATE_COST
		}
		if ( best == null || cost < bestCost )
		{
			best = spot
			bestCost = cost
		}
	}
	return best
}

// Teammate pilots with a live route: how many, how many of them high, and how many going to the
// same place (or after the same prey) by each kind of route.
function CountTeamRoutes( bot, brain, dest, prey )
{
	local now = Time()
	local team = { total = 0, high = 0, sameHigh = 0, sameGround = 0 }
	foreach ( mate in GetTeammateBrains( bot ) )
	{
		local mb = mate.brain
		if ( mate.bot.IsTitan() || mb.routeKind == null || now - mb.routeLastUsed > BOT_ROUTE_STALE_TIME )
			continue
		local isHigh = mb.routeKind == "high"
		team.total++
		if ( isHigh )
			team.high++
		local same = ( prey != null && mb.prey == prey )
			|| ( mb.routeDest != null && Distance2D( mb.routeDest, dest ) < BOT_ROUTE_SAME_DEST_DIST )
		if ( same )
		{
			if ( isHigh )
				team.sameHigh++
			else
				team.sameGround++
		}
	}
	return team
}

// The ground route is the yardstick: its time ratio is 1 by definition.
function ScoreGroundRoute( team )
{
	return -1.0 - BOT_ROUTE_SAME_PENALTY * team.sameGround + RandomFloat( 0.0, BOT_ROUTE_NOISE )
}

// The high route: time against the ground route's, minus the risk of the climb, plus what being up
// there is worth here, the bot's taste for it, and how much the team wants someone up high.
// entry == null: we're up on the roofs already (no climb).
function ScoreHighRoute( bot, brain, dest, purpose, preyPos, entry, team, groundTime )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local up = entry == null
	local highTime = 0.0
	local risk = 0.0
	if ( up )
		highTime = Distance2D( origin, dest ) * BOT_ROUTE_ROOF_WIND / BOT_ROUTE_RUN_SPEED
	else
	{
		highTime = ( Distance2D( origin, entry.base ) * BOT_ROUTE_GROUND_WIND + Distance2D( entry.pos, dest ) * BOT_ROUTE_ROOF_WIND )
			/ BOT_ROUTE_RUN_SPEED + BOT_ROUTE_CLIMB_TIME
		risk += BOT_ROUTE_RISK_CLIMB * entry.height / BOT_CLIMB_REACH
		if ( entry.height > BOT_CLIMB_MAX_HEIGHT )
			risk += BOT_ROUTE_RISK_WALLRUN_CLIMB
		if ( IsBadClimbSpot( entry.base + entry.dir * 120.0 ) )
			risk += BOT_ROUTE_RISK_BAD_WALL
		if ( now < brain.underFireUntil )
			risk += BOT_ROUTE_RISK_UNDER_FIRE
		// An enemy known to be near the foot would catch us on the wall. (The team's leads read
		// straight from file.intel: GetTeamIntel would also roll the radar ping.)
		local myTeam = IntelKey( bot )
		if ( myTeam in file.intel )
		{
			foreach ( enemy, lead in file.intel[ myTeam ] )
			{
				if ( now - lead.time < BOT_INTEL_MEMORY && Distance2D( lead.pos, entry.base ) < BOT_ROUTE_EXPOSED_DIST )
				{
					risk += BOT_ROUTE_RISK_EXPOSED
					break
				}
			}
		}
	}
	risk += BOT_ROUTE_RISK_PER_FAIL * min( brain.routeHighFails, 3 )

	local roofZ = up ? origin.z : entry.pos.z
	local tactical = 0.0
	if ( preyPos != null && preyPos.z < roofZ - 64.0 )
		tactical += BOT_ROUTE_TACT_ABOVE_PREY
	if ( IsUnderRoof( dest ) )
		tactical -= BOT_ROUTE_INDOOR_DEST_PENALTY
	else
		tactical += BOT_ROUTE_TACT_OPEN_DEST
	if ( purpose == "objective" )
		tactical -= BOT_ROUTE_OBJECTIVE_PENALTY

	local taste = 0.0
	if ( brain.routeStyle == "high" )
		taste = BOT_ROUTE_TASTE_HIGH
	else if ( brain.routeStyle == "flank" )
		taste = BOT_ROUTE_TASTE_FLANK
	else if ( brain.routeStyle == "indoor" )
		taste = BOT_ROUTE_TASTE_INDOOR
	taste += ( brain.roofLove - 0.3 ) * BOT_ROUTE_TASTE_ROOF_LOVE
	taste += ( brain.lethality.pilot.roofSpotChanceScale - 1.0 ) * BOT_ROUTE_TASTE_LETHALITY

	local teamTerm = -BOT_ROUTE_SAME_PENALTY * team.sameHigh
	if ( team.total > 0 )
		teamTerm += ( BOT_ROUTE_TEAM_HIGH_SHARE - team.high.tofloat() / team.total ) * BOT_ROUTE_TEAM_WEIGHT

	return -highTime / groundTime - risk + tactical + taste + teamTerm + RandomFloat( 0.0, BOT_ROUTE_NOISE )
}

// The high route, this tick: where to head, and the stage changes (see GetRouteGoal). None of the
// timeouts cut a climb or a roof hop short: they wait for climbUntil / roofHop to be over.
function GetHighRouteGoal( bot, brain, dest, purpose, preyPos )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local spot = brain.routeEntry
	if ( brain.routeStage == "foot" || brain.routeStage == "climb" )
	{
		// Up there (the climb worked, or some other way up did): across the roofs now.
		if ( spot != null && !brain.indoors && ( ( IsBotUpHigh( bot, brain ) && !IsOnWalkableGround( bot, brain ) )
			|| ( BotOnFoot( bot ) && brain.climbUntil == 0.0 && origin.z > spot.pos.z - 48.0 ) ) )
		{
			StartRouteRoofs( bot, brain, dest )
			return dest
		}
		if ( spot == null || ( now > brain.routeStageUntil && brain.climbUntil == 0.0 ) )
		{
			RouteFallbackToGround( bot, brain, "too slow getting to the climb", false )
			return dest
		}
		if ( brain.routeStage == "foot" && brain.pathFailCount >= 2 )
		{
			RouteFallbackToGround( bot, brain, "no path to the climb", false )
			return dest
		}
		// A climb under way at the foot: the stage waits for it to end (a jump climb, its wallrun retry
		// and the other side of the wall can take longer than BOT_ROUTE_CLIMB_MAX_TIME together).
		if ( brain.roofStageSpot == spot && brain.climbUntil > 0.0 )
		{
			brain.roofStageUntil = max( brain.roofStageUntil, now + 1.5 )
			brain.routeStageUntil = max( brain.routeStageUntil, brain.roofStageUntil + 1.0 )
		}
		local stage = GetRoofSpotStage( bot, brain, spot )
		if ( brain.routeKind != "high" )
			return dest		// (GetRoofSpotStage gave the spot up: ground route)
		if ( brain.roofStageSpot == spot )
		{
			// At the foot: climbing now.
			if ( brain.routeStage != "climb" )
			{
				brain.routeStage = "climb"
				brain.routeClimbSince = now
				brain.routeStageUntil = now + BOT_ROUTE_CLIMB_MAX_TIME + 1.0
			}
			else if ( now - brain.routeClimbSince > BOT_ROUTE_CLIMB_START_TIME && brain.climbUntil == 0.0
				&& brain.climbStart < brain.routeClimbSince )
			{
				// Standing at the foot and no climb even started: nothing to climb from here.
				spot.badUntil = now + BOT_ROOF_SPOT_BAD_TIME
				RouteFallbackToGround( bot, brain, "no climb at the foot", true )
				return dest
			}
		}
		return stage
	}
	if ( brain.routeStage == "roofs" )
	{
		if ( now - brain.routeRoofsSince > BOT_ROUTE_ROOFS_GRACE && BotOnFoot( bot ) && brain.roofHop == null
			&& brain.climbUntil == 0.0 && ( !IsBotUpHigh( bot, brain )
				|| ( origin.z < brain.routeRoofsZ - 96.0 && IsOnWalkableGround( bot, brain ) ) ) )	// (down on a hill, still above the valley)
		{
			RouteFallbackToGround( bot, brain, "back down on the street", false )
			return dest
		}
		if ( Distance2D( origin, dest ) < BOT_ROUTE_HIGH_ARRIVE_DIST )
			return FinishHighRoute( bot, brain, dest, purpose, preyPos )
		if ( now > brain.routeStageUntil && brain.roofHop == null )
		{
			RouteFallbackToGround( bot, brain, "roof run took too long", false )
			return dest
		}
	}
	return dest
}

// Up on the roofs on a high route: run straight at dest across them (GetRoofRunDir hops the gaps).
function StartRouteRoofs( bot, brain, dest )
{
	local now = Time()
	local leg = Distance2D( bot.GetOrigin(), dest ) * BOT_ROUTE_ROOF_WIND / BOT_ROUTE_RUN_SPEED
	if ( brain.routeEntry != null && brain.roofStageSpot == brain.routeEntry )
		brain.roofStageSpot = null
	brain.routeStage = "roofs"
	brain.routeRoofsSince = now
	brain.routeRoofsZ = bot.GetOrigin().z
	brain.routeStageUntil = now + min( leg * 2.0 + 6.0, BOT_ROUTE_ROOF_MAX_TIME )
	brain.routeNoHopSince = 0.0
	// (Stay up there for the run: no dropping off the first edge, see GetRoofRunDir / IsBotUpHigh.)
	brain.roofRunUntil = max( brain.roofRunUntil, now + min( leg * 1.5 + 3.0, BOT_ROOF_RUN_MAX ) )
	brain.nextRepathTime = 0.0
	printt( "BotAI:", bot.GetPlayerName(), "up on the roofs, running across to the goal" )
}

// Made it across the roofs to dest. Roaming: usually stop to watch the streets (null = hold, the
// only time a route returns no goal). Hunting from above the prey: hold the height. Otherwise the
// roof run is over and dest is reached the ordinary way.
function FinishHighRoute( bot, brain, dest, purpose, preyPos )
{
	local now = Time()
	brain.routeStage = "done"
	if ( purpose == "roam" && RandomInt( 100 ) < BOT_ROOF_SPOT_HOLD_CHANCE + 40 * brain.roofLove + brain.lethality.pilot.roofHoldChanceAdd )
	{
		RememberVisited( brain, dest )
		brain.holdRoam = true
		brain.holdUntil = now + RandomFloat( BOT_ROOF_SPOT_HOLD_MIN, BOT_ROOF_SPOT_HOLD_MAX ) * brain.lethality.pilot.roofHoldTimeScale
		brain.nextHoldLook = 0.0
		brain.patrolGoal = null
		brain.patrolElevation = 0.0
		return null
	}
	if ( purpose == "hunt" && preyPos != null && preyPos.z < bot.GetOrigin().z - BOT_ELEVATED_TARGET_HEIGHT * 0.5 )
		StartVantageHold( brain )
	else
		brain.roofRunUntil = 0.0
	return dest		// (hunt / objective never get null)
}

// The high route went wrong: the ground route to the same destination (routeDest is kept, so this
// isn't re-planned straight away), and no new high route or casual climb for a while.
function RouteFallbackToGround( bot, brain, why, climbFailed )
{
	if ( brain.routeKind != "high" )
		return
	printt( "BotAI:", bot.GetPlayerName(), "high route off (" + why + "), ground route to the same goal" )
	if ( brain.routeEntry != null && brain.roofStageSpot == brain.routeEntry )
		brain.roofStageSpot = null
	brain.routeKind = "ground"
	brain.routeStage = "none"
	brain.routeEntry = null
	brain.routeNoHopSince = 0.0
	brain.routeFallbackUntil = Time() + BOT_ROUTE_FALLBACK_HOLD
	if ( climbFailed )
		brain.routeHighFails++
	brain.nextRepathTime = 0.0
}

function ChooseHuntGoal( bot )
{
	local enemies = []
	foreach ( enemy in SidePlayers( EnemySide( bot ) ) )
	{
		if ( IsAlive( enemy ) )
			enemies.append( enemy )
	}
	if ( enemies.len() == 0 )
		return null

	local enemyPos = enemies[ RandomInt( enemies.len() ) ].GetOrigin()
	return enemyPos + Vector( RandomFloat( -BOT_HUNT_SPREAD, BOT_HUNT_SPREAD ), RandomFloat( -BOT_HUNT_SPREAD, BOT_HUNT_SPREAD ), 0 )
}

function RememberVisited( brain, pos )
{
	brain.visitedGoals.append( pos )
	if ( brain.visitedGoals.len() > BOT_VISITED_MEMORY )
		brain.visitedGoals.remove( 0 )
}

function WasVisited( brain, pos )
{
	foreach ( visited in brain.visitedGoals )
	{
		if ( Distance( visited, pos ) < BOT_VISITED_RADIUS )
			return true
	}
	return false
}

function GetNodeVector( index )
{
	local pos = NavGetNodePosition( index )
	return Vector( pos[0], pos[1], pos[2] )
}

function GetPathDirection( bot, brain, goal, isTitan )
{
	if ( goal == null )
		return null

	local origin = bot.GetOrigin()
	// At a roof spot's foot, climbing it: straight at the roof over the wall, no path (a path to a
	// roof the graph doesn't cover led into the building under it, round the corner, or into a
	// detour, and the climb, which looks for the wall along the way we're going, never saw it).
	if ( !isTitan && IsClimbingToRoofSpot( bot, brain ) && Distance2D( goal, brain.roofStageSpot.pos ) < 1.0 )
	{
		brain.offGraph = false
		return goal - origin
	}
	local needsRepath = brain.pathGoal == null
		|| Distance( goal, brain.pathGoal ) > BOT_GOAL_REPATH_DIST
		|| Time() > brain.nextRepathTime
		|| ( brain.pathIndex >= brain.path.len() && Time() >= brain.pathRetryAt )	// (throttled: see BOT_PATH_FAIL_RETRY)
	// Mid-wallrun the timed repath would restart the path (and turn the view) halfway along the
	// wall: it waits until we're down again (ResetWallrunPlan repaths then), unless the goal moved.
	if ( needsRepath && ( brain.wrPhase == "run" || brain.wrPhase == "air" || brain.wrPhase == "kick" )
		&& Time() - brain.wrLastTick <= BOT_WR_STALE && brain.pathGoal != null && Distance( goal, brain.pathGoal ) <= BOT_GOAL_REPATH_DIST && brain.pathIndex < brain.path.len() )
		needsRepath = false

	if ( needsRepath )
	{
		BuildPath( bot, brain, goal, isTitan )
		// No route from here a few times running (a room the graph doesn't reach into): go round
		// through a reachable node first.
		if ( !isTitan && brain.path.len() == 0 && brain.pathFailCount >= 2 && brain.navDetour == null
			&& Length2D( goal - origin ) > 300.0 )
		{
			brain.pathFailCount = 0		// (tried again after two more failed searches)
			StartNavDetour( bot, brain, goal, BOT_DETOUR_MIN_DIST, BOT_DETOUR_MAX_DIST )
		}
	}

	local reached = isTitan ? BOT_TITAN_NODE_REACHED : ( brain.careful ? BOT_CAREFUL_NODE_REACHED : BOT_PILOT_NODE_REACHED )
	// Backtracking to a waypoint: walk all the way onto it before moving on.
	if ( Time() < brain.backtrackUntil )
		reached = BOT_BACKTRACK_NODE_REACHED
	// Titans: the wide radius must not count a waypoint on the floor above or below (switchback
	// stairs) as reached, or the titan cuts the corner into the wall.
	while ( brain.pathIndex < brain.path.len() && Distance2D( origin, brain.path[ brain.pathIndex ] ) < reached
		&& ( !isTitan || fabs( brain.path[ brain.pathIndex ].z - origin.z ) < BOT_TITAN_NODE_REACH_Z )
		// (On the evac run the route may go up a wall: the point on top isn't reached from below it.)
		&& ( isTitan || brain.evac == null || brain.path[ brain.pathIndex ].z - origin.z < BOT_EVAC_CLIMB_MIN ) )
	{
		brain.pathIndex++
		brain.backtrackUntil = 0.0
	}

	UpdateEvacClimbAhead( bot, brain )

	// At the end of a path that stops short of the goal (see BuildPath): since when.
	if ( brain.pathShort && brain.path.len() > 0 && brain.pathIndex >= brain.path.len() )
	{
		if ( brain.pathShortSince == 0.0 )
			brain.pathShortSince = Time()
	}
	else if ( brain.pathShort && Distance2D( origin, brain.path[ brain.path.len() - 1 ] ) > 300.0 )
		brain.pathShortSince = 0.0

	// Lost the line to the next waypoint (pushed past a door frame or a corner): go back to the
	// previous one, which we can still see, instead of grinding along the wall.
	if ( !isTitan && !brain.evacClimbAhead && brain.pathIndex > 0 && brain.pathIndex < brain.path.len() && Time() > brain.nextLosCheck && BotOnFoot( bot ) && brain.wrPhase == "none" )
	{
		brain.nextLosCheck = Time() + BOT_LOS_CHECK_INTERVAL
		local waist = Vector( 0, 0, 36 )
		local nextPos = brain.path[ brain.pathIndex ]
		local prevPos = brain.path[ brain.pathIndex - 1 ]
		if ( !HasClearLine( bot, origin + waist, nextPos + waist ) && HasClearLine( bot, origin + waist, prevPos + waist )
			&& Distance2D( origin, prevPos ) > BOT_BACKTRACK_NODE_REACHED
			// On a slope the ground hid the next waypoint from the last one too: back and forth between the two for good.
			&& !HasClearLine( bot, origin + Vector( 0, 0, BOT_BACKTRACK_HEAD ), nextPos + Vector( 0, 0, BOT_BACKTRACK_HEAD ) )
			&& ( brain.backtrackFor == null || Time() - brain.backtrackTime > BOT_BACKTRACK_AGAIN || Distance( brain.backtrackFor, nextPos ) > 1.0 ) )
		{
			brain.backtrackFor = nextPos
			brain.backtrackTime = Time()
			brain.backtrackCount++
			brain.pathIndex--
			brain.backtrackUntil = Time() + BOT_BACKTRACK_TIME
		}
	}

	// Up on a roof (or anything the node graph doesn't cover): the path's next node is somewhere
	// far below. Run straight at the goal across the roofs instead; edges are leapt by the
	// parkour code, and getting stuck up there hands control back to the path for a while.
	brain.offGraph = false
	// In the air on a roof-to-roof jump: keep steering for the landing (the path is down below), with
	// this bot's air control: how hard, and how far off, it steers (GetAirSteerInput). BotThinkTick
	// uses that input as it is, so a weak air control really is weak.
	if ( !isTitan && brain.roofHop != null && brain.roofHop.jumped && !BotOnFoot( bot ) )
	{
		brain.offGraph = true
		local hop = brain.roofHop
		hop.airInput = GetAirSteerInput( bot, brain, hop.land )
		hop.airInputAt = Time()
		return hop.land - origin
	}
	// (Not indoors: an upper floor without nodes is left by the stairs the path takes, not by
	// running straight at the goal into the wall.)
	if ( !isTitan && brain.path.len() > 0 && Time() > brain.offGraphBlockedUntil && BotOnFoot( bot ) && !brain.indoors )
	{
		local next = brain.path[ brain.pathIndex < brain.path.len() ? brain.pathIndex : brain.path.len() - 1 ]
		// (Still on ground the graph covers: the path just goes down from here, follow it.)
		if ( origin.z - next.z > BOT_OFFGRAPH_HEIGHT && Length2D( next - origin ) < 900.0
			&& ( brain.routeStage == "roofs" || Time() < brain.roofRunUntil || !IsOnWalkableGround( bot, brain ) ) )
		{
			local toGoal = goal - origin
			// Straight at the goal only over solid ground: the space between "up here" and the goal
			// can be the void off the edge of the map (spawn platforms above the graph, War Games).
			if ( Length2D( toGoal ) >= 1.0 && !IsVoidAt( bot, origin + Normalize2D( toGoal ) * BOT_VOID_AHEAD ) )
			{
				brain.offGraph = true
				// Roof edges on the way: jumped only with a landing on the other side (see GetRoofRunDir).
				return GetRoofRunDir( bot, brain, goal )
			}
			brain.offGraphBlockedUntil = Time() + BOT_OFFGRAPH_BLOCK_TIME
		}
	}
	// Back on the graph: a roof hop that hadn't jumped yet is off.
	if ( brain.roofHop != null && !brain.roofHop.jumped )
		brain.roofHop = null

	local waypoint = brain.pathIndex < brain.path.len() ? brain.path[ brain.pathIndex ] : goal
	local dir = waypoint - origin
	if ( Length2D( dir ) < 1.0 )
		return null
	return dir
}

function BuildPath( bot, brain, goal, isTitan )
{
	local origin = bot.GetOrigin()
	local flat = null
	if ( isTitan )
		flat = BuildTitanPath( origin, goal )
	else
	{
		// Pilots start from a nearby node in sight: the search starts at the node nearest to the
		// start point, which can be one behind a wall (the route then goes through it).
		local start = FindVisibleStartNode( bot, origin )
		if ( start == null )
			start = origin
		// Pilots: skip NPC traverse links a pilot can't follow (wall climbs, very long jumps), which
		// otherwise send bots jumping at buildings forever. Needs a DLL with NavFindPathPilot.
		flat = brain.evac != null ? EvacFindPath( start, goal ) : PilotFindPath( start, goal )
		// No walking route there (on a roof): to the nearest place there is one to, not straight at it.
		local short = false
		if ( flat.len() == 0 )
		{
			local near = GetReachableGoal( goal )
			if ( near != null )
			{
				flat = PilotFindPath( start, near )
				short = flat.len() > 0
			}
		}
		brain.pathShort = short
		if ( !short )
			brain.pathShortSince = 0.0
	}

	brain.path = []
	for ( local i = 0; i + 2 < flat.len(); i += 3 )
		brain.path.append( Vector( flat[i], flat[i + 1], flat[i + 2] ) )

	brain.pathIndex = 0
	brain.pathGoal = goal
	brain.nextRepathTime = Time() + BOT_REPATH_INTERVAL
	// Nothing found: try again in a moment, not every tick.
	if ( brain.path.len() == 0 )
	{
		brain.pathRetryAt = Time() + BOT_PATH_FAIL_RETRY
		brain.pathFailCount++
	}
	else
	{
		brain.pathRetryAt = Time() + BOT_PATH_END_REPATH
		brain.pathFailCount = 0
	}
}

// One pilot path query, flat [x, y, z, ...] (empty = no path), limited to the traverse links a
// pilot can follow when the DLL can.
function PilotFindPath( start, goal )
{
	if ( file.hasPilotNav )
		return NavFindPathPilot( start.x, start.y, start.z, goal.x, goal.y, goal.z, BOT_HULL_PILOT, BOT_PILOT_MAX_RISE, BOT_PILOT_MAX_GAP )
	return NavFindPath( start.x, start.y, start.z, goal.x, goal.y, goal.z, BOT_HULL_PILOT )
}

// A way to the evac: on foot if there is one, else with a climb (the ship often waits over a roof that
// only wall climbs lead to, which PilotFindPath leaves out). The lowest climbs that get there.
function EvacFindPath( start, goal )
{
	local flat = PilotFindPath( start, goal )
	if ( flat.len() >= 3 || !file.hasPilotNav )
		return flat
	foreach ( rise in [ BOT_EVAC_CLIMB_RISE, BOT_EVAC_CLIMB_RISE_WALL ] )
	{
		flat = NavFindPathPilot( start.x, start.y, start.z, goal.x, goal.y, goal.z, BOT_HULL_PILOT, rise, BOT_EVAC_CLIMB_GAP )
		if ( flat.len() >= 3 )
			break
	}
	return flat
}

// On the evac run and the next point of the route is up a wall right ahead (see EvacFindPath).
// Judged on foot and kept through the jump (brain.evacClimbAhead).
function UpdateEvacClimbAhead( bot, brain )
{
	if ( brain.evac == null || bot.IsTitan() )
	{
		brain.evacClimbAhead = false
		return
	}
	if ( !BotOnFoot( bot ) )
		return
	local origin = bot.GetOrigin()
	local ahead = false
	if ( brain.pathIndex < brain.path.len() )
	{
		// (A steep slope up isn't one: the last point of the route was down here with us then too,
		// so the climb has to be steeper than anything walked.)
		local next = brain.path[ brain.pathIndex ]
		local flat = Distance2D( origin, next )
		local up = next.z - origin.z
		ahead = up > BOT_EVAC_CLIMB_MIN && flat < BOT_EVAC_CLIMB_NEAR && up > flat * 0.8
	}
	if ( ahead && !brain.evacClimbAhead )
		printt( "BotAI:", bot.GetPlayerName(), "climbing on the way to the evac,", ( brain.path[ brain.pathIndex ].z - origin.z ).tointeger(), "up,",
			Distance2D( origin, brain.path[ brain.pathIndex ] ).tointeger(), "away" )
	brain.evacClimbAhead = ahead
}

// The nearest few graph nodes around origin (close in height too) are traced from waist height,
// nearest first: the first one in sight, or null.
function FindVisibleStartNode( bot, origin )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return null
	local list = []		// { pos, dist }
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( origin.x + dx * BOT_NAV_CELL, origin.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local dist = Distance2D( origin, pos )
				if ( dist < BOT_START_NODE_RADIUS && fabs( pos.z - origin.z ) < BOT_START_NODE_MAX_DZ )
					list.append( { pos = pos, dist = dist } )
			}
		}
	}

	local waist = Vector( 0, 0, 36 )
	for ( local check = 0; check < BOT_START_NODE_CHECKS && list.len() > 0; check++ )
	{
		local bestIndex = 0
		for ( local i = 1; i < list.len(); i++ )
		{
			if ( list[ i ].dist < list[ bestIndex ].dist )
				bestIndex = i
		}
		local node = list[ bestIndex ]
		list.remove( bestIndex )
		if ( HasClearLine( bot, origin + waist, node.pos + waist ) )
			return node.pos
	}
	return null
}

// Titan route, flat [x, y, z, ...]: on the titan-sized hull first (where the map's graph has
// links for it), then on the human hull without the NPC climbs and long jumps a titan can't take,
// then on the plain human graph. A titan hull that hardly ever finds a path on this map (the
// graph has no links for it) is dropped for the rest of the map.
function BuildTitanPath( origin, goal )
{
	if ( file.titanHull != null )
	{
		local flat = TitanFindPath( origin, goal, file.titanHull )
		file.titanHullTries++
		if ( flat.len() >= 3 )
		{
			file.titanHullHits++
			return flat
		}
		if ( file.titanHullTries >= 12 && file.titanHullHits < 3 )
		{
			printt( "BotAI: titan hull", file.titanHull, "found", file.titanHullHits, "paths in", file.titanHullTries, "tries, titans use the human graph on this map" )
			file.titanHull = null
		}
	}

	local flat = TitanFindPath( origin, goal, BOT_HULL_TITAN )
	if ( flat.len() >= 3 || !file.hasPilotNav )
		return flat
	return NavFindPath( origin.x, origin.y, origin.z, goal.x, goal.y, goal.z, BOT_HULL_TITAN )
}

// One titan path query on a hull, limited to traverse links a titan can follow when the DLL can.
function TitanFindPath( origin, goal, hull )
{
	if ( file.hasPilotNav )
		return NavFindPathPilot( origin.x, origin.y, origin.z, goal.x, goal.y, goal.z, hull, BOT_TITAN_MAX_RISE, BOT_TITAN_MAX_GAP )
	return NavFindPath( origin.x, origin.y, origin.z, goal.x, goal.y, goal.z, hull )
}

// Careful mode (see BOT_DOOR_APPROACH_DIST): indoors, approaching a roofed waypoint, or shortly
// after being stuck. Roof checks are cached per waypoint and throttled for the bot itself.
function UpdateCarefulMode( bot, brain )
{
	local now = Time()
	if ( now > brain.nextIndoorCheck )
	{
		brain.nextIndoorCheck = now + BOT_INDOOR_CHECK_INTERVAL
		brain.indoors = IsUnderRoof( bot.GetOrigin() )
	}

	local index = brain.pathIndex
	if ( brain.roofCheckPath != brain.path || brain.roofCheckIndex != index )
	{
		brain.roofCheckPath = brain.path
		brain.roofCheckIndex = index
		brain.waypointIndoor = false
		for ( local i = index; i < brain.path.len() && i <= index + 1; i++ )
		{
			if ( IsUnderRoof( brain.path[ i ] ) )
			{
				brain.waypointIndoor = true
				break
			}
		}
	}

	// (Not while climbing to a roof spot: the steering goes straight at the wall then, not along the
	// path, and careful mode would turn the climb off.)
	local doorAhead = brain.waypointIndoor && index < brain.path.len()
		&& Distance( bot.GetOrigin(), brain.path[ index ] ) < BOT_DOOR_APPROACH_DIST && !IsClimbingToRoofSpot( bot, brain )
	brain.careful = now < brain.carefulUntil || brain.indoors || doorAhead
}

// A jump straight at a wall can leave a pilot hanging on it (wall hang, the stairwells on Nest), and
// none of the rest lets go: it hung there until the trap check killed it. After a moment (longer in
// a fight, it's a firing spot) jump off it, away from the wall and on the way we were going; still
// hanging after that, duck to drop. Returns the move input and the buttons to use.
function UpdateWallHang( bot, brain, inEngageRange, forward, side )
{
	local result = { forward = forward, side = side, pressed = 0, buttons = 0 }
	if ( !bot.IsWallHanging() )
	{
		brain.wallHangStart = 0.0
		return result
	}
	local now = Time()
	if ( brain.wallHangStart == 0.0 )
	{
		brain.wallHangStart = now
		brain.wallHangNextJump = 0.0
	}
	local hang = now - brain.wallHangStart
	local hold = inEngageRange ? BOT_WALLHANG_FIGHT_TIME : BOT_WALLHANG_TIME
	if ( hang < hold )
		return result
	if ( hang > hold + BOT_WALLHANG_DROP_AFTER )
	{
		result.buttons = BOT_IN_DUCK
		return result
	}

	// Away from the wall, keeping the part of where we were going that runs along it.
	local yawRad = brain.yaw * ( PI / 180.0 )
	local fwd = Vector( cos( yawRad ), sin( yawRad ), 0 )
	local dirs = [ fwd ]
	for ( local i = 0; i < 8; i++ )
	{
		local a = i * ( PI / 4.0 )
		dirs.append( Vector( cos( a ), sin( a ), 0 ) )
	}
	local normal = FindRunWallNormal( bot, dirs )
	if ( normal != null )
	{
		local right = Vector( fwd.y, -fwd.x, 0 )
		local want = fwd * forward + right * side
		local along = want - normal * Dot2D( want, normal )
		local away = Normalize2D( normal + along * 0.7 )
		if ( !IsVoidAt( bot, bot.GetOrigin() + away * 200.0 ) )
		{
			local relative = MoveDirRelativeToView( away, brain.yaw )
			result.forward = relative.forward
			result.side = relative.side
		}
	}
	if ( now >= brain.wallHangNextJump )
	{
		brain.wallHangNextJump = now + BOT_WALLHANG_JUMP_EVERY
		result.pressed = BOT_IN_JUMP
	}
	return result
}

// Stuck is either standing still (blocked) or bouncing around without getting any closer to
// the next waypoint (hopping at a wall beside a door). Each repeat within a few seconds
// escalates: hop and re-path, then back off at an angle, then drop the waypoint and the goal.
function UpdateStuck( bot, brain, moveDir, forward, side, travelling, fighting = false )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local isTitan = bot.IsTitan()

	// In a synced animation (execution, embark, hatch): standing still there isn't being stuck.
	if ( bot.ContextAction_IsActive() )
	{
		brain.lastProgressPos = origin
		brain.lastProgressTime = now
		brain.wpProgressIndex = -1
		return
	}

	// On a wall we're moving (a wallrun detours from the route on purpose): the checks start over
	// once we're off it.
	if ( bot.IsWallRunning() )
	{
		brain.lastProgressPos = origin
		brain.lastProgressTime = now
		brain.wpProgressIndex = -1
		return
	}

	// Titans also check in a fight (the fight movement has no route behind it, so moveDir may be null);
	// but pushing into the target itself (a brawl, punching a pilot) or turning on a rider isn't stuck.
	local titanBrawl = isTitan && !travelling && ( brain.swatting || ( brain.target != null && IsValid( brain.target )
		&& Time() - brain.targetLastSeenTime < 0.5 && Distance2D( origin, brain.target.GetOrigin() ) < BOT_TITAN_STUCK_IGNORE_DIST ) )
	local wantsToMove = ( moveDir != null || isTitan ) && !titanBrawl && ( fabs( forward ) > 0.1 || fabs( side ) > 0.1 )
	local stuck = false

	if ( !wantsToMove || Distance( origin, brain.lastProgressPos ) > BOT_STUCK_DIST )
	{
		brain.lastProgressPos = origin
		brain.lastProgressTime = now
	}
	else if ( now - brain.lastProgressTime >= BOT_STUCK_TIME )
	{
		stuck = true
	}

	if ( travelling && brain.pathIndex < brain.path.len() )
	{
		local dist = Distance( origin, brain.path[ brain.pathIndex ] )
		if ( brain.wpProgressIndex != brain.pathIndex || brain.wpProgressPath != brain.path
			|| brain.wpProgressDist - dist > BOT_WAYPOINT_PROGRESS )
		{
			brain.wpProgressIndex = brain.pathIndex
			brain.wpProgressPath = brain.path
			brain.wpProgressDist = dist
			brain.wpProgressTime = now
		}
		else if ( now - brain.wpProgressTime > BOT_WAYPOINT_STUCK_TIME )
		{
			stuck = true
		}
	}
	else
	{
		brain.wpProgressIndex = -1
	}

	if ( !stuck )
		return

	// Titans have their own way out (they can't hop over things or back off at an angle into a doorway).
	if ( isTitan )
	{
		TitanStuckResponse( bot, brain, InputToWorldDir( brain.yaw, forward, side ), travelling )
		return
	}

	// Pinned in a corner mid-fight (the combat movement keeps pushing into it): circle the
	// other way for a while and hop, instead of re-pathing a route we aren't following.
	// Only while really fighting (not just travelling off the graph with an enemy in sight), and only
	// a few times in a row: still pinned after that, it's handled as being stuck (below).
	if ( !travelling && fighting && brain.target != null && Time() - brain.targetLastSeenTime < 0.5 )
	{
		if ( now - brain.fightStuckTime > 6.0 )
			brain.fightStuckCount = 0
		brain.fightStuckCount++
		brain.fightStuckTime = now
		if ( brain.fightStuckCount <= BOT_FIGHT_STUCK_MAX )
		{
			brain.strafeDir = -brain.strafeDir
			brain.nextStrafeFlip = now + RandomFloat( 1.5, 3.0 )
			brain.underFireUntil = now + 1.0	// leave the ranged "hold" so the bot actually moves
			BotPressButtons( bot, BOT_IN_JUMP )
			brain.lastProgressPos = origin
			brain.lastProgressTime = now
			return
		}
		brain.fightStuckCount = 0
	}

	// Up against a ledge, a crate, a wall top in reach: get up it (jump, double jump, mantle) the
	// way we were going, instead of a single hop that only reaches knee-high things.
	if ( TryStartLedgeMantle( bot, brain, InputToWorldDir( brain.yaw, forward, side ) ) )
	{
		brain.lastProgressPos = origin
		brain.lastProgressTime = now
		brain.wpProgressIndex = -1
		return
	}

	if ( now - brain.lastStuckTime > BOT_STUCK_RESET_TIME )
		brain.stuckCount = 0
	brain.stuckCount++
	brain.lastStuckTime = now
	brain.carefulUntil = now + BOT_CAREFUL_AFTER_STUCK
	brain.lastProgressPos = origin
	brain.lastProgressTime = now
	brain.wpProgressIndex = -1
	brain.nextRepathTime = 0.0
	brain.flankPoint = null

	if ( brain.stuckCount == 1 )
	{
		// First time: hop and pick a fresh route.
		BotPressButtons( bot, BOT_IN_JUMP )
		brain.patrolGoal = null
		return
	}

	// Again: back off for a moment, away from where we were heading and off to one side,
	// so the next approach comes in from a different angle (and lines up with the doorway).
	local away = moveDir != null ? Vector( -moveDir.x, -moveDir.y, 0 ) : bot.GetForwardVector() * -1.0
	local length = max( Length2D( away ), 1.0 )
	away = Vector( away.x / length, away.y / length, 0 )
	local perp = Vector( -away.y, away.x, 0 ) * ( RandomInt( 2 ) == 0 ? -1.0 : 1.0 )
	brain.unstickDir = away + perp * RandomFloat( 0.5, 1.0 )
	brain.unstickUntil = now + BOT_UNSTICK_TIME
	// Blocked while running across roofs: follow the node path down for a while.
	if ( brain.offGraph )
		brain.offGraphBlockedUntil = now + BOT_OFFGRAPH_BLOCK_TIME
	if ( brain.climbUntil > 0.0 && brain.climbWall != null )
		MarkBadClimbSpot( brain.climbWall )
	brain.climbUntil = 0.0

	if ( brain.stuckCount >= 3 )
	{
		// Still stuck: give up on this way through and on the goal behind it.
		brain.stuckCount = 0
		brain.patrolGoal = null
		brain.prey = null
		brain.flankFor = null
		if ( brain.target == null || Time() - brain.targetLastSeenTime > 1.0 )
			brain.targetLastSeenPos = null
		printt( "BotAI:", bot.GetPlayerName(), "stuck, picking a new goal" )

		// Gave up several times in the same spot (a tree or a pocket the nav graph doesn't know
		// about): nothing we try gets out, so let it respawn instead of standing there.
		if ( brain.trapPos != null && Distance( origin, brain.trapPos ) < 250.0 && now - brain.trapTime < 40.0 )
			brain.trapCount++
		else
			brain.trapCount = 1
		brain.trapPos = origin
		brain.trapTime = now
		// Never in the epilogue: there's no respawn then, the bot would just be dead (and out of the evac).
		local epilogue = GetGameState() == eGameState.Epilogue
		// (Nor mid-fight: pinned while fighting falls through to here now, see above.)
		if ( brain.trapCount >= 3 && IsAlive( bot ) && !bot.IsTitan() && !epilogue && !fighting )
		{
			printt( "BotAI:", bot.GetPlayerName(), "trapped at", origin, "- killing it so it respawns" )
			brain.trapCount = 0
			bot.TakeDamage( bot.GetMaxHealth() + 1000, null, null, { forceKill = true, damageSourceId = eDamageSourceId.suicide } )
			return
		}
		// Before that (and always in the epilogue): break out towards the nearest walkable node.
		if ( brain.trapCount >= 2 && !bot.IsTitan() )
			StartTrapEscape( bot, brain )
	}
}

// Trapped in a pocket the route can't get out of: head for the nearest node of the graph we have a
// clear line to (not the one we're on), mantling over whatever is in the way (jump, double jump,
// mantle) or else running and jumping at it.
function StartTrapEscape( bot, brain )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return
	local origin = bot.GetOrigin()
	local chest = origin + Vector( 0, 0, 40 )
	local best = null
	local bestDist = 0.0
	for ( local dx = -1; dx <= 1; dx++ )
	{
		for ( local dy = -1; dy <= 1; dy++ )
		{
			local key = NavCellKey( origin.x + dx * BOT_NAV_CELL, origin.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local dist = Distance( origin, pos )
				if ( dist < BOT_TRAP_ESCAPE_MIN_DIST || ( best != null && dist >= bestDist ) )
					continue
				if ( !HasClearLine( bot, chest, pos + Vector( 0, 0, 40 ) ) )
					continue
				best = pos
				bestDist = dist
			}
		}
	}
	// No node in sight (a room the graph doesn't reach into): out the most open way instead.
	if ( best == null )
	{
		StartOpenEscape( bot, brain, brain.pathGoal )
		return
	}

	local dir = Normalize2D( best - origin )
	printt( "BotAI:", bot.GetPlayerName(), "trapped, breaking out towards", best )
	brain.nextRepathTime = 0.0
	if ( TryStartLedgeMantle( bot, brain, dir ) )
	{
		brain.unstickUntil = 0.0	// the back-off set just before would hold the mantle up
		return
	}
	brain.unstickDir = dir
	brain.unstickUntil = Time() + BOT_TRAP_ESCAPE_TIME
	BotPressButtons( bot, BOT_IN_JUMP )
}

// No-progress watch, pilots travelling: once a second, where we are and how far from the goal
// the route is taking us to (routeGoal, a detour point first). BOT_OSC_SAMPLES seconds that all
// stayed in a small area without getting any closer = trapped, whatever the stuck checks say (each
// hop moves us far enough to reset them): escalate (see BotEscalateTrap). goal = where we're
// really going, for the detour.
function UpdateProgressWatch( bot, brain, routeGoal, goal )
{
	local now = Time()
	// (After the match everyone is frozen: that isn't being trapped.)
	if ( routeGoal == null || GetGameState() >= eGameState.Postmatch )
	{
		brain.oscSamples = []
		return
	}
	if ( brain.oscLevel > 0 && now - brain.oscLevelTime > BOT_OSC_LEVEL_RESET )
		brain.oscLevel = 0
	// A new goal starts the watch over.
	if ( brain.oscGoal == null || Distance( routeGoal, brain.oscGoal ) > BOT_GOAL_REPATH_DIST )
	{
		brain.oscGoal = routeGoal
		brain.oscSamples = []
		brain.nextOscSample = now
	}
	if ( now < brain.nextOscSample )
		return
	brain.nextOscSample = now + BOT_OSC_SAMPLE_INTERVAL

	local origin = bot.GetOrigin()
	local goalDist = Distance( origin, routeGoal )
	brain.oscSamples.append( { pos = origin, goalDist = goalDist } )
	if ( brain.oscSamples.len() > BOT_OSC_SAMPLES )
		brain.oscSamples.remove( 0 )
	local count = brain.oscSamples.len()
	if ( count < BOT_OSC_SAMPLES )
		return
	// There already, or getting closer.
	if ( goalDist < BOT_PILOT_NODE_REACHED * 2.0 )
		return
	if ( brain.oscSamples[ 0 ].goalDist - goalDist > BOT_OSC_MIN_GAIN )
		return
	local mean = Vector( 0, 0, 0 )
	foreach ( sample in brain.oscSamples )
		mean = mean + sample.pos
	mean = mean * ( 1.0 / count )
	foreach ( sample in brain.oscSamples )
	{
		if ( Distance( sample.pos, mean ) > BOT_OSC_RADIUS )
			return
	}
	// Waiting for the ship to come down (at our spot, or around the evac point): not trapped.
	if ( IsEvacHolding( brain ) )
		return
	if ( brain.evac != null && !brain.evac.board && !( "climb" in brain.evac ) && !( "approach" in brain.evac ) && goalDist < BOT_OSC_NEAR_GOAL * 1.5 )
		return
	// Close with the goal in plain sight: arrived and moving about it (spots around a capture point,
	// teammates pushing us aside), not trapped.
	local waist = Vector( 0, 0, 36 )
	if ( goalDist < BOT_OSC_NEAR_GOAL && HasClearLine( bot, origin + waist, routeGoal + waist ) )
		return

	brain.oscSamples = []
	BotEscalateTrap( bot, brain, goal != null ? goal : routeGoal )
}

// Trapped (see UpdateProgressWatch): the spot we were going for, the climb, the roof hop and the
// evac approach / launch point are dropped, and each time in a row something stronger is tried: a
// detour through a reachable node, running out the most open way, a farther detour. Still trapped
// after BOT_OSC_SUICIDE_LEVEL of those: respawn (never in the epilogue, there's no respawn then).
function BotEscalateTrap( bot, brain, goal )
{
	local now = Time()
	local origin = bot.GetOrigin()
	brain.oscLevel++
	brain.oscLevelTime = now
	printt( "BotAI:", bot.GetPlayerName(), "no progress for", BOT_OSC_SAMPLES, "s at", origin, "- escalation", brain.oscLevel )
	try { LogTrapState( bot, brain, goal ) }
	catch ( e ) {}

	if ( brain.pathIndex < brain.path.len() )
		MarkPilotBadNode( brain.path[ brain.pathIndex ] )
	if ( brain.navDetour != null )
	{
		MarkPilotBadNode( brain.navDetour )
		brain.navDetour = null
	}
	if ( brain.climbUntil > 0.0 && brain.climbWall != null )
		MarkBadClimbSpot( brain.climbWall )
	brain.climbUntil = 0.0
	brain.climbIsLedge = false
	brain.roofHop = null
	if ( brain.evacApproach != null && brain.evacApproach.pos != null )
		MarkPilotBadNode( brain.evacApproach.pos )
	brain.evacApproach = null
	brain.evacApproachRetry = 0.0
	if ( brain.evacLaunch != null && !brain.evacLaunch.reached )
		brain.evacLaunch.until = 0.0	// dropped by UpdateEvacLaunch next tick
	brain.offGraphBlockedUntil = now + BOT_OFFGRAPH_BLOCK_TIME
	brain.nextRepathTime = 0.0
	brain.pathRetryAt = 0.0
	if ( brain.evac == null )
	{
		brain.patrolGoal = null
		brain.prey = null
		brain.flankPoint = null
	}

	switch ( ( brain.oscLevel - 1 ) % 3 )
	{
		case 0:
			if ( !StartNavDetour( bot, brain, goal, BOT_DETOUR_MIN_DIST, BOT_DETOUR_MAX_DIST ) )
				StartOpenEscape( bot, brain, goal )
			break
		case 1:
			if ( !StartOpenEscape( bot, brain, goal ) )
				StartTrapEscape( bot, brain )
			break
		case 2:
			if ( !StartNavDetour( bot, brain, goal, BOT_DETOUR_MAX_DIST, BOT_DETOUR_MAX_DIST * 2.0 ) )
				StartOpenEscape( bot, brain, goal )
			break
	}

	if ( brain.oscLevel >= BOT_OSC_SUICIDE_LEVEL && GetGameState() != eGameState.Epilogue && IsAlive( bot ) && !bot.IsTitan() )
	{
		printt( "BotAI:", bot.GetPlayerName(), "trapped at", origin, "- killing it so it respawns" )
		brain.oscLevel = 0
		bot.TakeDamage( bot.GetMaxHealth() + 1000, null, null, { forceKill = true, damageSourceId = eDamageSourceId.suicide } )
	}
}

// What a trapped bot was up to, one line for the log.
function LogTrapState( bot, brain, goal )
{
	local origin = bot.GetOrigin()
	local text = "   path " + brain.pathIndex + "/" + brain.path.len() + ( brain.pathShort ? " (short)" : "" ) + " fails " + brain.pathFailCount
	if ( brain.pathIndex < brain.path.len() )
	{
		local wp = brain.path[ brain.pathIndex ]
		local waist = Vector( 0, 0, 36 )
		text += format( ", next %.0f away %+.0f up, in sight %s", Distance2D( origin, wp ), wp.z - origin.z,
			HasClearLine( bot, origin + waist, wp + waist ) ? "yes" : "no" )
	}
	if ( goal != null )
		text += format( ", goal %.0f away %+.0f up", Distance2D( origin, goal ), goal.z - origin.z )
	text += format( ", speed %.0f", Length2D( bot.GetVelocity() ) ) + ", steps back " + brain.backtrackCount
		+ ( brain.offGraph ? ", off graph" : "" ) + ( brain.careful ? ", careful" : "" ) + ( brain.navDetour != null ? ", detour" : "" )
		+ ( brain.engaged ? ", fighting" : "" ) + ( Time() < brain.unstickUntil ? ", backing off" : "" )
		+ ( brain.climbUntil > Time() ? ", climbing" : "" ) + ", route " + brain.routeKind + "/" + brain.routeStage
	printt( "BotAI:", bot.GetPlayerName(), text )
}

// The detour point (see StartNavDetour) instead of goal, until it's reached or its time is up.
function ApplyNavDetour( bot, brain, goal )
{
	if ( brain.navDetour == null )
		return goal
	local toDetour = brain.navDetour - bot.GetOrigin()
	if ( Time() > brain.navDetourUntil || ( Length2D( toDetour ) < BOT_DETOUR_REACHED && fabs( toDetour.z ) < 96.0 ) )
	{
		brain.navDetour = null
		brain.nextRepathTime = 0.0
		return goal
	}
	return brain.navDetour
}

// Detour: a graph node between minDist and maxDist from us that we can find a path to (roughly
// towards goal, outdoor ones first, a bit of chance so two tries don't pick the same). The route
// goes through it first for a while (see ApplyNavDetour). True if one was found.
function StartNavDetour( bot, brain, goal, minDist, maxDist )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return false
	local origin = bot.GetOrigin()
	local ringCells = ( maxDist / BOT_NAV_CELL ).tointeger() + 1
	if ( ringCells > BOT_DETOUR_MAX_CELLS )
		ringCells = BOT_DETOUR_MAX_CELLS
	local midDist = ( minDist + maxDist ) * 0.5
	local goalDist = goal != null ? Distance( origin, goal ) : 0.0

	local candidates = []	// { index, pos, score }
	for ( local dx = -ringCells; dx <= ringCells; dx++ )
	{
		for ( local dy = -ringCells; dy <= ringCells; dy++ )
		{
			local key = NavCellKey( origin.x + dx * BOT_NAV_CELL, origin.y + dy * BOT_NAV_CELL )
			if ( !( key in nav.cells ) )
				continue
			foreach ( index in nav.cells[ key ] )
			{
				local pos = nav.positions[ index ]
				local dist = Distance2D( origin, pos )
				if ( dist < minDist || dist > maxDist )
					continue
				local progress = goal != null ? goalDist - Distance( pos, goal ) : 0.0
				candidates.append( { index = index, pos = pos, score = progress * 0.6 - fabs( dist - midDist ) * 0.3 + RandomFloat( 0.0, 300.0 ) } )
			}
		}
	}

	// The best few (bad nodes skipped), outdoor ones moved up, then path-checked in that order.
	local best = []
	while ( best.len() < 6 && candidates.len() > 0 )
	{
		local bestIndex = 0
		for ( local i = 1; i < candidates.len(); i++ )
		{
			if ( candidates[ i ].score > candidates[ bestIndex ].score )
				bestIndex = i
		}
		local spot = candidates[ bestIndex ]
		candidates.remove( bestIndex )
		if ( IsPilotBadNode( spot.pos ) )
			continue
		if ( !IsNodeIndoor( nav, spot.index ) )
			spot.score += 400.0
		best.append( spot )
	}

	local start = FindVisibleStartNode( bot, origin )
	if ( start == null )
		start = origin
	for ( local t = 0; t < BOT_DETOUR_PATH_TRIES && best.len() > 0; t++ )
	{
		local bestIndex = 0
		for ( local i = 1; i < best.len(); i++ )
		{
			if ( best[ i ].score > best[ bestIndex ].score )
				bestIndex = i
		}
		local spot = best[ bestIndex ]
		best.remove( bestIndex )
		// (Two nodes at least: a path that's just the node we're on goes nowhere.)
		if ( PilotFindPath( start, spot.pos ).len() >= 6 )
		{
			printt( "BotAI:", bot.GetPlayerName(), "taking a detour through", spot.pos )
			brain.navDetour = spot.pos
			brain.navDetourUntil = Time() + BOT_DETOUR_TIME
			brain.nextRepathTime = 0.0
			return true
		}
	}
	return false
}

// Out the most open way: rays all around at chest height, the longest free ones scoring higher
// (more so towards goal, and in the open, less so the way we ran out last time); the best few
// checked for room for the body. Runs that way for BOT_ESCAPE_TIME, hopping what's in the way
// (see the unsticking in BotThinkTick). True if a way was found.
function StartOpenEscape( bot, brain, goal )
{
	local origin = bot.GetOrigin()
	local chest = origin + Vector( 0, 0, 40 )
	local toGoal = goal != null ? Normalize2D( goal - origin ) : Vector( 0, 0, 0 )

	local rays = []		// { dir, free, score }
	for ( local i = 0; i < BOT_ESCAPE_RAYS; i++ )
	{
		local yaw = 2.0 * PI * i / BOT_ESCAPE_RAYS
		local dir = Vector( cos( yaw ), sin( yaw ), 0 )
		local free = BOT_ESCAPE_RAY_LEN * TraceLine( chest, chest + dir * BOT_ESCAPE_RAY_LEN, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction
		if ( free < 96.0 )
			continue
		local score = free + Dot2D( dir, toGoal ) * 200.0 + RandomFloat( 0.0, 60.0 )
		if ( brain.escapeDir != null && Dot2D( dir, brain.escapeDir ) > 0.9 )
			score -= 300.0
		rays.append( { dir = dir, free = free, score = score } )
	}

	local best = null
	local lift = origin + Vector( 0, 0, BOT_WINDOW_JUMP_LIFT )
	for ( local check = 0; check < 3 && rays.len() > 0; check++ )
	{
		local bestIndex = 0
		for ( local i = 1; i < rays.len(); i++ )
		{
			if ( rays[ i ].score > rays[ bestIndex ].score )
				bestIndex = i
		}
		local ray = rays[ bestIndex ]
		rays.remove( bestIndex )
		local body = TraceHull( lift, lift + ray.dir * min( ray.free, 160.0 ), bot.GetPlayerMins(), bot.GetPlayerMaxs(), bot, TRACE_MASK_PLAYERSOLID, TRACE_COLLISION_GROUP_PLAYER )
		if ( body.startSolid || body.fraction < 0.95 )
			continue
		if ( !IsUnderRoof( chest + ray.dir * ray.free * 0.8 ) )
			ray.score += 250.0
		if ( best == null || ray.score > best.score )
			best = ray
	}
	if ( best == null )
		return false

	printt( "BotAI:", bot.GetPlayerName(), "trapped, running out into the open" )
	brain.escapeDir = best.dir
	brain.unstickDir = best.dir
	brain.unstickUntil = Time() + BOT_ESCAPE_TIME
	brain.escapeUntil = brain.unstickUntil
	brain.climbUntil = 0.0
	return true
}

// Nodes pilots got trapped going for (shared by all pilots for BOT_PILOT_BAD_NODE_TIME): skipped
// as detour points, evac approach and launch points. Expired ones are dropped here.
function IsPilotBadNode( pos )
{
	local now = Time()
	for ( local i = file.pilotBadNodes.len() - 1; i >= 0; i-- )
	{
		local spot = file.pilotBadNodes[ i ]
		if ( now > spot.until )
		{
			file.pilotBadNodes.remove( i )
			continue
		}
		if ( Distance( spot.pos, pos ) < BOT_PILOT_BAD_NODE_RADIUS )
			return true
	}
	return false
}

function MarkPilotBadNode( pos )
{
	local until = Time() + BOT_PILOT_BAD_NODE_TIME
	foreach ( spot in file.pilotBadNodes )
	{
		// Same spot again: just remember it longer.
		if ( Distance( spot.pos, pos ) < BOT_PILOT_BAD_NODE_RADIUS )
		{
			spot.until = until
			return
		}
	}
	file.pilotBadNodes.append( { pos = pos, until = until } )
	if ( file.pilotBadNodes.len() > BOT_PILOT_BAD_NODE_MAX )
		file.pilotBadNodes.remove( 0 )
}

// A titan stuck on stairs, steps or in a narrow passage. blockedDir is the way it was trying to
// go (world space, may be null). Every time: step out with a dash the way the hull fits. Again
// within a few seconds: in a fight, take a new angle on the target; travelling, skip the waypoint
// if the next one is in reach. A third time: avoid this spot (for every titan, for a while) and
// go around through a detour point.
function TitanStuckResponse( bot, brain, blockedDir, travelling )
{
	local now = Time()
	local origin = bot.GetOrigin()
	local fighting = !travelling && brain.target != null && IsValid( brain.target ) && now - brain.targetLastSeenTime < 0.5

	if ( now - brain.lastStuckTime > BOT_TITAN_STUCK_RESET_TIME )
		brain.stuckCount = 0
	brain.stuckCount++
	brain.lastStuckTime = now
	brain.lastProgressPos = origin
	brain.lastProgressTime = now
	brain.wpProgressIndex = -1

	if ( blockedDir == null )
	{
		local facing = bot.GetForwardVector()
		blockedDir = Vector( facing.x, facing.y, 0 )
	}
	brain.unstickDir = FindTitanFreeDir( bot, brain, blockedDir )
	brain.unstickUntil = now + BOT_TITAN_UNSTICK_TIME
	brain.unstickDash = true
	// Re-path once out, from wherever that leaves us.
	brain.nextRepathTime = now + BOT_TITAN_UNSTICK_TIME
	if ( fighting )
		brain.titanBackOffUntil = now + BOT_TITAN_BACKOFF_TIME

	if ( brain.stuckCount == 2 )
	{
		if ( fighting )
		{
			local point = ChooseRepositionPoint( bot, brain, brain.target.GetOrigin() )
			if ( point != null )
			{
				brain.repositionPoint = point.pos
				brain.repositionUntil = now + BOT_REPOSITION_TIME
				brain.nextRepositionTime = now + BOT_REPOSITION_COOLDOWN
			}
		}
		else if ( TitanSkipWaypoint( bot, brain ) )
		{
			// Keep the shortened route instead of re-deriving the same one right away.
			brain.nextRepathTime = now + BOT_REPATH_INTERVAL
		}
		return
	}

	if ( brain.stuckCount < 3 )
		return

	// Still stuck: this way through doesn't work for a titan. Remember the spot, and go around.
	brain.stuckCount = 0
	local length = max( Length2D( blockedDir ), 0.01 )
	// The waypoint we couldn't reach, or (fighting, off the route) the spot just ahead of us.
	local blocked = ( travelling && brain.pathIndex < brain.path.len() ) ? brain.path[ brain.pathIndex ]
		: origin + Vector( blockedDir.x / length, blockedDir.y / length, 0 ) * BOT_TITAN_PROBE_DIST
	MarkTitanBadSpot( blocked )
	if ( brain.pathGoal != null )
	{
		local point = ChooseRepositionPoint( bot, brain, brain.pathGoal )
		if ( point != null )
		{
			brain.titanDetour = point.pos
			brain.titanDetourUntil = now + BOT_TITAN_DETOUR_TIME
		}
	}
	brain.patrolGoal = null
	brain.prey = null
	if ( !fighting )
		brain.targetLastSeenPos = null
	brain.nextRepathTime = 0.0
	printt( "BotAI:", bot.GetPlayerName(), "titan stuck at", origin, "- avoiding the spot", brain.titanDetour != null ? "and taking a detour" : "" )
}

// Unit direction (world space) a titan can step out to: hull probes, raised over steps and a bit
// narrower than the titan, at growing angles from the blocked direction (the current orbit side
// first). Straight back if nothing is clear.
function FindTitanFreeDir( bot, brain, blockedDir )
{
	local length = max( Length2D( blockedDir ), 0.01 )
	local baseYaw = atan2( blockedDir.y / length, blockedDir.x / length )
	local origin = bot.GetOrigin()
	local start = origin + Vector( 0, 0, BOT_TITAN_STEP_HEIGHT )
	local playerMins = bot.GetPlayerMins()
	local playerMaxs = bot.GetPlayerMaxs()
	local scale = BOT_TITAN_PROBE_HULL_SCALE
	local mins = Vector( playerMins.x * scale, playerMins.y * scale, 0 )
	local maxs = Vector( playerMaxs.x * scale, playerMaxs.y * scale, playerMaxs.z * scale )

	local sign = brain.strafeDir >= 0.0 ? 1.0 : -1.0
	foreach ( offset in [ 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0 ] )
	{
		local yaw = baseYaw + offset * sign * ( PI / 180.0 )
		local dir = Vector( cos( yaw ), sin( yaw ), 0 )
		local result = TraceHull( start, start + dir * BOT_TITAN_PROBE_DIST, mins, maxs, bot, TRACE_MASK_PLAYERSOLID_BRUSHONLY, TRACE_COLLISION_GROUP_PLAYER )
		if ( !result.startSolid && result.fraction >= BOT_TITAN_PROBE_CLEAR )
			return dir
	}
	return Vector( -blockedDir.x / length, -blockedDir.y / length, 0 )
}

// Stuck on the way to a waypoint: if the hull fits straight to the one after it, go for that one.
// True if the waypoint was skipped.
function TitanSkipWaypoint( bot, brain )
{
	if ( brain.pathIndex + 1 >= brain.path.len() )
		return false
	local step = Vector( 0, 0, BOT_TITAN_STEP_HEIGHT )
	local playerMins = bot.GetPlayerMins()
	local playerMaxs = bot.GetPlayerMaxs()
	local scale = BOT_TITAN_PROBE_HULL_SCALE
	local mins = Vector( playerMins.x * scale, playerMins.y * scale, 0 )
	local maxs = Vector( playerMaxs.x * scale, playerMaxs.y * scale, playerMaxs.z * scale )
	local result = TraceHull( bot.GetOrigin() + step, brain.path[ brain.pathIndex + 1 ] + step, mins, maxs, bot, TRACE_MASK_PLAYERSOLID_BRUSHONLY, TRACE_COLLISION_GROUP_PLAYER )
	if ( result.startSolid || result.fraction < 0.95 )
		return false
	brain.pathIndex++
	brain.wpProgressIndex = -1
	return true
}

// Places titans got stuck for good (shared by all titans for BOT_TITAN_BAD_SPOT_TIME): tactical
// points and flee spots there are skipped. Expired ones are dropped here.
function IsTitanBadSpot( pos )
{
	local now = Time()
	for ( local i = file.titanBadSpots.len() - 1; i >= 0; i-- )
	{
		local spot = file.titanBadSpots[ i ]
		if ( now > spot.until )
		{
			file.titanBadSpots.remove( i )
			continue
		}
		if ( Distance( spot.pos, pos ) < BOT_TITAN_BAD_SPOT_RADIUS )
			return true
	}
	return false
}

function MarkTitanBadSpot( pos )
{
	local until = Time() + BOT_TITAN_BAD_SPOT_TIME
	foreach ( spot in file.titanBadSpots )
	{
		// Same spot again: just remember it longer.
		if ( Distance( spot.pos, pos ) < BOT_TITAN_BAD_SPOT_RADIUS )
		{
			spot.until = until
			return
		}
	}
	file.titanBadSpots.append( { pos = pos, until = until } )
	if ( file.titanBadSpots.len() > BOT_TITAN_BAD_SPOT_MAX )
		file.titanBadSpots.remove( 0 )
}

//---------------------------------------------------------
// Movement helpers
//---------------------------------------------------------
// Air control: in the air the move input still steers a jump (air acceleration along the input),
// the way a player corrects a jump on the way. Input towards `target` (flat) with the lethality's
// airControl strength, off by up to airSteerError degrees (rolled again every half second). Already
// carried far enough to come down over the target before it: pull back a little instead, so we
// don't sail past (not with `allowBrake` false: on a climb the target is past a wall that stops us
// anyway, and pulling back there turned the double jump away from the building). Over it: hands
// off. Returns { forward, side } relative to brain.yaw.
function GetAirSteerInput( bot, brain, target, allowBrake = true )
{
	local skill = brain.lethality.pilot
	local origin = bot.GetOrigin()
	local toTarget = Vector( target.x - origin.x, target.y - origin.y, 0 )
	local dist = Length2D( toTarget )
	if ( dist < 24.0 || skill.airControl <= 0.0 )
		return { forward = 0.0, side = 0.0 }
	local now = Time()
	if ( now >= brain.nextAirSteerRoll )
	{
		brain.nextAirSteerRoll = now + 0.5
		brain.airSteerErr = RandomFloat( -skill.airSteerError, skill.airSteerError )
	}
	local dir = toTarget * ( 1.0 / dist )
	local yaw = atan2( dir.y, dir.x ) + brain.airSteerErr * ( PI / 180.0 )
	local steer = Vector( cos( yaw ), sin( yaw ), 0 )
	local scale = skill.airControl
	// Time left until we're back down at the target's height (none: it's above the arc, push on).
	local vel = bot.GetVelocity()
	local g = 750.0		// sv_gravity
	local disc = vel.z * vel.z - 2.0 * g * ( target.z - origin.z )
	if ( allowBrake && disc > 0.0 )
	{
		local t = ( vel.z + sqrt( disc ) ) / g
		local along = vel.x * dir.x + vel.y * dir.y
		if ( t > 0.0 && along * t > dist + 32.0 )
		{
			steer = steer * -1.0
			scale *= 0.5
		}
	}
	local relative = MoveDirRelativeToView( steer, brain.yaw )
	return { forward = relative.forward * scale, side = relative.side * scale }
}

function MoveDirRelativeToView( moveDir, viewYaw )
{
	local moveYaw = atan2( moveDir.y, moveDir.x ) * ( 180.0 / PI )
	local delta = NormalizeYaw( moveYaw - viewYaw ) * ( PI / 180.0 )
	// Source movement: +forward along view, +side to the right (negative yaw direction).
	return { forward = cos( delta ), side = -sin( delta ) }
}

// A pit or the edge of the map at pos: no floor below it within BOT_VOID_PROBE, or a floor deeper
// than the lowest node of the graph (nothing the map means to be walked on is down there).
function IsVoidAt( bot, pos )
{
	local nav = GetNavCache()
	if ( nav.positions.len() == 0 )
		return false
	local start = pos + Vector( 0, 0, 32 )
	local down = TraceLine( start, start - Vector( 0, 0, BOT_VOID_PROBE ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( down.startSolid )
		return false	// probe started inside a wall: that's a wall ahead, not a pit
	if ( down.fraction < 1.0 && down.endPos.z >= nav.minZ - BOT_VOID_MARGIN )
		return false
	// No floor to the brush-only probe: some floors aren't brushes (the Runoff canal bed and its
	// grated doorways), and the probe went straight through them. What a player stands on decides.
	local solid = TraceLine( start, start - Vector( 0, 0, BOT_VOID_PROBE ), bot, TRACE_MASK_PLAYERSOLID, TRACE_COLLISION_GROUP_NONE )
	if ( solid.startSolid )
		return false
	if ( solid.fraction < 1.0 && solid.endPos.z >= nav.minZ - BOT_VOID_MARGIN )
		return false
	return !IsGroundRisingTo( bot, pos, 32.0 )
}

// Ground at pos higher than `from` above it, as on a steep slope. Terrain is a thin sheet: a probe
// down that starts under it finds nothing at all, and bots stood still at the foot of a slope as if
// it was a pit. Looked for from as high up as a walkable slope gets by there.
function IsGroundRisingTo( bot, pos, from )
{
	local low = pos + Vector( 0, 0, from )
	local rise = BotClamp( Distance2D( bot.GetOrigin(), pos ), 48.0, BOT_SLOPE_RISE_MAX )
	local up = TraceLine( low + Vector( 0, 0, rise ), low, bot, TRACE_MASK_PLAYERSOLID, TRACE_COLLISION_GROUP_NONE )
	return !up.startSolid && up.fraction < 1.0 && up.surfaceNormal.z > 0.6
}

// Last check before a pilot on the ground moves: never step or jump into the void. The path's
// next waypoint is taken instead if that way is safe (the graph never leads into a pit), else the
// bot stops where it is. Returns the adjusted { forward, side, pressed }.
function AvoidVoid( bot, brain, forward, side, pressed )
{
	if ( bot.IsTitan() )
		return AvoidVoidTitan( bot, brain, forward, side, pressed )
	local result = { forward = forward, side = side, pressed = pressed }
	// (IsOnGround can be true on a wall: a wall over a pit is no reason to stop.)
	if ( !bot.IsOnGround() || bot.IsWallRunning() )
		return result
	// The input was turned with the aim (see BotThinkTick), so it's relative to the final yaw.
	local dir = InputToWorldDir( brain.yaw, forward, side )
	if ( dir == null )
		return result
	local origin = bot.GetOrigin()
	// Running in for a planned wallrun over a pit (or jumping for it this tick): the wall is the floor
	// (the plan checked the far end), as long as we're fast and about to jump onto it. The edge of the
	// pit coming before the planned jump point: jump for the wall from there.
	if ( ( brain.wrPhase == "approach" || brain.wrPhase == "air" ) && brain.wrAlong != null && Dot2D( dir, brain.wrAlong ) > 0.7
		&& Dot2D( brain.wrWallPoint - origin, brain.wrInto ) < BOT_WR_JUMP_MAX + 40.0
		&& Length2D( bot.GetVelocity() ) > BOT_WR_MIN_SPEED )
	{
		if ( brain.wrPhase == "approach" && IsVoidAt( bot, origin + dir * BOT_WR_JUMP_MIN ) )
		{
			brain.wrPhase = "air"
			brain.wrPhaseStart = Time()
			brain.wrJumped = true
			brain.usedDoubleJump = false
			result.pressed = pressed | BOT_IN_JUMP
		}
		return result
	}
	// Same for a roof hop over a pit (GetRoofRunDir checked the landing): running at it, the edge of
	// the pit is the takeoff (if RoofHopButtons hasn't jumped already). Landed on the other side (the
	// hop is over), the void checks apply again.
	if ( brain.roofHop != null )
	{
		// (Jumped this tick, or a moment ago: the bot still looks to be on the ground at the edge.)
		// (Back on its feet after the hop, with nothing to end it yet: the void checks again.)
		if ( brain.roofHop.jumped && ( !BotOnFoot( bot ) || Time() - brain.roofHop.jumpTime < BOT_ROOF_HOP_MIN_AIR ) )
			return result
		if ( Dot2D( dir, brain.roofHop.dir ) > 0.8 )
		{
			if ( IsVoidAt( bot, origin + dir * 48.0 ) )
			{
				TakeOffRoofHop( brain, origin, false )
				result.pressed = pressed | BOT_IN_JUMP
			}
			return result
		}
	}
	local ahead = BOT_VOID_AHEAD
	if ( !IsVoidAt( bot, origin + dir * ahead ) )
	{
		// Floor to walk on, but a jump would come down past it.
		if ( ( pressed & BOT_IN_JUMP ) != 0 && IsVoidAt( bot, origin + dir * BOT_VOID_AHEAD_JUMP ) && !IsVoidAt( bot, origin ) )
			result.pressed = pressed & ~BOT_IN_JUMP
		return result
	}
	// The floor we're standing on reads as void too: the probe can't see this kind of floor, so it
	// says nothing about the floor ahead either. (Stopped dead here, bots stood in the Runoff canal.)
	if ( IsVoidAt( bot, origin ) )
		return result

	// Whatever sent us this way (running across "roofs", a window, a leap, a wallrun) is off for a while.
	brain.offGraphBlockedUntil = Time() + BOT_OFFGRAPH_BLOCK_TIME
	brain.windowExitUntil = 0.0
	brain.climbUntil = 0.0
	brain.climbIsLedge = false
	ResetWallrunPlan( bot, brain, "void" )
	result.pressed = pressed & ~BOT_IN_JUMP
	result.forward = 0.0
	result.side = 0.0
	if ( brain.pathIndex < brain.path.len() )
	{
		local toNode = brain.path[ brain.pathIndex ] - origin
		if ( Length2D( toNode ) > 1.0 && !IsVoidAt( bot, origin + Normalize2D( toNode ) * ahead ) )
		{
			local relative = MoveDirRelativeToView( toNode, brain.yaw )
			result.forward = relative.forward
			result.side = relative.side
		}
	}
	return result
}

// The same for a titan: its hull is wide, it slides on after a dash, and a dash goes a long way. The dash is
// dropped if there's a pit anywhere along it; walking at one, the closest way round is taken; sliding at one,
// or already hanging over the edge, it pushes back.
function AvoidVoidTitan( bot, brain, forward, side, pressed )
{
	local result = { forward = forward, side = side, pressed = pressed }
	if ( !bot.IsOnGround() )
		return result
	local origin = bot.GetOrigin()

	// Its middle is past the edge, standing on part of the hull: back to the side with a floor. With none on any
	// side this is a floor the probe can't see, which says nothing about the floor ahead either.
	if ( IsVoidAt( bot, origin ) )
	{
		local back = Vector( 0, 0, 0 )
		for ( local i = 0; i < 8; i++ )
		{
			local out = Vector( cos( i * PI / 4.0 ), sin( i * PI / 4.0 ), 0 )
			if ( !IsVoidAt( bot, origin + out * BOT_VOID_HULL_TITAN ) )
				back = back + out
		}
		if ( Length2D( back ) < 0.1 )
			return result
		return TitanVoidMove( brain, back, pressed )
	}

	// Still sliding (a dash, a shove): towards a pit, push against it.
	local velocity = bot.GetVelocity()
	local speed = Length2D( velocity )
	if ( speed > BOT_VOID_SLIDE_SPEED && !IsTitanWayClear( bot, origin, Normalize2D( velocity ), speed * BOT_VOID_SLIDE_TIME ) )
		return TitanVoidMove( brain, velocity * -1.0, pressed )

	local dir = InputToWorldDir( brain.yaw, forward, side )
	// (With no move input a dash goes forward.)
	local dashDir = dir != null ? dir : InputToWorldDir( brain.yaw, 1.0, 0.0 )
	if ( ( pressed & BOT_IN_DODGE ) != 0 && !IsTitanWayClear( bot, origin, dashDir, BOT_VOID_DASH_TITAN ) )
		result.pressed = pressed & ~BOT_IN_DODGE
	if ( dir == null || IsTitanWayClear( bot, origin, dir, BOT_VOID_AHEAD_TITAN ) )
		return result

	// Round it: the route's next point, else the smallest turn that is clear.
	if ( brain.pathIndex < brain.path.len() )
	{
		local toNode = brain.path[ brain.pathIndex ] - origin
		if ( Length2D( toNode ) > 1.0 && IsTitanWayClear( bot, origin, Normalize2D( toNode ), BOT_VOID_AHEAD_TITAN ) )
			return TitanVoidMove( brain, toNode, pressed )
	}
	foreach ( turn in [ 40.0, -40.0, 80.0, -80.0, 120.0, -120.0 ] )
	{
		local rad = turn * PI / 180.0
		local turned = Vector( dir.x * cos( rad ) - dir.y * sin( rad ), dir.x * sin( rad ) + dir.y * cos( rad ), 0 )
		if ( IsTitanWayClear( bot, origin, turned, BOT_VOID_AHEAD_TITAN ) )
			return TitanVoidMove( brain, turned, pressed )
	}
	result.forward = 0.0
	result.side = 0.0
	result.pressed = pressed & ~BOT_IN_DODGE
	return result
}

function TitanVoidMove( brain, dir, pressed )
{
	local relative = MoveDirRelativeToView( dir, brain.yaw )
	return { forward = relative.forward, side = relative.side, pressed = pressed & ~BOT_IN_DODGE }
}

// No pit along dir (unit length) for reach, nor under either shoulder on the first step.
function IsTitanWayClear( bot, origin, dir, reach )
{
	local shoulder = Vector( -dir.y, dir.x, 0 ) * BOT_VOID_HULL_TITAN
	local first = origin + dir * BOT_VOID_STEP_TITAN
	if ( IsVoidAt( bot, first + shoulder ) || IsVoidAt( bot, first - shoulder ) )
		return false
	for ( local ahead = BOT_VOID_STEP_TITAN; ahead <= reach; ahead += BOT_VOID_STEP_TITAN )
	{
		if ( IsVoidAt( bot, origin + dir * ahead ) )
			return false
	}
	return true
}

// The inverse: the world-space unit direction a forward/side input moves in, or null for no input.
function InputToWorldDir( viewYaw, forward, side )
{
	if ( fabs( forward ) < 0.01 && fabs( side ) < 0.01 )
		return null
	local yaw = viewYaw * ( PI / 180.0 ) + atan2( -side, forward )
	return Vector( cos( yaw ), sin( yaw ), 0 )
}

// Standing / running on the floor. IsOnGround can be true while wallrunning too, so anything
// that means "on foot" checks this instead.
function BotOnFoot( bot )
{
	return bot.IsOnGround() && !bot.IsWallRunning()
}

// Dot product of the horizontal parts of a and b.
function Dot2D( a, b )
{
	return a.x * b.x + a.y * b.y
}

// forward / side input worked out for view yaw Y, turned so it moves the same way in the world
// when sent with view yaw Y + turned (degrees).
// MoveDirRelativeToView: forward = cos( d ), side = -sin( d ) with d = moveYaw - viewYaw, and
// InputToWorldDir adds atan2( -side, forward ) = d back onto the view yaw. With the view turned by
// t, the same world direction needs d - t: cos( d - t ) = forward * cos( t ) - side * sin( t ),
// -sin( d - t ) = side * cos( t ) + forward * sin( t ). (Linear, so a scaled input stays scaled.)
function RotateInputForYaw( forward, side, turned )
{
	local t = turned * ( PI / 180.0 )
	local c = cos( t )
	local s = sin( t )
	local newForward = forward * c - side * s
	local newSide = side * c + forward * s
	// A full diagonal (1, 1) turned onto an axis would be 1.41 there: scale back into -1..1,
	// keeping the direction.
	local over = max( max( fabs( newForward ), fabs( newSide ) ), 1.0 )
	return { forward = newForward / over, side = newSide / over }
}

// How far out from a wall to jump at it: the time to cover the gap at our speed into the wall, so
// a shallow run-in jumps close and a steep one earlier.
function WallrunJumpDist( bot, into )
{
	local perp = max( Dot2D( bot.GetVelocity(), into ), 60.0 )
	return BotClamp( perp * BOT_WR_JUMP_LEAD, BOT_WR_JUMP_MIN, BOT_WR_JUMP_MAX )
}

// How keen the route style is on wallrunning just for the speed of it.
function WallrunStyleFactor( brain )
{
	switch ( brain.routeStyle )
	{
		case "high":	return 1.0
		case "flank":	return 0.9
		case "indoor":	return 0.35
	}
	return 0.7
}

//---------------------------------------------------------
// Planned wallruns
//---------------------------------------------------------
// On foot and moving, every BOT_WR_PLAN_INTERVAL: is there a wall along the way that takes us up
// (the route / goal is above), across a gap, or just a good way further at speed? If so: run in at
// an angle, jump onto it from the right distance, ride it leaning in, and kick off it towards
// where the route goes (double jumping on if the way on isn't below), or hop across to a facing
// wall. Wallruns we didn't plan (fell onto a wall) are adopted and finished the same way.
// Returns buttons to press; while brain.wrPhase != "none", brain.wrMoveDir / wrLookDir say where
// to move and look.

// Where the route takes us from here: the next waypoint (or the one after, when that's close), the
// goal itself off the graph, else straight on.
function GetWallrunSteerTarget( bot, brain, moveDir )
{
	local origin = bot.GetOrigin()
	if ( brain.offGraph && brain.pathGoal != null )
		return brain.pathGoal
	local count = brain.path.len()
	if ( brain.pathIndex < count )
	{
		local i = brain.pathIndex
		if ( i + 1 < count && Distance2D( origin, brain.path[ i ] ) < BOT_WR_LOOKAHEAD_DIST )
			i++
		return brain.path[ i ]
	}
	return origin + moveDir
}

// A wall on `side` (flat unit vector) of a run in direction d, a little ahead: near-vertical, facing
// us, running roughly along d, and high enough to run on. { point, normal, along, lateral } or null.
function ProbeWallrunWall( bot, origin, d, side )
{
	local start = origin + Vector( 0, 0, 48 ) + d * BOT_WR_LEAD
	local hit = TraceLine( start, start + side * BOT_WR_SIDE_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( hit.fraction >= 1.0 || hit.startSolid )
		return null
	if ( fabs( hit.surfaceNormal.z ) > 0.3 )
		return null		// a slope or a ledge top, not a wall
	local normal = Normalize2D( hit.surfaceNormal )
	if ( Dot2D( normal, side ) > -0.7 )
		return null		// facing away from us at a slant
	if ( fabs( Dot2D( normal, d ) ) > BOT_WR_MAX_ANGLE_COS )
		return null		// runs across the way we're going, not along it
	local along = Normalize2D( d - normal * Dot2D( d, normal ) )
	local lateral = BOT_WR_SIDE_DIST * hit.fraction
	// Tall enough: a fence or a low wall doesn't take a wallrun.
	local high = origin + Vector( 0, 0, BOT_WR_MIN_WALL_HEIGHT ) + d * BOT_WR_LEAD
	if ( HasClearLine( bot, high, high + side * ( lateral + 24.0 ) ) )
		return null
	return { point = hit.endPos, normal = normal, along = along, lateral = lateral }
}

// Room to run the whole length along the wall (nothing in the way), and the wall really goes on
// that far (same face halfway and at the end).
function CheckWallrunRoom( bot, wall )
{
	local runStart = wall.point + wall.normal * BOT_WR_WALL_OFFSET
	local runEnd = runStart + wall.along * BOT_WR_RUN_LENGTH
	if ( !HasClearLine( bot, runStart, runEnd ) )
		return false
	foreach ( frac in [ 0.5, 1.0 ] )
	{
		local p = runStart + wall.along * ( BOT_WR_RUN_LENGTH * frac )
		local face = TraceLine( p, p - wall.normal * ( BOT_WR_WALL_OFFSET + 24.0 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( face.fraction >= 1.0 || face.startSolid || Dot2D( Normalize2D( face.surfaceNormal ), wall.normal ) < 0.85 )
			return false
	}
	return true
}

// Look for a wall worth running along (see above). True if a plan was made (wrPhase = "approach").
function PlanWallrun( bot, brain, moveDir )
{
	// Near doors / indoors the walls are door frames and corridors.
	if ( brain.careful || brain.indoors )
		return false
	if ( Length2D( bot.GetVelocity() ) < BOT_WR_MIN_SPEED )
		return false
	local now = Time()
	local origin = bot.GetOrigin()
	local target = GetWallrunSteerTarget( bot, brain, moveDir )
	local toTarget = target - origin
	local flat = Length2D( toTarget )
	if ( flat < 150.0 )
		return false
	local d = Normalize2D( toTarget )

	// Why run the wall: for height, across a gap, or (by taste) just for the speed on a long way.
	local reason = null
	if ( ( toTarget.z > BOT_WR_UP_MIN && flat < BOT_WR_UP_MAX_DIST ) || IsRepositioningUp( bot, brain ) )
		reason = "up"
	else if ( IsGapAhead( bot, d, BOT_WR_GAP_AHEAD ) )
		reason = "gap"
	else if ( flat > BOT_WALLRUN_MIN_DIST && RandomFloat( 0.0, 1.0 ) < ( brain.patrolElevation >= BOT_VANTAGE_MIN_ELEVATION ? 1.0 : brain.wallLove * WallrunStyleFactor( brain ) )
		* brain.lethality.pilot.wallrunScale )
		reason = "long"
	else
		return false

	local best = null
	local bestScore = 0.0
	foreach ( side in [ Vector( d.y, -d.x, 0 ), Vector( -d.y, d.x, 0 ) ] )
	{
		local wall = ProbeWallrunWall( bot, origin, d, side )
		if ( wall == null )
			continue
		if ( brain.wrBadWall != null && now < brain.wrBadUntil && Distance( wall.point, brain.wrBadWall ) < BOT_WR_BAD_WALL_RADIUS )
			continue
		local runStart = wall.point + wall.normal * BOT_WR_WALL_OFFSET
		local runEnd = runStart + wall.along * BOT_WR_RUN_LENGTH
		// The run must take us closer to where we're going (for height, just not away from it).
		local progress = flat - Length2D( target - runEnd )
		if ( reason == "up" ? progress < 0.0 : progress < BOT_WR_RUN_LENGTH * BOT_WR_MIN_PROGRESS )
			continue
		if ( IsUnderRoof( runStart ) )
			continue
		if ( !CheckWallrunRoom( bot, wall ) )
			continue
		// Somewhere to come down past the end of it.
		if ( IsVoidAt( bot, runEnd + wall.along * BOT_WR_LAND_AHEAD ) )
			continue
		local score = progress - wall.lateral * 0.5
		if ( best == null || score > bestScore )
		{
			best = wall
			bestScore = score
		}
	}
	if ( best == null )
		return false

	brain.wrPhase = "approach"
	brain.wrReason = reason
	brain.wrExit = reason == "up" ? "ledge" : "goal"
	brain.wrInto = best.normal * -1.0
	brain.wrAlong = best.along
	brain.wrWallPoint = best.point
	brain.wrTarget = target
	brain.wrMoveDir = null
	brain.wrLookDir = null
	brain.wrKickDir = null
	brain.wrPhaseStart = now
	brain.wrChain = 0
	brain.wrPlanDouble = false
	brain.wrJumped = false
	if ( BOT_DEBUG_WALLRUN )
		printt( "BotAI:", bot.GetPlayerName(), "wallrun planned:", reason, "- wall", best.lateral, "away, progress", bestScore )
	return true
}

// Flat normal of a wall within 64 units of the chest in one of dirs (first hit wins), or null.
function FindRunWallNormal( bot, dirs )
{
	local chest = bot.GetOrigin() + Vector( 0, 0, 40 )
	foreach ( dir in dirs )
	{
		local hit = TraceLine( chest, chest + dir * 64.0, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( hit.fraction >= 1.0 || hit.startSolid )
			continue
		local normal = Normalize2D( hit.surfaceNormal )
		if ( Length2D( normal ) > 0.5 )
			return normal
	}
	return null
}

// The wall we're on has this flat normal: into it, and along it the way we're moving.
function SetWallrunWall( brain, normal, vel )
{
	brain.wrInto = normal * -1.0
	local along = Normalize2D( vel - normal * Dot2D( vel, normal ) )
	if ( Length2D( along ) > 0.5 )
		brain.wrAlong = along
	else if ( brain.wrAlong == null )
		brain.wrAlong = Vector( -normal.y, normal.x, 0 )
}

// On a wall we didn't plan for (fell / jumped onto it): take it over as a run. True if the wall was found.
function WallrunAdopt( bot, brain, moveDir )
{
	local vel = bot.GetVelocity()
	local v = Normalize2D( vel )
	if ( Length2D( v ) < 0.5 )
		return false
	local right = Vector( v.y, -v.x, 0 )
	local normal = FindRunWallNormal( bot, [ right, right * -1.0 ] )
	if ( normal == null )
		return false
	SetWallrunWall( brain, normal, vel )
	brain.wrPhase = "run"
	brain.wrRunStart = brain.wallrunStartTime
	brain.wrReason = "adopted"
	brain.wrExit = "goal"
	brain.wrChain = 1
	brain.wrPlanDouble = false
	brain.wrWallPoint = bot.GetOrigin() + Vector( 0, 0, 48 )
	brain.wrTarget = GetWallrunSteerTarget( bot, brain, moveDir )
	return true
}

// A wall facing ours across the gap (an alley), close enough to hop over to.
function FindHopWall( bot, brain )
{
	local away = brain.wrInto * -1.0
	local p = bot.GetOrigin() + Vector( 0, 0, 40 ) + brain.wrAlong * 64.0
	local hit = TraceLine( p, p + away * BOT_WR_HOP_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	return hit.fraction < 1.0 && !hit.startSolid && Dot2D( Normalize2D( hit.surfaceNormal ), away ) < -0.85
}

// Kick-off direction towards toTarget, always pushing off the wall at least a bit; null if the
// target is behind the wall (kicking off would only take us away from it).
function GetWallrunKickDir( brain, toTarget )
{
	local away = brain.wrInto * -1.0
	local dir = Normalize2D( toTarget )
	if ( Length2D( dir ) < 0.5 )
		dir = brain.wrAlong
	local a = Dot2D( dir, away )
	if ( a < -0.5 )
		return null
	return Normalize2D( ( dir - away * a ) + away * max( a, BOT_WR_KICK_AWAY ) )
}

// The plan is over: result is "done" / "missed" / "timeout" / "void" / "aborted" / "error". A wall
// we failed to get onto isn't planned again for a while; the stuck checks start over from here.
function ResetWallrunPlan( bot, brain, result )
{
	if ( brain.wrPhase == "none" )
		return
	local now = Time()
	if ( BOT_DEBUG_WALLRUN )
		printt( "BotAI:", bot.GetPlayerName(), "wallrun", brain.wrReason, "ended in phase", brain.wrPhase, "-", result, "after", brain.wrChain, "walls" )
	local failed = result == "missed" || result == "timeout" || result == "void"
	if ( failed && brain.wrWallPoint != null )
	{
		brain.wrBadWall = brain.wrWallPoint
		brain.wrBadUntil = now + BOT_WR_BAD_WALL_TIME
	}
	brain.wrPhase = "none"
	brain.wrReason = null
	brain.wrExit = null
	brain.wrInto = null
	brain.wrAlong = null
	brain.wrWallPoint = null
	brain.wrTarget = null
	brain.wrMoveDir = null
	brain.wrLookDir = null
	brain.wrKickDir = null
	brain.wrChain = 0
	brain.wrPlanDouble = false
	brain.wrJumped = false
	brain.wrNextPlan = now + ( failed ? BOT_WR_FAIL_COOLDOWN : BOT_WR_PLAN_INTERVAL )
	brain.wpProgressIndex = -1
	brain.lastProgressPos = bot.GetOrigin()
	brain.lastProgressTime = now
	// Landed somewhere else than the route expected: find the way on from here.
	if ( result == "done" )
		brain.nextRepathTime = 0.0
}

// Kick off the wall in dir: jump now, steer that way in the air.
function StartWallrunKick( brain, dir, now )
{
	brain.wrKickDir = dir
	brain.wrPhase = "kick"
	brain.wrPhaseStart = now
	brain.wrMoveDir = dir
	brain.wrLookDir = dir
}

function UpdateWallrun( bot, brain, moveDir )
{
	local now = Time()
	// Not run for a while (a rodeo, a fight, a climb): whatever the plan was, it's out of date.
	if ( brain.wrPhase != "none" && now - brain.wrLastTick > BOT_WR_STALE )
		ResetWallrunPlan( bot, brain, "aborted" )
	brain.wrLastTick = now

	local origin = bot.GetOrigin()
	local vel = bot.GetVelocity()
	local wallRunning = bot.IsWallRunning()
	local onFoot = bot.IsOnGround() && !wallRunning
	// (UpdateParkour / UpdateCombatJumps keep these too; whichever runs first this tick sets them.)
	if ( wallRunning && !brain.wasWallRunning )
	{
		brain.wallrunStartTime = now
		brain.wallrunHopAfter = RandomFloat( 0.6, 1.4 )
	}
	brain.wasWallRunning = wallRunning
	if ( wallRunning )
	{
		brain.usedDoubleJump = false	// touching a wall gives the double jump back
		if ( BOT_DEBUG_WALLRUN && !file.wrGroundLogged && bot.IsOnGround() )
		{
			file.wrGroundLogged = true
			printt( "BotAI:", bot.GetPlayerName(), "IsOnGround() is true while wallrunning" )
		}
	}

	if ( brain.wrPhase == "none" )
	{
		if ( wallRunning )
		{
			// Near doors / indoors UpdateParkour gets us off the wall instead.
			if ( brain.careful || !WallrunAdopt( bot, brain, moveDir ) )
				return 0
		}
		else if ( onFoot && now >= brain.wrNextPlan )
		{
			brain.wrNextPlan = now + ( WantsHigherGround( bot, brain ) ? BOT_WR_PLAN_INTERVAL_UP : BOT_WR_PLAN_INTERVAL )
			if ( !PlanWallrun( bot, brain, moveDir ) )
				return 0
		}
		else
			return 0
	}

	// Running in at the wall at an angle, and jumping onto it from the right distance.
	if ( brain.wrPhase == "approach" )
	{
		if ( wallRunning )
		{
			brain.wrPhase = "run"
			brain.wrRunStart = now
			brain.wrChain = 1
		}
		else if ( !onFoot )
		{
			brain.wrPhase = "air"
			brain.wrPhaseStart = now
		}
		else
		{
			local lateral = Dot2D( brain.wrWallPoint - origin, brain.wrInto )
			local passed = Dot2D( origin - brain.wrWallPoint, brain.wrAlong ) > BOT_WR_RUN_LENGTH * 0.5
			if ( lateral < -16.0 || passed || now - brain.wrPhaseStart > BOT_WR_APPROACH_TIME )
			{
				ResetWallrunPlan( bot, brain, "timeout" )
				return 0
			}
			local angle = ( lateral > BOT_WR_FAR_LATERAL ? BOT_WR_APPROACH_ANGLE_FAR : BOT_WR_APPROACH_ANGLE ) * ( PI / 180.0 )
			brain.wrMoveDir = brain.wrAlong * cos( angle ) + brain.wrInto * sin( angle )
			brain.wrLookDir = brain.wrMoveDir
			if ( lateral <= WallrunJumpDist( bot, brain.wrInto ) && Length2D( vel ) > BOT_WR_MIN_SPEED )
			{
				brain.wrPhase = "air"
				brain.wrPhaseStart = now
				brain.wrJumped = true
				brain.usedDoubleJump = false
				return BOT_IN_JUMP
			}
			return 0
		}
	}

	// Jumped: steer onto the wall, double jumping if we're dropping short of it.
	if ( brain.wrPhase == "air" )
	{
		if ( wallRunning )
		{
			brain.wrPhase = "run"
			brain.wrRunStart = now
			brain.wrChain++
		}
		else
		{
			local inAir = now - brain.wrPhaseStart
			if ( ( onFoot && inAir > 0.15 ) || inAir > BOT_WR_LATCH_TIME )
			{
				// (Off the ground without our jump, a step or a bump: not the wall's fault.)
				ResetWallrunPlan( bot, brain, brain.wrJumped ? "missed" : "aborted" )
				return 0
			}
			brain.wrMoveDir = Normalize2D( brain.wrAlong + brain.wrInto * BOT_WR_AIR_LEAN )
			brain.wrLookDir = brain.wrAlong
			local lateral = Dot2D( brain.wrWallPoint - origin, brain.wrInto )
			// Without our jump only over a real drop (off an edge), not stepping down a stair.
			if ( lateral > 24.0 && !brain.usedDoubleJump && vel.z < 0.0 && ( brain.wrJumped
				|| TraceLine( origin, origin - Vector( 0, 0, 96 ), bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction >= 1.0 ) )
			{
				brain.usedDoubleJump = true
				return BOT_IN_JUMP
			}
			return 0
		}
	}

	// On the wall: run along it leaning in, then kick off towards the route (or hop to a facing wall).
	if ( brain.wrPhase == "run" )
	{
		if ( !wallRunning )
		{
			if ( onFoot )
			{
				ResetWallrunPlan( bot, brain, "done" )
				return 0
			}
			// Fell off (the wall ended): carry on the way we're flying.
			local flying = Normalize2D( vel )
			StartWallrunKick( brain, Length2D( flying ) > 0.5 ? flying : brain.wrAlong, now )
			return 0
		}

		// Follow the wall as it bends; nothing beside us or just ahead = it ends here.
		local normal = FindRunWallNormal( bot, [ brain.wrInto ] )
		local wallEnds = normal == null
		if ( normal != null )
		{
			if ( Length2D( vel ) > 50.0 )
				SetWallrunWall( brain, normal, vel )
			else
				brain.wrInto = normal * -1.0
			local ahead = origin + Vector( 0, 0, 40 ) + brain.wrAlong * BOT_WR_END_CHECK
			wallEnds = HasClearLine( bot, ahead, ahead + brain.wrInto * 64.0 )
		}

		brain.wrTarget = GetWallrunSteerTarget( bot, brain, moveDir )
		local toTarget = brain.wrTarget - origin
		local targetAhead = Dot2D( toTarget, brain.wrAlong )
		local ride = now - brain.wrRunStart
		brain.wrMoveDir = Normalize2D( brain.wrAlong + brain.wrInto * BOT_WR_LEAN )
		brain.wrLookDir = brain.wrAlong

		// A door / indoors coming up: off the wall now, to walk in on the ground.
		if ( brain.careful )
		{
			local dir = GetWallrunKickDir( brain, toTarget )
			if ( dir != null && !IsVoidAt( bot, origin + dir * BOT_WR_KICK_REACH ) )
			{
				brain.wrPlanDouble = false
				StartWallrunKick( brain, dir, now )
				return BOT_IN_JUMP
			}
			ResetWallrunPlan( bot, brain, "aborted" )
			return 0
		}

		if ( ride < BOT_WR_MIN_RUN && !wallEnds )
			return 0

		// An alley: hop across to the facing wall and keep going on that one.
		if ( now >= brain.wrNextHopCheck && brain.wrChain < BOT_WR_MAX_CHAIN && ride > 0.4 && targetAhead > BOT_WR_KICK_AHEAD * 2.0 )
		{
			brain.wrNextHopCheck = now + BOT_WR_HOP_CHECK
			if ( FindHopWall( bot, brain ) )
			{
				brain.wrExit = "hop"
				brain.wrPlanDouble = false
				StartWallrunKick( brain, Normalize2D( brain.wrAlong * 0.8 - brain.wrInto * 0.6 ), now )
				return BOT_IN_JUMP
			}
		}

		// The wall ends, we've been on it long enough, or the route leaves it: kick off towards
		// the route, double jumping on unless the way on is down. Never into the void: then we
		// ride it out instead.
		if ( wallEnds || ride > BOT_WR_MAX_RUN || targetAhead < BOT_WR_KICK_AHEAD )
		{
			local dir = GetWallrunKickDir( brain, toTarget )
			if ( dir != null && !IsVoidAt( bot, origin + dir * BOT_WR_KICK_REACH ) )
			{
				brain.wrPlanDouble = toTarget.z > -64.0
				StartWallrunKick( brain, dir, now )
				return BOT_IN_JUMP
			}
		}
		return 0
	}

	// Off the wall: fly the kick direction until we land or catch the next wall.
	if ( brain.wrPhase == "kick" )
	{
		local sinceKick = now - brain.wrPhaseStart
		if ( wallRunning && sinceKick > 0.2 )
		{
			// The next wall (hopped across, or caught on the way): on the side we pushed off towards
			// first, else whichever side it is.
			local normal = FindRunWallNormal( bot, [ brain.wrInto * -1.0 ] )
			if ( normal == null )
			{
				local v = Normalize2D( vel )
				local right = Vector( v.y, -v.x, 0 )
				normal = FindRunWallNormal( bot, [ right, right * -1.0 ] )
			}
			if ( normal != null )
				SetWallrunWall( brain, normal, vel )
			brain.wrPhase = "run"
			brain.wrRunStart = now
			brain.wrChain++
			brain.wrExit = "goal"
			brain.wrMoveDir = Normalize2D( brain.wrAlong + brain.wrInto * BOT_WR_LEAN )
			brain.wrLookDir = brain.wrAlong
			return 0
		}
		if ( onFoot || sinceKick > 1.5 )
		{
			ResetWallrunPlan( bot, brain, "done" )
			return 0
		}
		brain.wrMoveDir = brain.wrKickDir
		brain.wrLookDir = brain.wrKickDir
		// (Not while still on the wall: that press would be another wall jump.)
		if ( wallRunning )
			return 0
		if ( brain.wrPlanDouble && !brain.usedDoubleJump && vel.z < 60.0 )
		{
			brain.usedDoubleJump = true
			brain.wrPlanDouble = false
			return BOT_IN_JUMP
		}
		// Hopping across: the double jump carries us the rest of the way to the facing wall.
		if ( brain.wrExit == "hop" && !brain.usedDoubleJump && vel.z < -60.0 )
		{
			brain.usedDoubleJump = true
			return BOT_IN_JUMP
		}
		return 0
	}
	return 0
}

function UpdateParkour( bot, brain, moveDir, forward )
{
	local now = Time()
	local wallRunning = bot.IsWallRunning()
	if ( wallRunning && !brain.wasWallRunning )
	{
		brain.wallrunStartTime = now
		brain.wallrunHopAfter = RandomFloat( 0.6, 1.4 )
	}
	brain.wasWallRunning = wallRunning

	local travelling = moveDir != null && forward > 0.3

	// A roof-to-roof jump with a landing found (see GetRoofRunDir) has its own jumping, a wall touched
	// on the way included (kicked off towards the landing, not left whenever the route says).
	if ( brain.roofHop != null )
		return RoofHopButtons( bot, brain )

	// First: IsOnGround can be true on a wall too, so the wall is checked before the ground.
	// On a wall we didn't plan (planned ones are run by UpdateWallrun, and parkour is off then):
	// kick off once the route leaves the wall (waypoint close or above us), or right away near a
	// door, to walk in on the ground. Touching a wall gives the double jump back.
	if ( wallRunning )
	{
		brain.usedDoubleJump = false
		if ( !travelling )
			return 0
		// Just kicked off this wall: still leaving it (another press now would be a second wall jump).
		if ( brain.wallKickUpUntil - now > BOT_WALL_KICK_UP_TIME - 0.2 )
			return 0
		// The way on is above us (the next waypoint up there, or a goal / target up high): ride the
		// wall up to the top of the run, then kick off up towards it (the move input steers the
		// kick that way) and keep the double jump the wall gave back for the top of the kick (below),
		// so the pair takes us up there instead of just dropping off the wall.
		if ( !brain.careful && ( moveDir.z > 48.0 || WantsHigherGround( bot, brain ) ) )
		{
			local ride = now - brain.wallrunStartTime
			if ( ride < 0.6 && !( ride > 0.15 && bot.GetVelocity().z < 40.0 ) )
				return 0
			brain.wallKickUpUntil = now + BOT_WALL_KICK_UP_TIME
			return BOT_IN_JUMP
		}
		if ( brain.careful || Length2D( moveDir ) < 150.0 )
			return BOT_IN_JUMP
		return 0
	}

	// Kicked up off a wall towards a way on above (see above): the double jump goes at the top of
	// the kick while the way on is still above, not right away on the way up (the one further
	// down would spend it there, where it adds next to nothing).
	// (Not travelling any more, a fight or a stop: the rest of parkour isn't held off for it.)
	if ( BotOnFoot( bot ) || !travelling )
		brain.wallKickUpUntil = 0.0
	else if ( brain.wallKickUpUntil > now )
	{
		if ( !brain.usedDoubleJump && bot.GetVelocity().z < BOT_CLIMB_DOUBLE_VZ && travelling
			&& ( moveDir.z > 24.0 || WantsHigherGround( bot, brain ) ) )
		{
			brain.usedDoubleJump = true
			brain.wallKickUpUntil = 0.0
			printt( "BotAI:", bot.GetPlayerName(), "wall kick + double jump up to the way on" )
			return BOT_IN_JUMP
		}
		return 0
	}

	if ( bot.IsOnGround() )
	{
		brain.usedDoubleJump = false
		brain.planGapDouble = false

		// Running at a roof edge or a ledge over a drop: leap it (and double jump across) instead
		// of stepping off, so bots cross from one building to the next. Never a leap that ends in
		// the void (open map edges), whatever is just past the edge.
		if ( travelling && forward > 0.6 && !brain.careful && Length2D( bot.GetVelocity() ) > 200.0 && IsGapAhead( bot, moveDir ) )
		{
			local leapDir = Normalize2D( moveDir )
			local origin = bot.GetOrigin()
			if ( !IsVoidAt( bot, origin + leapDir * 260.0 ) && !IsVoidAt( bot, origin + leapDir * 420.0 ) )
			{
				brain.planGapDouble = true
				return BOT_IN_JUMP
			}
		}

		if ( travelling )
		{
			// Next waypoint is above us: jump to climb onto it.
			// (Up a wall on the evac run: from close to it, the climb code didn't take it.)
			if ( moveDir.z > 48.0 && Length2D( moveDir ) < ( brain.evacClimbAhead ? 130.0 : 250.0 ) )
				return BOT_IN_JUMP

			// Something knee-high in the way: hop it.
			if ( IsObstacleAhead( bot, moveDir ) )
				return BOT_IN_JUMP
		}

		// (Jumping onto walls while travelling is planned, see PlanWallrun.)
		return 0
	}

	// Airborne: double jump if we still need height. Near doors only for a real ledge right ahead
	// (a doorway node sitting a little higher used to trigger double jumps into the door frame).
	// Gap leap: second jump near the top of the arc if there's still nothing below ahead.
	if ( brain.planGapDouble && !brain.usedDoubleJump && bot.GetVelocity().z < 40.0 && IsGapAhead( bot, bot.GetVelocity() ) )
	{
		brain.usedDoubleJump = true
		brain.planGapDouble = false
		return BOT_IN_JUMP
	}

	if ( !brain.usedDoubleJump )
	{
		local needHeight = travelling && ( brain.careful ? ( moveDir.z > 64.0 && Length2D( moveDir ) < 200.0 ) : moveDir.z > 24.0 )
		// (Up a wall on the evac run, at the top of the jump: right after takeoff it adds next to nothing.)
		if ( needHeight && ( !( brain.evacClimbAhead || IsClimbingToRoofSpot( bot, brain ) ) || bot.GetVelocity().z < BOT_CLIMB_DOUBLE_VZ ) )
		{
			brain.usedDoubleJump = true
			return BOT_IN_JUMP
		}
	}

	return 0
}

// Where a pilot runs during a gunfight (world space; the aim stays on the target):
// along a wall if one is at hand, otherwise circling the target while holding its preferred range.
function GetPilotCombatMove( bot, brain, targetIsTitan )
{
	local origin = bot.GetOrigin()
	local toTarget = brain.target.GetOrigin() - origin
	local dist = max( Length2D( toTarget ), 1.0 )
	local dir = Vector( toTarget.x / dist, toTarget.y / dist, 0 )
	// Grunts and spectres are no match for a pilot: push right in on them (shooting on the way,
	// kicking when close) instead of trading shots from cover like against another pilot. Not on what flies,
	// nor on a dangerous group the bot is keeping back from (see WantsNPCStandoff): weapon range, as with a pilot.
	local vsInfantry = !targetIsTitan && !brain.target.IsPlayer() && !IsFOAirTarget( brain.target )
		&& !( brain.npcStandoff && Time() < brain.npcFightUntil )
	// A suicide spectre: never let it close in. Back off while side-stepping (it runs straight at
	// us), hold and shoot once it's far enough.
	if ( IsBotSuicideSpectre( brain.target ) )
	{
		brain.combatWallSeen = false
		if ( Time() > brain.nextStrafeFlip )
		{
			brain.strafeDir = -brain.strafeDir
			brain.nextStrafeFlip = Time() + RandomFloat( BOT_COMBAT_STRAFE_MIN, BOT_COMBAT_STRAFE_MAX )
		}
		local sidestep = Vector( -dir.y, dir.x, 0 ) * brain.strafeDir
		if ( dist < BOT_SUICIDE_KEEP_DIST )
			return sidestep * 0.5 - dir
		brain.combatHold = true
		return sidestep
	}
	local preferred = targetIsTitan ? BOT_AT_PREFERRED_DIST : ( vsInfantry ? BOT_PILOT_RANGE_MIN : GetPilotPreferredDist( bot, brain ) )
	local closeIn = dist > preferred

	// Up on a roof over a target below: keep the height, side-stepping along the roof, never closing
	// in (that walked us off the edge, down to its level). The caller keeps us off the edge.
	if ( toTarget.z < -BOT_ELEVATED_TARGET_HEIGHT && !bot.IsWallRunning() && IsBotUpHigh( bot, brain ) )
	{
		brain.combatHold = true
		brain.combatWallSeen = false
		if ( Time() > brain.nextStrafeFlip )
		{
			brain.strafeDir = -brain.strafeDir
			brain.nextStrafeFlip = Time() + RandomFloat( BOT_COMBAT_STRAFE_MIN, BOT_COMBAT_STRAFE_MAX )
		}
		return Vector( -dir.y, dir.x, 0 ) * brain.strafeDir
	}

	// Up on a roof or a high ledge: from right underneath, the roof edge hides it, and circling or
	// running along the building's wall (below) only kept us there, out of sight. Back off, side-
	// stepping, until there's an angle up past the edge (the titans' version: GetTitanCombatMove).
	local above = toTarget.z
	if ( !targetIsTitan && above > BOT_ELEVATED_TARGET_HEIGHT && !bot.IsWallRunning() )
	{
		local standoff = min( above * BOT_ELEVATED_STANDOFF_SCALE, BOT_ELEVATED_STANDOFF_MAX )
		if ( dist < standoff - BOT_COMBAT_RANGE_SLACK * 0.5 )
		{
			if ( Time() > brain.nextStrafeFlip )
			{
				brain.strafeDir = -brain.strafeDir
				brain.nextStrafeFlip = Time() + RandomFloat( BOT_COMBAT_STRAFE_MIN, BOT_COMBAT_STRAFE_MAX )
			}
			brain.combatWallSeen = false
			return Vector( -dir.y, dir.x, 0 ) * brain.strafeDir * 0.5 - dir
		}
		// Far enough out: don't close back in under it either.
		preferred = max( preferred, standoff )
		closeIn = dist > preferred
	}

	// At range and not being hit: plant and shoot. Side-step slowly and only drift towards the
	// preferred range; no walls, no hops (the caller scales this down to a walk).
	if ( !vsInfantry && dist > BOT_HOLD_DIST && Time() > brain.underFireUntil && !bot.IsWallRunning() )
	{
		brain.combatHold = true
		brain.combatWallSeen = false
		if ( Time() > brain.nextStrafeFlip )
		{
			brain.strafeDir = -brain.strafeDir
			brain.nextStrafeFlip = Time() + RandomFloat( BOT_COMBAT_STRAFE_MIN, BOT_COMBAT_STRAFE_MAX )
		}
		// Too far: walk in. Closer than we'd like: stand our ground (no backpedalling away),
		// except from a titan: give ground to keep it at anti-titan range.
		local holdRadial = dist > preferred + BOT_COMBAT_RANGE_SLACK * 2 ? 1.0 : 0.0
		if ( targetIsTitan && dist < preferred - BOT_COMBAT_RANGE_SLACK )
			holdRadial = -BOT_COMBAT_RADIAL_SPEED
		else if ( !targetIsTitan && dist < preferred * BOT_SNIPE_BACK_OFF && IsBotSniperWeapon( bot.GetActiveWeapon() ) )
			holdRadial = -BOT_COMBAT_RADIAL_SPEED
		return Vector( -dir.y, dir.x, 0 ) * brain.strafeDir + dir * holdRadial
	}

	// Already on a wall: keep riding it the way we're going.
	if ( bot.IsWallRunning() )
	{
		local velocity = bot.GetVelocity()
		local speed = Length2D( velocity )
		if ( speed > 50.0 )
			return Vector( velocity.x / speed, velocity.y / speed, 0 )
	}

	if ( Time() > brain.nextStrafeFlip )
	{
		brain.strafeDir = -brain.strafeDir
		brain.nextStrafeFlip = Time() + RandomFloat( BOT_COMBAT_STRAFE_MIN, BOT_COMBAT_STRAFE_MAX )
	}
	local perp = Vector( -dir.y, dir.x, 0 ) * brain.strafeDir

	// A wall to either side of the line to the target: run along it (towards the target when
	// far, sideways around it otherwise) with a slight lean into it; the combat jumps put us on it.
	// Not near doors or indoors, where the "walls" are door frames and corridor corners.
	local wallSide = brain.careful ? null : FindWallAlong( bot, perp, BOT_WALL_COMBAT_DIST * brain.wallLove )
	brain.combatWallSeen = wallSide != null
	if ( wallSide != null )
	{
		// A titan right on us: along the wall but backing off, never running in under its feet.
		if ( targetIsTitan && dist < BOT_TITAN_TOO_CLOSE_DIST )
			return perp - dir * BOT_COMBAT_RADIAL_SPEED + wallSide * BOT_COMBAT_WALL_LEAN
		local along = closeIn ? dir : perp
		return along + wallSide * BOT_COMBAT_WALL_LEAN
	}

	// Open ground: circle the target, closing in when too far. Only backs off when the enemy
	// is right on top of a long-range weapon; otherwise a closer enemy is just fought.
	local radial = 0.0
	if ( dist > preferred + BOT_COMBAT_RANGE_SLACK )
		radial = BOT_COMBAT_RADIAL_SPEED
	else if ( targetIsTitan && dist < preferred - BOT_COMBAT_RANGE_SLACK )
		radial = -BOT_COMBAT_RADIAL_SPEED	// a titan closing in: keep the distance, it stomps and punches
	else if ( dist < preferred * BOT_BACKOFF_FRACTION && preferred > BOT_BACKOFF_MIN_PREFERRED )
		radial = -BOT_COMBAT_RADIAL_SPEED * 0.5
	return perp + dir * radial
}

// The range this titan fights from, inside its main weapon's damage band (file.titanWeaponRanges,
// else the weapon file's falloff distances). Rolled again only when the weapon changes, so each bot
// keeps its own spot in the band.
function UpdateTitanPreferredDist( bot, brain )
{
	local weapon = bot.GetActiveWeapon()
	if ( !IsValid( weapon ) )
		return brain.titanPreferredDist
	local weaponClass = BotWeaponClass( weapon )
	if ( weaponClass == brain.titanRangeClass )
		return brain.titanPreferredDist
	brain.titanRangeClass = weaponClass

	local band = null
	if ( weaponClass in file.titanWeaponRanges )
		band = file.titanWeaponRanges[ weaponClass ]
	else
	{
		local ranges = GetWeaponRanges( weapon )
		band = { min = BotClamp( ranges.near * 0.6, 250.0, 1500.0 ), max = BotClamp( ranges.near, 400.0, 2000.0 ) }
		if ( band.max < band.min )
			band.max = band.min
	}
	brain.titanPreferredDist = RandomFloat( band.min, band.max )
	// Low lethality: sloppier about staying inside the weapon's band.
	local jitter = brain.lethality.titan.rangeJitter
	if ( jitter > 0.0 )
		brain.titanPreferredDist *= RandomFloat( 1.0 - jitter, 1.0 + jitter )
	return brain.titanPreferredDist
}

// Where a titan moves in a fight (world space; the aim stays on the target): circle the target
// while closing to its preferred range, and charge in for the punch when the target is weak.
function GetTitanCombatMove( bot, brain )
{
	local target = brain.target
	local toTarget = target.GetOrigin() - bot.GetOrigin()
	local dist = max( Length2D( toTarget ), 1.0 )
	local dir = Vector( toTarget.x / dist, toTarget.y / dist, 0 )

	// Orbit the target in one direction for a while (not a side-to-side shuffle), and pick the
	// direction that takes us away from friendly titans fighting the same fight.
	if ( Time() > brain.nextStrafeFlip )
	{
		brain.strafeDir = ChooseTitanOrbitDir( bot, dir, -brain.strafeDir )
		brain.nextStrafeFlip = Time() + RandomFloat( BOT_TITAN_ORBIT_MIN, BOT_TITAN_ORBIT_MAX )
	}
	local perp = Vector( -dir.y, dir.x, 0 ) * brain.strafeDir

	local preferred = brain.titanPreferredDist
	local targetFrac = target.GetHealth().tofloat() / max( target.GetMaxHealth(), 1 )
	local ownFrac = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )
	local heightDiff = target.GetOrigin().z - bot.GetOrigin().z
	if ( !IsTitanEntity( target ) && heightDiff > BOT_MELEE_MAX_HEIGHT_DIFF && !brain.swatting )
	{
		// A pilot up on a roof or a ledge: no punching that. Back off far enough to get an angle
		// on it instead of standing underneath.
		preferred = max( preferred, BOT_TITAN_ELEVATED_TARGET_DIST )
	}
	else if ( IsBotSuicideSpectre( target ) )
	{
		// Its blast takes a big bite out of a titan: shot from range, never walked up to and punched.
		preferred = max( preferred, BOT_SUICIDE_KEEP_DIST_TITAN )
	}
	else if ( IsBotNukeTitan( target ) )
	{
		// Doomed, it goes nuclear next to the nearest player titan: worn down from range.
		preferred = max( preferred, BOT_FD_NUKE_KEEP_DIST )
	}
	else
	{
		local wantsPunch = TitanMeleeAllowed( brain, target )
			&& ( !IsTitanEntity( target ) || targetFrac < brain.lethality.titan.pressHealth || targetFrac < ownFrac )
		if ( wantsPunch && Time() > brain.meleeBlockedUntil )
			preferred = BOT_TITAN_MELEE_RUSH_DIST * 0.8
	}
	// Just got stuck charging in (see TitanStuckResponse): hold range for a while instead.
	if ( Time() < brain.titanBackOffUntil && !brain.swatting )
		preferred = max( preferred, IsTitanEntity( target ) ? BOT_TITAN_RANGE_MAX : BOT_TITAN_ELEVATED_TARGET_DIST )

	local radial = 0.0
	if ( dist > preferred + BOT_COMBAT_RANGE_SLACK )
		radial = 1.0
	else if ( dist < preferred - BOT_COMBAT_RANGE_SLACK )
		radial = -0.6
	return perp * 0.8 + dir * radial
}

// Orbit direction (1 / -1, see GetTitanCombatMove) away from the nearest friendly titan,
// or `fallback` when there is none nearby.
function ChooseTitanOrbitDir( bot, dirToTarget, fallback )
{
	local origin = bot.GetOrigin()
	local nearest = null
	local nearestDist = 0.0
	foreach ( ally in GetTitansOfTeam( OwnSide( bot ), origin, BOT_TITAN_COMBAT_SPACING_DIST * 1.5 ) )
	{
		if ( ally == bot )
			continue
		local dist = Distance( origin, ally.GetOrigin() )
		if ( nearest == null || dist < nearestDist )
		{
			nearest = ally
			nearestDist = dist
		}
	}
	if ( nearest == null )
		return fallback
	local perp = Vector( -dirToTarget.y, dirToTarget.x, 0 )
	return ( nearest.GetOrigin() - origin ).Dot( perp ) > 0.0 ? -1.0 : 1.0
}

// Away from friendly titans inside radius, stronger the closer they are; null if none.
// Wider in a fight, so a team of titans spreads around its target instead of standing in a pile.
function GetTitanSpacingPush( bot, radius = BOT_TITAN_SPACING_DIST )
{
	local origin = bot.GetOrigin()
	local push = Vector( 0, 0, 0 )
	local found = false
	foreach ( ally in GetTitansOfTeam( OwnSide( bot ), origin, radius ) )
	{
		if ( ally == bot )
			continue
		local away = origin - ally.GetOrigin()
		local dist = Length2D( away )
		if ( dist >= radius )
			continue
		if ( dist < 1.0 )
		{
			// Right on top of each other: pick a side.
			away = bot.GetRightVector()
			dist = 1.0
		}
		local weight = 1.0 - dist / radius
		push = push + Vector( away.x / dist, away.y / dist, 0 ) * weight
		found = true
	}
	return found ? push : null
}

// Titans bunched up with other friendly titans in a fight: some break off and come back from
// a new angle (same idea as UpdateReposition for pilots; the titan keeps shooting on the way).
function UpdateTitanReposition( bot, brain, hasVisibleTarget )
{
	local now = Time()
	if ( now < brain.repositionUntil )
	{
		if ( brain.repositionPoint == null || Distance( bot.GetOrigin(), brain.repositionPoint ) < BOT_FLANK_REACHED )
			brain.repositionUntil = 0.0
		return
	}
	if ( !hasVisibleTarget || now < brain.nextBrawlCheck || now < brain.nextRepositionTime )
		return
	brain.nextBrawlCheck = now + BOT_BRAWL_CHECK_INTERVAL

	// The list includes this bot's own titan.
	local allies = GetTitansOfTeam( OwnSide( bot ), bot.GetOrigin(), BOT_TITAN_BUNCHED_DIST ).len() - 1
	if ( allies < 1 || RandomInt( 100 ) >= BOT_TITAN_REPOSITION_CHANCE )
		return

	local point = ChooseRepositionPoint( bot, brain, brain.target.GetOrigin() )
	if ( point == null )
		return
	brain.repositionPoint = point.pos
	brain.repositionUntil = now + BOT_REPOSITION_TIME
	brain.nextRepositionTime = now + BOT_REPOSITION_COOLDOWN
	brain.nextRepathTime = 0.0
}

// Titans out on our team minus titans out on the other (players in titans and auto-titans, map-wide).
function GetTeamTitanLead( bot )
{
	// Only two teams can be compared: everyone else's titans together always outnumber ours.
	if ( file.sidesMode != BOT_SIDES_TEAMS )
		return 0
	local team = bot.GetTeam()
	local origin = bot.GetOrigin()
	return GetTitansOfTeam( team, origin, -1 ).len() - GetTitansOfTeam( GetOtherTeam( team ), origin, -1 ).len()
}

// Titans of a team or side (see EnemySide; player titans and auto-titans) within radius of origin (-1 = whole map).
function GetTitansOfTeam( team, origin, radius )
{
	local titans = SideNPCs( "npc_titan", team, origin, radius.tointeger() )
	foreach ( player in SidePlayers( team ) )
	{
		if ( IsAlive( player ) && player.IsTitan() && ( radius < 0 || Distance( origin, player.GetOrigin() ) < radius ) )
			titans.append( player )
	}
	return titans
}

// Unit vector towards a wall within dist on the strafe side or the opposite side, or null.
function FindWallAlong( bot, perp, dist )
{
	local start = bot.GetOrigin() + Vector( 0, 0, 40 )
	foreach ( side in [ perp, perp * -1.0 ] )
	{
		if ( TraceLine( start, start + side * dist, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0 )
			return side
	}
	return null
}

// Gunfight movement for pilots: hop every so often (half the time with a double jump),
// jump onto walls that are right beside us, and hop off a wall after a moment on it.
function UpdateCombatJumps( bot, brain )
{
	local now = Time()
	local wallRunning = bot.IsWallRunning()
	if ( wallRunning && !brain.wasWallRunning )
	{
		brain.wallrunStartTime = now
		brain.wallrunHopAfter = RandomFloat( 0.6, 1.4 )
	}
	brain.wasWallRunning = wallRunning

	if ( wallRunning )
	{
		brain.usedDoubleJump = false	// touching a wall gives the double jump back
		return now - brain.wallrunStartTime > brain.wallrunHopAfter ? BOT_IN_JUMP : 0
	}

	// Holding a spot for a ranged shot, or fighting near a door / indoors: stay on the ground.
	if ( brain.combatHold || brain.careful )
		return 0

	if ( bot.IsOnGround() )
	{
		brain.usedDoubleJump = false
		if ( brain.combatWallSeen && IsWallBeside( bot ) )
			return BOT_IN_JUMP
		if ( now > brain.nextCombatHop )
		{
			brain.nextCombatHop = now + RandomFloat( BOT_COMBAT_HOP_MIN, BOT_COMBAT_HOP_MAX ) * brain.lethality.pilot.hopIntervalScale
			brain.planDoubleJump = RandomInt( 100 ) < brain.lethality.pilot.doubleJumpChance
			return BOT_IN_JUMP
		}
		return 0
	}

	// Near the top of the jump: double jump if planned, or to reach a wall we're heading for.
	if ( !brain.usedDoubleJump && bot.GetVelocity().z < 80.0 )
	{
		local reachWall = brain.combatWallSeen && FindWallSide( bot, BOT_WALL_AIR_DIST ) != 0
		if ( brain.planDoubleJump || reachWall )
		{
			brain.usedDoubleJump = true
			brain.planDoubleJump = false
			return BOT_IN_JUMP
		}
	}
	return 0
}

// Which side has a wall within dist: 1 = right, -1 = left, 0 = none (nearest wins).
function FindWallSide( bot, dist )
{
	local origin = bot.GetOrigin() + Vector( 0, 0, 40 )
	local right = bot.GetRightVector()
	local rightHit = TraceLine( origin, origin + right * dist, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction
	local leftHit = TraceLine( origin, origin - right * dist, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction
	if ( rightHit >= 1.0 && leftHit >= 1.0 )
		return 0
	return rightHit <= leftHit ? 1 : -1
}

function IsObstacleAhead( bot, moveDir )
{
	local length = Length2D( moveDir )
	if ( length < 1.0 )
		return false

	local dir = Vector( moveDir.x / length, moveDir.y / length, 0 )
	local origin = bot.GetOrigin()
	local knee = origin + Vector( 0, 0, 24 )
	local head = origin + Vector( 0, 0, 72 )
	local low = TraceLine( knee, knee + dir * BOT_OBSTACLE_CHECK_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	if ( low.fraction >= 1.0 )
		return false

	// Only jump if it's low enough to clear; a full wall is the pathing/stuck logic's problem.
	local high = TraceLine( head, head + dir * BOT_OBSTACLE_CHECK_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
	return high.fraction >= 1.0
}

function IsWallBeside( bot )
{
	local origin = bot.GetOrigin() + Vector( 0, 0, 40 )
	local right = bot.GetRightVector()
	foreach ( dir in [ right, right * -1 ] )
	{
		local result = TraceLine( origin, origin + dir * BOT_WALL_CHECK_DIST, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE )
		if ( result.fraction < 1.0 )
			return true
	}
	return false
}

//---------------------------------------------------------
// Aim and weapons
//---------------------------------------------------------
function AimAt( brain, from, to, addError )
{
	local angles = VectorToAngles( to - from )
	local desiredPitch = NormalizeYaw( angles.x )
	local desiredYaw = angles.y

	if ( addError )
	{
		desiredPitch += RandomFloat( -brain.skill.aimError, brain.skill.aimError ) * 0.5
		desiredYaw += RandomFloat( -brain.skill.aimError, brain.skill.aimError )
	}

	local turn = brain.skill.turnSpeed
	brain.yaw = NormalizeYaw( brain.yaw + BotClamp( NormalizeYaw( desiredYaw - brain.yaw ), -turn, turn ) )
	brain.pitch = BotClamp( brain.pitch + BotClamp( desiredPitch - brain.pitch, -turn, turn ), -89.0, 89.0 )
}

// Pilots travelling: turned the way they go, the head kept steady. Looking straight at each
// waypoint swung the view up and down on slopes and whenever the route changed.
function AimAlongPath( brain, moveDir )
{
	local turn = brain.skill.turnSpeed
	local flat = Length2D( moveDir )
	if ( flat >= 1.0 )
		brain.yaw = NormalizeYaw( brain.yaw + BotClamp( NormalizeYaw( VectorToAngles( moveDir ).y - brain.yaw ), -turn, turn ) )
	local pitch = -atan2( moveDir.z, max( flat, BOT_TRAVEL_LOOK_DIST ) ) * 180.0 / PI
	pitch = BotClamp( pitch, -BOT_TRAVEL_PITCH_MAX, BOT_TRAVEL_PITCH_MAX )
	brain.pitch = BotClamp( brain.pitch + BotClamp( ( pitch - brain.pitch ) * BOT_TRAVEL_PITCH_SMOOTH, -turn, turn ), -89.0, 89.0 )
}

// How far the view is off the direction `angles` (from VectorToAngles), in degrees, pitch included.
// The yaw alone overstated it for a target steeply above (up there, a few degrees of yaw are a hair
// on screen, so the trigger stayed off) and ignored a view still level with the wall under it.
function GetAimAngleOff( brain, angles )
{
	local pitch = NormalizeYaw( angles.x )
	local yawOff = fabs( NormalizeYaw( angles.y - brain.yaw ) ) * cos( pitch * PI / 180.0 )
	local pitchOff = fabs( pitch - brain.pitch )
	return max( yawOff, pitchOff )
}

function UpdateFiring( bot, brain, canShoot )
{
	if ( !canShoot || brain.gunless || Time() - brain.targetAcquiredTime < brain.reactionTime )
	{
		brain.firing = false
		return 0
	}

	// Hands off the trigger while a weapon switch plays out.
	if ( Time() - brain.weaponSwitchTime < BOT_WEAPON_DEPLOY_TIME )
	{
		brain.firing = false
		return 0
	}

	// Only shoot once on target, by this bot's own standard: trigger-happy ones open up while
	// still swinging onto the target, patient ones wait; everyone is pickier at long range.
	local inTitan = bot.IsTitan()
	local targetDist = Distance( bot.GetOrigin(), brain.target.GetOrigin() )
	local triggerAngle = min( brain.triggerAngle, brain.skill.triggerAngleMax )	// lethality cap (14 = none)
	if ( inTitan )
		triggerAngle = min( triggerAngle, BOT_TITAN_TRIGGER_ANGLE )
	local maxAngle = BotClamp( triggerAngle * 800.0 / max( targetDist, 1.0 ), 2.0, triggerAngle )
	// (A rider: the part of it AimAtTarget aims at, seen over the hull; its center is in the titan.
	// Same for a pilot whose head only shows over a roof's parapet, see UpdateTarget.)
	local aimPoint = brain.target.GetWorldSpaceCenter()
	if ( brain.targetAimOffset != null )
		aimPoint = brain.target.GetOrigin() + brain.targetAimOffset
	local toTarget = VectorToAngles( aimPoint - bot.EyePosition() )
	local angleOff = GetAimAngleOff( brain, toTarget )
	local onTarget = angleOff <= maxAngle

	local now = Time()
	local weapon = bot.GetActiveWeapon()
	if ( IsLauncherShotUnsafe( bot, brain, weapon ) )
	{
		brain.firing = false
		return 0
	}
	local fireMode = IsValid( weapon ) ? GetWeaponFireMode( weapon ) : null
	if ( fireMode == "charge" )
	{
		// Charge Rifle: start charging once roughly lined up and keep holding while the aim
		// settles (letting go early wastes the charge). Let go when the shot went off (the clip
		// dropped), when fully charged and on target, or after holding too long either way.
		if ( !brain.firing )
		{
			if ( now < brain.nextFireToggle || angleOff > BOT_AT_CHARGE_START_ANGLE )
				return 0
			brain.firing = true
			brain.chargeStart = now
			brain.chargeClip = weapon.GetWeaponPrimaryClipCount()
			brain.atAimingTime = now
			return BOT_IN_ATTACK
		}
		brain.atAimingTime = now
		local fired = weapon.GetWeaponPrimaryClipCount() < brain.chargeClip
		local charged = weapon.GetWeaponChargeFraction() >= 1.0
		if ( fired || now - brain.chargeStart > BOT_AT_CHARGE_MAX_HOLD || ( charged && onTarget ) )
		{
			brain.firing = false
			brain.nextFireToggle = now + BOT_AT_PAUSE
			return 0
		}
		return BOT_IN_ATTACK
	}

	// Archer: the sights are up (see UpdateAds) and it's locking on: that counts as aiming at
	// the titan, even before the crosshair is on it (keeps a peek out from cover going).
	if ( fireMode == "lock" && IsSmartAmmoLocking( weapon ) )
		brain.atAimingTime = now

	if ( fireMode == "smart" )
		return UpdateSmartPistolFiring( bot, brain, weapon, angleOff, onTarget, now )

	if ( fireMode == "spin" )
		return UpdateMinigunFiring( brain, weapon, angleOff, maxAngle, now )

	// Archer: a homing rocket, so it doesn't need the crosshair as tight as the onTarget check below.
	if ( fireMode == "lock" )
		return UpdateArcherFiring( bot, brain, weapon, angleOff, now )

	if ( fireMode == "sniper" && !inTitan )
		return UpdateSniperFiring( bot, brain, weapon, targetDist, now )

	// Arc Cannon / Railgun at an enemy titan: charged shots (null: fire as usual).
	if ( inTitan && IsValid( weapon ) )
	{
		local charged = UpdateTitanChargeFiring( bot, brain, weapon, onTarget, targetDist, now )
		if ( charged != null )
			return charged
	}

	if ( !onTarget )
	{
		brain.firing = false
		return 0
	}

	if ( fireMode == "guided" )
	{
		// Archer with guided missiles: no lock-on, the rocket follows the sights. Tap the trigger
		// only while aiming down sights (UpdateAds holds them), and keep the aim on the target.
		if ( !brain.wantAds || IsTooCloseForLauncher( bot, brain ) )
		{
			brain.firing = false
			return 0
		}
		brain.atAimingTime = now
		brain.firing = !brain.firing
		return brain.firing ? BOT_IN_ATTACK : 0
	}

	if ( Time() > brain.nextFireToggle )
	{
		brain.firing = !brain.firing
		local burst = brain.usingAntiTitan ? BOT_AT_BURST : brain.skill.burst * brain.burstScale
		local pause = brain.usingAntiTitan ? BOT_AT_PAUSE : brain.skill.pause * brain.pauseScale
		// Far away: shorter bursts with longer gaps, so recoil and spread reset between them.
		if ( !brain.usingAntiTitan && targetDist > BOT_HOLD_DIST * 1.5 )
		{
			burst *= 0.6
			pause *= 1.5
		}
		// No two bursts alike, and now and then a longer gap to re-settle the aim. In a titan:
		// long bursts, short gaps, no hesitating.
		burst *= RandomFloat( 0.6, 1.5 )
		pause *= RandomFloat( 0.6, 1.5 )
		if ( inTitan )
		{
			burst = max( burst, brain.skill.burst )
			pause *= BOT_TITAN_PAUSE_SCALE
		}
		else if ( !brain.firing && RandomInt( 100 ) < BOT_FIRE_HESITATE_CHANCE )
			pause += RandomFloat( 0.2, 0.6 )
		brain.nextFireToggle = Time() + ( brain.firing ? burst : pause )
	}
	if ( !brain.firing )
		return 0
	// Semi-auto weapons: press, release, press... for the length of the burst.
	if ( IsValid( weapon ) && IsSemiAutoWeapon( weapon ) )
	{
		brain.triggerPulse = !brain.triggerPulse
		return brain.triggerPulse ? BOT_IN_ATTACK : 0
	}
	return BOT_IN_ATTACK
}

// Titan charge guns against an enemy titan. Both were fired like any titan gun (press, release, press...), so
// every shot went out uncharged, even at a titan that out-gunned us.
//   Arc Cannon: charges while the trigger is held and fires on release (at full charge it fires by itself,
//   charge_end_forces_fire). Held until the charge goal, then let go.
//   Railgun: charges while in the sights (charge_is_triggered_by_ADS; UpdateAds holds them from
//   BOT_TITAN_RAIL_CLOSE_DIST out) and fires on the trigger: one press once at the charge goal.
// The goal is a full charge for elite titans, else 50 to 100% per shot. Pilots, grunts and a titan up close get
// the usual rapid fire (returns null then); a titan rushing in mid-charge gets what has charged so far.
function UpdateTitanChargeFiring( bot, brain, weapon, onTarget, targetDist, now )
{
	local weaponClass = BotWeaponClass( weapon )
	local arc = weaponClass == "mp_titanweapon_arc_cannon"
	local rail = weaponClass == "mp_titanweapon_sniper"
	if ( !arc && !rail )
	{
		brain.titanCharging = false
		return null
	}
	local closeDist = arc ? BOT_TITAN_ARC_CLOSE_DIST : BOT_TITAN_RAIL_CLOSE_DIST
	// (A railgun out of the sights doesn't charge at all: no ADS bit found, or UpdateAds let go.)
	local chargeIt = IsTitanEntity( brain.target ) && targetDist > closeDist && ( arc || brain.wantAds )
	if ( !chargeIt )
	{
		if ( !brain.titanCharging )
			return null
		// Was charging: let go (the arc cannon fires what it has), then rapid fire from the next tick.
		BotTestLog( bot.GetPlayerName() + " " + weaponClass + " stops charging (target " + BotTestName( brain.target ) + format( " at %.0f): rapid fire", targetDist ) )
		brain.titanCharging = false
		brain.firing = false
		return 0
	}

	local frac = 0.0
	try { frac = weapon.GetWeaponChargeFraction() }
	catch ( e ) {}
	if ( !brain.titanCharging )
	{
		if ( now < brain.nextFireToggle )
			return 0
		brain.titanCharging = true
		brain.firing = false
		brain.chargeStart = now
		brain.chargeClip = weapon.GetWeaponPrimaryClipCount()
		brain.titanChargeGoal = brain.lethality.level >= 3 ? 1.0 : RandomFloat( BOT_TITAN_CHARGE_MIN_GOAL, 1.0 )
	}

	// The shot went off: the clip dropped, or (railgun, after our press) the charge started over.
	local fired = weapon.GetWeaponPrimaryClipCount() < brain.chargeClip || ( rail && brain.firing && frac < 0.05 )
	if ( fired || now - brain.chargeStart > BOT_TITAN_CHARGE_MAX_HOLD )
	{
		BotTestLog( bot.GetPlayerName() + " " + weaponClass + ( fired ? " shot went off" : " gave the charge up" )
			+ format( " after %.1f s (goal %.0f%%, charge now %.0f%%)", now - brain.chargeStart, brain.titanChargeGoal * 100.0, frac * 100.0 ) )
		brain.titanCharging = false
		brain.firing = false
		brain.nextFireToggle = now + BOT_TITAN_CHARGE_PAUSE
		return 0
	}

	local ready = frac >= brain.titanChargeGoal - 0.01
	if ( arc )
	{
		if ( ready && onTarget )
		{
			BotTestLog( bot.GetPlayerName() + " arc cannon released at " + BotTestName( brain.target )
				+ format( " %.0f away, charge %.0f%% (goal %.0f%%)", targetDist, frac * 100.0, brain.titanChargeGoal * 100.0 ) )
			brain.titanCharging = false
			brain.nextFireToggle = now + BOT_TITAN_CHARGE_PAUSE
			return 0
		}
		return BOT_IN_ATTACK
	}
	// Railgun: the press, held until the shot is seen (semi-auto: holding doesn't fire again).
	if ( brain.firing || ( ready && onTarget ) )
	{
		if ( !brain.firing )
			BotTestLog( bot.GetPlayerName() + " railgun fires at " + BotTestName( brain.target )
				+ format( " %.0f away, charge %.0f%% (goal %.0f%%)", targetDist, frac * 100.0, brain.titanChargeGoal * 100.0 ) )
		brain.firing = true
		return BOT_IN_ATTACK
	}
	return 0
}

// Kraber: scoped in, then one press once the aim has settled near where AimAtTarget wants it (the
// led, drop-corrected point), within about a body's width at that range. Then the bolt cycles.
function UpdateSniperFiring( bot, brain, weapon, targetDist, now )
{
	// Released between shots, so the next press is a fresh one.
	if ( brain.triggerPulse )
	{
		brain.triggerPulse = false
		return 0
	}
	brain.firing = false
	local inAds = false
	try { inAds = weapon.IsWeaponInAds() }
	catch ( e ) { inAds = brain.wantAds }
	if ( !brain.wantAds || !inAds || weapon.GetWeaponPrimaryClipCount() <= 0 )
	{
		brain.sniperNearSince = 0.0
		return 0
	}

	local tight = max( BOT_SNIPER_MIN_ANGLE, atan( BOT_SNIPER_HIT_RADIUS / max( targetDist, 1.0 ) ) * 180.0 / PI )
	local off = GetAimAngleOff( brain, Vector( brain.aimIdealPitch, brain.aimIdealYaw, 0 ) )
	if ( off > tight * BOT_SNIPER_NEAR_SCALE )
	{
		brain.sniperNearSince = 0.0
		return 0
	}
	if ( brain.sniperNearSince == 0.0 )
		brain.sniperNearSince = now
	local held = now - brain.sniperNearSince
	if ( now < brain.nextFireToggle )
		return 0
	local settled = off <= tight && held >= BOT_SNIPER_SETTLE_TIME
	local nearly = off <= tight * BOT_SNIPER_FORCE_SCALE && held >= BOT_SNIPER_FORCE_TIME
	if ( !settled && !nearly && held < BOT_SNIPER_LAST_TIME )
		return 0

	brain.triggerPulse = true
	brain.firing = true
	brain.sniperNearSince = 0.0
	brain.nextFireToggle = now + GetSniperBallistics( weapon ).cycle
	return BOT_IN_ATTACK
}

// Frontier Overhaul's AG-8 minigun: it spins up before it fires, so short bursts would mostly be spin-up.
// Held down while roughly on target, let go just short of an empty clip (empty = overheated until it
// has all regenerated) and only spun up again once it has mostly regenerated.
function UpdateMinigunFiring( brain, weapon, angleOff, maxAngle, now )
{
	local size = max( GetWeaponClipSize( weapon ), 1 )
	local clip = weapon.GetWeaponPrimaryClipCount()
	if ( brain.spinCooling )
	{
		if ( clip < size * BOT_MINIGUN_RESUME_FRAC )
		{
			brain.firing = false
			return 0
		}
		brain.spinCooling = false
	}
	if ( brain.firing )
	{
		if ( clip <= size * BOT_MINIGUN_STOP_FRAC )
		{
			brain.firing = false
			brain.spinCooling = true
			return 0
		}
		if ( angleOff > maxAngle * BOT_MINIGUN_KEEP_ANGLE )
		{
			brain.firing = false
			brain.nextFireToggle = now + 0.2
			return 0
		}
		return BOT_IN_ATTACK
	}
	if ( angleOff > maxAngle || now < brain.nextFireToggle )
		return 0
	brain.firing = true
	return BOT_IN_ATTACK
}

// Smart pistol: keep the target in the search cone until the locks are on, then tap once (the
// press fires one guided bullet per lock and clears them). The game's lock-on doesn't build for
// bots (it parks the target at 0.0001, same as the Archer, see UpdateArcherFiring), so the locks
// are built here at the weapon's own targeting time (quicker up close) and set with
// SmartAmmo_SetTarget; the victim sees them build on the HUD as from a human. Now and then a shot
// goes one lock short, the margin of error. A target it can't lock (a titan, past the search
// distance) gets plain semi-auto fire while on target.
function UpdateSmartPistolFiring( bot, brain, weapon, angleOff, onTarget, now )
{
	if ( brain.firing )
	{
		brain.firing = false
		brain.nextFireToggle = now + BOT_SMART_REPRESS
		brain.smartLocksWanted = -1
		brain.smartLockedTime = -1.0
		brain.smartLockStart = -1.0
		return 0
	}

	local target = brain.target
	local settings = GetSmartPistolSettings( weapon )
	local dist = Distance( bot.EyePosition(), target.GetWorldSpaceCenter() )
	if ( IsTitanEntity( target ) || dist > settings.searchDist )
	{
		brain.smartLockStart = -1.0
		brain.smartLockedTime = -1.0
		if ( !onTarget || now < brain.nextFireToggle )
			return 0
		brain.triggerPulse = !brain.triggerPulse
		return brain.triggerPulse ? BOT_IN_ATTACK : 0
	}

	if ( now < brain.nextFireToggle || angleOff > BOT_SMART_LOCK_ANGLE || now - brain.targetLastSeenTime > BOT_SMART_SIGHT_GAP )
	{
		brain.smartLockStart = -1.0
		brain.smartLockedTime = -1.0
		return 0
	}

	// A new target starts over: its own lock count (a soldier's 1 kept for a pilot fired one lock short of 3).
	if ( brain.smartLockStart < 0 || brain.smartLockTarget != target )
	{
		if ( brain.smartLockTarget != target )
			brain.smartLocksWanted = -1
		brain.smartLockStart = now
		brain.smartLockTarget = target
	}

	local maxLocks = GetSmartAmmoMaxLocks( weapon, target )
	if ( brain.smartLocksWanted < 0 )
	{
		brain.smartLocksWanted = maxLocks
		if ( maxLocks > 1 && RandomInt( 100 ) < BOT_SMART_EARLY_CHANCE )
			brain.smartLocksWanted = maxLocks - 1
	}
	local edge = BotClamp( dist / max( settings.searchDist, 1.0 ), 0.0, 1.0 )
	local perLock = target.IsPlayer() ? settings.timeMin + ( settings.timeMax - settings.timeMin ) * edge
		: settings.npcMin + ( settings.npcMax - settings.npcMin ) * edge
	local fraction = min( ( now - brain.smartLockStart ) / max( perLock, 0.05 ), maxLocks.tofloat() )
	fraction = max( fraction, GetSmartAmmoTargetFraction( weapon, target ) )	// (in case the game's own lock does build)
	if ( fraction > 0.01 )
	{
		try
		{
			if ( !weapon.SmartAmmo_IsEnabled() )
				weapon.SmartAmmo_Enable()
			weapon.SmartAmmo_SetTarget( target, fraction )
		}
		catch ( e ) {}
	}

	if ( floor( fraction + 0.001 ) < min( brain.smartLocksWanted, maxLocks ) )
	{
		brain.smartLockedTime = -1.0
		return 0
	}
	if ( brain.smartLockedTime < 0 )
		brain.smartLockedTime = now + RandomFloat( BOT_SMART_SETTLE_MIN, BOT_SMART_SETTLE_MAX )
	if ( now < brain.smartLockedTime )
		return 0
	// Once per bot: enough in pilotbots.log to tell whether the script locks do their job.
	if ( !( "smartLogged" in brain ) )
	{
		brain.smartLogged <- true
		local line = "BotAI: " + bot.GetPlayerName() + " smart pistol: locked press, " + floor( fraction + 0.001 ) + " of " + maxLocks
			+ " locks on " + ( target.IsPlayer() ? "a pilot" : target.GetClassname() ) + format( " at %.0f u", dist )
			+ format( ", %.2f s per lock, game fraction %.4f", perLock, GetSmartAmmoTargetFraction( weapon, target ) )
		printt( line )
		if ( "PilotBotsLog" in getroottable() )
			PilotBotsLog( line )
	}
	brain.firing = true
	return BOT_IN_ATTACK
}

// Smart pistol lock settings, mods included (silencer: slower; enhanced targeting: quicker and farther).
function GetSmartPistolSettings( weapon )
{
	local settings = { searchDist = 1050.0, timeMin = 0.37, timeMax = 0.65, npcMin = 0.1, npcMax = 0.2 }
	local fields = { searchDist = "smart_ammo_search_distance", timeMin = "smart_ammo_targeting_time_min",
		timeMax = "smart_ammo_targeting_time_max", npcMin = "smart_ammo_targeting_time_min_npc", npcMax = "smart_ammo_targeting_time_max_npc" }
	foreach ( key, field in fields )
	{
		try
		{
			local value = weapon.GetWeaponModSetting( field )
			if ( value != null )
				settings[ key ] = value.tofloat()
		}
		catch ( e ) {}
	}
	return settings
}

// Archer (lock-on): UpdateAds keeps the sights up; the trigger is tapped only once locked on, as
// the weapon refuses to fire unlocked (SmartAmmo_SetAllowUnlockedFiring false). The game's lock-on
// doesn't complete for bots (the titans' homing rockets never lock either, see UpdateTitanOrdnance),
// so after the sights have been on a titan for BOT_ARCHER_LOCK_TIME the lock is set from script, the
// way Respawn's own AI fires smart ammo (_coop_titans.nut). Every locked press is checked to have
// fired; after BOT_ARCHER_MAX_MISSES that didn't, the Archer is dropped for the map (GetBotAntiTitanWeapon).
function UpdateArcherFiring( bot, brain, weapon, angleOff, now )
{
	if ( brain.archerFireCheckAt > 0.0 && now >= brain.archerFireCheckAt )
	{
		// Long overdue (the Archer was put away right after the press): the clip says nothing now.
		local stale = now - brain.archerFireCheckAt > BOT_ARCHER_FIRE_CHECK
		brain.archerFireCheckAt = 0.0
		if ( !stale && weapon.GetWeaponPrimaryClipCount() < brain.archerFireClip )
		{
			brain.archerMisses = 0
			ArcherLog( bot, weapon, "fired", "a locked press fired" )
		}
		else if ( !stale )
		{
			ArcherMiss( bot, brain, weapon, "a locked press fired nothing" )
		}
	}

	// Tapped: one think on the trigger, then let go and wait for the check above.
	if ( brain.firing )
	{
		brain.firing = false
		return 0
	}
	if ( brain.archerFireCheckAt > 0.0 || weapon.GetWeaponPrimaryClipCount() <= 0 )
		return 0

	local target = brain.target
	if ( target != brain.archerLockTarget )
	{
		brain.archerLockTarget = target
		brain.archerLockStart = -1.0
	}

	local inAds = false
	try { inAds = weapon.IsWeaponInAds() }
	catch ( e ) {}
	if ( !inAds || !IsTitanEntity( target ) || angleOff > BOT_ARCHER_LOCK_ANGLE )
	{
		brain.archerLockStart = -1.0
		return 0
	}
	brain.atAimingTime = now

	if ( !IsSmartAmmoLocked( weapon ) )
	{
		if ( brain.archerLockStart < 0 )
			brain.archerLockStart = now
		if ( now - brain.archerLockStart < BOT_ARCHER_LOCK_TIME )
			return 0

		ArcherLog( bot, weapon, "scriptlock", "no lock from the game after " + BOT_ARCHER_LOCK_TIME + " s in the sights, setting it from script" )
		try
		{
			if ( !weapon.SmartAmmo_IsEnabled() )
				weapon.SmartAmmo_Enable()
			weapon.SmartAmmo_SetTarget( target, 1.0 )
		}
		catch ( e )
		{
			ArcherLog( bot, weapon, "seterror", "setting the lock failed: " + e )
		}
		if ( !IsSmartAmmoLocked( weapon ) )
		{
			brain.archerLockStart = -1.0	// try again after another lock time
			ArcherMiss( bot, brain, weapon, "the lock set from script didn't take" )
			return 0
		}
	}

	brain.firing = true
	brain.archerLockStart = -1.0
	brain.archerFireClip = weapon.GetWeaponPrimaryClipCount()
	brain.archerFireCheckAt = now + BOT_ARCHER_FIRE_CHECK
	return BOT_IN_ATTACK
}

// Lock-on warning for the player a bot is locking onto ("ENEMY PILOT LOCKING ON" and the alarm).
// The game builds it from the locking weapon's smart ammo targets, but bot locks don't build: the
// Archer's lock is set from script at the end of its aim time (UpdateArcherFiring) and Multi-Target
// Missiles are just held (UpdateTitanOrdnance), so the player was never warned. Same fix as
// Respawn's coop AI (_coop_titans.nut LockOntoEnemy): a timed warning source that the game ramps
// from 0 to full over the time left to the lock. Taken down as soon as the weapon has a real lock
// on that player (the game shows that one itself; two sources would read as two enemies).
function UpdateLockWarning( bot, brain, isTitan )
{
	local want = GetLockWarningWanted( bot, brain, isTitan )
	local cur = brain.lockWarn
	if ( cur != null && ( want == null || want.weapon != cur.weapon || want.victim != cur.victim ) )
	{
		ClearLockWarning( brain )
		cur = null
	}
	if ( want == null )
		return

	if ( cur == null )
	{
		cur = { weapon = want.weapon, victim = want.victim, active = false, seen = Time() }
		brain.lockWarn = cur
		if ( !WeaponHasLockOn( want.weapon, want.victim ) )
		{
			try
			{
				SmartAmmo_SetCustomFractionSource( want.weapon, want.victim, want.time )
				cur.active = true
				thread LockWarningWatch( bot, cur )
				LockWarningLog( bot, want )
			}
			catch ( e )
			{
				if ( !( "lockwarn" in file.archerReported ) )
				{
					file.archerReported[ "lockwarn" ] <- true
					local line = "BotAI: lock-on warning failed: " + e
					printt( line )
					if ( "PilotBotsLog" in getroottable() )
						PilotBotsLog( line )
				}
			}
		}
	}
	else if ( cur.active && WeaponHasLockOn( cur.weapon, cur.victim ) )
	{
		ClearLockWarningEntry( cur )
	}
	cur.seen = Time()
}

// { weapon, victim, time to the full lock } for the lock the bot is building on a human player, or null.
function GetLockWarningWanted( bot, brain, isTitan )
{
	local victim = brain.target
	if ( !IsValid( victim ) || !victim.IsPlayer() || victim.IsBot() || !IsAlive( victim ) )
		return null
	local now = Time()

	if ( isTitan )
	{
		local weapon = bot.GetOffhandWeapon( 0 )
		if ( !IsValid( weapon ) )
			return null
		// Multi-Target Missiles held on the target.
		if ( brain.ordnanceHoldUntil > 0.0 )
		{
			if ( brain.ordnanceMode != "charge" )
				return null
			return { weapon = weapon, victim = victim, time = max( BOT_TITAN_ORDNANCE_LOCK_MIN - ( now - brain.ordnanceHoldStart ), 0.05 ) }
		}
		// Slaved Warheads counting down to the lock set from script (UpdateTitanOrdnance checks it
		// only every BOT_TITAN_ORDNANCE_CHECK, hence the gap).
		local gap = BOT_TITAN_ORDNANCE_CHECK * brain.lethality.titan.ordnanceDelayScale + 0.2
		if ( brain.ordnanceLockWaitSince <= 0.0 || now - brain.ordnanceLockSeen > gap || GetTitanOrdnanceMode( weapon ) != "lock" )
			return null
		return { weapon = weapon, victim = victim, time = max( BOT_TITAN_SLAVED_LOCK_TIME - ( now - brain.ordnanceLockWaitSince ), 0.05 ) }
	}

	// Archer sights on the titan, counting down to the lock (archerLockStart is left behind when
	// the bot stops shooting, hence the recent-aim check).
	local weapon = bot.GetActiveWeapon()
	if ( !IsValid( weapon ) || GetWeaponFireMode( weapon ) != "lock" || brain.archerLockStart < 0
		|| brain.archerLockTarget != victim || now - brain.atAimingTime > BOT_LOCK_WARN_AIM_GAP )
		return null
	return { weapon = weapon, victim = victim, time = max( BOT_ARCHER_LOCK_TIME - ( now - brain.archerLockStart ), 0.05 ) }
}

// First warning per weapon class per map in pilotbots.log, to tell from there that the detector went off.
function LockWarningLog( bot, want )
{
	local weaponClass = want.weapon.GetWeaponClassName()
	if ( ( "lockwarn " + weaponClass ) in file.archerReported )
		return
	file.archerReported[ "lockwarn " + weaponClass ] <- true
	local line = "BotAI: lock-on warning: " + bot.GetPlayerName() + " -> " + want.victim.GetPlayerName() + " (" + weaponClass + ", " + want.time + " s to the lock)"
	printt( line )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( line )
}

// The weapon's own smart ammo is building a lock on this player (the game warns them itself).
function WeaponHasLockOn( weapon, victim )
{
	if ( !weapon.SmartAmmo_IsEnabled() )
		return false
	foreach ( target in weapon.SmartAmmo_GetTargets() )
	{
		if ( target.entity == victim && target.fraction > 0.01 )	// _smart_ammo.nut parks known targets at 0.0001
			return true
	}
	return false
}

// Takes the warning down if no think keeps it up any more (bot died, think stopped, intro hold...).
function LockWarningWatch( bot, entry )
{
	bot.EndSignal( "OnDeath" )
	bot.EndSignal( "OnDestroy" )
	bot.EndSignal( "Disconnected" )

	OnThreadEnd(
		function() : ( entry )
		{
			ClearLockWarningEntry( entry )
		}
	)

	while ( entry.active && Time() - entry.seen < BOT_LOCK_WARN_STALE )
		wait 0.1
}

function ClearLockWarning( brain )
{
	if ( brain.lockWarn == null )
		return
	ClearLockWarningEntry( brain.lockWarn )
	brain.lockWarn = null
}

// (The game drops the source by itself once the weapon or the player is gone.)
function ClearLockWarningEntry( entry )
{
	if ( !entry.active )
		return
	entry.active = false
	if ( IsValid( entry.weapon ) && IsValid( entry.victim ) )
	{
		try { SmartAmmo_ClearCustomFractionSource( entry.weapon, entry.victim ) }
		catch ( e ) {}
	}
}

function ArcherMiss( bot, brain, weapon, why )
{
	ArcherLog( bot, weapon, why, why )
	if ( ++brain.archerMisses < BOT_ARCHER_MAX_MISSES || file.archerBroken )
		return
	file.archerBroken = true
	ArcherLog( bot, weapon, "broken", BOT_ARCHER_MAX_MISSES + " misses in a row: the Archer is no longer used against titans on this map" )
}

// One line per kind of event per map in the console and pilotbots.log, with the lock-on state.
function ArcherLog( bot, weapon, key, text )
{
	if ( key in file.archerReported )
		return
	file.archerReported[ key ] <- true

	local state = "ads bit " + ( file.adsBit == null ? "?" : file.adsBit )
	try
	{
		state += ", in ads " + weapon.IsWeaponInAds() + ", smart ammo " + weapon.SmartAmmo_IsEnabled()
		if ( weapon.SmartAmmo_IsEnabled() )
		{
			foreach ( entry in weapon.SmartAmmo_GetTargets() )
				state += ", target " + ( IsValid( entry.entity ) ? entry.entity.GetClassname() : "?" ) + " " + entry.fraction
		}
	}
	catch ( e ) {}

	local line = "BotAI: " + bot.GetPlayerName() + " Archer: " + text + " (" + state + ")"
	printt( line )
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( line )
}

// Lock progress of a smart ammo weapon on one target: whole numbers are full locks.
function GetSmartAmmoTargetFraction( weapon, target )
{
	if ( !weapon.SmartAmmo_IsEnabled() )
		return 0.0
	foreach ( entry in weapon.SmartAmmo_GetTargets() )
	{
		if ( entry.entity == target )
			return entry.fraction
	}
	return 0.0
}

// Locks the smart pistol takes on a target (weapon file: players 3, spectres 2, soldiers 1; mods change it).
function GetSmartAmmoMaxLocks( weapon, target )
{
	local locks = null
	try { locks = SmartAmmo_GetTargetMaxLocks( weapon, target ) }
	catch ( e ) {}
	if ( locks != null && locks >= 1 )
		return locks.tointeger()

	if ( target.IsPlayer() )
		return 3
	if ( target.GetClassname() == "npc_spectre" )
		return 2
	return 1
}

// How long before the first shot at a new target: the skill's reaction with human spread,
// slower when it showed up off to the side or behind, or when we're the one being shot at.
function RollReactionTime( bot, brain, target )
{
	local reaction = brain.skill.reaction * RandomFloat( 0.7, 1.6 )
	local toTarget = VectorToAngles( target.GetWorldSpaceCenter() - bot.EyePosition() )
	local offAngle = fabs( NormalizeYaw( toTarget.y - brain.yaw ) )
	if ( offAngle > 90.0 )
		reaction += RandomFloat( 0.2, 0.45 )
	else if ( offAngle > 40.0 )
		reaction += RandomFloat( 0.05, 0.2 )
	if ( Time() < brain.underFireUntil )
		reaction += RandomFloat( 0.0, 0.2 )
	if ( bot.IsTitan() )
		reaction *= IsTitanEntity( target ) ? BOT_TITAN_REACTION_SCALE : BOT_TITAN_VS_SMALL_REACTION_SCALE
	return reaction
}

// Aim at a target with lead for both sides' movement and a persistent error that settles
// while tracking. A fresh target starts with a bigger error (the "flick"); being airborne,
// moving fast or hipfiring keeps the wobble up, aiming down sights steadies it.
function AimAtTarget( bot, brain, target )
{
	local inTitan = bot.IsTitan()
	// In a titan the aim is steady against other titans; against a pilot (small, fast, wallrunning)
	// a titan's guns are no laser, or titans just mow pilots down and the match snowballs.
	local smallTarget = inTitan && !IsTitanEntity( target )
	local aimError = brain.skill.aimError * ( inTitan ? ( smallTarget ? BOT_TITAN_VS_SMALL_AIM_ERROR_SCALE : BOT_TITAN_AIM_ERROR_SCALE ) : 1.0 )
	local activeWeapon = bot.GetActiveWeapon()
	local sniper = !inTitan && IsValid( activeWeapon ) && activeWeapon.GetWeaponClassName() == BOT_SNIPER_CLASS
	if ( sniper )
		aimError *= BOT_SNIPER_AIM_ERROR_SCALE
	// Elite titan with a long-range gun: a marksman's aim, steady through its own dashes, every shot led.
	local marksman = inTitan && brain.lethality.titan.longRangeAimScale < 1.0 && IsLongRangeTitanWeapon( activeWeapon )
	if ( marksman )
		aimError *= brain.lethality.titan.longRangeAimScale
	// Only a shape in the electric smoke: guessing (see UpdateTarget).
	if ( brain.inSmokeAim )
		aimError *= brain.lethality.level >= 3 ? BOT_SMOKE_AIM_ERROR_MAX : BOT_SMOKE_AIM_ERROR_HIGH
	local eye = bot.EyePosition()
	if ( brain.aimErrTarget != target )
	{
		brain.aimErrTarget = target
		// A flick usually overshoots: the error lands past the target, in the direction of the swing.
		local swing = NormalizeYaw( VectorToAngles( target.GetWorldSpaceCenter() - eye ).y - brain.yaw )
		local swingSign = swing >= 0.0 ? 1.0 : -1.0
		if ( RandomInt( 100 ) < brain.overshootChance )
			brain.aimErrYaw = swingSign * RandomFloat( 0.4, 1.0 ) * aimError * BOT_AIM_FLICK_ERROR
		else
			brain.aimErrYaw = RandomFloat( -1.0, 1.0 ) * aimError * BOT_AIM_FLICK_ERROR
		brain.aimErrPitch = RandomFloat( -0.5, 0.5 ) * aimError * BOT_AIM_FLICK_ERROR
	}

	local ownSpeed = Length2D( bot.GetVelocity() )
	local wobble = 1.0
	if ( !bot.IsOnGround() && !bot.IsWallRunning() )
		wobble += 1.0
	if ( ownSpeed > 250.0 )
		wobble += 0.5
	// Getting shot rattles the aim.
	if ( Time() < brain.underFireUntil )
		wobble += 0.5
	if ( brain.wantAds )
		wobble *= 0.5
	if ( marksman )
		wobble = 1.0 + ( wobble - 1.0 ) * BOT_TITAN_MARKSMAN_WOBBLE

	local noise = aimError * BOT_AIM_NOISE * wobble
	brain.aimErrYaw = brain.aimErrYaw * BOT_AIM_SETTLE + RandomFloat( -noise, noise )
	brain.aimErrPitch = brain.aimErrPitch * BOT_AIM_SETTLE + RandomFloat( -noise, noise ) * 0.5

	local point = target.GetWorldSpaceCenter()
	local targetVel = target.GetVelocity()
	if ( IsRodeoing( target ) )
	{
		// A rider: at the part of it seen over the hull (see GetRiderVisiblePoint), else the head;
		// the center is usually inside the titan, which soaks the shots. It moves with the titan.
		point = brain.targetAimOffset != null ? target.GetOrigin() + brain.targetAimOffset : target.EyePosition()
		local soul = target.GetTitanSoulBeingRodeoed()
		local titan = soul.GetTitan()
		if ( IsValid( titan ) )
			targetVel = titan.GetVelocity()
	}
	// Only its head in sight (up on a roof behind the parapet, see UpdateTarget): at the head.
	else if ( brain.targetAimOffset != null )
		point = target.GetOrigin() + brain.targetAimOffset
	// Pilots: a bit above the center, towards the chest.
	else if ( target.IsPlayer() && !target.IsTitan() )
		point = point + ( target.EyePosition() - point ) * 0.3
	// Lead moving targets: by the think delay, plus the projectile's flight time for slow
	// projectiles. Some bots lead well, others trail behind; in a titan everyone leads properly.
	local leadSkill = max( brain.leadSkill, brain.skill.leadMin )	// lethality floor (0 = none)
	if ( inTitan && !smallTarget )
		leadSkill = max( leadSkill, BOT_TITAN_MIN_LEAD_SKILL )
	local leadTime = BOT_AIM_LEAD_TIME
	local speed = BotGetProjectileSpeed( bot.GetActiveWeapon() )
	if ( speed > 0.0 )
		leadTime += Distance( eye, point ) / speed
	// (A Kraber round is slow enough at range that it's always led, whatever this bot's habit.)
	if ( sniper )
		leadSkill = max( leadSkill, 0.9 )
	if ( marksman )
		leadSkill = max( leadSkill, 1.0 )
	// What shots like this one, from about this far, have shown (see UpdateLeadLearning).
	local leadBase = leadTime
	local learnKey = GetLeadLearnKey( activeWeapon, speed, Distance( eye, point ), inTitan )
	local learned = GetLearnedLead( learnKey, leadBase - BOT_AIM_LEAD_TIME )
	leadTime = max( leadTime + learned.add, 0.0 )
	leadSkill = 1.0 + ( leadSkill - 1.0 ) * ( 1.0 - learned.sure * ( brain.lethality.level >= 2 ? BOT_LEAD_STEADY_HIGH : BOT_LEAD_STEADY_LOW ) )
	leadTime = min( leadTime * leadSkill, BOT_LEAD_MAX_TIME )
	// (Our own movement only counts until the shot is off: the round doesn't drift along with us.)
	point = point + targetVel * leadTime - bot.GetVelocity() * min( leadTime, BOT_AIM_LEAD_TIME )
	if ( learnKey != null && !IsRodeoing( target ) )
		brain.leadAim = { time = Time(), key = learnKey, base = leadBase, used = leadTime, flight = leadBase - BOT_AIM_LEAD_TIME, target = target, vel = targetVel }
	if ( sniper )
		point = point + Vector( 0, 0, BotGetSniperDrop( activeWeapon, Distance( eye, point ) ) )
	else if ( speed > 0.0 && activeWeapon.GetWeaponClassName() == BOT_FO_BOW )
	{
		local flight = Distance( eye, point ) / speed
		point = point + Vector( 0, 0, 0.5 * GetBowBallistics( activeWeapon ).gravity * flight * flight )
	}

	local angles = VectorToAngles( point - eye )
	brain.aimIdealYaw = angles.y
	brain.aimIdealPitch = NormalizeYaw( angles.x )
	if ( !inTitan )
		TrackTarget( brain, target, leadSkill )
	AimTowards( brain, angles.y + brain.aimErrYaw, NormalizeYaw( angles.x ) + brain.aimErrPitch )
}

// Learning to lead: "lead_<weapon>_<distance band>" (the weapons that hit at once share one), or null for
// the ones that steer their own shots.
function GetLeadLearnKey( weapon, speed, dist, inTitan )
{
	if ( !IsValid( weapon ) )
		return null
	local fireMode = GetWeaponFireMode( weapon )
	if ( fireMode == "lock" || fireMode == "guided" || fireMode == "smart" )
		return null
	local band = 4
	if ( dist < 600.0 )
		band = 0
	else if ( dist < 1200.0 )
		band = 1
	else if ( dist < 2000.0 )
		band = 2
	else if ( dist < 3000.0 )
		band = 3
	return "lead_" + ( speed > 0.0 ? weapon.GetWeaponClassName() : ( inTitan ? "titanhitscan" : "hitscan" ) ) + "_" + band
}

// { add = seconds to add to the computed lead, sure = 0..1, how much we have seen of it }. Nothing learned yet: 0, 0.
function GetLearnedLead( key, flight )
{
	local result = { add = 0.0, sure = 0.0 }
	if ( key == null || !( "PilotBotsLearning" in getroottable() ) || ::PilotBotsLearning.aim == null
		|| !( key in ::PilotBotsLearning.aim.values ) )
		return result
	local nums = ::PilotBotsLearning.aim.values[ key ]
	if ( nums.len() < 2 || nums[ 1 ] <= 0.0 )
		return result
	local limit = BOT_LEAD_LEARN_MAX_BASE + flight * BOT_LEAD_LEARN_MAX_FLIGHT
	result.add = BotClamp( nums[ 0 ] / ( nums[ 1 ] + BOT_LEAD_LEARN_PRIOR ), -limit, limit )
	result.sure = nums[ 1 ] / ( nums[ 1 ] + BOT_LEAD_LEARN_PRIOR )
	return result
}

// Every shot at a moving target teaches the lead, hit or miss: where the gun pointed when it went off against where
// the target was once the shot got that far. How far ahead or behind along the target's course, over its speed, is
// the time the lead was off by. Kept per weapon and distance, for all bots, between matches. Runs every think, after
// the aim is final.
function UpdateLeadLearning( bot, brain, attacking )
{
	if ( !( "LearnLeadShot" in getroottable() ) )
		return
	local now = Time()

	// The shots in the air: has it got there yet?
	for ( local i = brain.leadShots.len() - 1; i >= 0; i-- )
	{
		local shot = brain.leadShots[ i ]
		local gone = !IsValid( shot.target ) || !IsAlive( shot.target )
		local pos = gone ? null : shot.target.GetOrigin()
		if ( now - shot.lastTime > BOT_LEAD_LEARN_STALE || ( pos != null && Distance( pos, shot.lastPos ) > 500.0 ) )
		{
			brain.leadShots.remove( i )		// (lost track of it, or it's somewhere else altogether: respawned)
			continue
		}
		if ( now < shot.due && !gone )
		{
			shot.lastPos = pos
			shot.lastTime = now
			continue
		}
		// (Dead by now, often by this very shot: it would have gone straight on. Dropping those would teach from
		// the misses only.)
		local at = shot.lastPos
		if ( gone )
			at = shot.lastPos + shot.vel * max( shot.due - shot.lastTime, 0.0 )
		else if ( now > shot.lastTime )
			at = shot.lastPos + ( pos - shot.lastPos ) * BotClamp( ( shot.due - shot.lastTime ) / ( now - shot.lastTime ), 0.0, 1.0 )
		brain.leadShots.remove( i )

		local toTarget = at - shot.eye
		local miss = toTarget - shot.dir * ( Length2D( toTarget ) / max( Length2D( shot.dir ), 0.05 ) )
		local limit = 0.25 + shot.flight
		local late = BotClamp( ( miss.x * shot.across.x + miss.y * shot.across.y ) / shot.speed, -limit, limit )
		LearnLeadShot( shot.key, shot.used + late - shot.base, shot.speed )
	}

	// Did the last think's trigger press go off?
	local weapon = bot.GetActiveWeapon()
	local clip = -1
	local weaponClass = null
	if ( IsValid( weapon ) )
	{
		weaponClass = weapon.GetWeaponClassName()
		clip = weapon.GetWeaponPrimaryClipCount()
	}
	local last = brain.leadLast
	brain.leadLast = null
	if ( last != null && last.weaponClass == weaponClass && clip < last.clip && now - last.time < BOT_LEAD_LEARN_STALE && IsValid( last.aim.target ) )
	{
		local dir = Vector( last.pitch, last.yaw, 0 ).AnglesToForward()
		local flat = max( Length2D( dir ), 0.05 )
		local perp = Vector( -dir.y / flat, dir.x / flat, 0 )
		local speed = last.aim.vel.x * perp.x + last.aim.vel.y * perp.y
		if ( speed < 0.0 )
		{
			perp = perp * -1.0
			speed = -speed
		}
		if ( speed >= BOT_LEAD_LEARN_MIN_SPEED )
		{
			// (Automatic fire goes off all through the think: its middle.)
			local delay = IsSemiAutoWeapon( weapon ) ? 0.02 : BOT_THINK_INTERVAL * 0.5
			brain.leadShots.append( { key = last.aim.key, target = last.aim.target, vel = last.aim.vel, across = perp, speed = speed,
				eye = last.eye, dir = dir, used = last.aim.used, base = last.aim.base, flight = last.aim.flight,
				due = last.time + delay + last.aim.flight, lastPos = last.pos, lastTime = last.time } )
		}
	}
	// (A shot already due is worked out next think: the target's position is known on both sides of it then.)

	// This think's aim, if it's really at a target and close to where it was meant to be.
	if ( attacking && clip > 0 && brain.leadAim != null && brain.leadAim.time == now
		&& GetAimAngleOff( brain, Vector( brain.aimIdealPitch, brain.aimIdealYaw, 0 ) ) <= BOT_LEAD_LEARN_MAX_OFF )
		brain.leadLast = { aim = brain.leadAim, weaponClass = weaponClass, clip = clip, time = now, eye = bot.EyePosition(),
			yaw = brain.yaw, pitch = brain.pitch, pos = brain.leadAim.target.GetOrigin() }
}

// AimTowards only closes part of the gap each think, so the aim stayed behind a target running across: the lead was
// worked out, but the gun never got to it. This moves the view along with the aim point first, at its speed across
// the view so far. That speed is picked up over a few thinks, so a change of direction still throws the aim off.
// How much of it goes by how well this bot leads.
function TrackTarget( brain, target, leadSkill )
{
	local now = Time()
	local dt = now - brain.trackTime
	if ( brain.trackTarget != target || dt > BOT_THINK_INTERVAL * 3 )
	{
		brain.trackTarget = target
		brain.trackYawRate = 0.0
		brain.trackPitchRate = 0.0
	}
	else if ( dt > 0.0 )
	{
		brain.trackYawRate += ( NormalizeYaw( brain.aimIdealYaw - brain.trackYaw ) / dt - brain.trackYawRate ) * BOT_AIM_TRACK_SMOOTH
		brain.trackPitchRate += ( ( brain.aimIdealPitch - brain.trackPitch ) / dt - brain.trackPitchRate ) * BOT_AIM_TRACK_SMOOTH
		local share = BotClamp( leadSkill, 0.0, 1.0 ) * ( brain.skill.leadMin > 0.0 ? 1.0 : BOT_AIM_TRACK_LOW )
		local limit = brain.skill.turnSpeed * 0.5
		brain.yaw = NormalizeYaw( brain.yaw + BotClamp( brain.trackYawRate * dt * share, -limit, limit ) )
		brain.pitch = BotClamp( brain.pitch + BotClamp( brain.trackPitchRate * dt * share, -limit, limit ), -89.0, 89.0 )
	}
	brain.trackTime = now
	brain.trackYaw = brain.aimIdealYaw
	brain.trackPitch = brain.aimIdealPitch
}

// Projectile speed of a weapon for leading shots, or 0 for hitscan / unknown.
function BotGetProjectileSpeed( weapon )
{
	if ( !IsValid( weapon ) )
		return 0.0
	// Homing / guided rockets steer themselves: leading them only throws the aim off.
	local fireMode = GetWeaponFireMode( weapon )
	if ( fireMode == "lock" || fireMode == "guided" )
		return 0.0
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass == BOT_SNIPER_CLASS )
		return GetSniperBallistics( weapon ).speed
	if ( weaponClass == BOT_FO_BOW )
		return GetBowArrowSpeed( weapon )
	return weaponClass in file.projectileSpeeds ? file.projectileSpeeds[ weaponClass ] : 0.0
}

// Frontier Overhaul's Bocek, from its weapon file (read once): arrow speed with no draw and with a full
// one, the seconds a full draw takes, and how hard the arrow drops.
function GetBowBallistics( weapon )
{
	if ( "bowBallistics" in file )
		return file.bowBallistics
	local info = { slow = 0.0, fast = 0.0, chargeTime = 0.0, drawTime = 0.0, gravity = 0.0 }
	try
	{
		info.slow = weapon.GetWeaponInfoFileKeyField( "projectile_launch_speed" ).tofloat()
		info.fast = weapon.GetWeaponInfoFileKeyField( "projectile_launch_speed_full_charge" ).tofloat()
		info.chargeTime = weapon.GetWeaponInfoFileKeyField( "charge_time" ).tofloat()
		info.drawTime = weapon.GetWeaponInfoFileKeyField( "bow_draw_time" ).tofloat()
		info.gravity = GetConVarFloat( "sv_gravity" ) * weapon.GetWeaponInfoFileKeyField( "projectile_gravity_scale" ).tofloat()
	}
	catch ( e ) {}
	file.bowBallistics <- info
	return info
}

// The arrow's speed if it were let go now, as the bow's own script works it out (GetBowDraw, FireArrow).
function GetBowArrowSpeed( weapon )
{
	local info = GetBowBallistics( weapon )
	local draw = 0.0
	if ( info.drawTime > 0.0 && info.fast > info.slow )
	{
		try { draw = min( 1.0, weapon.GetWeaponChargeFraction() * info.chargeTime / info.drawTime ) }
		catch ( e ) {}
	}
	return info.slow + ( info.fast - info.slow ) * draw
}

// The Kraber's round, from its weapon file (read once, logged): speed, how hard it drops, and the
// bolt cycle between shots. The game's file has no speed (it was taken for hitscan, and every shot at
// a moving target went behind it): BOT_SNIPER_BOLT_SPEED then, with no drop.
function GetSniperBallistics( weapon )
{
	if ( "sniperBallistics" in file )
		return file.sniperBallistics
	local info = { speed = 0.0, gravity = 0.0, cycle = 1.3 }
	local raw = {}
	foreach ( key in [ "projectile_launch_speed", "bolt_speed", "bolt_gravity_enabled", "projectile_gravity_scale", "bolt_gravity_amount", "fire_rate" ] )
	{
		local value = null
		try { value = weapon.GetWeaponInfoFileKeyField( key ) }
		catch ( e ) {}
		raw[ key ] <- value
	}
	if ( raw.projectile_launch_speed != null && raw.projectile_launch_speed.tofloat() > 0.0 )
		info.speed = raw.projectile_launch_speed.tofloat()
	else if ( raw.bolt_speed != null && raw.bolt_speed.tofloat() > 0.0 )
		info.speed = raw.bolt_speed.tofloat()
	else
		info.speed = BOT_SNIPER_BOLT_SPEED
	if ( info.speed > 0.0 && raw.bolt_gravity_enabled != null && raw.bolt_gravity_enabled.tointeger() != 0 )
	{
		local scale = 1.0
		if ( raw.projectile_gravity_scale != null )
			scale = raw.projectile_gravity_scale.tofloat()
		else if ( raw.bolt_gravity_amount != null )
			scale = raw.bolt_gravity_amount.tofloat()
		local gravity = 750.0
		try { gravity = GetConVarFloat( "sv_gravity" ) }
		catch ( e ) {}
		info.gravity = gravity * scale
	}
	if ( raw.fire_rate != null && raw.fire_rate.tofloat() > 0.0 )
		info.cycle = 1.0 / raw.fire_rate.tofloat() + 0.1
	file.sniperBallistics <- info
	local text = "kraber: speed " + info.speed + ", drop gravity " + info.gravity + format( ", %.2f s between shots (", info.cycle )
	foreach ( key, value in raw )
		text += key + "=" + value + " "
	text += ")"
	printt( "BotAI:", text )
	if ( "PilotBots_Log" in getroottable() )
		PilotBots_Log( text )
	return info
}

// How far the Kraber round falls over this distance: aimed that much higher.
function BotGetSniperDrop( weapon, dist )
{
	local info = GetSniperBallistics( weapon )
	if ( info.speed <= 0.0 || info.gravity <= 0.0 )
		return 0.0
	local t = dist / info.speed
	return 0.5 * info.gravity * t * t
}

// Mouse-like turning: big swings fast, the last few degrees slower (a fraction of what's left
// each think, at this bot's own smoothness), never faster than the skill's turn speed.
function AimTowards( brain, desiredYaw, desiredPitch )
{
	// Swatting a pilot off a rodeo attempt: whip around fast and decisively.
	local turn = brain.skill.turnSpeed * ( brain.swatting ? BOT_SWAT_TURN_BONUS : 1.0 )
	local smooth = brain.swatting ? max( brain.aimSmooth, 0.85 ) : brain.aimSmooth
	local yawDelta = NormalizeYaw( desiredYaw - brain.yaw )
	local pitchDelta = desiredPitch - brain.pitch
	local yawStep = BotClamp( yawDelta * smooth + ( yawDelta >= 0.0 ? 0.3 : -0.3 ), -turn, turn )
	local pitchStep = BotClamp( pitchDelta * smooth, -turn, turn )
	if ( fabs( yawStep ) > fabs( yawDelta ) )
		yawStep = yawDelta
	brain.yaw = NormalizeYaw( brain.yaw + yawStep )
	brain.pitch = BotClamp( brain.pitch + pitchStep, -89.0, 89.0 )
}

// Hold ADS for shots at range.
function UpdateAds( bot, brain, isTitan, hasVisibleTarget )
{
	local weapon = bot.GetActiveWeapon()
	brain.wantAds = false
	if ( !hasVisibleTarget || brain.fleeing || !IsValid( weapon ) || file.adsBit == 0 )
	{
		brain.adsHeldBit = 0
		return 0
	}
	// Titan weapons whose ADS changes how they fire rather than how accurate they are.
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass == "mp_titanweapon_rocket_launcher" || weaponClass == "mp_titanweapon_triple_threat" || weaponClass == "mp_titanweapon_shotgun" )
		return 0
	// Weapons that stop working when aimed (the smart pistol doesn't lock on in ADS).
	if ( WeaponBlocksAds( weapon ) )
	{
		brain.adsHeldBit = 0
		return 0
	}

	// The Archer locks on (or guides its missile) only through the sights, at any range.
	local fireMode = GetWeaponFireMode( weapon )
	// AllStar's Legion: the Predator Cannon fires nothing from the hip (its script drops the shot), so its sights stay up at any range.
	local needsAds = ( !isTitan && ( fireMode == "lock" || fireMode == "guided" || fireMode == "sniper" ) ) || weaponClass == BOT_AS_LEGION_GUN
	local dist = Distance( bot.GetOrigin(), brain.target.GetOrigin() )
	local tooClose = dist < ( isTitan ? BOT_TITAN_MELEE_RUSH_DIST * 1.5 : BOT_ADS_MIN_DIST )
	if ( ( tooClose && !needsAds ) || brain.gunless || IsTooCloseForLauncher( bot, brain ) || Time() - brain.targetAcquiredTime < brain.skill.reaction * 0.5
		|| Time() - brain.weaponSwitchTime < BOT_WEAPON_DEPLOY_TIME )
	{
		brain.adsHeldBit = 0
		return 0
	}

	brain.adsHeldBit = file.adsBit
	brain.wantAds = true
	return brain.adsHeldBit
}

// Smart ammo weapons (the smart pistol) with "smart_ammo_allow_ads_lock 0" don't lock on while
// aiming down sights, so a bot must never ADS with them. The Archer is smart ammo too, but it
// only works through its sights and has its own fire mode (see GetWeaponFireMode).
function WeaponBlocksAds( weapon )
{
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass in file.noAds )
		return file.noAds[ weaponClass ]

	local blocks = false
	try
	{
		local searchAngle = weapon.GetWeaponInfoFileKeyField( "smart_ammo_search_angle" )
		local adsLock = weapon.GetWeaponInfoFileKeyField( "smart_ammo_allow_ads_lock" )
		local fireMode = GetWeaponFireMode( weapon )
		// (Only where the file says no lock in ADS: the Kraber and the Valkyrie have a search angle too, for a mod.
		// Taken for smart pistols, they never went to the sights, and a Kraber doesn't fire without them.)
		blocks = searchAngle != null && adsLock != null && adsLock.tointeger() == 0 && fireMode != "lock" && fireMode != "guided"
	}
	catch ( e ) {}
	file.noAds[ weaponClass ] <- blocks
	return blocks
}

// Semi-automatic weapons fire once per trigger press, so holding the button for a whole burst
// gives a single shot: the trigger has to be pulsed.
function IsSemiAutoWeapon( weapon )
{
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass in file.semiAuto )
		return file.semiAuto[ weaponClass ]

	local semiAuto = false
	try { semiAuto = weapon.GetWeaponInfoFileKeyField( "fire_mode" ) == "semi-auto" }
	catch ( e ) {}
	file.semiAuto[ weaponClass ] <- semiAuto
	return semiAuto
}

// Taking damage breaks a ranged hold for a moment: dodge first, settle again after.
function UpdateUnderFire( bot, brain )
{
	local health = bot.GetHealth()
	if ( health < brain.lastHealth )
		brain.underFireUntil = Time() + RandomFloat( BOT_UNDER_FIRE_MIN, BOT_UNDER_FIRE_MAX )
	brain.lastHealth = health
}

// Damage falloff distances of a weapon, read once per weapon class from its weapon file.
function GetWeaponRanges( weapon )
{
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass in file.weaponRanges )
		return file.weaponRanges[ weaponClass ]

	local ranges = { near = 800.0, far = 1500.0 }
	try
	{
		local near = weapon.GetWeaponInfoFileKeyField( "damage_near_distance" )
		local far = weapon.GetWeaponInfoFileKeyField( "damage_far_distance" )
		if ( near != null )
			ranges.near = near.tofloat()
		if ( far != null )
			ranges.far = far.tofloat()
	}
	catch ( e ) {}
	file.weaponRanges[ weaponClass ] <- ranges
	return ranges
}

// Inside this, a pilot stops travelling and fights with what's in hand.
function GetPilotEngageDist( bot )
{
	local weapon = bot.GetActiveWeapon()
	if ( !IsValid( weapon ) )
		return BOT_PILOT_ENGAGE_MIN
	return BotClamp( GetWeaponRanges( weapon ).far, BOT_PILOT_ENGAGE_MIN, BOT_PILOT_ENGAGE_MAX )
}

// The range this pilot likes to fight at with its current weapon.
function GetPilotPreferredDist( bot, brain )
{
	local weapon = bot.GetActiveWeapon()
	if ( IsBotSniperWeapon( weapon ) )
		return GetSnipeDist( bot, brain )
	local near = IsValid( weapon ) ? GetWeaponRanges( weapon ).near : 600.0
	return BotClamp( near * brain.rangeFactor, BOT_PILOT_RANGE_MIN, BOT_PILOT_RANGE_MAX )
}

// Always reload when dry. Out of a fight, top up once the clip is under this bot's own
// threshold: some reload after every few shots, others only ever run dry.
function UpdateReload( bot, brain, inFight )
{
	// Mid weapon switch (the sidearm swap, see UpdateWeaponChoice): the weapon still in hand isn't
	// the one we want, so reloading it would only hold the switch up.
	if ( Time() - brain.weaponSwitchTime < BOT_WEAPON_DEPLOY_TIME )
		return 0
	local weapon = bot.GetActiveWeapon()
	if ( !IsValid( weapon ) )
		return 0
	if ( brain.gunless )
		return 0
	local clip = weapon.GetWeaponPrimaryClipCount()
	if ( clip == 0 )
		return BOT_IN_RELOAD
	// Hiding behind cover (or told to reload): top up whenever the clip isn't full.
	if ( brain.wantReload )
	{
		local size = GetWeaponClipSize( weapon )
		return size > 1 && clip < size ? BOT_IN_RELOAD : 0
	}
	if ( inFight || Time() - brain.targetLastSeenTime < 1.5 || brain.reloadAt <= 0.0 || Time() < brain.nextReloadCheck )
		return 0

	brain.nextReloadCheck = Time() + 1.0
	local clipSize = GetWeaponClipSize( weapon )
	return clipSize > 1 && clip < clipSize * brain.reloadAt ? BOT_IN_RELOAD : 0
}

// Magazine size from the weapon file, cached per class (0 if unknown).
function GetWeaponClipSize( weapon )
{
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass in file.clipSizes )
		return file.clipSizes[ weaponClass ]

	local size = 0
	try
	{
		local value = weapon.GetWeaponInfoFileKeyField( "ammo_clip_size" )
		if ( value != null )
			size = value.tointeger()
	}
	catch ( e ) {}
	file.clipSizes[ weaponClass ] <- size
	return size
}

function IsTitanEntity( ent )
{
	return ent.IsPlayer() ? ent.IsTitan() : ent.GetClassname() == "npc_titan"
}

// A titan fresh from titanfall, still inside its dome shield (nothing gets through it).
function IsInBubbleShield( ent )
{
	if ( !IsTitanEntity( ent ) )
		return false
	local soul = ent.GetTitanSoul()
	return IsValid( soul ) && IsValid( soul.bubbleShield )
}

// Enemy pilot currently riding a titan (ours or anyone's).
// Suicide spectres: the spectre subclass that runs at you and blows up (Frontier Overhaul sends
// them in waves).
function IsBotSuicideSpectre( ent )
{
	if ( !IsValid( ent ) || !ent.IsNPC() || ent.GetClassname() != "npc_spectre" )
		return false
	return IsSuicideSpectre( ent )
}

function IsSuicideSpectreNear( bot, radius )
{
	foreach ( spectre in SideNPCs( "npc_spectre", EnemySide( bot ), bot.GetOrigin(), radius.tointeger() ) )
	{
		if ( IsAlive( spectre ) && IsBotSuicideSpectre( spectre ) )
			return true
	}
	return false
}

function IsRodeoing( ent )
{
	return ent.IsPlayer() && !ent.IsTitan() && IsValid( ent.GetTitanSoulBeingRodeoed() )
}

// Diagnostics for in-game tests: written to pilotbots.log only (not the console), and only while
// ::PilotBotsTestLog is true (a test script sets it; the release never does). Lines start with "PBTEST:".
function BotTestLog( text )
{
	if ( !( "PilotBotsTestLog" in getroottable() ) || !::PilotBotsTestLog )
		return
	if ( "PilotBotsLog" in getroottable() )
		PilotBotsLog( "PBTEST: " + text )
}

function BotTestName( ent )
{
	if ( !IsValid( ent ) )
		return "null"
	return ent.IsPlayer() ? ent.GetPlayerName() + ( ent.IsTitan() ? "(titan)" : "(pilot)" ) : ent.GetClassname()
}

// Executing someone: the animation has our body and the first person camera, lined up with the point it plays from
// (CreateMeleeScriptMoverBetweenEnts: from the attacker to the victim), which is also our parent for its length. The
// brain kept aiming at whoever was around meanwhile, and in the kill replay the view was pulled off the execution. A
// human looks at the victim when it starts, so the bot does until it ends.
function BotUpdateExecuting( bot, brain )
{
	local ref = bot.GetParent()
	local state = bot.PlayerMelee_GetState()
	if ( !IsValid( ref ) || !bot.ContextAction_IsActive()
		|| ( state != PLAYER_MELEE_STATE_TITAN_EXECUTION && state != PLAYER_MELEE_STATE_HUMAN_EXECUTION ) )
	{
		if ( "pilotBotsExecuting" in bot.s )
			delete bot.s.pilotBotsExecuting
		return false
	}
	local angles = ref.GetAngles()
	if ( !( "pilotBotsExecuting" in bot.s ) )
	{
		bot.s.pilotBotsExecuting <- { start = Time(), logged = false }
	}
	else if ( !bot.s.pilotBotsExecuting.logged && Time() - bot.s.pilotBotsExecuting.start > 1.0 )
	{
		// Once per execution, well into it: the view held, what the eyes, body and first person arms really have.
		bot.s.pilotBotsExecuting.logged = true
		local eye = bot.EyeAngles()
		local proxy = bot.GetFirstPersonProxy()
		local arms = IsValid( proxy ) ? proxy.GetAngles().y : 999.0
		if ( "PilotBots_Log" in getroottable() )
			PilotBots_Log( format( "execution by %s at %.1f: view held at p%.0f y%.0f, eye p%.0f y%.0f, body y%.0f, arms y%.0f", bot.GetPlayerName(),
				Time().tofloat(), angles.x.tofloat(), angles.y.tofloat(), eye.x.tofloat(), eye.y.tofloat(), bot.GetAngles().y.tofloat(), arms.tofloat() ) )
	}
	brain.pitch = angles.x
	brain.yaw = angles.y
	BotSetInput( bot, 0.0, 0.0, brain.pitch.tofloat(), brain.yaw.tofloat(), 0 )
	return true
}

// The victim of a melee execution: R1Delta marks it with s.meleeExecutionAttacker for the length of the animation
// (_melee_titan.nut, _melee_shared.nut). It counts while the attacker is alive and still in the animation, or
// while we're still attached to it.
// A mark left behind is cleared here. MeleeThread_TitanRipsPilot (the Stryder / Atlas execution of a player's
// titan) calls PlayerMelee_ExecutionEndTarget on the pilot in its OnThreadEnd, but started target mode on the
// temporary NPC titan: that call fails ("Not currently in melee execution target mode") and the rest of OnThreadEnd
// never runs, so the pilot kept the mark and stayed invulnerable.
function BotIsBeingExecuted( bot )
{
	if ( !( "meleeExecutionAttacker" in bot.s ) )
		return false
	local attacker = bot.s.meleeExecutionAttacker
	if ( IsValid( attacker ) && IsAlive( attacker ) && ( attacker.ContextAction_IsActive() || IsValid( bot.GetParent() ) ) )
		return true
	delete bot.s.meleeExecutionAttacker
	if ( IsAlive( bot ) )
		bot.ClearInvulnerable()
	printt( "BotAI:", bot.GetPlayerName(), "cleared an execution mark left behind" )
	return false
}

// An enemy titan within dist of pos, from the pilot's titan scan (brain.titanEnemies: every
// enemy titan within BOT_TITAN_FIGHT_RADIUS, refreshed by ScanTitanFight each half second).
function IsNearEnemyTitan( brain, pos, dist )
{
	foreach ( titan in brain.titanEnemies )
	{
		if ( IsValid( titan ) && IsAlive( titan ) && Distance( titan.GetOrigin(), pos ) < dist )
			return true
	}
	return false
}

// On foot: anti-titan weapon out while an enemy titan is the target or close by in sight, the
// primary otherwise. The choice is held for a few seconds: switching every time the nearest
// target changed between a titan and a grunt kept restarting the (slow) anti-titan deploy, so the
// weapon never actually came out.
function UpdateWeaponChoice( bot, brain, isTitan )
{
	if ( isTitan )
		return

	local active = bot.GetActiveWeapon()
	brain.usingAntiTitan = IsValid( active ) && IsAntiTitanWeapon( active )
	CheckWeaponSwitch( bot, brain, active )
	// Empty hands (Gun Game takes the weapon and gives the next one): no waiting out the last switch.
	if ( !IsValid( active ) )
		brain.nextWeaponSwitchTime = min( brain.nextWeaponSwitchTime, Time() )

	// Primary dry with a pilot (or grunt) close and in sight: the sidearm is quicker than a reload.
	// Held a few seconds, then the usual choice below brings the primary back to be reloaded (and
	// no swap again until that has had time).
	local now = Time()
	local target = brain.target
	if ( brain.evac == null && IsValid( active ) && !brain.usingAntiTitan && active.GetWeaponPrimaryClipCount() == 0
		&& now - brain.sidearmSwapTime > BOT_SIDEARM_SWAP_COOLDOWN && now - brain.weaponSwitchTime > BOT_WEAPON_DEPLOY_TIME
		&& target != null && IsValid( target ) && !IsTitanEntity( target ) && now - brain.targetLastSeenTime < 0.3
		&& Distance( bot.GetOrigin(), target.GetOrigin() ) < BOT_SIDEARM_SWAP_DIST )
	{
		local sidearm = GetPilotSideArmWeapon( bot )
		if ( sidearm != null && sidearm != active && sidearm.GetWeaponPrimaryClipCount() > 0 )
		{
			bot.SetActiveWeapon( sidearm.GetWeaponClassName() )
			brain.weaponWanted = sidearm
			brain.weaponSwitchTime = now
			brain.weaponCheckDone = false
			brain.sidearmSwapTime = now
			brain.nextWeaponSwitchTime = now + BOT_SIDEARM_HOLD_TIME
			return
		}
	}

	if ( now < brain.nextWeaponSwitchTime )
		return

	local weapon = WantsAntiTitanWeapon( bot, brain ) ? GetBotUsableAntiTitanWeapon( bot ) : null
	if ( weapon == null )
		weapon = GetBotPilotPrimaryWeapon( bot )
	// Kraber with a pilot or grunt right in its face: the sidearm (a scoped bolt action loses that).
	if ( weapon != null && weapon.GetWeaponClassName() == BOT_SNIPER_CLASS && brain.evac == null
		&& target != null && IsValid( target ) && !IsTitanEntity( target ) && now - brain.targetLastSeenTime < 0.5
		&& Distance( bot.GetOrigin(), target.GetOrigin() ) < BOT_SNIPER_CLOSE_DIST )
	{
		local sidearm = GetPilotSideArmWeapon( bot )
		if ( sidearm != null && sidearm.GetWeaponPrimaryClipCount() > 0 )
		{
			if ( !IsValid( active ) || active != sidearm )
			{
				bot.SetActiveWeapon( sidearm.GetWeaponClassName() )
				brain.weaponWanted = sidearm
				brain.weaponSwitchTime = now
				brain.weaponCheckDone = false
			}
			brain.nextWeaponSwitchTime = now + BOT_SNIPER_CLOSE_HOLD
			return
		}
	}
	if ( weapon == null )
		weapon = GetPilotSideArmWeapon( bot )
	// Neither, as with Gun Game's launchers and its knife: whatever there is.
	if ( weapon == null && !IsValid( active ) )
	{
		local mains = bot.GetMainWeapons()
		if ( mains.len() > 0 )
			weapon = mains[0]
	}
	if ( weapon == null || ( IsValid( active ) && active == weapon ) )
		return

	bot.SetActiveWeapon( weapon.GetWeaponClassName() )
	brain.weaponWanted = weapon
	brain.weaponSwitchTime = Time()
	brain.weaponCheckDone = false
	brain.nextWeaponSwitchTime = Time() + BOT_WEAPON_HOLD_TIME
}

// Gun Game leaves bots with weapons that are little use up close: at the knife level an unloaded pistol (see
// PilotBots_GunGameGiveKnife), and launchers against pilots. They run in and kick from farther out then.
function UpdateMeleeRush( bot, brain, isTitan, targetIsTitan )
{
	brain.gunless = false
	brain.meleeRushDist = 0.0
	if ( isTitan || GameRules.GetGameMode() != "gg" )
		return
	local active = bot.GetActiveWeapon()
	if ( !IsValid( active ) )
		return

	local hasAmmo = false
	foreach ( weapon in bot.GetMainWeapons() )
	{
		if ( BotWeaponHasAmmo( bot, weapon ) )
			hasAmmo = true
	}
	if ( !hasAmmo )
	{
		brain.gunless = true
		brain.meleeRushDist = BOT_GUNLESS_RUSH_DIST
	}
	else if ( !targetIsTitan && ( BotWeaponClass( active ) == "mp_weapon_rocket_launcher" || BotWeaponClass( active ) == BOT_MGL_CLASS ) )
		brain.meleeRushDist = max( BOT_LAUNCHER_RUSH_DIST, GetLauncherSafeDist( active ) + BOT_LAUNCHER_RUSH_MARGIN )
}

// How far the explosion of this weapon reaches, mods included (0 if unknown).
function GetWeaponBlastRadius( weapon )
{
	local radius = null
	try { radius = weapon.GetWeaponModSetting( "explosionradius" ) }
	catch ( e ) {}
	return radius != null ? radius.tofloat() : 0.0
}

function GetLauncherSafeDist( weapon )
{
	return max( BOT_LAUNCHER_MIN_DIST, GetWeaponBlastRadius( weapon ) + BOT_LAUNCHER_BLAST_MARGIN )
}

// Gun Game, a launcher in hand and a pilot right here: the kick, not a shot at our own feet.
function IsTooCloseForLauncher( bot, brain )
{
	if ( brain.meleeRushDist <= 0.0 || brain.gunless || brain.target == null || !IsValid( brain.target ) )
		return false
	local weapon = bot.GetActiveWeapon()
	if ( !IsValid( weapon ) )
		return false
	local minDist = GetLauncherSafeDist( weapon )
	if ( fabs( brain.target.GetOrigin().z - bot.GetOrigin().z ) >= BOT_MELEE_MAX_HEIGHT_DIFF )
		minDist *= BOT_LAUNCHER_HEIGHT_SCALE
	return Distance( bot.GetOrigin(), brain.target.GetOrigin() ) < minDist
}

// On foot with the Grenade Launcher (any mode) or, in Gun Game, the Archer: would this shot go off in our own
// face? (Target too close, or a wall or the ground in the line of fire within the blast.)
function IsLauncherShotUnsafe( bot, brain, weapon )
{
	if ( bot.IsTitan() || !IsValid( weapon ) )
		return false
	local weaponClass = BotWeaponClass( weapon )
	if ( weaponClass != BOT_MGL_CLASS && !( weaponClass == "mp_weapon_rocket_launcher" && brain.meleeRushDist > 0.0 ) )
		return false
	if ( IsTooCloseForLauncher( bot, brain ) )
		return true
	local eye = bot.EyePosition()
	local ahead = eye + Vector( brain.pitch, brain.yaw, 0 ).AnglesToForward() * GetWeaponBlastRadius( weapon )
	return TraceLine( eye, ahead, bot, TRACE_MASK_SOLID_BRUSHONLY, TRACE_COLLISION_GROUP_NONE ).fraction < 1.0
}

// The Charge Rifle counts too: R1Delta's own mp_weapon_defender.txt has no "is_anti_titan" key
// (Frontier Overhaul's copy does), so without the class check bots never took it out against titans.
function IsAntiTitanWeapon( weapon )
{
	return weapon.GetWeaponInfoFileKeyField( "is_anti_titan" ) == 1 || weapon.GetWeaponClassName() == "mp_weapon_defender"
}

// GetPilotAntiTitanWeapon / GetPilotAntiPersonnelWeapon (_utility.nut), with IsAntiTitanWeapon.
function GetBotPilotAntiTitanWeapon( bot )
{
	foreach ( weapon in bot.GetMainWeapons() )
	{
		if ( IsAntiTitanWeapon( weapon ) )
			return weapon
	}
	return null
}

function GetBotPilotPrimaryWeapon( bot )
{
	foreach ( weapon in bot.GetMainWeapons() )
	{
		if ( weapon.GetWeaponInfoFileKeyField( "is_sidearm" ) != 1 && !IsAntiTitanWeapon( weapon ) )
			return weapon
	}
	return null
}

// Anti-titan weapon out? Kept out for a while once a titan was around (each switch costs a slow
// deploy), and while peeking at titans from cover; but an enemy pilot in sight up close is a
// gunfight, and that needs the primary.
function WantsAntiTitanWeapon( bot, brain )
{
	// On the evac run titans aren't fought: the primary stays out (a launcher's ADS / charge
	// would stop the sprint).
	if ( brain.evac != null )
		return false
	local now = Time()
	local target = brain.target
	local targetKnown = target != null && IsValid( target ) && now - brain.targetLastSeenTime < 3.0
	local pilotInSight = targetKnown && now - brain.targetLastSeenTime < BOT_THINK_INTERVAL * 2 && target.IsPlayer() && !target.IsTitan()
	if ( pilotInSight && Distance( bot.GetOrigin(), target.GetOrigin() ) < BOT_AT_PILOT_SWAP_DIST )
		return false

	if ( targetKnown && IsTitanEntity( target ) )
	{
		brain.atWantUntil = now + BOT_AT_KEEP_TIME
		return true
	}
	if ( brain.cover != null && brain.cover.titanCover && brain.cover.canPeek )
		return true
	// The keep-out time doesn't hold the launcher against a pilot we're now fighting (the Archer
	// can't even lock onto one); a titan still in sight below does.
	if ( now < brain.atWantUntil && !pilotInSight )
		return true

	local eye = bot.EyePosition()
	foreach ( titan in GetTitansOfTeam( EnemySide( bot ), bot.GetOrigin(), BOT_PILOT_AT_ENGAGE_DIST ) )
	{
		if ( IsAlive( titan ) && CanSee( bot, eye, titan ) )
		{
			brain.atWantUntil = now + BOT_AT_KEEP_TIME
			return true
		}
	}
	return false
}

// The Archer only fires with ADS held (lock-on starts on zoom in), so it's useless if the ADS
// button was never found; the bot then treats titans as if it had no anti-titan weapon.
function GetBotAntiTitanWeapon( bot )
{
	local weapon = GetBotPilotAntiTitanWeapon( bot )
	if ( weapon != null && weapon.GetWeaponClassName() == "mp_weapon_rocket_launcher" && ( file.adsBit == 0 || file.archerBroken ) )
		return null
	return weapon
}

// The anti-titan weapon, if it can be used right now (see GetBotAntiTitanWeapon) and still has
// ammo (loaded or in reserve); else null. An empty launcher is no reason to stand and fight a titan.
function GetBotUsableAntiTitanWeapon( bot )
{
	local weapon = GetBotAntiTitanWeapon( bot )
	if ( weapon == null || !BotWeaponHasAmmo( bot, weapon ) )
		return null
	return weapon
}

// Weapons that need more than holding the trigger: "lock" (Archer: ADS until locked on),
// "guided" (Archer with guided missiles: no lock-on, fired through the sights and steered by
// the aim), "charge" (Charge Rifle: hold until fully charged, then let go), or null.
function GetWeaponFireMode( weapon )
{
	local weaponClass = BotWeaponClass( weapon )
	if ( weaponClass == "mp_weapon_rocket_launcher" )
	{
		local guided = false
		// (Frontier Overhaul's launcher only knows its own mod: with the stock name it still needs a lock.)
		try { guided = weapon.HasMod( PilotBots_GuidedMissileMod() ) }
		catch ( e ) {}
		return guided ? "guided" : "lock"
	}
	if ( weaponClass == "mp_weapon_defender" )
		return "charge"
	if ( weaponClass == "mp_weapon_smart_pistol" )
		return "smart"
	if ( weaponClass == BOT_SNIPER_CLASS )
		return "sniper"
	if ( weaponClass == BOT_FO_MINIGUN )
		return "spin"
	return null
}

// Server-side check that a requested switch went through, reported once per bot.
function CheckWeaponSwitch( bot, brain, active )
{
	if ( brain.weaponCheckDone || Time() - brain.weaponSwitchTime < BOT_WEAPON_SWITCH_CHECK )
		return
	brain.weaponCheckDone = true
	if ( !IsValid( brain.weaponWanted ) || ( IsValid( active ) && active == brain.weaponWanted ) )
		return

	if ( !( "botWeaponSwitchReported" in level ) )
		level.botWeaponSwitchReported <- {}
	local name = bot.GetPlayerName()
	if ( name in level.botWeaponSwitchReported )
		return
	level.botWeaponSwitchReported[ name ] <- true
	printt( "BotAI:", name, "asked for", brain.weaponWanted.GetWeaponClassName(), "but still has",
		IsValid( active ) ? active.GetWeaponClassName() : "nothing" )
}

// Archer lock-on complete on any target?
function IsSmartAmmoLocked( weapon )
{
	if ( !weapon.SmartAmmo_IsEnabled() )
		return false
	foreach ( target in weapon.SmartAmmo_GetTargets() )
	{
		if ( target.fraction >= 1.0 )
			return true
	}
	return false
}

// Archer lock-on under way on any target? (SmartAmmo_IsEnabled alone only means the sights are up.)
function IsSmartAmmoLocking( weapon )
{
	if ( !weapon.SmartAmmo_IsEnabled() )
		return false
	foreach ( target in weapon.SmartAmmo_GetTargets() )
	{
		if ( target.fraction > 0.01 )	// _smart_ammo.nut parks known targets at 0.0001
			return true
	}
	return false
}

// Tactical ability and ordnance, used when they help the bot survive a fight.
// Pressing one that isn't charged does nothing, so a failed press is just retried later.
function UpdateAbilities( bot, brain, isTitan, hasVisibleTarget )
{
	local pressed = 0
	local now = Time()
	local healthFrac = bot.GetHealth().tofloat() / max( bot.GetMaxHealth(), 1 )

	if ( !isTitan )
		ConfirmTactic( bot, brain, now )

	if ( now > brain.nextTacticalTime )
	{
		local useTactical = false
		if ( isTitan )
		{
			// Smoke / particle wall while taking a beating. The vortex shield is held, not tapped
			// (see UpdateTitanVortex).
			local tactical = bot.GetOffhandWeapon( 1 )
			local isVortex = IsValid( tactical ) && tactical.GetWeaponClassName() == "mp_titanweapon_vortex_shield"
			useTactical = !isVortex && hasVisibleTarget && healthFrac < brain.lethality.titan.tacticalHealth
		}
		else if ( GetBotTacticalClass( bot ) == BOT_FO_COVER )
		{
			useTactical = WantsDeployableCover( bot, brain, hasVisibleTarget )
			if ( useTactical )
				StartCoverThrow( bot, brain )
		}
		else if ( GetBotTacticalClass( bot ) == BOT_FO_HOLOGRAM )
		{
			useTactical = WantsHologram( bot, brain, hasVisibleTarget, healthFrac )
		}
		else
		{
			// Cloak/stim to break away as soon as a retreat starts, or when a fight is going badly.
			// Out of combat, the odd use while hunting (active radar pings who's around).
			// On the evac run: stim / cloak the moment anything threatens the way to the ship.
			// (Cloak is kept for the retreat: shooting on breaks it. Nor is it spent on dodging a grenade.)
			local isCloak = GetBotTacticalClass( bot ) == BOT_CLOAK_CLASS
			useTactical = ( brain.fleeing && !( isCloak && brain.fleeDirect ) && now - brain.fleeStartTime < 1.0 )
				|| ( !isCloak && hasVisibleTarget && healthFrac < BOT_TACTICAL_LOW_HEALTH )
				|| ( !hasVisibleTarget && brain.prey != null && RandomInt( 150 ) == 0 )
				|| ( brain.evac != null && ( hasVisibleTarget || now < brain.underFireUntil || brain.titanEnemies.len() > 0 ) )
			if ( !useTactical && isCloak && healthFrac > 0.9 )
				useTactical = WantsCloakAmbush( bot, brain, hasVisibleTarget, now )
		}

		if ( useTactical )
		{
			pressed = pressed | BOT_IN_OFFHAND_TACTICAL
			brain.nextTacticalTime = now + RandomFloat( BOT_TACTICAL_RETRY_MIN, BOT_TACTICAL_RETRY_MAX )
		}
	}

	// Pilots on the evac run: no grenades (the throw turns the view and holds it on the arc,
	// skewing the run).
	if ( !isTitan && brain.evac != null )
		return pressed

	if ( isTitan )
		pressed = pressed | UpdateTitanCore( bot, brain, hasVisibleTarget, healthFrac )

	// Titan ordnance is held, not pressed: see UpdateTitanOrdnance.
	if ( isTitan || now <= brain.nextOrdnanceTime )
		return pressed

	// Something is already on its way out of the hand (a grenade, or the Deployable Cover just above).
	if ( brain.lobPos != null && now < brain.lobUntil )
		return pressed

	// Pressing it with no charge left does nothing: don't burn the whole cooldown on that.
	local ordnance = bot.GetOffhandWeapon( 0 )
	if ( !IsValid( ordnance ) || ordnance.GetWeaponPrimaryClipCount() <= 0 )
	{
		brain.nextOrdnanceTime = now + BOT_ORDNANCE_NOT_READY
		return pressed
	}
	local profile = GetOrdnanceProfile( ordnance )

	// A throw now would cut short the weapon coming out, or a launcher that's shooting / locked on.
	if ( now - brain.weaponSwitchTime < BOT_WEAPON_DEPLOY_TIME
		|| ( brain.usingAntiTitan && ( brain.firing || IsAntiTitanLockedNow( bot ) ) ) )
	{
		brain.nextOrdnanceTime = now + BOT_ORDNANCE_BUSY_RETRY
		return pressed
	}

	// Pilots: where to throw, if anywhere this check. Running away, only satchels and mines are
	// worth it: dropped behind us, in the way of whoever is chasing.
	// (Dropped at our feet, looking down along the run: turning to face the pursuer would stall the
	// run, and the aim hold would keep turning back to the spot as we pass it.)
	local throwAt = null
	local origin = bot.GetOrigin()
	local drop = false
	if ( brain.fleeing )
	{
		drop = !brain.fleeDirect && profile.drop && brain.fleeFrom != null && Distance( origin, brain.fleeFrom ) < BOT_ORDNANCE_DROP_DIST
		if ( drop )
			throwAt = origin
	}
	else
	{
		throwAt = GetPilotGrenadeSpot( bot, brain, hasVisibleTarget, healthFrac, profile, ordnance )
	}
	if ( throwAt == null )
	{
		brain.nextOrdnanceTime = now + RandomFloat( BOT_ORDNANCE_RETRY_MIN, BOT_ORDNANCE_RETRY_MAX )
		return pressed
	}

	brain.lobPos = throwAt
	brain.lobProfile = profile
	brain.lobDrop = drop
	brain.lobTarget = ( "straight" in profile ) ? brain.target : null
	brain.lobUntil = now + BOT_ORDNANCE_LOB_TIME
	if ( drop )
		AimTowards( brain, brain.yaw, BOT_ORDNANCE_DROP_PITCH )
	else
		AimLob( bot, brain, throwAt, profile )
	pressed = pressed | BOT_IN_OFFHAND_ORDNANCE
	brain.nextOrdnanceTime = now + RandomFloat( BOT_ORDNANCE_COOLDOWN_MIN, BOT_ORDNANCE_COOLDOWN_MAX ) * brain.lethality.pilot.grenadeCooldownScale
	if ( brain.gunless && "straight" in profile )
		brain.nextOrdnanceTime = now + RandomFloat( BOT_GUNLESS_KNIFE_MIN, BOT_GUNLESS_KNIFE_MAX )
	return pressed
}

function GetBotTacticalClass( bot )
{
	local tactical = bot.GetOffhandWeapon( 1 )
	return IsValid( tactical ) ? BotWeaponClass( tactical ) : ""
}

// The weapon's class, with older Frontier Overhaul gear (mp_weapon_megaN) under its current name.
function BotWeaponClass( weapon )
{
	local weaponClass = weapon.GetWeaponClassName()
	switch ( weaponClass )
	{
		case "mp_weapon_mega3":
			return BOT_FO_MINIGUN
		case "mp_weapon_mega5":
			return BOT_FO_KNIFE
		case "mp_weapon_mega6":
			return BOT_FO_COVER
		case "mp_weapon_mega7":
			return BOT_FO_HOLOGRAM
	}
	return weaponClass
}

//---------------------------------------------------------
// Frontier Overhaul tacticals (only reached with that addon's weapons, see BOT_FO_*)
//---------------------------------------------------------
// Deployable Cover: taking fire in a fight, on our feet: drop it at our feet and fight from inside
// the dome. Not against titans (a stomp or a few rounds and it's gone), not while running away.
function WantsDeployableCover( bot, brain, hasVisibleTarget )
{
	if ( brain.dome != null || brain.evac != null || brain.fleeing || !hasVisibleTarget )
		return false
	if ( Time() > brain.underFireUntil || !IsBotOnFloor( bot ) || bot.IsWallRunning() )
		return false
	if ( brain.target == null || !IsValid( brain.target ) || IsTitanEntity( brain.target ) )
		return false
	local tactical = bot.GetOffhandWeapon( 1 )
	return IsValid( tactical ) && tactical.GetWeaponPrimaryClipCount() > 0
}

// The cover is tossed like a satchel being dropped: looking down at our feet (it sticks there).
function StartCoverThrow( bot, brain )
{
	local now = Time()
	brain.lobPos = bot.GetOrigin()
	brain.lobProfile = null
	brain.lobDrop = true
	brain.lobTarget = null
	brain.lobUntil = now + BOT_ORDNANCE_LOB_TIME
	AimTowards( brain, brain.yaw, BOT_ORDNANCE_DROP_PITCH )
	brain.dome = { pos = bot.GetOrigin(), start = now, until = now + BOT_COVER_HOLD_MAX, sphere = null, nextScan = now + BOT_COVER_ARM_TIME }
}

// Where to move to stay in our dome, or null once it's over. A zero vector means stand still.
// Until the dome is up: fight as usual (the cover sticks at our feet). Then: near its center, side-stepping across
// the line to the target. An enemy that walked in makes it useless: back to fighting as usual.
function GetCoverHoldMove( bot, brain )
{
	local c = brain.dome
	local now = Time()
	if ( now > c.until || brain.evac != null )
	{
		brain.dome = null
		return null
	}
	local origin = bot.GetOrigin()

	if ( c.sphere == null )
	{
		if ( now >= c.nextScan )
		{
			c.nextScan = now + 0.25
			c.sphere = FindOwnCoverDome( bot, c.pos )
			if ( c.sphere != null )
				brain.nextTacticalTime = now + BOT_COVER_COOLDOWN
		}
		if ( c.sphere == null )
		{
			if ( now - c.start > BOT_COVER_FIND_TIME )
			{
				// The toss didn't happen (still recharging, or it fell somewhere it couldn't stick).
				brain.dome = null
				brain.nextTacticalTime = now + BOT_COVER_RETRY
			}
			return null	// keep fighting as usual until the dome is up
		}
	}
	if ( !IsValid( c.sphere ) )
	{
		brain.dome = null	// timed out or shot down
		return null
	}

	local center = c.sphere.GetOrigin()
	local target = brain.target
	if ( target == null || !IsValid( target ) || !IsAlive( target ) )
	{
		local toCenter = center - origin
		toCenter = Vector( toCenter.x, toCenter.y, 0 )
		return Length2D( toCenter ) > BOT_COVER_STAY_RADIUS ? toCenter : Vector( 0, 0, 0 )
	}
	local fromTarget = center - target.GetOrigin()
	fromTarget = Vector( fromTarget.x, fromTarget.y, 0 )
	local len = Length2D( fromTarget )
	if ( len < BOT_COVER_DOME_RADIUS )	// an enemy walked in: the dome no longer shields us from it
	{
		brain.dome = null
		return null
	}
	fromTarget = fromTarget * ( 1.0 / len )
	local along = Vector( -fromTarget.y, fromTarget.x, 0 )
	if ( now > brain.nextStrafeFlip )
	{
		brain.strafeDir = -brain.strafeDir
		brain.nextStrafeFlip = now + RandomFloat( 0.8, 1.6 )
	}
	local lateral = BotClamp( ( origin - center ).Dot( along ) + brain.strafeDir * 50.0, -BOT_COVER_STRAFE, BOT_COVER_STRAFE )
	local toSpot = center + along * lateral - origin
	return Vector( toSpot.x, toSpot.y, 0 )
}

// The dome is a vortex_sphere owned by the pilot that threw the cover, where the cover stuck.
function FindOwnCoverDome( bot, near )
{
	foreach ( ent in GetEntArrayByClass_Expensive( "vortex_sphere" ) )
	{
		if ( IsValid( ent ) && ent.GetOwner() == bot && Distance( ent.GetOrigin(), near ) < 600.0 )
			return ent
	}
	return null
}

// Hologram: a fake pilot runs off the way we face and we cloak for a moment. Sent at the enemy when
// a fight is going badly (it draws the fire while we slip away), when shot by someone we can't see,
// on the evac run under threat, and now and then to open a new fight.
function WantsHologram( bot, brain, hasVisibleTarget, healthFrac )
{
	local now = Time()
	// Ours is still running about: another press would replace it (and the log would show uses
	// that are only presses during the cooldown).
	if ( "hologram" in bot.s && IsValid( bot.s.hologram ) )
		return false
	// The decoy copies an anti-titan weapon in our hands (GetHologramATWeaponName), and Frontier
	// Overhaul's soldier AI then fails to hand it over whenever the decoy spots a titan (a script
	// error each time). With a rifle out, the decoy gets that instead.
	local active = bot.GetActiveWeapon()
	if ( IsValid( active ) )
	{
		switch ( active.GetWeaponClassName() )
		{
			case "mp_weapon_rocket_launcher":
			case "mp_weapon_smr":
			case "mp_weapon_mgl":
			case "mp_weapon_defender":
				return false
		}
	}
	if ( brain.evac != null )
		return hasVisibleTarget || now < brain.underFireUntil
	if ( hasVisibleTarget && healthFrac < BOT_TACTICAL_LOW_HEALTH )
		return true
	if ( !hasVisibleTarget && now < brain.underFireUntil && ( brain.target == null || !IsValid( brain.target ) ) )
		return true
	if ( hasVisibleTarget && brain.hologramRollTarget != brain.target && !IsTitanEntity( brain.target ) )
	{
		brain.hologramRollTarget = brain.target
		local open = BOT_HOLOGRAM_ENGAGE_CHANCE / 100.0
		return RollHologram( bot, brain, "holo2_" + TacticRange( Distance( bot.GetOrigin(), brain.target.GetOrigin() ) ), open )
	}
	// Breaking off from a fight: a decoy to chase, or keep it (once per retreat).
	if ( brain.fleeing && !brain.fleeDirect && brain.holoFleeRoll != brain.fleeStartTime && now - brain.fleeStartTime < 1.5 )
	{
		brain.holoFleeRoll = brain.fleeStartTime
		return RollHologram( bot, brain, "holo2_run", 0.75 )
	}
	return false
}

// Use the Hologram for this, or save it? chance: the odds before what has worked comes in.
function RollHologram( bot, brain, topic, chance )
{
	local enemy = brain.target
	local option = PickTactic( bot, brain, topic, [ "use", "save" ], [ chance, 1.0 - chance ], enemy )
	if ( option == "save" )
	{
		FollowTactic( bot, topic, option, enemy, BOT_TACTIC_FOLLOW )
		return false
	}
	brain.tacticPending = { at = Time() + BOT_ABILITY_CONFIRM, kind = "hologram", topic = topic, option = option, enemy = enemy }
	return true
}

// Cloak to sneak up on a pilot who hasn't noticed us (in sight and looking elsewhere, or a lead we're
// following), or keep it to get away with? Asked now and then; by what has worked.
function WantsCloakAmbush( bot, brain, hasVisibleTarget, now )
{
	if ( now < brain.nextCloakThink || brain.fleeing || brain.evac != null || now < brain.underFireUntil
		|| IsCloaked( bot ) || IsBotSniperWeapon( bot.GetActiveWeapon() ) )
		return false
	local enemy = null
	local pos = null
	if ( hasVisibleTarget )
	{
		enemy = brain.target
		if ( !enemy.IsPlayer() || enemy.IsTitan() || IsLookingAt( enemy, bot ) )
			return false
		pos = enemy.GetOrigin()
	}
	else
	{
		enemy = brain.prey
		if ( enemy == null || !IsValid( enemy ) || !enemy.IsPlayer() || enemy.IsTitan() )
			return false
		local lead = GetIntel( IntelKey( bot ), enemy )
		if ( lead == null )
			return false
		pos = lead.pos
	}
	local dist = Distance( bot.GetOrigin(), pos )
	if ( dist < BOT_CLOAK_AMBUSH_MIN || dist > BOT_CLOAK_AMBUSH_MAX )
		return false

	brain.nextCloakThink = now + BOT_CLOAK_THINK
	local option = PickTactic( bot, brain, "cloak", [ "ambush", "save" ], [ 0.4, 0.6 ], enemy )
	if ( option == "save" )
	{
		FollowTactic( bot, "cloak", option, enemy, BOT_CLOAK_THINK )
		return false
	}
	brain.tacticPending = { at = now + BOT_ABILITY_CONFIRM, kind = "cloak", topic = "cloak", option = option, enemy = enemy }
	return true
}

// Pressing an ability that is still recharging does nothing: the choice only counts once it's seen working.
function ConfirmTactic( bot, brain, now )
{
	local pending = brain.tacticPending
	if ( pending == null || now < pending.at )
		return
	brain.tacticPending = null
	local enemy = pending.enemy != null && IsValid( pending.enemy ) ? pending.enemy : null
	if ( pending.kind == "cloak" )
	{
		if ( !IsCloaked( bot ) )
			return
		brain.stalkUntil = now + BOT_CLOAK_STALK_TIME
		FollowTactic( bot, pending.topic, pending.option, enemy, BOT_CLOAK_THINK )
		return
	}
	if ( !( "hologram" in bot.s ) || !IsValid( bot.s.hologram ) )
		return
	// (The bot fights on: walking off to another angle right after, in full view, got it killed.)
	FollowTactic( bot, pending.topic, pending.option, enemy, BOT_TACTIC_FOLLOW )
}

// Sneaking up cloaked on the pilot in sight, who hasn't noticed: true while it's worth holding fire for.
// Over for good once they turn to us, hit us, or we're close enough to open up.
function IsCloakStalking( bot, brain, hasVisibleTarget )
{
	local now = Time()
	if ( now >= brain.stalkUntil )
		return false
	if ( !IsCloaked( bot ) || now < brain.underFireUntil || brain.fleeing || brain.evac != null )
	{
		brain.stalkUntil = 0.0
		return false
	}
	if ( !hasVisibleTarget )
		return false
	local enemy = brain.target
	if ( !enemy.IsPlayer() || enemy.IsTitan() || IsLookingAt( enemy, bot )
		|| Distance( bot.GetOrigin(), enemy.GetOrigin() ) < BOT_CLOAK_STALK_DIST )
	{
		brain.stalkUntil = 0.0
		return false
	}
	return true
}

// Throw range and arc for this ordnance (see file.ordnanceProfiles); frag-like defaults otherwise.
function GetOrdnanceProfile( weapon )
{
	local weaponClass = BotWeaponClass( weapon )
	if ( weaponClass in file.ordnanceProfiles )
		return file.ordnanceProfiles[ weaponClass ]
	return { minDist = BOT_ORDNANCE_MIN_DIST, maxDist = BOT_ORDNANCE_MAX_DIST, lift = 0.008, liftMax = 12.0, drop = false }
}

// The Archer out and locked on: a grenade now would throw the lock away.
function IsAntiTitanLockedNow( bot )
{
	local active = bot.GetActiveWeapon()
	return IsValid( active ) && GetWeaponFireMode( active ) == "lock" && IsSmartAmmoLocked( active )
}

// Where a pilot bot should throw its grenade right now, or null.
// - Target in sight (within this ordnance's range): titans always, pilots often (always when
//   we're losing), grunts and spectres always when bunched up and often on their own (NPC pilots always, arc grenades
//   even more often against spectres). A proximity mine goes in a soldier's path, short of it.
// - Pilot target that just ducked behind cover: at where it was last seen, it's still there.
function GetPilotGrenadeSpot( bot, brain, hasVisibleTarget, healthFrac, profile, ordnance )
{
	local target = brain.target
	if ( target == null || !IsValid( target ) || !IsAlive( target ) )
		return null

	local origin = bot.GetOrigin()
	local ordnanceClass = ordnance.GetWeaponClassName()
	// (A grenade thrown at a drone or a gunship just falls back down.)
	if ( IsFOAirTarget( target ) )
		return null
	if ( hasVisibleTarget )
	{
		local targetPos = target.GetOrigin()
		local dist = Distance( origin, targetPos )
		if ( dist < profile.minDist || dist > profile.maxDist )
			return null
		// Throwing knife: it does nothing to titans, and kills anything else in one hit. Thrown
		// straight at the body (the hold after the press keeps tracking it, see BotThinkTick).
		if ( "straight" in profile )
		{
			if ( IsTitanEntity( target ) )
				return null
			if ( !target.IsPlayer() && RandomInt( 100 ) >= BOT_ORDNANCE_NPC_CHANCE )
				return null
			return target.GetWorldSpaceCenter()
		}
		local isTitan = IsTitanEntity( target )
		local use = false
		if ( isTitan )
			use = true
		else if ( target.IsPlayer() )
			use = healthFrac < 0.7 || RandomInt( 100 ) < brain.lethality.pilot.grenadePilotChance
		else
		{
			local chance = BOT_ORDNANCE_NPC_CHANCE
			if ( target.GetClassname() == "npc_spectre" && ordnanceClass == "mp_weapon_grenade_emp" )
				chance += BOT_ORDNANCE_SPECTRE_EMP_BONUS
			use = RandomInt( 100 ) < chance || GetNPCDanger( target ) >= BOT_NPC_DANGER_TURRET
				|| GetEnemyNPCs( target.GetTeam(), targetPos, BOT_NPC_GROUP_RADIUS ).len() >= BOT_NPC_GRENADE_GROUP
		}
		if ( !use )
			return null
		if ( !isTitan && ordnanceClass == "mp_weapon_proximity_mine" )
			return origin + ( targetPos - origin ) * 0.7
		// Very high lethality: throw where the target is going (range checked on where it is).
		local grenadeLead = brain.lethality.pilot.grenadeLead
		if ( grenadeLead > 0.0 )
		{
			local vel = target.GetVelocity()
			local lead = Vector( vel.x, vel.y, 0 ) * grenadeLead
			local leadLen = Length2D( lead )
			if ( leadLen > 300.0 )
				lead = lead * ( 300.0 / leadLen )
			targetPos = targetPos + lead
		}
		return targetPos
	}

	// Flush it out of cover (not with a knife: it only hits what it's thrown straight at).
	if ( "straight" in profile || !target.IsPlayer() || IsTitanEntity( target ) || brain.targetLastSeenPos == null )
		return null
	local lost = Time() - brain.targetLastSeenTime
	if ( lost < BOT_ORDNANCE_COVER_MIN || lost > BOT_ORDNANCE_COVER_MAX )
		return null
	local dist = Distance( origin, brain.targetLastSeenPos )
	if ( dist < profile.minDist || dist > profile.maxDist )
		return null
	return RandomInt( 100 ) < brain.lethality.pilot.grenadeCoverChance ? brain.targetLastSeenPos : null
}

//---------------------------------------------------------
// Titan ordnance
//---------------------------------------------------------
// How the titan's ordnance is fired: "lock" (Slaved Warheads: needs a full lock when pressed, or it
// dry-fires), "charge" (Multi-Target Missiles: locks build while held, fire on release), "tap".
function GetTitanOrdnanceMode( weapon )
{
	local weaponClass = weapon.GetWeaponClassName()
	if ( weaponClass == "mp_titanweapon_homing_rockets" )
		return "lock"
	if ( weaponClass == "mp_titanweapon_shoulder_rockets" )
		return "charge"
	return "tap"
}

// Off cooldown and loaded (same test the rocket pods use, see _titan_shared.nut).
function IsTitanOrdnanceReady( weapon )
{
	try
	{
		if ( !weapon.IsReadyToFire() || weapon.IsReloading() )
			return false
	}
	catch ( e ) {}
	local clipSize = GetWeaponClipSize( weapon )
	return clipSize <= 0 || weapon.GetWeaponPrimaryClipCount() > 0
}

// Rockets locked so far: a target's fraction counts its full locks (2.0 = two rockets on it).
function GetSmartAmmoLockCount( weapon )
{
	if ( !weapon.SmartAmmo_IsEnabled() )
		return 0.0
	local locks = 0.0
	foreach ( target in weapon.SmartAmmo_GetTargets() )
	{
		if ( target.fraction >= 1.0 )
			locks += floor( target.fraction )
	}
	return locks
}

// Lock-on ordnance (Multi-Target Missiles, Slaved Warheads) is anti-titan: only ever at titans. The locks
// are set from script, so nothing else stops it. Grunts and spectres used to pass whenever the weapon's
// smart_ammo_target_max_locks_soldier/_spectre read as one or more, and FO's and AllStar's weapon files
// leave those keys out, so the default let titans spend their missiles on infantry.
function CanTitanOrdnanceLock( weapon, target )
{
	return IsTitanEntity( target )
}

// Titans always get the ordnance; grunts/spectres when bunched up; pilots often. The pilot roll is
// made once per BOT_TITAN_ORDNANCE_PILOT_SKIP, not every check (that came out as always).
function IsWorthTitanOrdnance( brain, target )
{
	if ( IsTitanEntity( target ) )
		return true
	if ( target.IsPlayer() )
	{
		local now = Time()
		if ( now < brain.ordnancePilotSkipUntil )
			return false
		if ( RandomInt( 100 ) < brain.lethality.titan.ordnancePilotChance )
			return true
		brain.ordnancePilotSkipUntil = now + BOT_TITAN_ORDNANCE_PILOT_SKIP
		return false
	}
	return GetEnemyNPCs( target.GetTeam(), target.GetOrigin(), BOT_NPC_GROUP_RADIUS ).len() >= BOT_TITAN_ORDNANCE_GROUP
}

// Vortex shield: hold the tactical to put it up and catch what's coming at us, let go to throw it
// all back where we're aiming (at the target: the aim stays on it). Put up when an enemy titan in
// sight is shooting at us (we're taking damage, or its rockets are flying our way); held a moment
// so it catches a volley, then released before the charge runs out (the game forces it at full).
// Returns the buttons to hold this tick.
function UpdateTitanVortex( bot, brain, hasVisibleTarget )
{
	local now = Time()
	local vortex = bot.GetOffhandWeapon( 1 )
	if ( !IsValid( vortex ) || vortex.GetWeaponClassName() != "mp_titanweapon_vortex_shield" )
	{
		brain.vortexHoldUntil = 0.0
		return 0
	}
	local charge = vortex.GetWeaponChargeFraction()	// how much of the shield's time is used up

	if ( brain.vortexHoldUntil > 0.0 )
	{
		// Let go: time's up, almost drained, or the target is gone (nothing to throw it at).
		local held = now - brain.vortexHoldStart
		if ( now >= brain.vortexHoldUntil || charge >= BOT_VORTEX_RELEASE_CHARGE
			|| ( !hasVisibleTarget && held > BOT_VORTEX_MIN_HOLD ) )
		{
			brain.vortexHoldUntil = 0.0
			brain.nextVortexTime = now + RandomFloat( BOT_VORTEX_COOLDOWN_MIN, BOT_VORTEX_COOLDOWN_MAX ) * brain.lethality.titan.vortexCooldownScale
			return 0
		}
		return BOT_IN_OFFHAND_TACTICAL
	}

	if ( now < brain.nextVortexTime || !hasVisibleTarget || brain.fleeingNuke || brain.swatting || brain.ordnanceHoldUntil > 0.0
		|| charge > BOT_VORTEX_MAX_START_CHARGE || !IsTitanEntity( brain.target ) )
		return 0
	if ( Distance( bot.GetOrigin(), brain.target.GetOrigin() ) > BOT_VORTEX_MAX_DIST )
		return 0

	// Something to catch: hits coming in, or enemy rockets / grenades flying around us.
	local underFire = now < brain.underFireUntil
	local incoming = false
	if ( !underFire )
	{
		local enemyTeam = EnemySide( bot )
		incoming = SideProjectiles( "rpg_missile", enemyTeam, bot.GetOrigin(), BOT_VORTEX_PROJECTILE_RADIUS ).len() > 0
			|| SideProjectiles( "npc_grenade_frag", enemyTeam, bot.GetOrigin(), BOT_VORTEX_PROJECTILE_RADIUS ).len() > 0
	}
	if ( !underFire && !incoming )
		return 0

	brain.vortexHoldStart = now
	brain.vortexHoldUntil = now + RandomFloat( BOT_VORTEX_HOLD_MIN, BOT_VORTEX_HOLD_MAX )
	return BOT_IN_OFFHAND_TACTICAL
}

// In a titan: fire the ordnance whenever it's ready and there's something worth it in sight.
// Returns the buttons to hold this tick (for BotSetInput): a press is held for a moment (or, for
// Multi-Target Missiles, until enough locks are on), then released. A release is checked a bit
// later to have fired something; a press that never does is logged once per weapon class.
function UpdateTitanOrdnance( bot, brain, hasVisibleTarget )
{
	local now = Time()
	local weapon = bot.GetOffhandWeapon( 0 )

	if ( brain.ordnanceHoldUntil > 0.0 )
	{
		local release = now >= brain.ordnanceHoldUntil || !IsValid( weapon )
		if ( !release && brain.ordnanceMode == "charge" )
		{
			// The game's lock never builds for bots (as with the smart pistol and the Archer): one lock per
			// BOT_TITAN_MTM_LOCK_TIME of hold on the target, set from script (KeepTitanOrdnanceLock).
			local target = brain.ordnanceTarget
			if ( IsValid( target ) && IsAlive( target ) )
			{
				local maxLocks = min( GetSmartAmmoMaxLocks( weapon, target ), BOT_TITAN_ORDNANCE_LOCKS )
				brain.ordnanceLocks = min( ( now - brain.ordnanceHoldStart ) / BOT_TITAN_MTM_LOCK_TIME, maxLocks.tofloat() )
				brain.ordnanceLocks = max( brain.ordnanceLocks, GetSmartAmmoTargetFraction( weapon, target ) )
				if ( now - brain.ordnanceHoldStart >= BOT_TITAN_ORDNANCE_LOCK_MIN )
					release = !hasVisibleTarget || brain.ordnanceLocks >= maxLocks
			}
			else
				release = true
		}
		if ( !release )
			return BOT_IN_OFFHAND_ORDNANCE
		brain.ordnanceHoldUntil = 0.0
		// Let go: the charge ends and the missiles go out on the next usercmd, at whatever is locked then.
		brain.ordnanceFireUntil = brain.ordnanceLocks >= 1.0 ? now + BOT_TITAN_ORDNANCE_FIRE_WINDOW : 0.0
		brain.ordnanceVerifyAt = now + BOT_TITAN_ORDNANCE_VERIFY
		brain.nextOrdnanceTime = now + BOT_TITAN_ORDNANCE_AFTER * brain.lethality.titan.ordnanceDelayScale
		return 0
	}

	if ( brain.ordnanceVerifyAt > 0.0 && now >= brain.ordnanceVerifyAt )
	{
		brain.ordnanceVerifyAt = 0.0
		if ( IsValid( weapon ) )
		{
			local fired = weapon.GetWeaponPrimaryClipCount() < brain.ordnanceClip || !IsTitanOrdnanceReady( weapon )
			local weaponClass = weapon.GetWeaponClassName()
			local key = weaponClass + ( fired ? " fired" : " miss" )
			if ( !( key in file.ordnanceMissReported ) )
			{
				file.ordnanceMissReported[ key ] <- true
				local line = "BotAI: " + bot.GetPlayerName() + " " + weaponClass + " (" + brain.ordnanceMode + "): "
					+ ( fired ? "fired" : "held but nothing fired" ) + format( ", %.1f locks", brain.ordnanceLocks )
				printt( line )
				if ( "PilotBotsLog" in getroottable() )
					PilotBotsLog( line )
			}
		}
	}

	if ( !hasVisibleTarget )
		brain.ordnanceLockWaitSince = 0.0
	if ( now < brain.nextOrdnanceTime || !hasVisibleTarget || brain.fleeingNuke || !IsValid( weapon ) || brain.vortexHoldUntil > 0.0 )
		return 0
	brain.nextOrdnanceTime = now + BOT_TITAN_ORDNANCE_CHECK * brain.lethality.titan.ordnanceDelayScale

	local target = brain.target
	if ( IsInBubbleShield( target ) || !IsTitanOrdnanceReady( weapon ) )
		return 0
	local dist = Distance( bot.GetOrigin(), target.GetOrigin() )
	if ( dist < BOT_TITAN_ORDNANCE_MIN_DIST || dist > BOT_TITAN_ORDNANCE_MAX_DIST || !IsWorthTitanOrdnance( brain, target ) )
		return 0

	local mode = GetTitanOrdnanceMode( weapon )
	if ( mode != "tap" && !CanTitanOrdnanceLock( weapon, target ) )
		return 0
	if ( mode == "lock" )
	{
		// Pressed without a full lock it only dry-fires and starts the cooldown.
		local locked = false
		try { locked = IsSmartAmmoLocked( weapon ) }
		catch ( e ) {}
		if ( !locked )
		{
			// The game's lock-on doesn't build for bots (same as the Archer, see UpdateArcherFiring):
			// once the target has been in front of us for BOT_TITAN_SLAVED_LOCK_TIME, the lock is set
			// from script, the way Respawn's coop titans fire it (_coop_titans.nut RocketPodsFire_HomingRockets).
			// Meanwhile the player being locked onto gets the warning (UpdateLockWarning).
			local toTarget = VectorToAngles( target.GetWorldSpaceCenter() - bot.EyePosition() )
			if ( fabs( NormalizeYaw( toTarget.y - brain.yaw ) ) > BOT_TITAN_SLAVED_LOCK_ANGLE )
			{
				brain.ordnanceLockWaitSince = 0.0
				return 0
			}
			if ( brain.ordnanceLockWaitSince == 0.0 )
				brain.ordnanceLockWaitSince = now
			brain.ordnanceLockSeen = now
			if ( now - brain.ordnanceLockWaitSince < BOT_TITAN_SLAVED_LOCK_TIME )
				return 0

			try
			{
				if ( !weapon.SmartAmmo_IsEnabled() )
					weapon.SmartAmmo_Enable()
				local locks = 1.0
				try { locks = max( SmartAmmo_GetTargetMaxLocks( weapon, target ), 1.0 ) }
				catch ( e ) {}
				weapon.SmartAmmo_SetTarget( target, locks )
				locked = IsSmartAmmoLocked( weapon )
				brain.ordnanceLocks = locks
			}
			catch ( e ) {}
			if ( !locked )
			{
				// The lock set from script didn't take either: say so once, try again after another lock time.
				if ( !( "nolock" in file.ordnanceMissReported ) )
				{
					file.ordnanceMissReported[ "nolock" ] <- true
					local line = "BotAI: " + bot.GetPlayerName() + " couldn't set a " + weapon.GetWeaponClassName() + " lock from script"
					printt( line )
					if ( "PilotBotsLog" in getroottable() )
						PilotBotsLog( line )
				}
				brain.ordnanceLockWaitSince = 0.0
				return 0
			}
		}
		brain.ordnanceLockWaitSince = 0.0
	}
	else if ( mode == "charge" )
	{
		// Locking takes a while: not with the target already on top of us (we're punching it).
		if ( dist < BOT_TITAN_MELEE_RUSH_DIST )
			return 0
	}
	else
	{
		// Dumb-fire: only when actually pointed at the target.
		local toTarget = VectorToAngles( target.GetWorldSpaceCenter() - bot.EyePosition() )
		if ( fabs( NormalizeYaw( toTarget.y - brain.yaw ) ) > BOT_TITAN_ORDNANCE_ANGLE )
			return 0
	}

	BotTestLog( bot.GetPlayerName() + " titan ordnance " + weapon.GetWeaponClassName() + " (" + mode + ") at " + BotTestName( target ) )
	brain.ordnanceMode = mode
	brain.ordnanceHoldStart = now
	brain.ordnanceHoldUntil = now + ( mode == "charge" ? BOT_TITAN_ORDNANCE_LOCK_MAX : BOT_TITAN_ORDNANCE_TAP_HOLD )
	brain.ordnanceClip = weapon.GetWeaponPrimaryClipCount()
	brain.ordnanceTarget = target
	if ( mode == "charge" )
		brain.ordnanceLocks = 0.0
	else if ( mode == "lock" )
		brain.ordnanceFireUntil = brain.ordnanceHoldUntil + BOT_TITAN_ORDNANCE_FIRE_WINDOW
	else
		brain.ordnanceTarget = null
	return BOT_IN_OFFHAND_ORDNANCE
}

// Keeps the lock the held / just fired lock-on ordnance needs (Slaved Warheads, Multi-Target Missiles).
// Run after UpdateLockWarning: taking the lock-on warning down clears its custom fraction source on the
// victim, and that wiped the lock the press was about to fire at (the warning showed, nothing came).
function KeepTitanOrdnanceLock( bot, brain )
{
	local target = brain.ordnanceTarget
	if ( target == null )
		return
	local now = Time()
	local holding = brain.ordnanceHoldUntil > 0.0
	if ( ( !holding && now > brain.ordnanceFireUntil ) || !IsValid( target ) || !IsAlive( target ) )
	{
		brain.ordnanceTarget = null
		brain.ordnanceFireUntil = 0.0
		return
	}
	local weapon = bot.GetOffhandWeapon( 0 )
	if ( !IsValid( weapon ) || brain.ordnanceLocks <= 0.01 )
		return
	if ( !weapon.SmartAmmo_IsEnabled() )
		weapon.SmartAmmo_Enable()
	weapon.SmartAmmo_SetTarget( target, brain.ordnanceLocks )
	// The weapon's own search (smart_ammo_search_players / _npcs) can add pilots and grunts in view to the
	// volley while it's held: only titans keep a lock (see CanTitanOrdnanceLock).
	try
	{
		foreach ( lock in weapon.SmartAmmo_GetTargets() )
		{
			if ( lock.fraction > 0.0 && IsValid( lock.entity ) && lock.entity != target && !IsTitanEntity( lock.entity ) )
				weapon.SmartAmmo_SetTarget( lock.entity, 0.0 )
		}
	}
	catch ( e ) {}
}

// Satchels only go off on the clacker: once an enemy is on top of one of ours (and we're clear of
// it), set them all off after a short reaction, like the clacker's fire does (Player_DetonateSatchels).
// The enemy has to be in sight, or be the target we just lost behind cover (thrown on purpose).
function UpdateSatchelDetonation( bot, brain )
{
	if ( !( "activeSatchels" in bot.s ) )
		return
	ArrayRemoveInvalid( bot.s.activeSatchels )
	if ( bot.s.activeSatchels.len() == 0 )
	{
		brain.satchelDetonateAt = null
		return
	}

	if ( !SatchelHasVictim( bot, brain ) )
	{
		brain.satchelDetonateAt = null
		return
	}

	local now = Time()
	if ( brain.satchelDetonateAt == null )
	{
		brain.satchelDetonateAt = now + RandomFloat( BOT_SATCHEL_REACTION_MIN, BOT_SATCHEL_REACTION_MAX )
		return
	}
	if ( now < brain.satchelDetonateAt )
		return

	brain.satchelDetonateAt = null
	printt( "BotAI:", bot.GetPlayerName(), "detonating satchels" )
	Player_DetonateSatchels( bot )
}

function SatchelHasVictim( bot, brain )
{
	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()
	local enemyTeam = EnemySide( bot )
	local justLost = brain.target != null && IsValid( brain.target ) && Time() - brain.targetLastSeenTime < BOT_ORDNANCE_COVER_MAX

	foreach ( satchel in bot.s.activeSatchels )
	{
		local pos = satchel.GetOrigin()
		if ( Distance( origin, pos ) < BOT_SATCHEL_SAFE_DIST )
			continue

		local enemies = GetEnemyNPCs( enemyTeam, pos, BOT_SATCHEL_SCAN_RADIUS )
		enemies.extend( SideNPCs( "npc_titan", enemyTeam, pos, BOT_SATCHEL_SCAN_RADIUS ) )
		enemies.extend( SidePlayers( enemyTeam ) )
		foreach ( enemy in enemies )
		{
			if ( !IsAlive( enemy ) )
				continue
			local reach = IsTitanEntity( enemy ) ? BOT_SATCHEL_TITAN_DIST : BOT_SATCHEL_TRIGGER_DIST
			if ( Distance( pos, enemy.GetOrigin() ) > reach )
				continue
			if ( ( justLost && enemy == brain.target ) || CanSee( bot, eye, enemy ) )
				return true
		}
	}
	return false
}

// Aim a grenade at a spot: higher the farther away it is, so it arcs onto it. Slow tosses
// (satchels, mines) need a much higher arc, see file.ordnanceProfiles.
function AimLob( bot, brain, spot, profile = null )
{
	local eye = bot.EyePosition()
	local angles = VectorToAngles( spot - eye )
	local liftPerUnit = profile != null ? profile.lift : 0.008
	local liftMax = profile != null ? profile.liftMax : 12.0
	local lift = min( Distance( eye, spot ) * liftPerUnit, liftMax )
	AimTowards( brain, angles.y, BotClamp( NormalizeYaw( angles.x ) - lift, -89.0, 89.0 ) )
}

// Titan dash: a tap of dodge while moving. It goes the way the titan is already moving, so
// sideways while strafing in a fight and along the escape route when running away.
function UpdateTitanDash( bot, brain, hasVisibleTarget, inEngageRange, forward, side )
{
	local now = Time()
	// No dashing with an enemy rider on (one jumping off mid-dash gets thrown by the hull), nor
	// right after it got off: the pilot is still against the hull, and a dash throws it sky-high.
	// Checked first: it also keeps riderSeenTime fresh while we hold in our smoke, so a rider jumping
	// off as the smoke ends still blocks the dash (the smoke check used to skip that refresh).
	if ( IsRiderNear( bot, brain ) )
		return 0
	// A dash would carry us out of our own electric smoke with a rider still on.
	if ( IsHoldingInSmoke( bot, brain ) )
		return 0

	// Just got stuck (see TitanStuckResponse): dash out the way we're stepping, cooldown or not
	// (the dash meter is the real limit).
	if ( brain.unstickDash )
	{
		brain.unstickDash = false
		if ( now < brain.unstickUntil )
		{
			brain.nextDashTime = now + RandomFloat( BOT_TITAN_DASH_COOLDOWN_MIN, BOT_TITAN_DASH_COOLDOWN_MAX ) * brain.lethality.titan.dashCooldownScale
			return BOT_IN_DODGE
		}
	}

	if ( now < brain.nextDashTime )
		return 0

	// Rodeo attempt from behind, too close to turn and punch in time: dash away from the pilot
	// (the dash goes the way we're moving, so move away from it this tick and dash).
	if ( IsRodeoThreatBehind( bot, brain ) )
	{
		brain.nextDashTime = now + RandomFloat( BOT_TITAN_DASH_COOLDOWN_MIN, BOT_TITAN_DASH_COOLDOWN_MAX ) * brain.lethality.titan.dashCooldownScale
		return BOT_IN_DODGE
	}

	local hurt = bot.GetHealth() < bot.GetMaxHealth() * 0.5
	local t = brain.lethality.titan
	local odds = hurt ? t.dodgeOddsHurt : t.dodgeOdds	// 1 in this many
	// In a fight: dodge sideways while strafing, and any way we're moving while taking hits.
	local underFire = now < brain.underFireUntil
	local strafing = fabs( side ) > 0.3
	local moving = fabs( side ) > 0.2 || fabs( forward ) > 0.2
	local dodgeInFight = inEngageRange && ( strafing || ( underFire && moving ) ) && ( odds <= 1 || RandomInt( odds ) == 0 )
	local breakAway = brain.fleeing && now - brain.fleeStartTime < 0.5
	// Target in sight but still far: dash straight at it to start the brawl sooner.
	local dashIn = hasVisibleTarget && !brain.fleeing && forward > 0.7
		&& Distance( bot.GetOrigin(), brain.target.GetOrigin() ) > brain.titanPreferredDist + t.dashInDist
	// On the way somewhere with the road clear ahead: dash now and then to get there sooner.
	local travelDash = false
	if ( !inEngageRange && !hasVisibleTarget && !brain.fleeing && forward > 0.9 && fabs( side ) < 0.3 && bot.IsOnGround() )
	{
		local dir = InputToWorldDir( brain.yaw, forward, side )
		local chest = bot.GetOrigin() + Vector( 0, 0, 100 )
		if ( dir != null && HasClearLine( bot, chest, chest + dir * BOT_TITAN_DASH_CLEAR_DIST ) )
		{
			if ( RandomInt( 100 ) < t.dashTravelChance )
				travelDash = true
			else
				brain.nextDashTime = now + BOT_TITAN_DASH_TRAVEL_RETRY
		}
	}
	if ( !dodgeInFight && !breakAway && !dashIn && !travelDash )
		return 0

	local coreScale = IsBotTitanCoreActive( bot ) ? BOT_TITAN_CORE_DASH_SCALE : 1.0
	brain.nextDashTime = now + RandomFloat( BOT_TITAN_DASH_COOLDOWN_MIN, BOT_TITAN_DASH_COOLDOWN_MAX ) * t.dashCooldownScale * coreScale
	return BOT_IN_DODGE
}

function IsBotTitanCoreActive( bot )
{
	local soul = bot.GetTitanSoul()
	return IsValid( soul ) && Time() < soul.GetCoreChargeExpireTime()
}

// Titan core (Damage Core on an Atlas, Shield Core on an Ogre, Dash Core on a Stryder): set off in a
// titan fight, or when hurt with anything in sight. Ready is the HUD's "CORE READY" test (the soul's
// next charge time has passed). A press that started nothing is retried a few times, then logged.
function UpdateTitanCore( bot, brain, hasVisibleTarget, healthFrac )
{
	local soul = bot.GetTitanSoul()
	if ( !IsValid( soul ) )
		return 0
	local doomed = false
	try { doomed = bot.GetDoomedState() }
	catch ( e ) {}
	if ( doomed )
		return 0

	local now = Time()
	if ( now < soul.GetCoreChargeExpireTime() )
	{
		if ( brain.corePressTime != null )
		{
			brain.corePressTime = null
			brain.coreFails = 0
			if ( !file.coreConfirmed )
			{
				file.coreConfirmed = true
				printt( "BotAI:", bot.GetPlayerName(), "titan core started (offhand3 works)" )
			}
		}
		return 0
	}
	if ( soul.GetNextCoreChargeAvailable() > now )
	{
		brain.coreReadySince = null
		return 0
	}

	// Pressed and still not running: count it.
	if ( brain.corePressTime != null && now - brain.corePressTime > 0.5 )
	{
		brain.corePressTime = null
		brain.coreFails++
		if ( brain.coreFails == BOT_TITAN_CORE_MAX_FAILS )
			BotReportError( bot, "UpdateTitanCore", "core ready but " + BOT_TITAN_CORE_MAX_FAILS + " presses of offhand3 didn't start it" )
	}
	if ( brain.coreFails >= BOT_TITAN_CORE_MAX_FAILS || now < brain.nextCoreTry )
		return 0

	if ( brain.coreReadySince == null )
		brain.coreReadySince = now
	if ( now - brain.coreReadySince < brain.lethality.titan.coreDelay )
		return 0

	if ( !hasVisibleTarget || !IsValid( brain.target ) )
		return 0
	local titanFight = IsTitanEntity( brain.target )
		&& Distance( bot.GetOrigin(), brain.target.GetOrigin() ) < brain.titanPreferredDist + BOT_TITAN_ENGAGE_MARGIN
	if ( !titanFight && healthFrac >= BOT_TITAN_CORE_LOW_HEALTH )
		return 0

	brain.nextCoreTry = now + BOT_TITAN_CORE_RETRY
	brain.corePressTime = now
	return BOT_IN_OFFHAND_CORE
}

// Elite titans (meleeOnlyBelow) only go hand to hand with an enemy titan that's nearly done; pilots,
// grunts and riders as usual. Everyone else: always.
function TitanMeleeAllowed( brain, target )
{
	local gate = brain.lethality.titan.meleeOnlyBelow
	if ( gate <= 0.0 || !IsTitanEntity( target ) )
		return true
	return target.GetHealth().tofloat() / max( target.GetMaxHealth(), 1 ) < gate
}

function IsLongRangeTitanWeapon( weapon )
{
	if ( !IsValid( weapon ) )
		return false
	local weaponClass = BotWeaponClass( weapon )
	return weaponClass in file.titanWeaponRanges && file.titanWeaponRanges[ weaponClass ].min >= BOT_TITAN_LONG_RANGE_MIN
}

// Titan: an enemy is riding us, or got off less than BOT_TITAN_RIDER_DASH_BLOCK ago (and is still
// against the hull). No dash or punch then: a punch's push lands on the rider even though its
// damage doesn't, and throws it far.
function IsRiderNear( bot, brain )
{
	local now = Time()
	local soul = bot.GetTitanSoul()
	local rider = IsValid( soul ) ? soul.GetRiderEnt() : null
	if ( IsValid( rider ) && BotIsEnemy( bot, rider ) )
		brain.riderSeenTime = now
	return now - brain.riderSeenTime < BOT_TITAN_RIDER_DASH_BLOCK
}

// Enemy pilot closing in on us (or right next to us), not yet on board: the one to deal with
// first. Nearest such pilot, or null.
function FindRodeoThreat( bot, brain )
{
	local origin = bot.GetOrigin()
	local eye = bot.EyePosition()
	local best = null
	local bestDist = 0.0
	foreach ( enemy in SidePlayers( EnemySide( bot ) ) )
	{
		if ( !IsAlive( enemy ) || enemy.IsTitan() || IsValid( enemy.GetTitanSoulBeingRodeoed() ) )
			continue
		// Just jumped off a titan (or out of one): the game won't let them rodeo again yet
		// (rodeoDisabledTime), so no swat or dash-away at them. Dashing into a pilot still against
		// the hull, or punching one in mid-air, is what threw riders sky-high.
		if ( enemy.rodeoDisabledTime > Time() )
			continue
		local toUs = origin - enemy.GetOrigin()
		local dist = Distance( origin, enemy.GetOrigin() )
		if ( dist > BOT_SWAT_DIST || ( IsCloaked( enemy ) && dist > BOT_CLOAK_SWAT_DIST ) || !CanSee( bot, eye, enemy ) )
			continue
		if ( IsSmokeBetween( eye, enemy.GetWorldSpaceCenter() ) )
			continue
		local closing = enemy.GetVelocity().Dot( toUs * ( 1.0 / max( dist, 1.0 ) ) )
		if ( dist > BOT_SWAT_CLOSE_DIST && closing < BOT_SWAT_APPROACH_SPEED )
			continue
		if ( best == null || dist < bestDist )
		{
			best = enemy
			bestDist = dist
		}
	}
	return best
}

// Make the rodeo threat (if any) the target right away, with a quick reaction: the titan turns
// on it (faster, see AimTowards), the combat code charges it and UpdateMelee punches it.
function UpdateRodeoIntercept( bot, brain )
{
	local threat = FindRodeoThreat( bot, brain )
	if ( threat == null )
		return

	if ( brain.target != threat )
	{
		brain.target = threat
		brain.targetAcquiredTime = Time()
		brain.reactionTime = brain.skill.reaction * RandomFloat( 0.4, 0.8 )
	}
	brain.targetLastSeenPos = threat.GetOrigin()
	brain.targetLastSeenTime = Time()
	brain.swatting = true
}

// The rodeo threat is close behind us: too late to turn and punch, get away from it instead.
function IsRodeoThreatBehind( bot, brain )
{
	if ( !brain.swatting || brain.target == null || !IsValid( brain.target ) )
		return false
	local toPilot = brain.target.GetOrigin() - bot.GetOrigin()
	local offAngle = fabs( NormalizeYaw( VectorToAngles( toPilot ).y - brain.yaw ) )
	return offAngle > BOT_SWAT_DODGE_ANGLE && Length2D( toPilot ) < BOT_SWAT_DODGE_DIST
}

// Kick / titan punch / execution when the target is right in front of us. Calls the same
// script entry point code uses for +melee, so the game's own melee rules apply.
// Swatting a pilot off a rodeo attempt ignores the "melee keeps missing" lockout and uses a
// wider reach and angle (the punch cone catches a pilot in mid-air).
function UpdateMelee( bot, brain, isTitan, hasVisibleTarget )
{
	local swat = isTitan && brain.swatting
	if ( !hasVisibleTarget || Time() < brain.nextMeleeTime || ( !swat && Time() < brain.meleeBlockedUntil ) )
		return

	// A pilot on a titan's back is shot off, never swung at (the swing lands on the titan).
	local target = brain.target
	if ( IsRodeoing( target ) )
		return
	// Never at a suicide spectre, or with one close enough for the swing to land on it: the hit
	// sets it off right in our face.
	if ( IsBotSuicideSpectre( target ) || IsSuicideSpectreNear( bot, BOT_SUICIDE_MELEE_CLEARANCE ) || IsBotNukeTitan( target ) )
		return
	// Nor with a rider on us or just off: the punch would throw it.
	if ( isTitan && IsRiderNear( bot, brain ) )
		return
	if ( isTitan && !swat && !TitanMeleeAllowed( brain, target ) )
		return
	// On foot a kick only ever goes at pilots and grunts: never at a titan (the user in one got
	// kicked at), not while running away or for the evac ship, and not with an enemy titan right
	// there, since the game's melee cone picks whatever is in front and that would be the titan.
	if ( !isTitan )
	{
		if ( IsTitanEntity( target ) || brain.fleeing || brain.evac != null )
			return
	}

	local range = swat ? BOT_SWAT_MELEE_RANGE : ( isTitan ? BOT_TITAN_MELEE_RANGE : BOT_PILOT_MELEE_RANGE )
	if ( Distance( bot.GetOrigin(), target.GetOrigin() ) > range )
		return

	local toTarget = VectorToAngles( target.GetWorldSpaceCenter() - bot.EyePosition() )
	if ( fabs( NormalizeYaw( toTarget.y - brain.yaw ) ) > ( swat ? BOT_SWAT_MELEE_ANGLE : 30.0 ) )
		return

	if ( !bot.PlayerMelee_CanMelee() || bot.PlayerMelee_GetState() != PLAYER_MELEE_STATE_NONE )
	{
		if ( Time() >= brain.nextMeleeLog )
		{
			brain.nextMeleeLog = Time() + BOT_MELEE_LOG_INTERVAL
			BotGunGameMeleeLog( bot, "refused by the game (can melee " + bot.PlayerMelee_CanMelee() + ", state " + bot.PlayerMelee_GetState() + ")" )
		}
		return
	}

	// Checked live (not from the half-second titan scan) since a swing is about to go out: a titan
	// that just walked up must not catch the kick.
	if ( !isTitan && GetTitansOfTeam( EnemySide( bot ), bot.GetOrigin(), BOT_MELEE_TITAN_CLEARANCE ).len() > 0 )
		return

	brain.nextMeleeTime = Time() + ( swat ? BOT_SWAT_COOLDOWN : BOT_MELEE_COOLDOWN )
	BotMeleeSnapAim( bot, brain, target )
	if ( isTitan )
		BotTestLog( bot.GetPlayerName() + " titan punch at " + BotTestName( target ) + format( ", height %+.0f, pitch %.0f",
			target.GetWorldSpaceCenter().z - bot.EyePosition().z, brain.pitch ) )
	CodeCallback_OnMeleePressed( bot )
	thread BotMeleeFollowUp( bot, brain, target )
}

// Gun Game: how the kicks go, with what in hand (bots were seen not hitting with the Archer out).
function BotGunGameMeleeLog( bot, text )
{
	if ( bot.IsTitan() || GameRules.GetGameMode() != "gg" || !( "PilotBotsLog" in getroottable() ) )
		return
	local weapon = bot.GetActiveWeapon()
	PilotBotsLog( "Gun Game kick: " + bot.GetPlayerName() + " " + text + ", holding " + ( IsValid( weapon ) ? weapon.GetWeaponClassName() : "nothing" ) )
}

// The swing hits what a short trace along the view finds (PlayerMelee_AttackTrace). A human's view is
// pulled onto the target by the client's melee aim assist (PlayerMelee_SetAimAssistTarget, client only);
// a bot has no client, and its pitch (aim error, smoothing) is rarely right on, so a titan punched only
// what stood level with it: never a pilot above or below. The view goes straight at the target instead.
function BotMeleeSnapAim( bot, brain, target )
{
	if ( !IsValid( target ) || !IsAlive( target ) )
		return
	local angles = VectorToAngles( target.GetWorldSpaceCenter() - bot.EyePosition() )
	brain.yaw = NormalizeYaw( angles.y )
	brain.pitch = BotClamp( NormalizeYaw( angles.x ), -89.0, 89.0 )
	bot.SnapEyeAngles( Vector( brain.pitch, brain.yaw, 0 ) )
}

// The hit of a kick/punch is applied from an animation event of the first-person melee anim
// (CodeCallback_OnMeleeAttackAnimEvent), which doesn't seem to fire for bots: the swing plays,
// never connects, and the bot swings again forever at point blank. Fire the same callback
// during the swing (it's a no-op once something was hit), and if swings still keep missing,
// stop meleeing for a while and go back to shooting.
// On foot: the kick's own trace is short (75) and thin. A human's kick reaches farther, as the client's melee aim
// assist pulls them onto the target (looked for at 1.65 to 2.5 times that range); bots have no client, and most of
// their kicks at a moving pilot hit nothing. What the trace misses lands here instead: the target of the swing,
// still an enemy, in sight and within BOT_PILOT_KICK_REACH. True if that killed it. Same damage as HumanAttackHumanSized (_melee_shared.nut).
function BotKickLands( bot, target )
{
	if ( bot.IsTitan() || !IsAlive( bot ) || !IsValid( target ) || !IsAlive( target ) )
		return false
	if ( IsTitanEntity( target ) || !target.IsHumanSized() || !BotIsEnemy( bot, target ) || IsRodeoing( target ) )
		return false
	if ( target.IsPlayer() && target.ContextAction_IsActive() )
		return false
	if ( Distance( bot.GetOrigin(), target.GetOrigin() ) > BOT_PILOT_KICK_REACH || !CanSee( bot, bot.EyePosition(), target ) )
		return false
	if ( bot.PlayerMelee_IsAttackActive() )
		bot.PlayerMelee_SetAttackHitEntity( target )
	target.TakeDamage( target.GetHealth() + 1, bot, bot, { scriptType = damageTypes.HumanMelee, damageType = DMG_MELEE_ATTACK, damageSourceId = eDamageSourceId.human_melee } )
	return !IsValid( target ) || !IsAlive( target )
}

// On foot, the swing ended on something (hit) or in an execution. Only a dead target counts: two bots kicked each
// other for half a minute with every swing "connecting" and neither dying. One still alive gets the kick from here.
function BotKickResult( bot, target, what )
{
	if ( !IsValid( target ) || !IsAlive( target ) )
		return { connected = true, how = " (" + what + ")" }
	if ( BotKickLands( bot, target ) )
		return { connected = true, how = " (from script after " + what + ")" }
	return { connected = false, how = " (" + what + ", target survived)" }
}

function BotMeleeFollowUp( bot, brain, target )
{
	bot.EndSignal( "OnDeath" )
	bot.EndSignal( "OnDestroy" )
	bot.EndSignal( "Disconnected" )

	local connected = false
	local how = ""
	local startDist = Distance( bot.GetOrigin(), target.GetOrigin() )
	local swinging = bot.PlayerMelee_IsAttackActive()
	local endTime = Time() + BOT_MELEE_SWING_TIME
	wait BOT_MELEE_HIT_DELAY
	while ( Time() < endTime )
	{
		// Went into a synced execution instead: that's a success, the animation handles the rest.
		if ( bot.ContextAction_IsActive() )
		{
			connected = true
			if ( !bot.IsTitan() )
			{
				local giveUp = Time() + BOT_KICK_EXECUTION_TIME
				while ( bot.ContextAction_IsActive() && Time() < giveUp )
					wait 0.1
				local result = BotKickResult( bot, target, "execution" )
				connected = result.connected
				how = result.how
			}
			break
		}
		if ( !bot.PlayerMelee_IsAttackActive() )
		{
			how = swinging ? " (swing cut short)" : " (no swing)"
			break
		}
		// The pilot swatted at mid-air got on during the swing: no hit (it would land on the rider,
		// and the push throws it far). Counted as connected so it isn't a miss.
		if ( bot.IsTitan() && IsRiderNear( bot, brain ) )
		{
			connected = true
			break
		}
		if ( !IsValid( bot.PlayerMelee_GetAttackHitEntity() ) )
		{
			BotMeleeSnapAim( bot, brain, target )
			CodeCallback_OnMeleeAttackAnimEvent( bot )
		}
		// The swing can end during the callback above: asking for the
		// hit entity outside a swing is a script error that stopped this thread.
		local hit = bot.PlayerMelee_IsAttackActive() ? bot.PlayerMelee_GetAttackHitEntity() : null
		if ( IsValid( hit ) )
		{
			connected = true
			// (Someone else killed by it is fine too.)
			if ( !bot.IsTitan() && !( hit != target && ( hit.IsPlayer() || hit.IsNPC() ) && !IsAlive( hit ) ) )
			{
				local result = BotKickResult( bot, target, "hit " + ( hit == target ? "the target" : hit.GetClassname() ) )
				connected = result.connected
				how = result.how
			}
			break
		}
		if ( BotKickLands( bot, target ) )
		{
			connected = true
			how = " (from script)"
			break
		}
		wait 0.05
	}

	if ( bot.IsTitan() )
		BotTestLog( bot.GetPlayerName() + " titan punch " + ( connected ? "connected" : "missed" ) + " (" + BotTestName( target ) + ")" )
	local targetText = "target gone"
	if ( IsValid( target ) )
		targetText = BotTestName( target ) + ( IsAlive( target ) ? " alive" : " dead" ) + ( target.GetTeam() == bot.GetTeam() ? ", same team" : ", other team" )
			+ format( ", distance %.0f to %.0f", startDist, Distance( bot.GetOrigin(), target.GetOrigin() ) )
	BotGunGameMeleeLog( bot, ( connected ? "connected" : "missed" ) + how + " on " + targetText )
	if ( connected )
	{
		brain.meleeMisses = 0
		return
	}
	if ( ++brain.meleeMisses >= BOT_MELEE_MAX_MISSES )
	{
		brain.meleeMisses = 0
		brain.meleeBlockedUntil = Time() + ( brain.meleeRushDist > 0.0 ? BOT_RUSH_MELEE_BLOCK : RandomFloat( BOT_MELEE_BLOCK_MIN, BOT_MELEE_BLOCK_MAX ) )
	}
}

//---------------------------------------------------------
// Math
//---------------------------------------------------------
function NormalizeYaw( yaw )
{
	yaw = yaw % 360.0
	if ( yaw > 180.0 )
		yaw -= 360.0
	else if ( yaw < -180.0 )
		yaw += 360.0
	return yaw
}

function BotClamp( value, low, high )
{
	return value < low ? low : ( value > high ? high : value )
}

function Length2D( v )
{
	return sqrt( v.x * v.x + v.y * v.y )
}

// Flat unit vector along v, or a zero vector if v has no horizontal length.
function Normalize2D( v )
{
	local length = Length2D( v )
	if ( length < 0.001 )
		return Vector( 0, 0, 0 )
	return Vector( v.x / length, v.y / length, 0 )
}
