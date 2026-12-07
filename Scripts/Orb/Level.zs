// Orb of Dilaaria's level scripting (ORB.EXE: player tile check 0x18549,
// MorphTrigger 0x18958, Teleport 0x18ae0, Reinforce 0x18d10, level end
// 0xe112, once-a-second hazards 0x175cc). Plane 1 holds the trigger codes,
// plane 2 their tags; plane 2's first row is the level header (OrbHeader).
class OrbHeader
{
	// Header words (plane 2, row 0): 0 act/scene of maps past the first 30,
	// 1/2 default ceiling/floor page, 7 song, 12 + 10*set sky page, 13 + 10*set
	// area kind (6 water, 7 slime, 8 lava: drowning there without air)
	static int Word(ParsedMap pm, int w)
	{
		return pm && w < pm.planes[2].Size() ? pm.planes[2][w] : 0;
	}

	static int ActScene(ParsedMap pm)
	{
		int slot = OrbGame.SlotOf(pm);
		if (slot < 0) { return 0; }
		return slot < 30 ? slot + 1 : Word(pm, 0);
	}
}

class OrbArea
{
	const Count = 5;

	static void Build(ParsedMap pm, OrbMapData data)
	{
		int size = pm.width * pm.height;
		data.areas.Resize(size);
		for (int i = pm.width; i < size; i++)
		{
			int code = pm.planes[1][i];
			int id = pm.planes[2][i] & 0xFF;
			if (code >= 290 && code <= 293 && !data.teleportDestinations.GetIfExists(id))
			{
				data.teleportDestinations.Insert(id, i);
			}
		}

		Array<int> seeds;
		seeds.Resize(size);
		bool hasAreas = false;
		for (int i = pm.width; i < size; i++)
		{
			int code = pm.planes[1][i];
			if (code >= 19 && code <= 22) { seeds[i] = 1; }
			if (code < 280 || code > 283 || !pm.planes[2][i]) { continue; }
			int tag = pm.planes[2][i];
			int to = data.teleportDestinations.GetIfExists(tag & 0xFF);
			if (!to) { continue; }
			int set = tag >> 8;
			if (set >= Count) { set = 0; }
			// Fatum Nefas and Thy Will be Done both have one landing tile
			// with dry and submerged arrivals. Keep its explicit nonzero set.
			seeds[to] = max(seeds[to], set + 1);
			hasAreas = hasAreas || set != 0;
		}
		if (!hasAreas) { return; }

		Array<int> queue;
		for (int i = 0; i < size; i++)
		{
			if (!seeds[i]) { continue; }
			data.areas[i] = seeds[i];
			queue.Push(i);
		}
		// Flood all destinations together through the walkable tiles, including
		// doors. A tile between different seeds takes the nearest by path length.
		static const int dx[] = { -1, 1, 0, 0 };
		static const int dy[] = { 0, 0, -1, 1 };
		for (int head = 0; head < queue.Size(); head++)
		{
			int tile = queue[head];
			for (int d = 0; d < 4; d++)
			{
				int x = tile % pm.width + dx[d];
				int y = tile / pm.width + dy[d];
				if (x < 0 || x >= pm.width || y < 0 || y >= pm.height) { continue; }
				int next = y * pm.width + x;
				int wall = pm.planes[0][next];
				int obj = pm.planes[1][next];
				if (data.areas[next] || (wall > 0 && wall < 90 && obj != 98 && obj != 1200)) { continue; }
				data.areas[next] = data.areas[tile];
				queue.Push(next);
			}
		}
		for (int i = 0; i < size; i++) { data.areas[i] = max(0, data.areas[i] - 1); }
	}

	clearscope static int At(ParsedMap pm, Vector2 pos)
	{
		let data = OrbMapData.Get(pm);
		if (!data || !data.areas.Size()) { return 0; }
		Vector2 grid = ParsedMap.CoordsToGrid(pos);
		if (grid.x < 0 || grid.x >= pm.width || grid.y < 0 || grid.y >= pm.height) { return 0; }
		return data.areas[int(grid.y) * pm.width + int(grid.x)];
	}

	clearscope static int Kind(ParsedMap pm, Vector2 pos) { return OrbHeader.Word(pm, 13 + 10 * At(pm, pos)); }
}

class OrbLevel : EventHandler
{
	int builtmap;
	int lasttile;          // tile index the player stood on last tic
	int quake;             // earthquake tics left (70 Hz)
	int morphtag, morphtics;
	int secondtic, poisontic;
	bool exiting;
	bool victory;
	bool useHeld;
	bool markedScenery;
	bool checkpointRecorded, retryReveal;
	int entryScore;
	// This level's own copies of planes 0 and 2: triggers spend their tags and
	// morphs change walls here, never in the TC's parsed map, which is shared
	// by every restart and isn't part of a save
	Array<int> walls, tags;
	bool patched; // wall patches painted (the Options menu can take them off)
	Array<int> patchside; // sidedefs a patch was painted on, and what they showed
	Array<String> patchtex;
	Array<Actor> dormant;  // reinforcements waiting for their tag
	Array<int> dormanttag;

	clearscope static OrbLevel Get() { return OrbLevel(EventHandler.Find("OrbLevel")); }

	play static void CompleteBabel()
	{
		let handler = OrbLevel(EventHandler.Find("OrbLevel"));
		ParsedMap pm = OrbGame.CurrentMap();
		if (handler && OrbGame.SlotOf(pm) == 14) { handler.Exit(pm, 0); }
	}

	ParsedMap CurMap()
	{
		ParsedMap pm = OrbGame.CurrentMap();
		return pm && OrbGame.IsGame(pm.extension) ? pm : null;
	}

	int Index(ParsedMap pm, Vector2 grid) { return int(grid.y) * pm.width + int(grid.x); }

	void RetryScene(ODLPlayer player)
	{
		let maps = MapHandler.Get();
		let map = CurMap();
		let presentation = OrbPresentation(StaticEventHandler.Find("OrbPresentation"));
		let score = Score(player.FindInventory("Score"));
		presentation.retryMap = map.mapnum;
		presentation.retryScore = checkpointRecorded ? entryScore : player.CountInv("Score");
		presentation.retryNextLife = score ? score.lifeamount : 40000;
		maps.queuedmap = map;
		level.ChangeLevel("Level", 0, CHANGELEVEL_NOINTERMISSION);
	}

	override void OnRegister()
	{
		SetOrder(100);
	}

	override void WorldLoaded(WorldEvent e)
	{
		MapHandler h = MapHandler.Get();
		ParsedMap loaded = h && h.curmap && OrbGame.IsGame(h.curmap.extension) ? h.curmap : null;
		if (!e.IsSaveGame && loaded && builtmap != loaded.mapnum) { Setup(loaded); }

		let presentation = OrbPresentation(StaticEventHandler.Find("OrbPresentation"));
		if (!presentation || !presentation.retryMap) { return; }
		int retryMap = presentation.retryMap;
		presentation.retryMap = 0;

		let map = CurMap();
		PlayerPawn player = players[consoleplayer].mo;
		if (e.IsSaveGame || !map || map.mapnum != retryMap || !player) { return; }

		// The DOS restart rolls the score back to the start of the scene,
		// but keeps the next extra-life threshold (0xe053, 0xdf90).
		player.GiveInventoryType("Score");
		let score = Score(player.FindInventory("Score"));
		score.Amount = presentation.retryScore;
		score.lifeamount = presentation.retryNextLife;
		retryReveal = true;
	}

	override void WorldTick()
	{
		ParsedMap pm = CurMap();
		if (!pm || level.time < 1) { return; }
		if (builtmap != pm.mapnum) { Setup(pm); }
		if (!markedScenery) { MarkScenery(); }
		if (patched != orb_patches) { SetPatches(pm, orb_patches); }

		PlayerPawn pl = players[consoleplayer].mo;
		if (!pl || pl.health <= 0) { return; }
		if (!checkpointRecorded)
		{
			entryScore = pl.CountInv("Score");
			checkpointRecorded = true;
		}
		if (retryReveal)
		{
			retryReveal = false;
			EventHandler.SendInterfaceEvent(consoleplayer, "fizzle", ODLPlayer.DeathColor, 0, -1920);
		}

		Vector2 grid = ParsedMap.CoordsToGrid(pl.pos.xy);
		int i = Index(pm, grid);
		if (i != lasttile && i >= 0 && i < pm.planes[1].Size())
		{
			lasttile = i;
			Touch(pm, pl, grid, i);
		}

		Morph(pm);
		Hazards(pm, pl);

		int buttons = pl.player.cmd.buttons;
		bool using = (buttons & BT_USE) != 0;
		if (using && !useHeld) { Use(pm, pl, grid); }
		useHeld = using;

		if (quake > 0)
		{
			quake -= 2;
			pl.A_Quake(3, 2, 0, 128, "");
		}
	}

	void MarkScenery()
	{
		// The TC leaves extension maps to their own handlers. Run once per
		// scene so older saves get markers and newer saves keep theirs.
		markedScenery = true;
		Class<Actor> markerType = "ODLBlockMarker";
		if (!markerType) { return; }

		let it = ThinkerIterator.Create("Actor");
		Actor mo;
		while (mo = Actor(it.Next()))
		{
			if (!mo.bSolid || !(mo is "ODLSolidDecoration")) { continue; }

			let marker = Actor.Spawn(markerType, mo.pos);
			if (!marker) { continue; }

			marker.master = mo;
			marker.args[1] = 1; // only after its sector is seen
			marker.args[2] = 1; // scale with automap zoom
		}
	}

	void Setup(ParsedMap pm)
	{
		builtmap = pm.mapnum;
		lasttile = -1;
		quake = morphtag = morphtics = 0;
		exiting = false;
		useHeld = false;
		orb = false;
		storm = false;
		dormant.Clear();
		dormanttag.Clear();
		walls.Copy(pm.planes[0]);
		tags.Copy(pm.planes[2]);
		// ScanInfoPlane arms every earthquake tile (code 103) with tag 1 (0xc6d0)
		for (int i = pm.width; i < tags.Size(); i++) { if (pm.planes[1][i] == 103) { tags[i] = 1; } }

		patchside.Clear();
		patchtex.Clear();
		SetPatches(pm, orb_patches);
		Decorate(pm);

		// Tagged enemies wait out of sight until a code-300 tile with their tag
		// is crossed (SpawnStand 0x1b404 → 0x1bb99)
		let cheats = OrbCheats(StaticEventHandler.Find("OrbCheats"));
		bool suppress = goobers && cheats && cheats.noSpawning;
		ThinkerIterator it = ThinkerIterator.Create("ODLEnemy");
		ODLEnemy e;
		while (e = ODLEnemy(it.Next()))
		{
			if (suppress)
			{
				e.ClearCounters();
				e.Destroy();
				continue;
			}
			int i = Index(pm, ParsedMap.CoordsToGrid(e.pos.xy));
			if (i < 0 || i >= tags.Size() || i < pm.width) { continue; }
			int tag = tags[i];
			if (!tag) { continue; }
			Hide(e, true);
			dormant.Push(e);
			dormanttag.Push(tag);
		}
	}

	static void Hide(Actor e, bool hide)
	{
		e.bInvisible = hide;
		e.bDormant = hide;
		e.bShootable = !hide;
		e.bSolid = !hide;
		// Unlink from blockmap while hidden and relink when revealed; toggling
		// bNoInteraction alone leaves revealed enemies unlinked (immortal).
		e.A_ChangeLinkFlags(hide, false);
	}

	// Player tile check (0x18549)
	void Touch(ParsedMap pm, PlayerPawn pl, Vector2 grid, int i)
	{
		int code = pm.planes[1][i];
		int tag = tags[i];

		switch (code)
		{
			case 105: Exit(pm, tag); break;                                   // exit: next scene
			case 104: if (tag && tag < 0x67) { S_StartSound(String.Format("orb/snd%02x", tag), CHAN_AUTO); tags[i] = 0; } break;
			case 103: if (tag) { tags[i] = 0; S_StartSound("orb/snd58", CHAN_AUTO); quake = 350; } break;
			case 300: if (tag) { Reinforce(pm, tag); } break;
			case 280: Teleport(pm, pl, tag, "orb/snd27"); break;
			case 281: Teleport(pm, pl, tag, ""); break;
			case 282: Teleport(pm, pl, tag, "orb/snd5a"); break;
			case 283: Teleport(pm, pl, tag, "orb/snd59"); break;
			case 305: if (tag) { StartMorph(pm, tag, true); } break;
			case 306: if (tag) { StartMorph(pm, tag, false); } break;
		}
	}

	// Wall patches (0x10d9a): object 1001-1024 on a wall paints patch n over
	// it (tools/assets.py renders each wall/patch pair); walls 26 and object
	// 1226 are possessed walls that throw fire (0x1a7b:0xf31)
	void Decorate(ParsedMap pm)
	{
		OrbMapData data = OrbMapData.Get(pm);
		for (int i = 0; i < pm.planes[1].Size(); i++)
		{
			int code = pm.planes[1][i];
			int wall = walls[i];
			Vector2 grid = (i % pm.width, i / pm.width);
			if (wall == 102 || wall == 103) { OrbSplitDoor.Build(pm, grid, wall); }
			if (wall == 26 || code == 1226)
			{
				// Code 1226 sleeps until a morph trigger raises it as wall 26 (ScanInfoPlane 0xd6e3)
				let w = ODLPossessedWall(Actor.Spawn("ODLPossessedWall", (ParsedMap.GridToCoords(grid), 32)));
				if (w) { w.dormant = wall != 26; }
			}
		}
	}

	// Patches follow the Options menu: painted over the walls, or the walls'
	// own textures put back (recorded per sidedef as they were painted)
	void SetPatches(ParsedMap pm, bool on)
	{
		patched = on;
		if (!on)
		{
			for (int k = 0; k < patchside.Size(); k++)
			{
				TextureID tex = TexMan.CheckForTexture(patchtex[k], TexMan.Type_Any);
				if (patchside[k] < level.sides.Size() && tex.IsValid()) { level.sides[patchside[k]].SetTexture(Side.mid, tex); }
			}
			patchside.Clear();
			patchtex.Clear();
			return;
		}
		OrbMapData data = OrbMapData.Get(pm);
		TextureID doorFrame = TexMan.CheckForTexture("ODL/Wall0194", TexMan.Type_Any);
		for (int i = 0; i < pm.planes[1].Size(); i++)
		{
			int code = pm.planes[1][i];
			int wall = walls[i];
			Vector2 grid = (i % pm.width, i / pm.width);
			if (code > 1000 && code <= 1024 && wall > 0 && wall < 64)
			{
				Sector sec = level.PointInSector(ParsedMap.GridToCoords(grid));
				TextureID tex = TexMan.CheckForTexture(String.Format("ODLP%03d%02d", wall - 1, code - 1000), TexMan.Type_Any);
				if (!sec || !tex.IsValid()) { continue; }
				for (int l = 0; l < sec.lines.Size(); l++)
				{
					Line ln = sec.lines[l];
					for (int s = 0; s < 2; s++)
					{
						if (ln.sidedef[s] && ln.sidedef[s].sector != sec && ln.sidedef[s].GetTexture(Side.mid) != doorFrame) { Patch(ln.sidedef[s], tex); }
					}
				}
			}
			if (code == 98 && data && wall > 0 && wall < 64)
			{
				int patch = data.pushwalls.GetIfExists(i) % 1000;
				if (patch > 0 && patch <= 24) { TexturePushwall(grid, wall - 1, patch); }
			}
		}
	}

	void Patch(Side sd, TextureID tex)
	{
		patchside.Push(sd.Index());
		patchtex.Push(TexMan.GetName(sd.GetTexture(Side.mid)));
		sd.SetTexture(Side.mid, tex);
	}

	void TexturePushwall(Vector2 grid, int wall, int patch)
	{
		let po = PolyobjectHandle.FindPolyobjAt(ParsedMap.GridToCoords(grid));
		TextureID tex = TexMan.CheckForTexture(String.Format("ODLP%03d%02d", wall, patch), TexMan.Type_Any);
		if (!po || !tex.IsValid()) { return; }
		for (int l = 0; l < po.Lines.Size(); l++)
		{
			Line ln = po.Lines[l];
			for (int s = 0; s < 2; s++)
			{
				if (ln.sidedef[s] && ln.sidedef[s].GetTexture(Side.mid).IsValid()) { Patch(ln.sidedef[s], tex); }
			}
		}
	}

	// DoorHandler resets a pushwall's sidedefs back to the unpatched wall
	// texture every tic during WDST_FIRSTOPENING. Appending a PolyobjectEffector
	// ensures we re-apply the patch right after DoorEffector.PolyTick() each tic.
	play static void TrackPushwall(PolyobjectHandle po)
	{
		let lv = Get();
		ParsedMap pm = OrbGame.CurrentMap();
		OrbMapData data = OrbMapData.Get(pm);
		if (!lv || !pm || !data || !po || po.FindEffector("OrbPushwallPatch")) { return; }
		Vector2 grid = ParsedMap.CoordsToGrid(po.StartSpotPos);
		int i = int(grid.y) * pm.width + int(grid.x);
		if (i < 0 || i >= lv.walls.Size()) { return; }
		int wall = lv.walls[i];
		int patch = data.pushwalls.GetIfExists(i) % 1000;
		if (wall <= 0 || wall >= 64 || patch <= 0 || patch > 24) { return; }
		TextureID tex = TexMan.CheckForTexture(String.Format("ODLP%03d%02d", wall - 1, patch), TexMan.Type_Any);
		if (!tex.IsValid()) { return; }
		let eff = new("OrbPushwallPatch");
		eff.tex = tex;
		po.AddEffector(eff);
	}

	// The use key on things (0x18fd4, 0x191c2): books and tombstones are read
	// (their plane 2 tag picks the text), the gargoyle gives up the Orb, fire burns
	void Use(ParsedMap pm, PlayerPawn pl, Vector2 grid)
	{
		double a = Actor.Normalize180(pl.angle);
		Vector2 front = grid;
		if (a >= -45 && a < 45) { front.x += 1; }
		else if (a >= 45 && a < 135) { front.y -= 1; }
		else if (a >= -135 && a < -45) { front.y += 1; }
		else { front.x -= 1; }
		int i = Index(pm, front);
		if (front.x < 0 || front.x >= pm.width || i < pm.width || i >= pm.planes[1].Size()) { return; }

		int code = pm.planes[1][i];
		int tag = tags[i];
		int wall = walls[i];

		// Monks speak when spoken to (0x192a9: sound 0x4d)
		Actor monk = OrbAnim.At(front, "ODLMonk");
		if (monk && monk.health > 0)
		{
			monk.A_StartSound("orb/snd4d", CHAN_VOICE, CHANF_NOSTOP);
			return;
		}

		// A closed book first opens ("Opened a book...", sound 0x63); open books
		// and tombstones are read (0x18fd4)
		Actor book = code == 82 ? OrbAnim.At(front, "ODLStatic82") : null;
		if (book && !book.InStateSequence(book.CurState, book.FindState("Open")))
		{
			book.SetStateLabel("Open");
			Console.MidPrint(null, "$ORB_MSG_82_1");
			pl.A_StartSound("orb/snd63", CHAN_AUTO);
		}
		else if ((code >= 0x1000 && code <= 0x1003) || (code >= 1 && code <= 4) || code == 82)
		{
			if (tag && pl.player) { EventHandler.SendInterfaceEvent(pl.PlayerNumber(), "orb_readbook", tag); }
		}
		else if (code == 77 && !orb)
		{
			// The Orb: an earthquake, and the map's tag-1000 reinforcements and walls
			orb = true;
			Actor gargoyle = OrbAnim.At(front, "ODLStatic77");
			if (gargoyle) { gargoyle.SetStateLabel("Taken"); }
			Console.MidPrint(null, "$ORB_MSG_77_1");
			pl.A_StartSound("orb/snd58", CHAN_AUTO);
			quake = 350;
			// Header word 9: the storm breaks once the Orb is taken (0x18fd4 sets word 14)
			if (OrbHeader.Word(pm, 9)) { storm = true; }
			Reinforce(pm, 1000);
			StartMorph(pm, 1000, true);
		}
		else if (code == 76 || code == 86 || code == 87 || wall == 24 || wall == 50)
		{
			Console.MidPrint(null, "$ORB_MSG_24_0");
			Hurt(pl, 5, ODLPlayerStatus.Get(pl), 3);
		}
	}

	bool orb;
	bool storm;            // lightning from the Orb's taking on (header word 9)

	// Level end (0xe112): the exit tile's tag names the next map (1-65), else
	// the next one; the 30th scene ends the game
	void Exit(ParsedMap pm, int tag)
	{
		if (exiting) { return; }
		exiting = true;

		if (OrbHeader.ActScene(pm) == 30) { OrbVictory.Start(); return; }

		int slot = OrbGame.SlotOf(pm);
		int next = tag > 0 && tag <= OrbGame.MAPS ? tag - 1 : slot + 1;
		MapHandler h = MapHandler.Get();
		ParsedMap target = h ? h.parsedmaps.GetMapDataByNumber(OrbGame.MAPBASE + next + 1, pm.datafile.path) : null;
		if (developer || orb_report) { console.printf("orb exit: tag %d -> slot %d %s", tag, next, target ? target.mapname : "(none)"); }
		if (h && target)
		{
			h.queuedmap = target;
			level.nextmap = "Level";
		}
		int article = OrbHeader.Word(pm, 8);
		if (!orb_report && article >= 203 && article <= 213)
		{
			EventHandler.SendInterfaceEvent(consoleplayer, "orb_exit_article", article);
		}
		level.ExitLevel(0, false);
	}

	// Reinforcements (0x18d10): every waiting enemy with the tag appears
	void Reinforce(ParsedMap pm, int tag)
	{
		for (int d = dormant.Size() - 1; d >= 0; d--)
		{
			if (dormanttag[d] != tag) { continue; }
			Actor e = dormant[d];
			if (e) { Hide(e, false); }
			dormant.Delete(d);
			dormanttag.Delete(d);
		}
		for (int i = pm.width; i < pm.planes[1].Size(); i++)
		{
			if (pm.planes[1][i] == 300 && tags[i] == tag) { tags[i] = 0; }
		}
	}

	// Touchplates (0x18ae0): to the code 290-293 tile with the same tag (low
	// byte), facing east/north/west/south; the high byte picks the area set
	void Teleport(ParsedMap pm, PlayerPawn pl, int tag, Sound snd)
	{
		if (!tag) { return; }
		let data = OrbMapData.Get(pm);
		int to = data ? data.teleportDestinations.GetIfExists(tag & 0xFF) : 0;
		if (!to) { return; }

		Vector2 pos = ParsedMap.GridToCoords((to % pm.width, to / pm.width));
		pl.Teleport((pos, pl.floorz), (pm.planes[1][to] - 290) * 90.0, TELF_SOURCEFOG | TELF_DESTFOG);
		pl.vel = (0, 0, 0);
		if (snd) { pl.A_StartSound(snd, CHAN_AUTO); }
		lasttile = to;
	}

	// Morphing walls (0x18958): tiles with the tag turn — code 1200 walls
	// vanish, codes 1201-1264 become wall 1-64 — through three fire frames
	void StartMorph(ParsedMap pm, int tag, bool noise)
	{
		if (morphtag) { return; }
		morphtag = tag;
		morphtics = 0;
		if (noise) { S_StartSound("orb/snd46", CHAN_AUTO); }
		for (int i = pm.width; i < pm.planes[1].Size(); i++)
		{
			int code = pm.planes[1][i];
			if (tags[i] != tag) { continue; }
			if (code == 305 || code == 306) { tags[i] = 0; }
		}
	}

	void Morph(ParsedMap pm)
	{
		if (!morphtag) { return; }
		morphtics += 2; // 70 Hz counter
		int frame = morphtics / 5;
		for (int i = pm.width; i < pm.planes[1].Size(); i++)
		{
			if (tags[i] != morphtag) { continue; }
			int code = pm.planes[1][i];
			if (code < 1200 || code > 1264) { continue; }
			Vector2 grid = (i % pm.width, i / pm.width);
			if (frame < 3)
			{
				// Wall faces show the fire frames (DOORWALL-3+n going, -1-n coming)
				int page = code == 1200 ? 186 + frame : 188 - frame;
				if (code == 1200) { TextureTile(pm, grid, String.Format("ODL/Wall%04i", page)); }
				continue;
			}
			if (code == 1200) { SetWall(pm, grid, 0); }
			else
			{
				CrushAt(grid);
				SetWall(pm, grid, code - 1200);
				if (code == 1226) { ODLPossessedWall.WakeAt(grid); }
			}
			tags[i] = 0;
		}
		if (frame >= 3) { morphtag = 0; }
	}

	// Whatever stands where a wall appears is crushed (MorphTrigger 0x18a29)
	void CrushAt(Vector2 grid)
	{
		Vector2 c = ParsedMap.GridToCoords(grid);
		ThinkerIterator it = ThinkerIterator.Create("Actor");
		Actor mo;
		while (mo = Actor(it.Next()))
		{
			if (mo.bShootable && !mo.player && mo.health > 0 && max(abs(mo.pos.x - c.x), abs(mo.pos.y - c.y)) < 32) { mo.DamageMobj(null, null, mo.health + 1000, 'Crush'); }
		}
	}

	// Raise or lower a tile's sector as the TC builds walls (wall 0 = floor)
	void SetWall(ParsedMap pm, Vector2 grid, int wall)
	{
		Vector2 c = ParsedMap.GridToCoords(grid);
		Sector sec = level.PointInSector(c);
		if (!sec) { return; }
		walls[int(grid.y) * pm.width + int(grid.x)] = wall ? wall : 0x6C;
		TextureID tex = wall ? TexMan.CheckForTexture(String.Format("ODL/Wall%04i", wall - 1), TexMan.Type_Any) : TexMan.CheckForTexture("-", TexMan.Type_Any);
		TextureID nulltex = TexMan.CheckForTexture("-", TexMan.Type_Any);

		if (wall)
		{
			sec.MoveFloor(256, sec.floorplane.PointToDist(sec.centerspot, sec.CenterCeiling()), 0, 1, false, true);
			sec.SetTexture(Sector.floor, tex);
		}
		else
		{
			sec.MoveFloor(256, sec.floorplane.PointToDist(sec.centerspot, sec.CenterCeiling() - 64), 0, -1, false, true);
		}
		for (int l = 0; l < sec.lines.Size(); l++)
		{
			Line ln = sec.lines[l];
			Side inner = null, outer = null;
			for (int s = 0; s < 2; s++)
			{
				if (!ln.sidedef[s]) { continue; }
				if (ln.sidedef[s].sector == sec) { inner = ln.sidedef[s]; }
				else { outer = ln.sidedef[s]; }
			}
			Sector other = outer ? outer.sector : null;
			bool otherSolid = !other || other.CenterCeiling() <= other.CenterFloor();

			if (wall)
			{
				ln.flags |= Line.ML_BLOCKING | Line.ML_BLOCKSIGHT | Line.ML_SOUNDBLOCK;
				if (outer)
				{
					outer.SetTexture(Side.mid, tex);
					outer.SetTexture(Side.bottom, tex);
				}
			}
			else
			{
				if (outer)
				{
					outer.flags &= ~Side.WALLF_BLOCKRENDERING;
					outer.SetTexture(Side.mid, nulltex);
					outer.SetTexture(Side.bottom, nulltex);
				}
				if (inner) { inner.flags &= ~Side.WALLF_BLOCKRENDERING; }

				if (otherSolid)
				{
					// Adjacent solid wall is now exposed to this newly open tile.
					ln.flags |= Line.ML_BLOCKING | Line.ML_BLOCKSIGHT | Line.ML_SOUNDBLOCK;
					ln.flags &= ~Line.ML_DONTDRAW;
					if (inner && other)
					{
						Vector2 og = ParsedMap.CoordsToGrid(other.centerspot);
						int oi = int(og.y) * pm.width + int(og.x);
						int ow = oi >= 0 && oi < walls.Size() ? walls[oi] : 0;
						if (ow > 0 && ow < 64)
						{
							TextureID otex = TexMan.CheckForTexture(String.Format("ODL/Wall%04i", ow - 1), TexMan.Type_Any);
							if (otex.IsValid())
							{
								inner.SetTexture(Side.mid, otex);
								inner.SetTexture(Side.bottom, otex);
							}
						}
					}
				}
				else
				{
					ln.flags &= ~(Line.ML_BLOCKING | Line.ML_BLOCKSIGHT | Line.ML_SOUNDBLOCK);
					if (inner)
					{
						inner.SetTexture(Side.mid, nulltex);
						inner.SetTexture(Side.bottom, nulltex);
					}
				}
			}
		}
	}

	static void TextureTile(ParsedMap pm, Vector2 grid, String texname)
	{
		Sector sec = level.PointInSector(ParsedMap.GridToCoords(grid));
		TextureID tex = TexMan.CheckForTexture(texname, TexMan.Type_Any);
		if (!sec || !tex.IsValid()) { return; }
		for (int l = 0; l < sec.lines.Size(); l++)
		{
			Line ln = sec.lines[l];
			for (int s = 0; s < 2; s++)
			{
				if (ln.sidedef[s] && ln.sidedef[s].sector != sec) { ln.sidedef[s].SetTexture(Side.mid, tex); }
			}
		}
	}

	// Once a second (0x175cc): health above the maximum drains, drowning
	// without air, lava (floor page 67) and slime (97) floors; poison every 100 tics
	void Hazards(ParsedMap pm, PlayerPawn pl)
	{
		let status = ODLPlayerStatus.Get(pl);

		if (status && status.poisoned && (poisontic += 2) >= 100)
		{
			poisontic = 0;
			Hurt(pl, 1, status, 4);
		}

		if ((secondtic += 2) < 70) { return; }
		secondtic = 0;

		if (pl.health > pl.GetMaxHealth(true)) { pl.health = pl.player.health = pl.health - 1; }

		int kind = OrbArea.Kind(pm, pl.pos.xy);
		if (kind >= 6 && kind <= 8 && status && !status.air) { Hurt(pl, 5, status, kind - 5); }

		OrbMapData data = OrbMapData.Get(pm);
		int i = Index(pm, ParsedMap.CoordsToGrid(pl.pos.xy));
		if (data && i >= 0 && i < data.flats.Size())
		{
			int flr = data.flats[i] & 0xFF;
			if (flr == 0x43) { Hurt(pl, 5, status, 3); }
			else if (flr == 0x61) { Hurt(pl, 1, status, 2); }
		}

		// Creatures on those floors too, bar the ones that fly or float
		if (!data) { return; }
		ThinkerIterator it = ThinkerIterator.Create("ODLEnemy");
		ODLEnemy e;
		while (e = ODLEnemy(it.Next()))
		{
			if (e.health <= 0 || e.bDormant || e.bNoGravity || e.bWraith || e.hidden) { continue; }
			int k = Index(pm, ParsedMap.CoordsToGrid(e.pos.xy));
			if (k < 0 || k >= data.flats.Size()) { continue; }
			int flr = data.flats[k] & 0xFF;
			if (flr == 0x43) { e.DamageMobj(null, null, 5, 'Fire'); }
			else if (flr == 0x61) { e.DamageMobj(null, null, 1, 'Slime'); }
		}
	}

	// Environmental damage (0x17956): kind 1 drowning grunts 0x5c, 2 slime and
	// 3 lava/fire 0x5b, 4 poison is silent; nothing hurts the invincible
	static void Hurt(Actor pl, int damage, ODLPlayerStatus status, int kind)
	{
		if (pl.health <= 0 || (status && status.invincible)) { return; }
		if (kind == 1) { pl.A_StartSound("orb/snd5c", CHAN_VOICE); }
		else if (kind == 2 || kind == 3) { pl.A_StartSound("orb/snd5b", CHAN_VOICE); }
		pl.DamageMobj(null, null, damage, 'Hazard', DMG_NO_ARMOR | DMG_THRUSTLESS);
		let player = ODLPlayer(pl);
		if (player && player.health <= 0) { player.fatalHazard = kind; }
	}
}

class OrbPushwallPatch : PolyobjectEffector
{
	TextureID tex;

	override void PolyTick()
	{
		if (!Polyobject) { Destroy(); return; }
		if (orb_patches)
		{
			for (int l = 0; l < Polyobject.Lines.Size(); l++)
			{
				Line ln = Polyobject.Lines[l];
				for (int s = 0; s < 2; s++)
				{
					if (ln.sidedef[s] && ln.sidedef[s].GetTexture(Side.mid).IsValid())
					{
						ln.sidedef[s].SetTexture(Side.mid, tex);
					}
				}
			}
		}
		let eff = DoorEffector(Polyobject.FindEffector("DoorEffector"));
		if (!eff || eff.Status != DoorEffector.WDST_FIRSTOPENING) { Destroy(); }
	}
}

// Orb scenery sprites are bottom-anchored (offset 32, 64), so on the textured
// automap scale them down slightly and shift south by half a scaled sprite to
// center the sprite on its tile.
class ODLBlockMarker : Wolf3DBlockMarker
{
	override void Tick()
	{
		Super.Tick();
		if (!master) { return; }
		CVar textured = CVar.FindCVar("am_textured");
		bool useSprite = textured && textured.GetBool() && !master.bInvisible && master.sprite > 0;
		double yshift = 0.0;
		if (useSprite)
		{
			// ODLStatic67 (impassable chain) is only 6px wide; widen it on the
			// textured automap so it doesn't disappear at sub-pixel width.
			if (master is "ODLStatic67") { Scale = (master.Scale.x * 0.9, master.Scale.y * 0.35); }
			else { Scale = master.Scale * 0.3; }
			yshift = -32.0 * Scale.y;
		}
		Vector3 want = (master.pos.x, master.pos.y + yshift, master.pos.z);
		if (pos != want) { SetOrigin(want, false); }
	}
}

// A possessed wall: throws a fireball at the player in sight now and then
class ODLPossessedWall : Actor
{
	int lastVolley;
	bool dormant;

	static void WakeAt(Vector2 grid)
	{
		ThinkerIterator it = ThinkerIterator.Create("ODLPossessedWall");
		ODLPossessedWall w;
		while (w = ODLPossessedWall(it.Next()))
		{
			if (ParsedMap.CoordsToGrid(w.pos.xy) == grid) { w.dormant = false; }
		}
	}

	Default
	{
		+NOGRAVITY
		+NOBLOCKMAP
		+NOINTERACTION
		+INVISIBLE
	}

	States
	{
		Spawn:
			TNT1 A 1 A_WallVolley();
			Loop;
	}

	// The original wall thinker (0x1b63a) fires once when (time >> 5) % 4
	// reaches 2, in each cardinal direction with an open neighboring tile.
	void A_WallVolley()
	{
		if (dormant) { return; }
		int phase = level.maptime / 16;
		// Heard only within ten tiles (0x1b69b)
		PlayerPawn pl = players[consoleplayer].mo;
		bool near = pl && max(abs(pl.pos.x - pos.x), abs(pl.pos.y - pos.y)) < 10 * 64;
		int volley = phase / 4 + 1;
		if (phase % 4 != 2 || lastVolley == volley) { return; }
		lastVolley = volley;

		for (int dir = 0; dir < 4; dir++)
		{
			double heading = dir * 90.0;
			Vector2 face = Actor.AngleToVector(heading, 40);
			int code;
			TileInfo tile;
			[code, tile] = MapHandler.TileAt(pos.xy + face);
			if (!tile || (tile.flags & (TileInfo.TILE_SOLID | TileInfo.TILE_DOOR))) { continue; }

			Actor fireball = Spawn("ODLWallFireball", pos + (face, 0));
			if (!fireball) { continue; }
			fireball.target = self;
			fireball.angle = heading;
			fireball.vel.xy = Actor.AngleToVector(heading, fireball.speed);
			if (near) { fireball.A_StartSound("orb/snd45", CHAN_WEAPON); }
		}
	}
}

// The wall's fire hurts whatever it meets, creatures too (variant 1)
class ODLWallFireball : ODLFireball
{
	override bool CanCollideWith(Actor other, bool passive) { return other.bShootable || other.player; }

	override int SpecialMissileHit(Actor victim)
	{
		if (victim.bShootable) { victim.DamageMobj(self, target, 30 + (GameHandler.WolfRandom() >> 3), 'Fire', DMG_THRUSTLESS); return 0; }
		return 1;
	}
}

// Doors that open in the middle (lock 6, plane 0 codes 102/103: SpawnDoor
// 0x19b57 sets the split flag and DrawScaleds draws each half sliding 32 units
// apart). The TC builds every door as one sliding polyobject and GZDoom can't
// add polyobjects, so the polyobject stays as the solid part with its door
// texture cleared, and two wall sprites draw the halves, kept in step with it.
class OrbSplitDoor : Thinker
{
	PolyobjectHandle po;
	Actor halves[2];
	Vector2 center, axis;

	static void Build(ParsedMap pm, Vector2 grid, int code)
	{
		Vector2 c = ParsedMap.GridToCoords(grid);
		PolyobjectHandle found;
		PolyobjectIterator it = PolyobjectIterator.Create();
		PolyobjectHandle h;
		while (h = it.Next())
		{
			if ((h.StartSpotPos - c).Length() < 40) { found = h; break; }
		}
		if (!found) { return; }

		if (orb_report)
		{
			int cleared = 0;
			TextureID dt = TexMan.CheckForTexture("ODL/Wall0195", TexMan.Type_Any);
			for (int l = 0; l < found.Lines.Size(); l++) { for (int s = 0; s < 2; s++) { if (found.Lines[l].sidedef[s] && found.Lines[l].sidedef[s].GetTexture(Side.mid) == dt) { cleared++; } } }
			console.printf("orb splitdoor: %d,%d po %d spot %.0f,%.0f center %.0f,%.0f lines %d doorsides %d", grid.x, grid.y, found.PolyobjectNum, found.StartSpotPos.x, found.StartSpotPos.y, c.x, c.y, found.Lines.Size(), cleared);
		}
		let d = new("OrbSplitDoor");
		d.po = found;
		d.center = c;
		// Even codes run north-south (vertical doors), odd ones east-west
		bool vertical = !(code & 1);
		d.axis = vertical ? (0, 1) : (1, 0);
		double angle = vertical ? 0 : 90;

		TextureID nulltex = TexMan.CheckForTexture("-", TexMan.Type_Any);
		TextureID doortex = TexMan.CheckForTexture("ODL/Wall0195", TexMan.Type_Any);
		for (int l = 0; l < found.Lines.Size(); l++)
		{
			Line ln = found.Lines[l];
			for (int s = 0; s < 2; s++)
			{
				if (ln.sidedef[s] && ln.sidedef[s].GetTexture(Side.mid) == doortex) { ln.sidedef[s].SetTexture(Side.mid, nulltex); }
			}
		}

		Sector sec = level.PointInSector(c);
		for (int k = 0; k < 2; k++)
		{
			Actor half = Actor.Spawn("ODLDoorHalf", (c, sec ? sec.CenterFloor() : 0));
			if (!half) { continue; }
			half.angle = angle;
			half.frame = k;
			d.halves[k] = half;
		}
		d.Tick();
	}

	override void Tick()
	{
		if (!po) { Destroy(); return; }
		// The polyobject slides 64 into the wall; each half goes half as far
		double open = (po.GetPos() - po.StartSpotPos).Length() / 2;
		for (int k = 0; k < 2; k++)
		{
			if (!halves[k]) { continue; }
			double side = k ? 1 : -1;
			Vector2 p = center + axis * side * (16 + open);
			halves[k].SetOrigin((p, halves[k].pos.z), true);
		}
	}
}

class ODLDoorHalf : Actor
{
	Default
	{
		+WALLSPRITE
		+NOGRAVITY
		+NOINTERACTION
		+NOBLOCKMAP
		Radius 16;
		Height 64;
	}

	States
	{
		Spawn:
			ODSP # -1;
			Stop;
	}
}
