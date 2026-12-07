// Orb's textured floors and ceilings: plane 3 gives each tile a floor (low
// byte) and ceiling (high byte) VSWAP page; 0 keeps the plain colour, a
// ceiling of 0xFF is open sky. Applied once the TC has built the level.
class OrbCloudLayer play
{
	Array<int> sectors;
	TextureID texture;
	double vx, vy;

	void Tick()
	{
		double x = level.time * vx;
		double y = level.time * vy;
		for (int k = 0; k < sectors.Size(); k++)
		{
			Sector sec = level.sectors[sectors[k]];
			sec.SetXOffset(Sector.ceiling, x);
			sec.SetYOffset(Sector.ceiling, y);
		}
	}
}

class OrbFlats : EventHandler
{
	const SKY = 0xFF;

	int painted; // mapnum painted, so a rebuild (style change) paints again
	Array<OrbCloudLayer> clouds; // one independently scrolling ceiling per area set
	int probe;   // a painted sector and its floor, to notice the TC repainting
	TextureID probetex;
	int paintedopts; // the Options menu settings painted with, plus one (0: not yet)
	Array<String> basefloor, baseceil; // the TC's own textures, to undo a switched-off option
	Array<int> pendingTiles; // pushwall tiles whose floor DoorHandler overwrites on open

	play static void QueueTile(Vector2 grid)
	{
		let flats = OrbFlats(EventHandler.Find("OrbFlats"));
		ParsedMap pm = OrbGame.CurrentMap();
		if (!flats || !pm || grid.x < 0 || grid.x >= pm.width || grid.y < 0 || grid.y >= pm.height) { return; }
		flats.pendingTiles.Push(int(grid.y) * pm.width + int(grid.x));
	}

	static int Options()
	{
		return orb_flats | orb_sky << 1 | orb_clouds << 2 | orb_shading << 3;
	}

	void SaveBase()
	{
		basefloor.Clear();
		baseceil.Clear();
		for (int i = 0; i < level.sectors.Size(); i++)
		{
			basefloor.Push(TexMan.GetName(level.sectors[i].GetTexture(Sector.floor)));
			baseceil.Push(TexMan.GetName(level.sectors[i].GetTexture(Sector.ceiling)));
		}
	}

	void RestoreBase()
	{
		if (basefloor.Size() != level.sectors.Size()) { return; }
		for (int i = 0; i < level.sectors.Size(); i++)
		{
			Sector sec = level.sectors[i];
			TextureID f = TexMan.CheckForTexture(basefloor[i], TexMan.Type_Any);
			TextureID c = TexMan.CheckForTexture(baseceil[i], TexMan.Type_Any);
			if (f.IsValid()) { sec.SetTexture(Sector.floor, f); }
			if (c.IsValid()) { sec.SetTexture(Sector.ceiling, c); }
			sec.SetXOffset(Sector.ceiling, 0);
			sec.SetYOffset(Sector.ceiling, 0);
		}
	}

	override void OnRegister()
	{
		SetOrder(100);
	}

	override void WorldLoaded(WorldEvent e)
	{
		// Paint before the first rendered frame (after MapHandler/ReplacementHandler).
		paintedopts = 0;
		ApplyFlats(true);
	}

	override void WorldTick()
	{
		for (int a = 0; a < clouds.Size(); a++) { if (clouds[a]) { clouds[a].Tick(); } }

		ApplyFlats(false);
	}

	void ApplyFlats(bool fromLoaded)
	{
		MapHandler h = MapHandler.Get();
		ParsedMap pm = fromLoaded ? (h ? h.curmap : null) : OrbGame.CurrentMap();
		OrbMapData data = OrbMapData.Get(pm);
		if (orb_report && !fromLoaded && level.time == 3) { console.printf("orb flats: map %s data %d", pm ? pm.mapname : "-", data != null); }
		if (!data || !OrbGame.IsGame(pm.extension)) { return; }

		if (pendingTiles.Size())
		{
			int defaultFloor = OrbHeader.Word(pm, 1);
			for (int k = 0; k < pendingTiles.Size(); k++)
			{
				int i = pendingTiles[k];
				if (i < 0 || i >= data.flats.Size()) { continue; }
				Sector sec = level.PointInSector(ParsedMap.GridToCoords((i % pm.width, i / pm.width)));
				if (!sec) { continue; }
				int flr = data.flats[i] & 0xFF;
				if (!flr) { flr = defaultFloor; }
				if (flr && orb_flats) { SetFlat(sec, Sector.floor, flr); }
			}
			pendingTiles.Clear();
		}

		// The TC repaints every floor and ceiling when its flats option changes
		// (ReplacementHandler.CheckFlats): paint Orb's again when a probe changes.
		// An Options menu change undoes the last paint and paints again.
		bool fresh = painted != pm.mapnum;
		if (!fresh && paintedopts == Options() + 1)
		{
			if (probe < 0 || probe >= level.sectors.Size()) { return; }
			if (level.sectors[probe].GetTexture(Sector.floor) == probetex) { return; }
			fresh = true;
		}
		if (fresh) { SaveBase(); } else { RestoreBase(); }
		paintedopts = Options() + 1;
		painted = pm.mapnum;
		if (orb_report) { console.printf("orb flats: painting %s, tile 1,32 = %x, size %d", pm.mapname, data.flats[32 * 64 + 1], data.flats.Size()); }
		Paint(pm, data);
		probe = -1;
		for (int i = 0; i < level.sectors.Size() && probe < 0; i++)
		{
			TextureID f = level.sectors[i].GetTexture(Sector.floor);
			if (TexMan.GetName(f).Left(8) ~== "ODL/Wall" && level.sectors[i].CenterCeiling() > level.sectors[i].CenterFloor()) { probe = i; probetex = f; }
		}
	}

	void Paint(ParsedMap pm, OrbMapData data)
	{
		Array<int> sectorAreas;
		sectorAreas.Resize(level.sectors.Size());
		int defaultFloor = OrbHeader.Word(pm, 1);
		int defaultCeil = DefaultCeiling(pm);
		for (int y = 0; y < pm.height; y++)
		{
			for (int x = 0; x < pm.width; x++)
			{
				int i = y * pm.width + x;
				int code = pm.planes[0][i];
				int obj = pm.planes[1][i];
				if (code > 0 && code < 90 && obj != 98 && obj != 1200) { continue; }
				Sector sec = level.PointInSector(ParsedMap.GridToCoords((x, y)));
				if (!sec) { continue; }

				sectorAreas[sec.Index()] = data.areas[i];

				int value = data.flats[i];
				int flr = ResolveFlat(pm, data, x, y, value & 0xFF, false);
				int ceil = ResolveFlat(pm, data, x, y, value >> 8, true);
				if (!flr) { flr = defaultFloor; }
				if (!ceil) { ceil = defaultCeil; }

				if (flr && orb_flats) { SetFlat(sec, Sector.floor, flr); }
				if (ceil == SKY) { if (orb_sky) { sec.SetTexture(Sector.ceiling, skyflatnum); } }
				else if (NightSky(pm, data.areas[i]))
				{
					// Header words 10 and 11: no textured ceilings (0x13f4f), the
					// night sky drawn behind everything (0x13062 -> 0x11a09)
					if (orb_sky) { sec.SetTexture(Sector.ceiling, skyflatnum); }
				}
				else if (ceil && orb_flats && !OrbHeader.Word(pm, 10 + 10 * data.areas[i])) { SetFlat(sec, Sector.ceiling, ceil); }
			}
		}

		int skyTransfers[OrbArea.Count];
		bool skyReady[OrbArea.Count];
		clouds.Clear();
		clouds.Resize(OrbArea.Count);
		int nextSkyLine;
		for (int i = 0; i < sectorAreas.Size(); i++)
		{
			Sector sec = level.sectors[i];
			int area = sectorAreas[i];
			bool outdoor = sec.GetTexture(Sector.ceiling) == skyflatnum;
			SetShading(pm, sec, area, outdoor);
			if (!outdoor) { continue; }

			if (!skyReady[area])
			{
				skyReady[area] = true;
				skyTransfers[area] = SetupSky(pm, area, nextSkyLine);
			}
			sec.sky = skyTransfers[area];
			let cloud = clouds[area];
			if (cloud)
			{
				cloud.sectors.Push(i);
				sec.SetTexture(Sector.ceiling, cloud.texture);
			}
		}
	}

	// ORB.EXE 0xf9f5 builds a 16-step palette ramp. Use its RGB targets
	// with UZDoom's continuous fog falloff.
	static void SetShading(ParsedMap pm, Sector sec, int area, bool outdoor)
	{
		// ORB.EXE 0xfa53-0xfb1b passes six-bit VGA target colors, scaled
		// here by four. The continuous density approximates the 16-step ramp.
		static const int colors[] = {
			0, 0, 0, 0x3C3C3C, 0x004000, 0x400000, 0x000080, 0x006000, 0x600000
		};
		static const int densities[] = { 0, 48, 96, 174, 174, 110, 192, 156, 156 };
		int profile = OrbHeader.Word(pm, 13 + 10 * area);
		if (profile >= colors.Size()) { profile = 0; }

		// Only the first area can limit the ramp to sky or roofed tiles.
		int mode = area == 0 ? OrbHeader.Word(pm, 6) & 0xFF : 0;
		bool shade = orb_shading && (mode == 0 || mode > 2 || outdoor == (mode == 1));
		sec.SetFade(shade ? colors[profile] : 0);
		sec.SetFogDensity(shade ? densities[profile] : 0);
	}

	int SetupSky(ParsedMap pm, int area, out int nextLine)
	{
		int offset = 10 * area;
		int page = OrbHeader.Word(pm, 12 + offset);
		String skyname = String.Format("ODLSKY%d", page ? page : 113);
		if (!page && NightSky(pm, area)) { skyname = "ODLSTARS"; }
		if (orb_clouds && OrbHeader.Word(pm, 15 + offset))
		{
			TextureID tex = TexMan.CheckForTexture(String.Format("ODLCL%02d%d", OrbGame.SlotOf(pm), area), TexMan.Type_Any);
			if (tex.IsValid())
			{
				let cloud = new("OrbCloudLayer");
				cloud.texture = tex;
				double speed = OrbHeader.Word(pm, 16 + offset) / 512.0;
				int angle = OrbHeader.Word(pm, 17 + offset);
				cloud.vx = cos(angle) * speed;
				cloud.vy = -sin(angle) * speed;
				clouds[area] = cloud;
				return 0;
			}
		}

		TextureID sky = TexMan.CheckForTexture(skyname, TexMan.Type_Any);
		if (!sky.IsValid()) { return 0; }
		if (area == 0)
		{
			level.ChangeSky(sky, sky);
			level.skyspeed1 = level.skyspeed2 = 0;
			return 0;
		}

		// UZDoom's Transfer_Sky uses the upper texture of a sidedef.
		// One-sided walls only draw their middle texture.
		while (nextLine < level.lines.Size())
		{
			int i = nextLine++;
			Line ln = level.lines[i];
			Side sd = ln.sidedef[0];
			if (!sd || ln.sidedef[1] || ln.special || (sd.flags & Side.WALLF_POLYOBJ)) { continue; }
			sd.SetTexture(Side.top, sky);
			sd.SetTextureXOffset(Side.top, 0);
			sd.SetTextureYOffset(Side.top, 0);
			ln.args[2] = 1;
			return 0x40000000 | (i + 1); // PL_SKYFLAT | the one-based linedef index
		}
		return 0;
	}

	// Word 2, or with only word 1 given the page after it (0x13d45)
	// Header words 10 and 11 (+10 per area set) both set: a starry night
	static bool NightSky(ParsedMap pm, int area)
	{
		return OrbHeader.Word(pm, 10 + 10 * area) && OrbHeader.Word(pm, 11 + 10 * area);
	}

	static int DefaultCeiling(ParsedMap pm)
	{
		int ceil = OrbHeader.Word(pm, 2);
		int flr = OrbHeader.Word(pm, 1);
		return ceil ? ceil : flr ? flr + 1 : 0;
	}

	// Plane 3 codes 0x81-0x84 on doorways are split-flat markers (their VSWAP
	// pages 129-132 are blank); pick a neighboring open tile's flat instead.
	static int ResolveFlat(ParsedMap pm, OrbMapData data, int x, int y, int val, bool isCeil)
	{
		if (val < 0x81 || val > 0x84) { return val; }
		int dx = val == 0x81 ? 0 : 1;
		int dy = val == 0x81 ? 1 : 0;
		bool sawDefault = false, sawSky = false;
		for (int s = -1; s <= 1; s += 2)
		{
			int nx = x + dx * s;
			int ny = y + dy * s;
			if (nx < 0 || nx >= pm.width || ny < 0 || ny >= pm.height) { continue; }
			int v = data.flats[ny * pm.width + nx];
			int nv = isCeil ? (v >> 8) : (v & 0xFF);
			if (nv == SKY) { sawSky = true; }
			else if (nv == 0) { sawDefault = true; }
			else if (nv < 0x81 || nv > 0x84) { return nv; }
		}
		if (sawDefault) { return 0; }
		return sawSky ? SKY : 0;
	}

	static void SetFlat(Sector sec, int which, int page)
	{
		TextureID tex = TexMan.CheckForTexture(String.Format("ODL/Wall%04i", page), TexMan.Type_Any);
		if (tex.IsValid()) { sec.SetTexture(which, tex); }
	}
}
