// Titan paint, client side: shows each player's Titan in the paint they picked.
//
// Each Titan texture of the addon has two pictures: the stock one and one with the armor in plain grey. A second, small
// texture has one picture per paint, which multiplies the grey. The materials ask the two functions below which pictures
// to use each time they draw something, so no model, skin or emblem changes.
// The paints come from the server (sv_titanpaint.nut) in the names of network markers, which reach every player.
// The menu (ui_titanpaint.nut) gets the saved paint of each loadout the same way.
::TitanPaintCl <- {
	colors = {},	// player name -> color, -1 for none
	bots = "",		// what the bots' marker last said
	botColors = {},	// entity number of a bot -> color
	menuTold = false,	// the menu got the saved paints
	cache = {},		// entity -> its frame, forgotten every 0.2 s: this is asked over a hundred times per picture
	failed = false,
}

// The player a Titan, its hatch panel or a pair of Titan arms belongs to, or null.
::TitanPaint_Owner <- function( ent )
{
	for ( local i = 0; i < 4 && IsValid( ent ); i++ )
	{
		if ( ent.IsPlayer() )
			return ent
		if ( ent.IsNPC() )
			return ent.GetBossPlayer()
		ent = ent.GetParent()
	}
	return null
}

::TitanPaint_Frame <- function( ent )
{
	local owner = TitanPaint_Owner( ent )
	if ( !IsValid( owner ) )
	{
		// the arms in first person hang on nothing, and only the player whose eyes we see through has any
		if ( !IsValid( ent ) )
			return 0
		local model = ent.GetModelName().tolower()
		if ( model.find( "atlaspov.mdl" ) == null && model.find( "ogrepov.mdl" ) == null && model.find( "stryderpov.mdl" ) == null )
			return 0
		owner = GetLocalViewPlayer()
		if ( !IsValid( owner ) )
			return 0
	}
	local name = owner.GetPlayerName()
	return name in TitanPaintCl.colors ? TitanPaintCl.colors[ name ] + 1 : 0
}

// Called by the materials. An error here would come back with every picture drawn, so the first one turns it off.
::VMTCallback_TitanPaintFrame <- function( ent )
{
	local cache = TitanPaintCl.cache
	if ( ent in cache )
		return cache[ ent ]
	if ( TitanPaintCl.failed || TitanPaintCl.colors.len() == 0 )
		return 0
	try
	{
		local frame = TitanPaint_Frame( ent )
		if ( ent != null )
			cache[ ent ] <- frame
		return frame
	}
	catch ( e )
	{
		TitanPaintCl.failed = true
		TitanPaintCl.cache = {}
		printt( "Titan paint off: " + e )
	}
	return 0
}

::VMTCallback_TitanPaintBase <- function( ent )
{
	return VMTCallback_TitanPaintFrame( ent ) > 0 ? 1 : 0
}

// The parts of "titanpaint|<color>|<loadout>:<color>,...", or null for the marker of something else.
::TitanPaint_ReadMark <- function( text )
{
	if ( text.find( "titanpaint|" ) != 0 )
		return null
	text = text.slice( 11 )
	local at = text.find( "|" )
	if ( at == null )
		return null
	return { color = text.slice( 0, at ).tointeger(), pairs = text.slice( at + 1 ) }
}

// "<number>:<color>,..." as a table. They come from someone else's computer: only numbers get through.
::TitanPaint_ReadPairs <- function( pairs )
{
	local result = {}
	while ( pairs != "" )
	{
		local comma = pairs.find( "," )
		local pair = comma == null ? pairs : pairs.slice( 0, comma )
		pairs = comma == null ? "" : pairs.slice( comma + 1 )
		local colon = pair.find( ":" )
		if ( colon != null )
			result[ pair.slice( 0, colon ).tointeger() ] <- pair.slice( colon + 1 ).tointeger()
	}
	return result
}

// pairs: "<loadout>:<color>,..."
::TitanPaint_TellMenu <- function( me, pairs )
{
	me.ClientCommand( "script_ui TitanPaintUI_Server()" )
	foreach ( loadout, color in TitanPaint_ReadPairs( pairs ) )
		me.ClientCommand( "script_ui TitanPaintUI_Saved(" + loadout + "," + color + ")" )
	me.ClientCommand( "script_ui TitanPaintUI_Synced()" )
}

::TitanPaint_ReadBots <- function( text )
{
	if ( text == TitanPaintCl.bots )
		return
	TitanPaintCl.bots = text
	TitanPaintCl.botColors = TitanPaint_ReadPairs( text )
}

::TitanPaint_ReadMarks <- function()
{
	local me = GetLocalClientPlayer()
	foreach ( ent in GetClientEntArrayBySignifier( "script_ref" ) )
	{
		local text = ent.GetName()
		if ( text.find( "titanpaintbots|" ) == 0 )
			TitanPaint_ReadBots( text.slice( 15 ) )
		local mark = TitanPaint_ReadMark( text )
		local owner = ent.GetOwner()
		if ( mark == null || !IsValid( owner ) || !owner.IsPlayer() )
			continue
		TitanPaintCl.colors[ owner.GetPlayerName() ] <- mark.color
		if ( owner == me && !TitanPaintCl.menuTold )
		{
			TitanPaintCl.menuTold = true
			TitanPaint_TellMenu( me, mark.pairs )
		}
	}
	if ( TitanPaintCl.botColors.len() == 0 )
		return
	foreach ( player in GetPlayerArray() )
	{
		if ( player.GetEntIndex() in TitanPaintCl.botColors )
			TitanPaintCl.colors[ player.GetPlayerName() ] <- TitanPaintCl.botColors[ player.GetEntIndex() ]
	}
}

::TitanPaint_Thread <- function()
{
	while ( !IsValid( GetLocalClientPlayer() ) )
		wait 0.2
	GetLocalClientPlayer().ClientCommand( "TitanPaintGet" )

	while ( !TitanPaintCl.failed )
	{
		wait 0.2
		TitanPaintCl.cache = {}
		try { TitanPaint_ReadMarks() }
		catch ( e )
		{
			TitanPaintCl.failed = true
			printt( "Titan paint off: " + e )
		}
	}
}
thread TitanPaint_Thread()
