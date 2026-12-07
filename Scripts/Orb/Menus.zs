// Keep the queued article available across the level/intermission transition.
class OrbPresentation : StaticEventHandler
{
	ui int exitArticle;
	ui int psychHold;
	ui Name lastmenu; // dev: orb_report logs menu changes
	int retryMap, retryScore, retryNextLife;

	// Orb's own default high score table (ORB.EXE 0x5466c: seven names,
	// 10000 points, level 1), in the TC's encoded form. Only empty slots are
	// filled, so earned scores stay.
	override void OnRegister()
	{
		static const String defaults[] = {
			"QmVibiFDanRmc319ISEhMn19MjExMTE=", "Q2Vtfn4iIiIzfn4zMjIyMg==",
			"VWxxanBkcX9/IyMjNH9/NDMzMzM=", "UWVubW8kUXNyb2lpgIAkJCQ1gIA1NDQ0NA==",
			"RnduanF6eIGBJSUlNoGBNjU1NTU=", "R1hrf2tWgoImJiY3goI3NjY2Ng==",
			"U3CBaCdeaHNzbICDgycnJziDgzg3Nzc3" };
		for (int s = 0; s < 7; s++)
		{
			CVar cv = CVar.FindCVar(String.Format("orb_highscore_%d", s + 1));
			if (cv && !cv.GetString().Length()) { cv.SetString(defaults[s]); }
		}
	}

	// Orb has one quit prompt (ORB.EXE 0x37d60) in place of Wolf's random
	// ones: swap it into the TC's quit box before it draws
	override void UiTick()
	{
		// Orb is the only game here: the TC's DOS start-up, its WW2 notice
		// and the game picker give way to Orb's title (first time) or main
		// menu, with Orb picked as the picker would pick it
		Menu current = Menu.GetCurrentMenu();
		Name now = current ? current.GetClassName() : 'None';
		if (orb_report && now != lastmenu) { console.printf("orb menu: %s", now); lastmenu = now; }
		if (current is "Startup" || current is "Notice" || current is "GameMenu")
		{
			bool fresh = g_sod < 0 || !OrbGame.IsGame(g_modgame);
			if (fresh)
			{
				CVar.FindCVar("g_modgame").SetString(OrbGame.EXT);
				CVar.FindCVar("g_sod").SetInt(0);
				CVar.FindCVar("g_initial").SetBool(false);
			}
			current.Close();
			Menu.SetMenu(fresh ? "IntroSlideShow" : "MainMenu", -1);
			current = Menu.GetCurrentMenu();
			if (current) { current.mParentMenu = null; }
			return;
		}

		if (current && current.GetClassName() == 'GetPsyched' && OrbGame.Playing())
		{
			let gp = GetPsyched(current);
			if (gp && gp.curstate == 1) { psychHold = 70; }
			else if (gp && gp.curstate == 2 && psychHold > 0)
			{
				psychHold--;
				gp.ticcount = 1;
			}
			return;
		}

		let box = ClassicMessageBox(Menu.GetCurrentMenu());
		if (!box || !OrbGame.IsGame(GameExtension.CurrentGame())) { return; }
		for (int m = 1; m <= 18; m++)
		{
			if (box.message ~== StringTable.Localize("QUITMSG" .. m, false))
			{
				box.message = "Are you sure you\nwant to quit?";
				return;
			}
		}
	}

	override void InterfaceProcess(ConsoleEvent e)
	{
		if (e.IsManual) { return; }
		if (e.Name == "orb_gameover")
		{
			OrbHighScores.OpenResult(e.args[0], OrbGame.CurrentMap());
		}
		if (e.Name == "orb_exit_article")
		{
			exitArticle = e.args[0];
			if (developer) { console.printf("orb article: queued %d", exitArticle); }
		}
		if (e.Name == "orb_readbook")
		{
			String key = String.Format("ORB_BOOK_%d", e.args[0]);
			String text = StringTable.Localize("$" .. key);
			if (text != key && text.length()) { ClassicMessageBox.PrintMessage(text, "BG_", 0xFCD4BC); }
		}
	}

	ui bool OpenExitArticle()
	{
		if (!exitArticle) { return false; }
		Menu.SetMenu(exitArticle == 200 ? 'OrbFinale' : 'OrbBestiary', -1);
		exitArticle = 0;
		return true;
	}
}

class OrbStats : ClassicStats
{
	bool victory, ending, resumeAfterArticle;
	int scene;
	int victoryTime, averageKills, averageSecrets, averageTreasure;
	TextureID emblem;
	Font orbFont;

	override void Start(wbstartstruct stats)
	{
		Super.Start(stats);
		scene = -1;
		if (!OrbGame.Playing()) { return; }

		ParsedMap map = OrbGame.CurrentMap();
		scene = OrbHeader.ActScene(map);
		orbFont = Font.GetFont("ODLIntermission");
		let presentation = OrbPresentation(StaticEventHandler.Find("OrbPresentation"));
		victory = presentation && presentation.exitArticle == 200;
		if (victory)
		{
			style = finale;
			emblem = TexMan.CheckForTexture("ODLV0116", TexMan.Type_Any);
			CalcVictoryStats(map);
			fadealpha = 0;
			GameHandler.ChangeMusic("URAHERO");
			return;
		}

		int picture = scene == 0 ? 75 : scene % 5 == 0 ? 74 : 68 + scene / 5;
		emblem = TexMan.CheckForTexture(String.Format("ODLV%04d", picture), TexMan.Type_Any);

		if (style != finale)
		{
			// The TC's secret map number belongs to Wolf3D. Orb uses scene 0
			// and the last scene of each act for the fixed completion bonus.
			style = scene % 5 == 0 ? secret : normal;
			initStats();
		}
	}

	// DOS Victory (0xb03e) averages the displayed percentages from completed
	// scenes that had a normal stats screen. Bosses and secret areas don't count.
	void CalcVictoryStats(ParsedMap map)
	{
		let stats = MapStatsHandler(StaticEventHandler.Find("MapStatsHandler"));
		let maps = MapHandler.Get();
		int completed;
		if (stats)
		{
			foreach (data : stats.Levels)
			{
				if (data.levelnum == map.mapnum) { continue; }
				ParsedMap previous = maps.parsedmaps.GetMapDataByNumber(data.levelnum, map.datafile.path);
				if (OrbHeader.ActScene(previous) % 5 == 0) { continue; }

				completed++;
				victoryTime += min(Thinker.Tics2Seconds(data.leveltime), 99 * 60);
				averageKills += data.totalkills ? 100 * data.killcount / data.totalkills : 100;
				averageSecrets += data.totalsecrets ? 100 * data.secretcount / data.totalsecrets : 100;
				averageTreasure += data.totalitems ? 100 * data.itemcount / data.totalitems : 100;
			}
		}
		if (completed)
		{
			averageKills /= completed;
			averageSecrets /= completed;
			averageTreasure /= completed;
		}
		if (!completed || victoryTime >= 1000 * 60) { victoryTime = -1; }
	}

	override void DrawStats()
	{
		if (scene < 0)
		{
			Super.DrawStats();
			return;
		}

		let bar = ClassicStatusBar(StatusBar);
		if (bar) { bar.DrawClassicBar(false, points, lives); }
		if (victory)
		{
			DrawImage(8, 4, emblem);
			WriteOrb(18, 2, "YOU WIN!");
			WriteOrb(14, 6, "TOTAL TIME");
			String time = victoryTime < 0 ? "999:99" : String.Format("%02d:%02d", victoryTime / 60, victoryTime % 60);
			WriteOrb(time.Length() == 6 ? 18 : 20, 8, time);
			WriteOrb(12, 12, "AVERAGES");
			WriteOrb(14, 14, "KILL");
			WriteOrb(10, 16, "SECRET");
			WriteOrb(6, 18, "TREASURE");
			WriteOrbRatio(14, averageKills, 100, 30);
			WriteOrbRatio(16, averageSecrets, 100, 30);
			WriteOrbRatio(18, averageTreasure, 100, 30);
			return;
		}
		DrawImage(16, 16, emblem);

		if (scene % 5 == 0)
		{
			static const String defeated[] = {
				"SECRET AREA\n  COMPLETED!", "ZAEHYLOS\nDEFEATED!", "MALLUS\nDEFEATED!",
				"DREKO\nDEFEATED!", "YSERBNIRA\nDEFEATED!", "SOMONDRE\nDEFEATED!",
				"COMPLETED"
			};
			WriteOrb(scene == 0 ? 13 : 14, 4, defeated[min(scene / 5, 6)]);
			WriteOrb(10, 16, "15000 BONUS!");
			return;
		}

		WriteOrb(14, 2, "ACT");
		WriteOrb(22, 2, String.Format("%d", (scene - 1) / 5 + 1));
		WriteOrb(26, 2, "SCENE");
		WriteOrb(38, 2, String.Format("%d", (scene - 1) % 5 + 1));
		WriteOrb(14, 4, "COMPLETED");

		WriteOrb(14, 7, "BONUS");
		WriteOrb(36, 7, String.Format("%d", cnt_bonus[me]), right);
		WriteOrb(16, 10, "TIME");
		WriteOrbTime(10, Thinker.Tics2Seconds(Plrs[me].stime));
		WriteOrb(18, 12, "PAR");
		WriteOrbTime(12, info.partime);

		WriteOrb(9, 14, "KILL RATIO");
		WriteOrbRatio(14, cnt_kills[me], wbs.maxkills);
		WriteOrb(5, 16, "SECRET RATIO");
		WriteOrbRatio(16, cnt_secret[me], wbs.maxsecret);
		WriteOrb(1, 18, "TREASURE RATIO");
		WriteOrbRatio(18, cnt_items[me], wbs.maxitems);

		if (multiplayer) { DrawScoreboard(21, 17); }
	}

	void WriteOrb(int x, int y, String text, int align = left)
	{
		DrawText(x * 8, y * 8, text, orbFont, align:align);
	}

	void WriteOrbTime(int y, int seconds)
	{
		seconds = clamp(seconds, 0, 99 * 60);
		WriteOrb(26, y, String.Format("%02d:%02d", seconds / 60, seconds % 60));
	}

	void WriteOrbRatio(int y, int count, int total, int x = 37)
	{
		WriteOrb(x, y, String.Format("%d", total > 0 ? 100 * count / total : 100), right); // nothing of the kind: all found
		WriteOrb(x, y, "%");
	}

	override void updateStats()
	{
		if (resumeAfterArticle)
		{
			resumeAfterArticle = false;
			acceleratestage = 1;
		}
		else if (sp_state == 10 || sp_state == 11)
		{
			// Boss and secret completion screens start at sp_state 10, bypassing
			// ClassicStats's sp_state < 10 acceleratestage reset. Clear any
			// lingering fire/use input so the screen waits for an explicit press.
			acceleratestage = 0;
		}
		else if (sp_state == 12 && acceleratestage)
		{
			let presentation = OrbPresentation(StaticEventHandler.Find("OrbPresentation"));
			if (presentation && presentation.exitArticle >= 203 && presentation.OpenExitArticle())
			{
				acceleratestage = 0;
				resumeAfterArticle = true;
				return;
			}
		}
		Super.updateStats();
	}

	override void Ticker()
	{
		if (ending || Menu.GetCurrentMenu() is "OrbBestiary") { return; }
		if (victory)
		{
			if (acceleratestage)
			{
				let presentation = OrbPresentation(StaticEventHandler.Find("OrbPresentation"));
				ending = presentation.OpenExitArticle();
			}
			return;
		}
		if (orb_report > 1 && OrbGame.Playing()) { nextStage(); }
		Super.Ticker();
	}
}

class OrbArticle : OldHelpMenu
{
	TextureID pageEdges[4];

	void OpenArticle(Menu parent, String path)
	{
		InitCommon(parent);
		allowexit = true;
		ReadLump(path).Split(pages, "^P");
		for (int i = 0; i < 4; i++)
		{
			pageEdges[i] = TexMan.CheckForTexture(String.Format("ODLV%04d", 4 + i), TexMan.Type_Any);
		}
	}

	void DrawIllustration(String arguments)
	{
		Array<String> fields;
		arguments.Split(fields, ",");
		if (fields.Size() != 3) { return; }

		int y = fields[0].ToInt(), x = fields[1].ToInt();
		TextureID picture = TexMan.CheckForTexture(String.Format("ODLV%04d", fields[2].ToInt()), TexMan.Type_Any);
		if (!picture.IsValid()) { return; }
		screen.DrawTexture(picture, false, x & ~7, y, DTA_320x200, true);

		Vector2 size = TexMan.GetScaledSize(picture);
		int top = max(0, (y - 16) / fontheight);
		int bottom = min(int(margins.Size()) - 1, (y + int(size.y) - 16) / fontheight);
		for (int row = top; row <= bottom; row++)
		{
			if (x + size.x / 2 > 160) { margins[row][1] = min(margins[row][1], x - 8); }
			else { margins[row][0] = max(margins[row][0], x + int(size.x) + 8); }
		}
	}

	// Orb's PageLayout (0x67ff) has 15 rows. A word can skip several rows
	// before it fits below a full-width picture.
	void DrawArticle(String input)
	{
		Array<String> lines;
		input.Split(lines, "\n");
		for (int row = 0; row < margins.Size(); row++)
		{
			margins[row][0] = 16;
			margins[row][1] = 304;
		}
		// Reserve the pictures' rows before laying out any text.
		for (int i = 1; i < lines.Size(); i++)
		{
			if (lines[i].Left(2).MakeUpper() == "^G") { DrawIllustration(lines[i].Mid(2)); }
		}

		int row = 0, colorRange = Font.FindFontColor("Palette00");
		Font body = SmallFont, runes = Font.GetFont("ODLRunes");
		for (int i = 1; i < lines.Size() && row < margins.Size(); i++)
		{
			String line = lines[i], command = line.Left(2).MakeUpper();
			if (command == "^G" || command == "^;" || line.Left(1) == ";") { continue; }

			int x = margins[row][0];
			int at = 0, end = int(line.Length());
			while (at < end)
			{
				int ch = line.ByteAt(at);
				if (ch == 94 && at + 1 < end) // ^
				{
					command = line.Mid(at, 2).MakeUpper();
					at += 2;
					if (command == "^C" && at + 2 <= end)
					{
						colorRange = Font.FindFontColor("Palette" .. line.Mid(at, 2));
						at += 2;
					}
					else if (command == "^F" && at < end && line.ByteAt(at) == 91) // [
					{
						int close = line.IndexOf("]", at + 1);
						if (close < 0) { break; }
						body = Font.GetFont(line.Mid(at + 1, close - at - 1));
						if (!body) { body = SmallFont; }
						at = close + 1;
					}
				}
				else if (ch <= 32)
				{
					if (ch == 9) { x = (x + 8) & 0xf8; }
					at++;
				}
				else
				{
					int start = at++;
					while (at < end && line.ByteAt(at) > 32) { at++; }
					String word = line.Mid(start, at - start);
					int width = body.StringWidth(word);
					x = max(x, margins[row][0]);
					while (x + width > margins[row][1])
					{
						if (++row >= margins.Size()) { return; }
						x = margins[row][0];
					}
					int y = 16 + row * fontheight;
					if (body == runes) { screen.DrawText(body, Font.CR_UNTRANSLATED, x, y, word, DTA_320x200, true, DTA_FillColor, 0); }
					else { screen.DrawText(body, colorRange, x, y, word, DTA_320x200, true); }
					x += width;
					// DOS adds seven pixels for each space after a word.
					while (at < end && line.ByteAt(at) == 32) { x += 7; at++; }
				}
			}
			row++;
		}
	}

	override void Drawer()
	{
		screen.Dim(0, 1, 0, 0, screen.GetWidth(), screen.GetHeight());
		screen.Dim(0xFCD4BC, 1, int(dimcoords.x), int(dimcoords.y), int(dimsize.x), int(dimsize.y));
		if (mScreen < pages.Size()) { DrawArticle(pages[mScreen]); }

		static const int edgeX[] = { 0, 0, 312, 8 };
		static const int edgeY[] = { 0, 8, 8, 176 };
		for (int i = 0; i < 4; i++)
		{
			if (pageEdges[i]) { screen.DrawTexture(pageEdges[i], false, edgeX[i], edgeY[i], DTA_320x200, true); }
		}
		// Article page counter (0x6935): x 235, y 183, palette entry 0x2c.
		String count = String.Format("pg %d of %d", mScreen, int(pages.Size()) - 1);
		screen.DrawText(SmallFont, Font.CR_UNTRANSLATED, 235, 183, count, DTA_320x200, true, DTA_FillColor, 0x640000);
		Menu.Drawer();
	}
}

class OrbReadThis : OrbArticle
{
	override void Init(Menu parent)
	{
		OpenArticle(parent, "Data/ODL/Help.txt");
	}
}

class OrbBestiary : OrbArticle
{
	override void Init(Menu parent)
	{
		let presentation = OrbPresentation(StaticEventHandler.Find("OrbPresentation"));
		int chunk = presentation ? presentation.exitArticle : 0;
		OpenArticle(parent, String.Format("Data/ODL/Bestiary/%d.txt", chunk));
	}

	override bool MenuEvent(int mkey, bool fromcontroller)
	{
		if ((mkey == MKEY_Enter || mkey == MKEY_Right) && mScreen >= pages.Size() - 1) { mkey = MKEY_Back; }
		return Super.MenuEvent(mkey, fromcontroller);
	}
}

class OrbFinale : OrbArticle
{
	override void Init(Menu parent)
	{
		OpenArticle(parent, "Data/ODL/End.txt");
		LifeHandler.FinishGame();
	}

	override bool MenuEvent(int mkey, bool fromcontroller)
	{
		if (mkey == MKEY_Back)
		{
			let player = players[consoleplayer].mo;
			OrbHighScores.OpenResult(player ? player.CountInv("Score") : 0, OrbGame.CurrentMap());
			return true;
		}
		return Super.MenuEvent(mkey, fromcontroller);
	}
}

class OrbHighScores : HighScores
{
	bool showTitle;

	override void Init(Menu parent)
	{
		GenericMenu.Init(parent);
		fadetarget = gametic + 15;
		inputindex = -1;
		[dimcoords, dimsize] = screen.VirtualToRealCoords((0, 0), (320, 200), (320, 200));
		title = TexMan.CheckForTexture("ODLV0121");
		nametitle = TexMan.CheckForTexture("ODLV0032");
		leveltitle = TexMan.CheckForTexture("ODLV0031");
		scoretitle = TexMan.CheckForTexture("ODLV0033");
		scoreprefix = GameExtension.GetHighScorePrefix();
		for (int i = 1; i <= 7; i++)
		{
			CVar cv = CVar.FindCVar(scoreprefix .. i);
			ScoreEntry row = New("ScoreEntry");
			String encoded = cv ? cv.GetString() : "";
			if (encoded.Length())
			{
				String entry = Decode(encoded, i);
				int scoreAt = entry.RightIndexOf("||");
				int sceneAt = scoreAt >= 0 ? entry.Left(scoreAt).RightIndexOf("||") : -1;
				if (sceneAt >= 0)
				{
					row.n = entry.Left(sceneAt);
					row.l = entry.Mid(sceneAt + 2, scoreAt - sceneAt - 2);
					row.s = entry.Mid(scoreAt + 2);
				}
			}
			scores.Push(row);
		}
		GameHandler.ChangeMusic("ROSTER");
	}

	static void OpenResult(int points, ParsedMap map)
	{
		// A direct map start bypasses the picker. Keep New Game in Orb
		// after the score table has returned to the title.
		if (OrbGame.SlotOf(map) >= 0 && !OrbGame.IsGame(g_modgame))
		{
			CVar.FindCVar("g_modgame").SetString(OrbGame.EXT);
		}
		Menu.SetMenu("OrbHighScores", -1);
		let table = OrbHighScores(Menu.GetCurrentMenu());
		if (!table) { return; }
		table.finale = true;
		table.mParentMenu = null;
		int scene = OrbHeader.ActScene(map);
		if (!scene) { scene = OrbGame.SlotOf(map) + 1; }
		table.AddResult(points, scene);
	}

	void AddResult(int points, int scene)
	{
		// CheckHighScore (0xc353) breaks a score tie by the scene reached.
		for (int i = 0; i < scores.Size(); i++)
		{
			int oldScore = scores[i].s.ToInt();
			if (points < oldScore || (points == oldScore && scene <= scores[i].l.ToInt())) { continue; }
			ScoreEntry row = New("ScoreEntry");
			row.l = String.Format("%d", scene);
			row.s = String.Format("%d", points);
			scores.Insert(i, row);
			scores.Pop();
			inputindex = i;
			return;
		}
		exittimeout = fadetarget + 500 * GameTicRate / 70;
	}

	override void Drawer()
	{
		screen.Dim(0, 1, 0, 0, screen.GetWidth(), screen.GetHeight());
		screen.Dim(0x707070, 1, int(dimcoords.x), int(dimcoords.y), int(dimsize.x), int(dimsize.y));
		Vector2 pos, size;
		[pos, size] = screen.VirtualToRealCoords((0, 10), (320, 24), (320, 200));
		screen.Dim(0, 1, int(pos.x), int(pos.y), int(size.x), int(size.y));
		ScorePicture(title, 48, 0);
		ScorePicture(nametitle, 32, 68);
		ScorePicture(leveltitle, 160, 68);
		ScorePicture(scoretitle, 240, 68);

		for (int i = 0; i < scores.Size(); i++)
		{
			int y = 76 + 16 * i;
			let row = scores[i];
			int scene = max(1, row.l.ToInt()) - 1;
			String entryName = row.n;
			if (i == inputindex && mInput)
			{
				entryName = mInput.GetText() .. (gametic % 30 < 15 ? "│" : "");
			}
			ScoreText(32, y, entryName);
			ScoreText(176, y, String.Format("%d", scene / 5 + 1), true);
			ScoreText(200, y, String.Format("%d", scene % 5 + 1), true);
			ScoreText(280, y, row.s, true);
		}
		screen.Dim(0, clamp(double(fadetarget - gametic) / 15, 0., 1.), 0, 0, screen.GetWidth(), screen.GetHeight());
	}

	void ScorePicture(TextureID pic, int x, int y)
	{
		screen.DrawTexture(pic, false, x, y, DTA_320x200, true, DTA_LeftOffset, 0, DTA_TopOffset, 0);
	}

	void ScoreText(int x, int y, String text, bool alignRight = false)
	{
		if (alignRight) { x -= SmallFont.StringWidth(text); }
		screen.DrawText(SmallFont, Font.CR_UNTRANSLATED, x, y, text, DTA_320x200, true, DTA_FillColor, 0xFCFCFC);
	}

	override void Ticker()
	{
		if (showTitle || (exittimeout && gametic >= exittimeout))
		{
			Menu.SetMenu("IntroSlideShowLoop", -1);
		}
		else if (inputindex >= 0 && !mInput && gametic >= fadetarget)
		{
			mInput = TextEnterMenu.OpenTextEnter(self, SmallFont, "", 100);
			mInput.ActivateMenu();
		}
	}

	override bool MenuEvent(int mkey, bool fromcontroller)
	{
		if (mInput && (mkey == MKEY_Input || mkey == MKEY_Abort))
		{
			if (mkey == MKEY_Input) { scores[inputindex].n = mInput.GetText(); }
			WriteScores();
			mInput = null;
			inputindex = -1;
			showTitle = true;
			return true;
		}
		if (!mkey || inputindex >= 0 || gametic < fadetarget) { return false; }
		if (finale) { showTitle = true; }
		else
		{
			GameHandler.ChangeMusic("WONDERIN");
			Close();
		}
		return true;
	}

	override bool OnUIEvent(UIEvent e)
	{
		if (e.Type == UIEvent.Type_KeyDown && MenuEvent(MKEY_Enter, false)) { return true; }
		return Super.OnUIEvent(e);
	}
}

class ListMenuItemOrbScores : ListMenuItemWolfTextItem
{
	override bool Activate()
	{
		if (!OrbGame.IsGame(GameExtension.CurrentGame())) { return Super.Activate(); }
		Menu.SetMenu("OrbHighScores");
		return true;
	}
}

class ListMenuItemOrbManual : ListMenuItemWolfTextItem
{
	override bool Activate()
	{
		GameExtension ex;
		String game;
		[ex, game] = GameExtension.Current();
		if (ex is "OrbExtension")
		{
			Menu.SetMenu("OrbReadThis");
			return true;
		}
		return Super.Activate();
	}
}

// Orb's Options entry: in the shared main menu for Orb only, the items
// below closing up for the other games
class ListMenuItemOrbOptionsItem : ListMenuItemWolfTextItem
{
	override void OnMenuCreated()
	{
		mEnabled = OrbGame.IsGame(GameExtension.CurrentGame());
		AllocateSpace();
	}
}

class ListMenuItemOrbSoundLink : ListMenuItemTextItem
{
	override bool Activate()
	{
		if (!OrbGame.IsGame(GameExtension.CurrentGame())) { return Super.Activate(); }
		Menu.SetMenu("OrbSoundOptions");
		return true;
	}
}

class OptionMenuItemOrbSoundHeading : OptionMenuItemStaticText
{
	String picture;

	OptionMenuItemOrbSoundHeading Init(String graphic)
	{
		Super.Init(" ", 0);
		picture = graphic;
		return self;
	}
}

class OrbSoundOptions : ExtendedOptionMenu
{
	// ExtendedOptionMenu.Drawer draws through a new "ExtendedOptionMenu";
	// draw through this class so the overrides below run
	override void Drawer()
	{
		if (g_defaultmenus)
		{
			OptionMenu.Drawer();
			return;
		}
		if (!source) { source = self; }
		GenericOptionMenu.Draw(source, "OrbSoundOptions");
		Menu.Drawer();
	}

	// Orb's section headings are pictures (VGAGRAPH 14-16), centred like
	// the TC's framed headings
	override ItemInfo DrawStaticText(OptionMenuItemStaticText item, int x, int y, Font fnt, double scale)
	{
		let heading = OptionMenuItemOrbSoundHeading(item);
		if (!heading) { return Super.DrawStaticText(item, x, y, fnt, scale); }

		ItemInfo row = MenuHandler.FindItem(item);
		TextureID tex = TexMan.CheckForTexture(heading.picture, TexMan.Type_Any);
		Vector2 size = TexMan.GetScaledSize(tex);
		row.width = int(size.x * CleanXfac_1 * scale);
		row.height = int((size.y + 12) * CleanYfac_1 * scale);
		row.x = Screen.GetWidth() / 2 - row.width / 2;
		row.y = y;
		row.valueleft = row.valueright = x + row.width;

		if (tex.IsValid() && y >= 0)
		{
			screen.DrawTexture(tex, false, row.x, y + int(4 * CleanYfac_1 * scale), DTA_CleanNoMove_1, true, DTA_DestWidth, row.width, DTA_DestHeight, int(size.y * CleanYfac_1 * scale));
		}
		return row;
	}
}

class OrbSkillMenu : SkillMenu
{
	Array<ListMenuItemTextItem> relabeled;
	Array<String> originalText;

	override void Init(Menu parent, ListMenuDescriptor desc)
	{
		if (OrbGame.IsGame(GameExtension.CurrentGame()))
		{
			for (int i = 0; i < desc.mItems.Size(); i++)
			{
				let item = ListMenuItemTextItem(desc.mItems[i]);
				if (!item || item.mParam < 0 || item.mParam >= 4) { continue; }
				String key = String.Format("ORB_SKILL_%d", item.mParam);
				String label = StringTable.Localize("$" .. key);
				if (label == key) { continue; }
				relabeled.Push(item);
				originalText.Push(item.mText);
				item.mText = label;
			}
		}
		Super.Init(parent, desc);
	}

	override void OnDestroy()
	{
		for (int i = 0; i < relabeled.Size(); i++) { relabeled[i].mText = originalText[i]; }
		Super.OnDestroy();
	}
}

// The church picture (VGAGRAPH 120) behind the main menu.
class ListMenuItemOrbBackdrop : ListMenuItem
{
	TextureID back, title;
	double titlex, titley;

	void Init(ListMenuDescriptor desc, String backname, String titlename, double x, double y)
	{
		Super.Init();
		back = TexMan.CheckForTexture(backname, TexMan.Type_Any);
		title = GameExtension.GetMenuTexture(titlename, TexMan.Type_Any);
		titlex = x;
		titley = y;
	}

	override bool Selectable() { return false; }

	override void Draw(bool selected, ListMenuDescriptor desc)
	{
		double x0 = Screen.GetWidth() / 2 - 160 * CleanXfac;
		double y0 = Screen.GetHeight() / 2 - 100 * CleanYfac;
		screen.Dim(0x383838, 1.0, 0, 0, Screen.GetWidth(), Screen.GetHeight());
		// Scale the church as a 320x200 screen and align the title with the items.
		if (back.IsValid()) { screen.DrawTexture(back, false, 0, 0, DTA_320x200, true, DTA_LeftOffset, 0, DTA_TopOffset, 0); }
		if (title.IsValid()) { screen.DrawTexture(title, false, x0 + titlex * CleanXfac, y0 + titley * CleanYfac, DTA_CleanNoMove, true, DTA_LeftOffset, 0, DTA_TopOffset, 0); }
	}
}
