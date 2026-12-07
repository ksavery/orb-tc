// Orb's weather (ORB.EXE, after the view is drawn, 0x13f6e): header word 11
// (+10 per area set) is the rain, word 14 the lightning.
//
// Rain (0x11c07): 400 drops at fixed random spots in a 16x16-tile cube that
// wraps round the player, falling, each drawn only where its tile is open
// sky (plane 3 ceiling 0xff) as three pixels from a palette ramp darkened
// with distance: word 11 = 2 grey (base 0x10), 4 red (0x20), 5 blue (0x90),
// 6 green (0x60); 3 is snow (0x11f3b), which no map uses.
// Lightning (0xf0be): at a random time (US_RndT * 2 tics) thunder (sound
// 0x0e) and a 12-tic flash, again and again; also once the Orb is taken
// where header word 9 is set (0x18fd4).
// Ambience (0xefd8): header word 19 = 1 plays sound 0x5f or 0x60, 2 plays
// 0x61 or 0x62, at a random tile within ten of the player, every 350 +
// (rand % 16) * 35 of Orb's tics.

class OrbRainDrop : VisualThinker
{
	void Place(Vector3 p, TextureID tex, double size, bool shown)
	{
		Pos = p;
		Prev = p;
		Texture = tex;
		Scale = (size, size);
		Alpha = shown ? 1.0 : 0.0;
		UpdateSector();
	}

	override void Tick() {} // placed by OrbWeather each tic
}

// A place for a sound to come from, gone once it has played
class OrbSoundSpot : Actor
{
	Default
	{
		+NOBLOCKMAP
		+NOGRAVITY
		+NOINTERACTION
		+NOSECTOR
	}
	States
	{
		Spawn:
			TNT1 A 350;
			Stop;
	}
}

class OrbWeather : EventHandler
{
	const NDROPS = 1000; // DOS has 400 in its view-space cube; spread through UZDoom's whole cube this many look as dense
	const CUBE = 1024;      // 16 tiles, wrapping round the player
	const FALL = 8;         // units a tic

	int base;               // the rain's palette base, 0: none
	Array<OrbRainDrop> drops;
	Array<int> rx, ry, rz;
	int thunder;            // tics to the next thunder
	int flash;              // tics of lightning flash left
	int ambient;            // tics to the next ambient sound

	override void WorldLoaded(WorldEvent e)
	{
		if (e.IsSaveGame) { return; }
		base = 0;
		drops.Clear();
		thunder = 0;
		flash = 0;
		ambient = (350 + Random[OrbRain](0, 15) * 35) / 2;
	}

	override void WorldTick()
	{
		ParsedMap pm = OrbGame.CurrentMap();
		if (!pm || !OrbGame.IsGame(pm.extension) || level.time < 1) { return; }
		OrbLevel lv = OrbLevel.Get();
		PlayerPawn pl = players[consoleplayer].mo;
		int area = pl ? OrbArea.At(pm, pl.pos.xy) : 0;

		static const int bases[] = { 0, 0, 0x10, 0, 0x20, 0x90, 0x60 };
		int kind = OrbHeader.Word(pm, 11 + 10 * area);
		int b = kind >= 0 && kind < bases.Size() ? bases[kind] : 0;
		if (b != base) { SetRain(b); }
		if (base) { MoveRain(pm); }

		Lightning(OrbHeader.Word(pm, 14 + 10 * area) || (lv && lv.storm));
		Ambience(pm, OrbHeader.Word(pm, 19 + 10 * area));
	}

	void Ambience(ParsedMap pm, int kind)
	{
		if (kind != 1 && kind != 2) { return; }
		if (ambient > 0) { ambient--; return; }
		ambient = (350 + Random[OrbRain](0, 15) * 35) / 2;
		PlayerPawn pl = players[consoleplayer].mo;
		if (!pl) { return; }
		Vector2 g = ParsedMap.CoordsToGrid(pl.pos.xy);
		int x = clamp(int(g.x) + 10 - Random[OrbRain](0, 19), 0, 63);
		int y = clamp(int(g.y) + 10 - Random[OrbRain](0, 19), 0, 63);
		int snd = (kind == 1 ? 0x5f : 0x61) + Random[OrbRain](0, 1);
		Vector2 at = ParsedMap.GridToCoords((x, y));
		Actor spot = Actor.Spawn("OrbSoundSpot", (at, pl.pos.z + 32));
		if (spot) { spot.A_StartSound(String.Format("orb/snd%02x", snd), CHAN_BODY); }
	}

	void SetRain(int b)
	{
		base = b;
		for (int k = 0; k < drops.Size(); k++) { if (drops[k]) { drops[k].Destroy(); } }
		drops.Clear();
		if (!base) { return; }
		rx.Clear();
		ry.Clear();
		rz.Clear();
		for (int k = 0; k < NDROPS; k++)
		{
			rx.Push(Random[OrbRain](0, CUBE - 1));
			ry.Push(Random[OrbRain](0, CUBE - 1));
			rz.Push(Random[OrbRain](0, 63));
			let drop = OrbRainDrop(level.SpawnVisualThinker("OrbRainDrop"));
			if (drop) { drop.Flags = SPF_FULLBRIGHT; } // the ramp already carries the distance shade
			drops.Push(drop);
		}
	}

	static int Wrap(double v)
	{
		int i = int(floor(v)) % CUBE;
		return i < 0 ? i + CUBE : i;
	}

	void MoveRain(ParsedMap pm)
	{
		PlayerPawn pl = players[consoleplayer].mo;
		OrbMapData data = OrbMapData.Get(pm);
		if (!pl || !data) { return; }

		TextureID shades[14];
		for (int d = 0; d < 14; d++) { shades[d] = TexMan.CheckForTexture(String.Format("ODLRN%02X%X", base, d), TexMan.Type_Any); }

		Vector2 eye = pl.pos.xy;
		int fall = level.time * FALL;
		OrbLevel lv = OrbLevel.Get();
		bool roofed = OrbHeader.Word(pm, 5) && OrbArea.At(pm, eye) == 0;
		for (int k = 0; k < drops.Size(); k++)
		{
			OrbRainDrop drop = drops[k];
			if (!drop) { continue; }

			// Fixed in the world until it wraps to the other side of the cube
			double x = eye.x + CUBE / 2 - Wrap(rx[k] + eye.x);
			double y = eye.y + CUBE / 2 - Wrap(ry[k] + eye.y);
			Vector2 grid = ParsedMap.CoordsToGrid((x, y));
			int i = int(grid.y) * pm.width + int(grid.x);
			// Header word 5 (area set 0 only, 0x13cb1) limits the rain to open
			// sky tiles (0x11e19); without it DOS draws drops under roofs too
			// (Thunderclap). The renderer occludes them against walls.
			bool sky = !roofed || (i >= 0 && i < data.flats.Size() && (data.flats[i] >> 8) == 0xFF);

			Sector sec = level.PointInSector((x, y));
			double flr = sec ? sec.floorplane.ZAtPoint((x, y)) : pl.floorz;
			double top = sec ? sec.ceilingplane.ZAtPoint((x, y)) : flr + 64;
			int wall = i >= 0 && i < pm.planes[0].Size() ? pm.planes[0][i] : 0;
			// Over walls too: DOS draws those drops above the wall tops
			if (wall > 0 && wall < 90) { flr = 0; }
			// Below the ceiling: a cloud ceiling is a flat here and would hide
			// drops above it, where DOS paints the rain over its sky. Over wall
			// tiles, the walls' height. They cycle every half second (0x708 a frame).
			double h = clamp((wall > 0 && wall < 90 ? 64 : top - flr) - 2, 8, 128);
			double cycle = (rz[k] / 64.0 + level.time / 18.0) % 1.0;
			double z = flr + h * (1 - cycle);

			// Shade: the depth in half tiles (0x11c07: depth >> 17), 13 at most;
			// farther drops aren't drawn. The ramps run brighter with the shade.
			Vector2 rel = (x - eye.x, y - eye.y);
			double depth = rel dot (cos(pl.angle), sin(pl.angle));
			int shade = int(depth / 32);
			// One 320x200 pixel wide and three tall whatever the distance
			drop.Place((x, y, z), shades[clamp(shade, 0, 13)], max(depth, 16.0) / 64.0, sky && depth > 0 && shade <= 13);
		}
	}

	void Lightning(int on)
	{
		if (flash > 0) { flash--; }
		if (!on) { return; }
		if (thunder > 0) { thunder--; return; }
		PlayerPawn pl = players[consoleplayer].mo;
		if (pl) { pl.A_StartSound("orb/snd0e", CHAN_AUTO, CHANF_DEFAULT, 1.0, ATTN_NONE); }
		flash = 6; // 12 of Orb's 70 Hz tics
		thunder = Random[OrbRain](0, 255); // US_RndT() * 2 Orb tics
	}

	override void RenderOverlay(RenderEvent e)
	{
		if (flash > 0) { Screen.Dim(0xFFFFFF, 0.08 * flash, 0, 0, Screen.GetWidth(), Screen.GetHeight()); }
	}
}
