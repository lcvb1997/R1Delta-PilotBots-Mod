"""Fixes for R1.5Delta AllStar's own bugs, applied by build_compat.py to PilotBots.Compat_AllStar.

Each fix replaces text that must be found exactly once (line ends compared as LF, spaces and tabs at
the end of a line ignored), so a fix that no longer fits AllStar's file stops the build instead of
being skipped. A file AllStar adds (not an R1Delta file, so not in the compat addon yet) is copied
from the AllStar checkout first.

They show with bots far more than with people: bots play every titan and use the core on cooldown.
"""
import os, re

CLASS_TITAN = "scripts/vscripts/mp/class_titan.nut"
FUSION_CORE = "scripts/vscripts/weapons/mp_titanability_fusion_core.nut"
SETTINGS = "scripts/vscripts/_settings.nut"
BASE_GAMETYPE = "scripts/vscripts/mp/_base_gametype.nut"
HOVER = "scripts/vscripts/weapons/mp_titanability_hover.nut"

FIXES = {
    # The campaign playlist's icon is not in AllStar's release: the client failed to precache it,
    # so _settings.nut did not load and the lobby ended in "Failed to CreateScriptInstance".
    SETTINGS: [
        ('\tGameMode_SetIcon( R1DOT5_CAMPAIGN, "../ui/menu/all_star_imgs/R1dot5AllStarsSign" )\n',
         '\tGameMode_SetIcon( R1DOT5_CAMPAIGN, "../ui/menu/playlist/campaign" )\t// AllStar\'s own icon (ui/menu/all_star_imgs/R1dot5AllStarsSign) '
         'is not in its release: precaching it broke the client\'s _settings.nut\n'),
    ],

    # Northstar's hover (mp_weapon_mega5) is not in R1Delta's eDamageSourceId: each of its hits was a
    # script error in the damage code.
    BASE_GAMETYPE: [
        ("\tlocal damageSourceInt = getconsttable().eDamageSourceId[ classname ]\n",
         "\t// Pilot Bots compat: AllStar's Northstar hover (mp_weapon_mega5) is not in eDamageSourceId: each of its hits\n"
         "\t// was a script error. A weapon missing there counts as unknown damage.\n"
         "\tif ( !( classname in getconsttable().eDamageSourceId ) )\n"
         "\t\treturn eDamageSourceId.unknown\n"
         "\tlocal damageSourceInt = getconsttable().eDamageSourceId[ classname ]\n"),
    ],

    # Titan offhands. A kit that swaps the tactical or ordnance kept the mods of the loadout's weapon on
    # the new one ("Error calculating bitfield for mods"), and the bubble shield had a weapon name that
    # does not exist ("Can't find weapon"). Either error stopped GiveTitanWeaponsForPlayer before the
    # titan got its core, so the core never charged.
    CLASS_TITAN: [
        ("""						if( t_a.weapon_overrides.replaces_tactical == true )
							offhand_weaponry[1].weapon = TryReplacementOverride( offhand_weaponry[1].weapon, offhand_weaponry[0].weapon, t_a.weapon_overrides, 1 )
						if( t_a.weapon_overrides.replaces_ordnance == true )
							offhand_weaponry[0].weapon = TryReplacementOverride( offhand_weaponry[1].weapon, offhand_weaponry[0].weapon, t_a.weapon_overrides, 0 )
""", """						// Pilot Bots compat: the mods of the loadout's weapon do not fit the weapon that replaces it ("Error
						// calculating bitfield for mods"), and that error stopped GiveTitanWeaponsForPlayer before the titan got
						// its core: the replacement comes without mods.
						if( t_a.weapon_overrides.replaces_tactical == true )
						{
							local replaced = TryReplacementOverride( offhand_weaponry[1].weapon, offhand_weaponry[0].weapon, t_a.weapon_overrides, 1 )
							if ( replaced != offhand_weaponry[1].weapon )
								offhand_weaponry[1].mods = []
							offhand_weaponry[1].weapon = replaced
						}
						if( t_a.weapon_overrides.replaces_ordnance == true )
						{
							local replaced = TryReplacementOverride( offhand_weaponry[1].weapon, offhand_weaponry[0].weapon, t_a.weapon_overrides, 0 )
							if ( replaced != offhand_weaponry[0].weapon )
								offhand_weaponry[0].mods = []
							offhand_weaponry[0].weapon = replaced
						}
"""),
        ("function TryDualOffhandWeaponry(",
         "// Pilot Bots compat: AllStar named the Titan bubble shield mp_titanweapon_bubble_shield, which is no weapon\n"
         "// (\"Can't find weapon\"); it is mp_titanability_bubble_shield.\nfunction TryDualOffhandWeaponry("),
        ('"mp_titanweapon_bubble_shield"', '"mp_titanability_bubble_shield"', 5),
        # A kit that swaps the ordnance gave an ordnance this list doesn't know (Frontier Overhaul's shoulder
        # turret) the vortex shield, with the vortex shield already as the tactical: "already equipped in another
        # slot" stopped the titan's creation halfway, and a bot hopping out of such a titan made broken titans
        # (every disembark makes one) until the game crashed.
        ("""				if ( loadout_ordnance == "mp_titanweapon_shoulder_rockets" )
					return "mp_titanability_bubble_shield"
				return "mp_titanweapon_vortex_shield"
""", """				if ( loadout_ordnance == "mp_titanweapon_shoulder_rockets" )
					return "mp_titanability_bubble_shield"
				// Pilot Bots compat: an ordnance this list doesn't know (Frontier Overhaul's shoulder turret) got the
				// vortex shield even with the vortex shield as the tactical: the same weapon twice ("already equipped in
				// another slot") stopped the titan's creation halfway, and a bot hopping out made broken titans until the game crashed.
				if ( loadout_special == "mp_titanweapon_vortex_shield" )
					return "mp_titanweapon_charge_cannon"
				return "mp_titanweapon_vortex_shield"
"""),
        # And whatever the kit: never the same weapon in both slots.
        ("""        if ( "weapon" in offhand_weaponry[0] )
        {
""", """		// Pilot Bots compat: never the same weapon in both slots (the engine refuses the second one with a script error,
		// and the rest of the titan, its core included, is never given). The ordnance slot takes another one.
		if ( offhand_weaponry[0].weapon != null && offhand_weaponry[0].weapon == offhand_weaponry[1].weapon )
		{
			local spares = [ "mp_titanweapon_salvo_rockets", "mp_titanweapon_shoulder_rockets", "mp_titanweapon_dumbfire_rockets", "mp_titanweapon_homing_rockets" ]
			foreach ( spare in spares )
			{
				if ( spare != offhand_weaponry[1].weapon )
				{
					printt( "Pilot Bots compat: " + offhand_weaponry[0].weapon + " in both titan offhand slots, ordnance is now " + spare )
					offhand_weaponry[0].weapon = spare
					offhand_weaponry[0].mods = []
					break
				}
			}
		}

        if ( "weapon" in offhand_weaponry[0] )
        {
"""),
    ],

    # Cores that swap a titan weapon (Ion, Legion, Ronin, Northstar, Scorch, Tone, the smart core).
    # - The weapons to give back after the core were kept once for the whole server, so two titans in
    #   their core at the same time got each other's weapons back: kept per titan soul now.
    # - Piercer Core gives the Charge Cannon as ordnance, but an Ion can have it as its tactical: "This
    #   weapon is already equipped in another slot", and the titan had no ordnance until it died. Now
    #   the weapon already in the other slot is left as it is.
    # - A titan with an empty slot stopped the core's end ("cannot index null").
    # - The weapon comes half a second later: by then the pilot may have left the titan or got in, so
    #   it goes to whoever is the titan now (it went to the pilot on foot), and the primary is made
    #   active on the titan (self was the fusion core weapon, unknown in the cores' own scripts).
    # - A core that ended during a melee execution left the titan with no weapon: the game refuses to
    #   give one while the weapon is put away ("Couldn't give weapon"). Tried again until it can.
    FUSION_CORE: [
        ("""function RegisterPreviousWeapons( titan )
{
	titan.HolsterWeapon()
	titan.DeployWeapon()//Make sure they don't have vortex out or it breaks
	primary_before_replace <- titan.GetActiveWeapon().GetWeaponClassName()
	ordnance_before_replace <- titan.GetOffhandWeapon( 0 ).GetWeaponClassName()
	special_before_replace <- titan.GetOffhandWeapon( 1 ).GetWeaponClassName()
	p_mods <- titan.GetActiveWeapon().GetMods()
	o_mods <- titan.GetOffhandWeapon( 0 ).GetMods() //mods
	s_mods <- titan.GetOffhandWeapon( 1 ).GetMods() //mods
}

function TakePlayerWeapons( soul, weapon_type )
{
	local titan = soul.GetTitan()
	titan.HolsterWeapon()
	titan.DeployWeapon()
	switch ( weapon_type )
	{
		case "primary":
			local weapon = titan.GetActiveWeapon().GetWeaponClassName()

			if ( weapon != null )
			{
				titan.TakeWeapon( weapon )
			}
			return

		case "ordnance":
			local weapon = titan.GetOffhandWeapon( 0 ).GetWeaponClassName()
			if ( weapon != null )
			{
				titan.TakeWeapon( weapon )
			}
			return

		case "special":
			local weapon = titan.GetOffhandWeapon( 1 ).GetWeaponClassName()
			if ( weapon != null )
			{
				titan.TakeWeapon( weapon )
			}
			return
	}
}

""", """// AllStar: make sure they don't have vortex out or it breaks. Pilot Bots compat: players only, the titan can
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

"""),
        ("""function ReplaceTitanWeapon( titan, weapon, mods, slot_string )
{
	wait( 0.5 )//I am a wizard, who conjours magic numbers

	if ( !IsAlive( titan ) || !IsValid( titan ) || titan == null )
		return

	switch ( slot_string )
	{
		case "primary":
			if ( weapon == null )
			{
				weapon = "mp_titanweapon_xo16"
			}

			titan.GiveWeapon( weapon, mods )
			local player = self.GetWeaponOwner()
			player.SetActiveWeapon( weapon )
			return

		case "ordnance":
			if ( weapon == null )
			{
				weapon = "mp_titanweapon_salvo_rockets"
			}

			titan.GiveOffhandWeapon( weapon, 0, mods )
			return

		case "special":
			if ( weapon == null )
			{
				weapon = "mp_titanweapon_vortex_shield"
			}

			titan.GiveOffhandWeapon( weapon, 1, mods )
			return
	}
	return
}
""", """function ReplaceTitanWeapon( titan, weapon, mods, slot_string )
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
"""),
    ],

    # Northstar's hover. HoverThink called itself again every 0.05 s instead of looping, so the call
    # stack grew for as long as the titan had the hover, and once the weapon was gone (titan destroyed,
    # pilot out) it called GetWeaponOwner on it: "Attempted to call GetWeaponOwner on invalid entity".
    # It also left hover_loop_active set when it stopped, so the next hover never started a loop.
    HOVER: [
        ("""function HoverThink()
{
	Assert( IsServer() )

	if ( hover_loop_active == false )
		return

	if ( !IsValid( self.GetWeaponOwner() ) )
		return

	local player = self.GetWeaponOwner()

	if ( player == null || !IsValid( player ))
		return

	if ( player.IsOnGround() && is_hovering == false )
	{
		init_hovered <- false
	}

	if ( intend_hover == true && player.IsTitan() )
	{
		is_hovering <- true
		if ( init_hovered == false )
		{
			init_hovered <- true
			HoverTitanWizardry( player, FORCE_INIT )
			wait( GROUNDED_UPDATE_SPEED )
			HoverThink()
			return
		}
		else if ( is_hovering == true )
		{
			HoverTitanWizardry( player, CUR_FORCE )
			wait( GROUNDED_UPDATE_SPEED )
			HoverThink()
			return
		}
	}
	else
	{
		is_hovering <- false
	}
	wait( GROUNDED_UPDATE_SPEED )
	if ( hover_loop_active == false )
		return
	HoverThink()
	return
}
""", """// Pilot Bots compat: a loop instead of HoverThink calling itself every 0.05 s (the call stack grew for as
// long as the hover was held), and it stops once the weapon or its owner is gone (it called GetWeaponOwner
// on a weapon already destroyed). hover_loop_active is cleared when it stops, so the next hover starts again.
function HoverThink()
{
	Assert( IsServer() )

	while ( hover_loop_active == true )
	{
		if ( !IsValid( self ) )
			return
		local player = self.GetWeaponOwner()
		if ( !IsValid( player ) )
		{
			hover_loop_active <- false
			intend_hover <- false
			is_hovering <- false
			return
		}

		if ( player.IsOnGround() && is_hovering == false )
			init_hovered <- false

		if ( intend_hover == true && player.IsTitan() )
		{
			is_hovering <- true
			if ( init_hovered == false )
			{
				init_hovered <- true
				HoverTitanWizardry( player, FORCE_INIT )
			}
			else
			{
				HoverTitanWizardry( player, CUR_FORCE )
			}
		}
		else
		{
			is_hovering <- false
		}
		wait( GROUNDED_UPDATE_SPEED )
	}
}
"""),
    ],
}


def apply(allstar_dir, compat_dir, existing_only=False):
    """Applies FIXES to the compat addon at compat_dir; returns the files changed. existing_only: only
    to the files the addon has (the FO + AllStar addon has AllStar's changes in FO's files)."""
    changed = []
    for rel, edits in FIXES.items():
        dst = os.path.join(compat_dir, rel)
        if existing_only and not os.path.exists(dst):
            continue
        changed.append(rel)
        src = dst if os.path.exists(dst) else os.path.join(allstar_dir, rel)
        raw = open(src, "rb").read()
        crlf = b"\r\n" in raw
        text = raw.decode("utf-8").replace("\r\n", "\n")
        for edit in edits:
            old, new = edit[0], edit[1]
            count = edit[2] if len(edit) > 2 else 1
            pattern = re.compile(r"[ \t]*\n".join(re.escape(line.rstrip(" \t")) for line in old.split("\n")))
            found = len(pattern.findall(text))
            if found != count:
                raise SystemExit("allstar_fixes: %s: expected %d of %r, found %d" % (rel, count, old[:70], found))
            text = pattern.sub(lambda _: new, text)
        if crlf:
            text = text.replace("\n", "\r\n")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "wb") as f:
            f.write(text.encode("utf-8"))
    return changed
