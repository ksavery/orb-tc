// Orb of Dilaaria (Adam Biser, 2006), played on the Wolf3D TC through its
// game-extension hooks. tools/stage.py splits the player's DATA.ORB into
// Wolf3D-style files with the .ODL extension.
class OrbGame
{
	const EXT = "ODL";
	const MAPBASE = 8000; // MAPINFO level numbers: MAPBASE + slot + 1
	const MAPS = 65;

	// Not "ext ~== EXT": that comparison with the string constant came out
	// true for any extension (the TC's shareware .sdm/.wl1 maps passed for Orb's)
	static clearscope bool IsGame(String ext) { return ext.MakeUpper() == "ODL"; }

	static clearscope int SlotOf(ParsedMap pm)
	{
		if (!pm || !IsGame(pm.extension)) { return -1; }
		return pm.mapnum - MAPBASE - 1;
	}

	static clearscope ParsedMap CurrentMap()
	{
		MapHandler handler = MapHandler.Get();
		if (!handler) { return null; }
		return handler.curmap ? handler.curmap : handler.queuedmap;
	}

	static clearscope bool Playing()
	{
		ParsedMap pm = CurrentMap();
		return pm && IsGame(pm.extension);
	}
}

// What GAMEMAPS.ODL can't hold: the full map name and plane 3 (floor texture
// in the low byte, ceiling in the high byte, per tile), from MAPEXTRA.ODL
class OrbMapData
{
	String fullname;
	Array<int> flats;
	Array<int> areas;
	Map<int, int> teleportDestinations;
	Map<int, int> pushwalls;

	// MAPEXTRA.ODL: "ODLX", word count, then per slot a 32-byte name and 64x64 words
	clearscope static OrbMapData Read(int slot)
	{
		int lump = Wads.CheckNumForFullName("MAPEXTRA.ODL");
		if (lump < 0 || slot < 0) { return null; }

		String data = Wads.ReadLump(lump);
		if (data.Left(4) != "ODLX" || slot >= data.ByteAt(4) + data.ByteAt(5) * 0x100) { return null; }

		OrbMapData d = new("OrbMapData");
		int at = 6 + slot * (32 + 8192);
		for (int c = 0; c < 32 && data.ByteAt(at + c); c++) { d.fullname.AppendCharacter(data.ByteAt(at + c)); }
		at += 32;
		for (int i = 0; i < 4096; i++) { d.flats.Push((data.ByteAt(at + i * 2) & 0xFF) + (data.ByteAt(at + i * 2 + 1) & 0xFF) * 0x100); }
		return d;
	}

	clearscope static OrbMapData Get(ParsedMap pm)
	{
		return pm ? OrbMapData(pm.extdata) : null;
	}
}

class OrbExtension : GameExtension
{
	// Games ------------------------------------------------------------------

	override bool Handles(String ext) { return OrbGame.IsGame(ext); }
	override void ListGames(in out Array<String> exts) { exts.Push(OrbGame.EXT); }
	override bool IsDefault() { return true; }
	override String DataSet(String ext) { return OrbGame.IsGame(ext) ? OrbGame.EXT : ""; }
	override String Title(String ext) { return OrbGame.IsGame(ext) ? "Orb of Dilaaria" : ""; }
	override String HighScorePrefix(String game) { return OrbGame.IsGame(game) ? "orb_highscore_" : ""; }
	override int GameType(String ext) { return 0; } // Wolf3D rules; the tables are Orb's own
	override int MapNumber(String ext, int slot) { return OrbGame.IsGame(ext) ? OrbGame.MAPBASE + slot + 1 : -1; }

	// Screens -----------------------------------------------------------------

	override bool SkipIntro(String game) { return true; }

	override String IntroGraphic(String game, String which)
	{
		switch (Name(which))
		{
			// Orb's sign-on screen, then its title (DOS v1.06 has no notice)
			case 'startup':
			case 'startup2': return "ODLSIGN";
			case 'title':
			case 'warning': return "ODLV0118";
			case 'credits': return "ODLV0119";
		}
		return "";
	}

	// The sign-on as ORB.EXE finishes it (Wolf3D's sign-on code, Orb's
	// layout): memory squares (6x5 at x 49/89/129, rows 163-8i, colours
	// 0x6c..0x63), device lights (12x2 at x 164: mouse y 82, joystick 105,
	// Sound Blaster 152), the bottom bar refilled in 0x2d with "Press a key"
	// in 0x0f and "v1.06" in 0x23
	override bool DrawIntroScreen(String game, String which, TextureID tex)
	{
		if (!tex.IsValid()) { return false; }
		screen.DrawTexture(tex, false, 0, 0, DTA_320x200, true);
		if (which != "startup2") { return true; }

		static const int memcolors[] = { 0x006400, 0x007000, 0x007C00, 0x008800, 0x009800, 0x00A400, 0x00B000, 0x00BC00, 0x00C800, 0x00D400 };
		static const int memrows[] = { 7, 10, 10 }; // main memory: 224K of 320K, as DOSBox shows; EMS and XMS full
		for (int c = 0; c < 3; c++)
		{
			for (int i = 0; i < memrows[c]; i++) { Box(49 + 40 * c, 163 - 8 * i, 6, 5, memcolors[i]); }
		}
		if (use_mouse) { Box(164, 82, 12, 2, 0xFCF400); }
		if (use_joystick) { Box(164, 105, 12, 2, 0xFCF400); }
		Box(164, 152, 12, 2, 0xFCF400);

		Box(0, 189, 320, 11, 0x580000);
		String press = "Press a key";
		screen.DrawText(SmallFont, Font.CR_UNTRANSLATED, 159 - SmallFont.StringWidth(press) / 2, 189, press, DTA_320x200, true, DTA_FillColor, 0x707070);
		screen.DrawText(SmallFont, Font.CR_UNTRANSLATED, 290, 189, "v1.06", DTA_320x200, true, DTA_FillColor, 0xD40000);
		return true;
	}

	// Prepare Thyself as DOS draws it (0xbfce): picture 186 at (48, 56) of the
	// 320x200 screen, the bar growing along its foot from x 53
	override bool DrawPsyched(String game, TextureID back, TextureID bar, int step, bool showbar)
	{
		if (!OrbGame.IsGame(game) || !back.IsValid()) { return false; }
		screen.DrawTexture(back, false, 48, 56, DTA_320x200, true, DTA_LeftOffset, 0, DTA_TopOffset, 0);
		if (showbar && bar.IsValid())
		{
			for (int i = 0; i < step; i += 4) { screen.DrawTexture(bar, false, 53 + i, 100, DTA_320x200, true, DTA_LeftOffset, 0, DTA_TopOffset, 0); }
		}
		return true;
	}

	// A filled box in the 320x200 picture's coordinates
	ui static void Box(double x, double y, double w, double h, Color c)
	{
		Vector2 pos, size;
		[pos, size] = Screen.VirtualToRealCoords((x, y), (w, h), (320, 200));
		screen.Dim(c, 1.0, int(pos.x), int(pos.y), int(ceil(size.x)), int(ceil(size.y)));
	}

	override TextureID MenuTexture(String game, String name, int usetype)
	{
		int pic;
		switch (Name(name))
		{
			case 'M_MENU': pic = 8; break;
			case 'M_OPTIONS': pic = 9; break;
			// The blue ball is Orb's cursor; the gems are its on/off lights
			case 'M_SEL1': pic = 10; break;
			case 'M_SEL2': pic = 11; break;
			case 'M_SELCT0': pic = 12; break;
			case 'M_SELCT1': pic = 13; break;
			case 'SNDMNU_TITLE': pic = 14; break;
			case 'M_CNTRLS':
			case 'M_GCNTRLS': pic = 17; break;
			case 'SKILL1': pic = 18; break;
			case 'SKILL2': pic = 19; break;
			case 'SKILL3': pic = 20; break;
			case 'SKILL4': pic = 21; break;
			case 'OPTMNU_CONTROLS': pic = 27; break;
			case 'M_CUSTOM': pic = 28; break;
			case 'M_LOADGM': pic = 29; break;
			case 'M_SAVEGM': pic = 30; break;
			case 'SCORES': pic = 121; break;
			// The TC marks Spear's secret-level scores ("21") with a spear; Orb's
			// own map numbers reach 21, so no icon here
			case 'SODICON': return TexMan.CheckForTexture("TNT1A0", TexMan.Type_Any);
			case 'W_PAUSE': pic = 185; break;
			case 'PSYCH': pic = 186; break;
		}
		if (pic) { return TexMan.CheckForTexture(String.Format("ODLV%04d", pic), TexMan.Type_Any); }
		return Super.MenuTexture(game, name, usetype);
	}

	override int IntermissionColor(String game) { return 0; }

	override bool ReadThis(String game) { return true; }

	// StartCPMusic (0xadd7): song 6 starts before the title (0x6144)
	// and again for the menu (0x62d7). The other screens start 13 at
	// level completion (0xb56c), 20 for scores (0xc401), and 21 at the win (0xb048).
	override String Music(String game, String song)
	{
		if (!OrbGame.IsGame(game) || song == "" || song.Left(6) ~== "ODLMUS") { return ""; }
		song = song.MakeUpper();
		int n = 6;
		if (song == "ENDLEVEL") { n = 13; }
		else if (song == "ROSTER") { n = 20; }
		else if (song == "URAHERO" || song == "XTHEEND") { n = 21; }
		return String.Format("ODLMUS%02i", n);
	}
	override int Episode(String game) { return OrbGame.IsGame(game) ? 9 : -1; }
	override Name FinaleMenu(String game) { return 'OrbFinale'; }
	override bool StockCheats(String game) { return !OrbGame.IsGame(game); }

	override bool InputProcess(String game, InputEvent e)
	{
		if (OrbCheats.Key(e)) { return true; }
		// F11: the map's name (0x1056c, "Map name:")
		if (e.Type == InputEvent.Type_KeyDown && e.KeyScan == InputEvent.Key_F11 && gamestate == GS_LEVEL)
		{
			ParsedMap pm = OrbGame.CurrentMap();
			OrbMapData data = OrbMapData.Get(pm);
			if (data) { ClassicMessageBox.PrintMessage("Map name:\n" .. data.fullname, align:2); }
			return true;
		}
		if (e.Type != InputEvent.Type_KeyDown || e.KeyScan != InputEvent.Key_F1) { return false; }
		Menu.SetMenu("OrbReadThis");
		return true;
	}

	// Map building -------------------------------------------------------------

	override void PrepareMap(ParsedMap pm)
	{
		OrbMapData data = OrbMapData.Read(OrbGame.SlotOf(pm));
		// Build all pushwalls with the TC's code 98. Keep the original codes
		// so the door-use hook can distinguish the two travel rules.
		for (int i = 0; i < pm.planes[1].Size(); i++)
		{
			int c = pm.planes[1][i];
			// Orb uses codes 1-8 for scenery. Use the aliases in TileCodes
			// before the TC scans this plane for player starts.
			if (c >= 1 && c <= 8) { pm.planes[1][i] = 0x1000 + c - 1; }
			else if (c == 99 || (c >= 2000 && c <= 2024) || (c >= 3000 && c <= 3024))
			{
				if (data) { data.pushwalls.Insert(i, c); }
				pm.planes[1][i] = 98;
			}
		}

		if (!data) { return; }

		pm.extdata = data;
		OrbArea.Build(pm, data);
		if (data.fullname.length()) { pm.mapname = data.fullname; }
	}

	// Orb draws walls from plane 0 whatever object shares the tile (wall
	// patches 1000-3024, animated wall markers 1200+...); only pushwalls move
	override bool WallActor(String ext, int code) { return OrbGame.IsGame(ext) && code != 98; }

	override bool AllowDoorUse(String game, Line ln, Actor activator)
	{
		pushwallLimit = 2;
		pushwallTic = level.time;
		ParsedMap pm = OrbGame.CurrentMap();
		OrbMapData data = OrbMapData.Get(pm);
		let po = PolyobjectHandle.FindPolyobj(ln.args[0]);
		if (!data || !po || !po.IsInitialized) { return true; }

		Vector2 tile = ParsedMap.CoordsToGrid(po.StartSpotPos);
		int code = data.pushwalls.GetIfExists(int(tile.y) * pm.width + int(tile.x));
		if (code != 99 && code < 3000) { return true; }

		Vector2 direction = Actor.AngleToVector(ln.args[2] * (360.0 / 256), 1);
		if (direction.x > 0.5) { pushwallLimit = pm.width - 1 - int(tile.x); }
		else if (direction.x < -0.5) { pushwallLimit = int(tile.x); }
		else if (direction.y > 0.5) { pushwallLimit = int(tile.y); }
		else { pushwallLimit = pm.height - 1 - int(tile.y); }
		return true;
	}

	int pushwallLimit, pushwallTic;

	override int PushwallMoves(String game, int setting)
	{
		// DoorHandler adds the effector during the same line activation.
		return level.time == pushwallTic ? pushwallLimit : 2;
	}

	override int DoorSound(String game, PolyobjectHandle po, bool pushwall)
	{
		if (pushwall && po)
		{
			OrbFlats.QueueTile(ParsedMap.CoordsToGrid(po.StartSpotPos));
			OrbLevel.TrackPushwall(po);
			if (orb_report)
			{
				let effector = DoorEffector(po.FindEffector("DoorEffector"));
				if (effector) { console.printf("orb pushwall: %d tiles", effector.distance / 64); }
			}
		}
		return -1;
	}

	// Solid ceiling and floor palette indices from the refresh (0x13d58).
	override int, int, String, String, bool LevelFlats(String game, ParsedMap map)
	{
		int ceiling = OrbHeader.Word(map, 3) & 0xFF;
		int floor = OrbHeader.Word(map, 4) & 0xFF;
		return ceiling ? ceiling : 0xDF, floor ? floor : 8, "", "", false;
	}

	// The play border: palette 5, dark grey (DrawPlayBorder 0xd77e)
	// Orb's menus (DOS v1.06): grey (palette 0x0f) behind them, windows
	// filled with 0x08 and edged 0x0c above and left, 0x18 below and right
	override int FadeColor(String game) { return OrbGame.IsGame(game) ? 0x707070 : -1; }

	override bool, Color, Color, Color WindowColors(String game)
	{
		if (!OrbGame.IsGame(game)) { return false, 0, 0, 0; }
		return true, 0x383838, 0x545454, 0xC0C0C0;
	}

	override bool DrawBackdrop(String game, int x, int y, int w, int h)
	{
		// Menus keep their own grey; the dark grey is the play border's
		Menu current = Menu.GetCurrentMenu();
		if (current is "ListMenu" || current is "OptionMenu") { return false; }
		if (!OrbGame.Playing()) { return false; }
		if (w > 0 && h > 0) { Screen.Dim(0x2C2C2C, 1.0, x, y, w, h); }
		if (current && current.GetClassName() == 'GetPsyched')
		{
			// ORB.EXE 0xbfce draws the scene and full map name above the plaque.
			// GetPsyched applies its fade after drawing this backdrop.
			ParsedMap pm = OrbGame.CurrentMap();
			int scene = OrbHeader.ActScene(pm);
			if (scene > 0)
			{
				String actScene = String.Format("Act %d, Scene %d", (scene - 1) / 5 + 1, (scene - 1) % 5 + 1);
				DrawLoadingLine(actScene, 2);
			}
			DrawLoadingLine(pm.mapname, 10);
		}
		return true;
	}

	ui static void DrawLoadingLine(String text, int y)
	{
		screen.DrawText(SmallFont, Font.CR_UNTRANSLATED, (320 - SmallFont.StringWidth(text)) / 2, y,
			text, DTA_320x200, true, DTA_FillColor, 0xFFFFFF);
	}

	// Status bar ---------------------------------------------------------------

	override bool DrawStatusBar(String game, ClassicStatusBar sb, int points, int lives)
	{
		ParsedMap pm = MapHandler.GetCurrentMap();
		if (!pm || !OrbGame.IsGame(pm.extension)) { return false; }
		OrbStatusBar.Draw(sb, pm, points, lives);
		return true;
	}

	// A fresh Orb game starts in The Dungeons unless a dev map was requested.
	override ParsedMap StartingMap(MapHandler handler)
	{
		if (!orb_startmap.length())
		{
			if (g_modgame.Length() && !OrbGame.IsGame(g_modgame)) { return null; }
			// Orb's own: the TC's shareware Wolf3D and Spear demo maps are
			// parsed too and their first maps share number 8001
			for (int m = 0; m < handler.parsedmaps.maps.Size(); m++)
			{
				ParsedMap pm = handler.parsedmaps.maps[m];
				if (OrbGame.IsGame(pm.extension) && pm.mapnum == OrbGame.MAPBASE + 1) { return pm; }
			}
			return null;
		}

		String target = orb_startmap;
		target.Substitute("_", " ");
		ParsedMap start;
		for (int m = 0; m < handler.parsedmaps.maps.Size(); m++)
		{
			ParsedMap pm = handler.parsedmaps.maps[m];
			if (OrbGame.IsGame(pm.extension) && pm.mapname ~== target) { start = pm; }
		}
		if (!start) { console.printf("orb_startmap: no map '%s'", orb_startmap); }

		CVar startmap = CVar.FindCVar("orb_startmap");
		if (startmap) { startmap.SetString(""); }
		return start;
	}
}
