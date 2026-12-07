// Base classes for Orb of Dilaaria's objects.

class ODLDecoration : ClassicDecoration
{
	Default
	{
		-SOLID
		+NOTONAUTOMAP
	}
}

class ODLSolidDecoration : ClassicDecoration
{
	Default
	{
		Height 64;
	}
}

// statinfo[] items whose bonus type (ORB.EXE GetBonus) isn't ported yet:
// shown, walked over, and listed by orb_report
class ODLBonusPlaceholder : ODLDecoration
{
	int bonustype;
	Property BonusType: bonustype;
}

// Codes 290-293 and 396: ScanInfoPlane sets actorat to 396, which stops
// enemies while letting the player (and pushwalls) through. The tile's edges
// become monster-blocking lines, matching AReyeP's EoDBlockingCode.
class ODLBlocker : Actor
{
	Default
	{
		+NOBLOCKMAP
		+NOGRAVITY
		+DONTSPLASH
	}

	void ApplyBlocker()
	{
		Sector sec = level.PointInSector(pos.xy);
		if (sec)
		{
			for (int l = 0; l < sec.lines.Size(); l++) { sec.lines[l].flags |= Line.ML_BLOCKMONSTERS; }
		}
		Destroy();
	}

	override void PostBeginPlay()
	{
		Super.PostBeginPlay();
		ApplyBlocker();
	}

	// Older saves may still contain solid ODLBlocker actors; convert them on load.
	override void Tick()
	{
		ApplyBlocker();
	}
}

// Object codes not identified yet (docs/PORTING.md): a marker, logged by orb_report
class ODLUnknown : Actor
{
	Default
	{
		+NOGRAVITY
		+NOINTERACTION
		+NOTONAUTOMAP
		Radius 8;
		Height 16;
	}

	States
	{
		Spawn:
			TNT1 A -1;
			Stop;
	}
}

// Codes OrbLevel reads from the map itself (triggers, patches, morph marks): nothing to spawn
class ODLMarker : ODLUnknown {}

class OrbAnim play
{
	// Start a looping static on the frame its tile gives it: (x + y) % 4 steps in
	static void Phase(Actor mo)
	{
		Vector2 g = ParsedMap.CoordsToGrid(mo.pos.xy);
		int skip = int(g.x + g.y) % 4;
		for (int k = 0; k < skip && mo.CurState && mo.CurState.NextState; k++) { mo.SetState(mo.CurState.NextState); }
	}

	// The static of a class standing on a tile
	static Actor At(Vector2 grid, Class<Actor> cls)
	{
		ThinkerIterator it = ThinkerIterator.Create(cls);
		Actor mo;
		while (mo = Actor(it.Next())) { if (ParsedMap.CoordsToGrid(mo.pos.xy) == grid) { return mo; } }
		return null;
	}
}
