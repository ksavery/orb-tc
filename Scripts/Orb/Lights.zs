// Dynamic lights for Orb of Dilaaria's flames, torches, magic items,
// projectiles, and glowing lava/slime floors. Follows the TC's dynamic lights
// option (g_dynamiclights via GameExtension.LightsOn()), checked once a second
// so toggling the menu option updates live.
class ODLFloorLight : Actor
{
	int kind; // 1 = lava (floor page 0x43), 2 = slime (floor page 0x61)

	Default
	{
		+NOGRAVITY
		+NOBLOCKMAP
		+NOINTERACTION
		+INVISIBLE
		+NOTONAUTOMAP
	}

	States
	{
		Spawn:
			TNT1 A -1;
			Stop;
	}
}

class OrbLights : EventHandler
{
	// Match AReyeP's shading/lamp dimming so sectors aren't stuck at fullbright
	// 255 where dynamic lights are washed out:
	// orb_shadestrength 0 = brightest, 1 = default, 2 = darkest; plus DIMFORLAMPS
	// whenever g_dynamiclights is enabled so torches/lava/projectiles illuminate.
	const SHADEBASE = 24;
	const SHADEDARK = 64;
	const DIMFORLAMPS = 56;

	Array<Actor> emitters;
	bool scanned;
	int dimmed;
	bool lastLightsOn;

	override void OnRegister()
	{
		SetOrder(110);
	}

	override void WorldLoaded(WorldEvent e)
	{
		scanned = false;
		if (!e.IsSaveGame)
		{
			dimmed = 0;
			Scan();
		}
	}

	override void WorldThingSpawned(WorldEvent e)
	{
		if (!e.Thing || !OrbGame.Playing() || !IsEmitter(e.Thing)) { return; }
		emitters.Push(e.Thing);
		ApplyLight(e.Thing);
	}

	override void WorldTick()
	{
		if (!OrbGame.Playing()) { return; }
		if (!scanned) { Scan(); }

		UpdateSectorLighting();

		bool lightsOn = GameExtension.LightsOn();
		bool toggled = lightsOn != lastLightsOn;
		if (!toggled && level.maptime % GameTicRate) { return; }
		lastLightsOn = lightsOn;

		for (int i = emitters.Size() - 1; i >= 0; i--)
		{
			if (!emitters[i]) { emitters.Delete(i); continue; }
			ApplyLight(emitters[i]);
		}
	}

	static double ShadingSlider()
	{
		CVar cv = CVar.GetCVar("orb_shadestrength", players[consoleplayer]);
		return cv ? cv.GetFloat() : 1.0;
	}

	static int TargetDim()
	{
		double strength = clamp(ShadingSlider(), 0.0, 2.0);
		int shade = int(SHADEBASE * min(strength, 1.0) + max(strength - 1.0, 0.0) * SHADEDARK);
		return shade + (GameExtension.LightsOn() ? DIMFORLAMPS : 0);
	}

	void UpdateSectorLighting()
	{
		int target = TargetDim();
		if (target == dimmed) { return; }
		int delta = target - dimmed;
		for (int s = 0; s < level.sectors.Size(); s++)
		{
			Sector sec = level.sectors[s];
			sec.SetLightLevel(clamp(sec.lightlevel - delta, 0, 255));
		}
		dimmed = target;
	}

	void Scan()
	{
		scanned = true;
		emitters.Clear();
		if (!OrbGame.Playing()) { return; }

		UpdateSectorLighting();
		lastLightsOn = GameExtension.LightsOn();
		SpawnFloorLights();

		ThinkerIterator it = ThinkerIterator.Create("Actor");
		Actor mo;
		while (mo = Actor(it.Next()))
		{
			if (!IsEmitter(mo)) { continue; }
			emitters.Push(mo);
			ApplyLight(mo);
		}
	}

	void SpawnFloorLights()
	{
		ParsedMap pm = OrbGame.CurrentMap();
		OrbMapData data = OrbMapData.Get(pm);
		if (!pm || !data || !data.flats.Size()) { return; }

		// Already spawned (e.g. loaded save)
		if (ThinkerIterator.Create("ODLFloorLight").Next()) { return; }

		int defaultFloor = OrbHeader.Word(pm, 1);
		for (int y = 0; y < pm.height; y++)
		{
			for (int x = 0; x < pm.width; x++)
			{
				int i = y * pm.width + x;
				int code = pm.planes[0][i];
				int obj = pm.planes[1][i];
				if (code > 0 && code < 90 && obj != 98 && obj != 1200) { continue; }

				int flr = data.flats[i] & 0xFF;
				if (!flr) { flr = defaultFloor; }
				int kind = flr == 0x43 ? 1 : flr == 0x61 ? 2 : 0;
				if (!kind) { continue; }

				// Grid-thin large lava/slime pools to every 2nd tile while
				// guaranteeing isolated 1-tile pockets still emit light.
				if ((x & 1) || (y & 1))
				{
					bool covered = false;
					for (int dy = -1; dy <= 1 && !covered; dy++)
					{
						for (int dx = -1; dx <= 1 && !covered; dx++)
						{
							int nx = x + dx, ny = y + dy;
							if ((nx & 1) || (ny & 1) || nx < 0 || nx >= pm.width || ny < 0 || ny >= pm.height) { continue; }
							int ni = ny * pm.width + nx;
							int nflr = data.flats[ni] & 0xFF;
							if (!nflr) { nflr = defaultFloor; }
							if (nflr == flr) { covered = true; }
						}
					}
					if (covered) { continue; }
				}

				Vector2 pos = ParsedMap.GridToCoords((x, y));
				let fl = ODLFloorLight(Actor.Spawn("ODLFloorLight", (pos, 0)));
				if (fl) { fl.kind = kind; }
			}
		}
	}

	static bool IsEmitter(Actor mo)
	{
		return mo is "ODLStatic76" || mo is "ODLStatic77" || mo is "ODLStatic78" ||
			mo is "ODLStatic86" || mo is "ODLStatic87" ||
			mo is "ODLStatic79" || mo is "ODLStatic81" || mo is "ODLStatic95" ||
			mo is "ODLFloorLight" ||
			mo is "ODLBolt" || mo is "ODLUnsummonOrb" ||
			mo is "ODLFireball" || mo is "ODLNekroOrb" || mo is "ODLSomondreOrb";
	}

	static void Boost(Actor mo, int radius, Color clr, double z)
	{
		if (GameExtension.LightsOn()) { mo.A_AttachLight("Boost", DynamicLight.PointLight, clr, radius, 0, 0, (0, 0, z)); }
		else { mo.A_RemoveLight("Boost"); }
	}

	static void Dark(Actor mo)
	{
		mo.A_RemoveLight("Light");
		mo.A_RemoveLight("DownLight");
		mo.A_RemoveLight("Boost");
	}

	static void ApplyLight(Actor mo)
	{
		if (!GameExtension.LightsOn())
		{
			Dark(mo);
			return;
		}

		// The Orb pedestal goes dark once the Orb has been taken
		if (mo is "ODLStatic77")
		{
			if (mo.InStateSequence(mo.CurState, mo.FindState("Taken"))) { Dark(mo); return; }
			Game.AttachLight(mo, 72, 0xC0E8FF, (0, 0, 40));
			Boost(mo, 48, 0xC0E8FF, 40);
			return;
		}

		if (mo is "ODLStatic78") // hanging ceiling flame / chandelier
		{
			Game.AttachLight(mo, 72, 0xFFB040, (0, 0, 56), DynamicLight.LF_SPOT, 20, 55, 90);
			Boost(mo, 56, 0xFFB040, 48);
		}
		else if (mo is "ODLStatic76") // tall torch / flame stand
		{
			Game.AttachLight(mo, 80, 0xFF9830, (0, 0, 48));
			Boost(mo, 56, 0xFF9830, 48);
		}
		else if (mo is "ODLStatic86") // tall standing brazier / flame
		{
			Game.AttachLight(mo, 88, 0xFF8820, (0, 0, 44));
			Boost(mo, 60, 0xFF8820, 44);
		}
		else if (mo is "ODLStatic87") // low floor brazier / fire pit
		{
			Game.AttachLight(mo, 68, 0xFF7820, (0, 0, 20));
			Boost(mo, 44, 0xFF7820, 20);
		}
		else if (mo is "ODLStatic95") { Game.AttachLight(mo, 32, 0x30FF60, (0, 0, 16)); } // soul crystal
		else if (mo is "ODLStatic79") { Game.AttachLight(mo, 28, 0xC0D8FF, (0, 0, 16)); } // invisibility ring
		else if (mo is "ODLStatic81") { Game.AttachLight(mo, 28, 0xFF90C0, (0, 0, 16)); } // heroic brew
		else if (mo is "ODLFloorLight")
		{
			let fl = ODLFloorLight(mo);
			if (fl.kind == 1) // lava
			{
				Game.AttachLight(mo, 88, 0xFF4810, (0, 0, 12));
				Boost(mo, 48, 0xFF4810, 12);
			}
			else if (fl.kind == 2) // slime (subtle sheen only)
			{
				Game.AttachLight(mo, 40, 0x185818, (0, 0, 8));
				mo.A_RemoveLight("Boost");
			}
		}
		else if (mo is "ODLBolt") { Game.AttachLight(mo, 44, 0x90E0FF, (0, 0, 4)); Boost(mo, 28, 0x90E0FF, 4); }
		else if (mo is "ODLUnsummonOrb") { Game.AttachLight(mo, 56, 0xD080FF, (0, 0, 8)); Boost(mo, 36, 0xD080FF, 8); }
		else if (mo is "ODLGreenFireball") { Game.AttachLight(mo, 56, 0x50FF40, (0, 0, 16)); Boost(mo, 36, 0x50FF40, 16); }
		else if (mo is "ODLFireball") { Game.AttachLight(mo, 56, 0xFF7020, (0, 0, 16)); Boost(mo, 36, 0xFF7020, 16); }
		else if (mo is "ODLNekroOrb") { Game.AttachLight(mo, 56, 0xB050FF, (0, 0, 16)); Boost(mo, 36, 0xB050FF, 16); }
		else if (mo is "ODLSomondreOrb") { Game.AttachLight(mo, 56, 0xFFA030, (0, 0, 16)); Boost(mo, 36, 0xFFA030, 16); }
	}
}
