// Orb's debug keys (ORB.EXE 0xfdde). In DOS they need the hidden "BUTCHER"
// parameter (decoded at 0x62e5) and Left Shift + Alt + Backspace, then Tab +
// a key. Here the TC's "Wolf3D-style cheats" option and its Shift + Alt +
// Backspace stand in for the parameter; Tab + key as in DOS:
//   C  20 crystals (the most)          I  health, every weapon, 200 magic
//   K  all keys                        N  no clipping
//   B  invincible 2100 tics, cured     V  invisible 2100 tics
//   F  position                       R  time and completion counts
//   A  analysis overlay               S  slow motion
//   L  trigger morphing walls         O  trigger reinforcements
//   Z  suppress monster spawns        W  warp (the TC's map list)
// G (god), E (end the level) and Q (quit) use the TC's keys.
// MLI only says "What? Did you think that would work?" in Orb.

class OrbCheats : StaticEventHandler
{
	ui bool tab, analysis, slow;
	ui double normalTimeScale;
	ui int activeEnemies, visibleEnemies;
	bool showAnalysis[MAXPLAYERS];
	bool noSpawning;

	static ui bool Key(InputEvent e)
	{
		let me = OrbCheats(StaticEventHandler.Find("OrbCheats"));
		if (!me) { return false; }
		let keys = KeyHandler(EventHandler.Find("KeyHandler"));
		if (keys && keys.cheatsenabled) { keys.gooberscount = 0; }
		if (e.KeyScan == InputEvent.Key_Tab)
		{
			me.tab = e.Type == InputEvent.Type_KeyDown;
			return false; // the TC tracks Tab too
		}
		if (e.Type != InputEvent.Type_KeyDown || !me.tab || !goobers || gamestate != GS_LEVEL) { return false; }
		if (!keys || !keys.cheatsenabled) { return false; }

		String text, net;
		switch (e.KeyChar)
		{
			case 97: // A
				me.analysis = !me.analysis;
				EventHandler.SendNetworkEvent("orb_analysis", me.analysis);
				ClassicMessageBox.PrintMessage(me.analysis ? "Analysis ON" : "Analysis OFF", align:2);
				return true;
			case 102: me.ShowPosition(); return true;                   // F
			case 108: OrbDebugTag.Open("Trigger wall ID(1-32000):", "orb_debug_morph"); return true;
			case 111: OrbDebugTag.Open("Reinforcement ID(1-32000):", "orb_debug_reinforce"); return true;
			case 114: EventHandler.SendNetworkEvent("orb_ratios"); return true;
			case 115: if (!netgame) { OrbSlowMotion.Open(me); } return true;
			case 122: // Z
				text = me.noSpawning ? "No spawning OFF" : "No spawning ON";
				net = "orb_nospawn";
				break;
			case 99: text = "Crystals!"; net = "orb_crystals"; break;  // C
			case 105: text = "Free items!"; net = "orb_items"; break;  // I
			case 107: text = "All keys!"; net = "orb_keys"; break;     // K
			case 110:                                                   // N
				text = players[consoleplayer].cheats & CF_NOCLIP ? "No clipping OFF" : "No clipping ON";
				net = "orb_noclip";
				break;
			case 98: text = "Invincible"; net = "orb_invincible"; break; // B
			case 118: text = "Invisible"; net = "orb_invisible"; break;  // V
			case 119: Menu.SetMenu("MapMenu"); return true;             // W
			default: return false;
		}
		ClassicMessageBox.PrintMessage(text, width:14, height:2, align:2);
		EventHandler.SendNetworkEvent(net);
		return true;
	}

	ui void ShowPosition()
	{
		let pl = players[consoleplayer].mo;
		let pm = OrbGame.CurrentMap();
		if (!pl || !pm) { return; }
		Vector2 grid = ParsedMap.CoordsToGrid(pl.pos.xy);
		int x = int((pl.pos.x + pm.width * 32) * 1024);
		int y = int((pm.height * 32 - pl.pos.y) * 1024);
		ClassicMessageBox.PrintMessage(String.Format("X:%d\nY:%d\nA:%d\nT:%d,%d", x, y, int(pl.angle), int(grid.x), int(grid.y)));
	}

	override void UiTick()
	{
		if (Menu.GetCurrentMenu() || gamestate != GS_LEVEL) { tab = false; }
		if (!OrbGame.Playing() || !goobers) { analysis = false; }
	}

	override void NewGame()
	{
		noSpawning = false;
		for (int i = 0; i < MAXPLAYERS; i++) { showAnalysis[i] = false; }
	}

	override void WorldTick()
	{
		if (!goobers || !OrbGame.Playing() || level.time % 8) { return; }
		for (int p = 0; p < MAXPLAYERS; p++)
		{
			if (showAnalysis[p] && players[p].mo) { SendEnemyCounts(p, "orb_analysis_counts"); }
		}
	}

	void SendEnemyCounts(int player, String message)
	{
		Actor pl = players[player].mo;
		int active, visible;
		ThinkerIterator it = ThinkerIterator.Create("ODLEnemy");
		ODLEnemy enemy;
		while (enemy = ODLEnemy(it.Next()))
		{
			if (enemy.health <= 0 || enemy.bDormant || enemy.hidden) { continue; }
			active++;
			if (pl.CheckSight(enemy)) { visible++; }
		}
		EventHandler.SendInterfaceEvent(player, message, active, visible);
	}

	override void RenderOverlay(RenderEvent e)
	{
		if (!analysis || gamestate != GS_LEVEL || !OrbGame.Playing()) { return; }
		// The DOS counters C and F refer to its span renderer. Show the port's
		// current fog density and area with the actor counts.
		let pl = players[consoleplayer].mo;
		if (!pl || !pl.CurSector) { return; }
		int area = OrbArea.At(OrbGame.CurrentMap(), pl.pos.xy);
		String report = String.Format("A: %d\nVis: %d\nFog: %d\nArea: %d",
			activeEnemies, visibleEnemies, pl.CurSector.ColorMap.FogDensity, area);
		screen.DrawText(SmallFont, Font.FindFontColor("TrueWhite"), 244, 125, report, DTA_320x200, true);
	}

	override void InterfaceProcess(ConsoleEvent e)
	{
		if (e.IsManual) { return; }
		if (e.Name == "orb_analysis_counts") { activeEnemies = e.args[0]; visibleEnemies = e.args[1]; }
		if (e.Name != "orb_ratio_counts") { return; }
		int elapsed = clamp(Thinker.Tics2Seconds(level.maptime), 0, 99 * 60);
		ClassicMessageBox.PrintMessage(String.Format("%02d:%02d\nK: %d/%d\nS: %d/%d\nT: %d/%d\nA: %d",
			elapsed / 60, elapsed % 60, level.killed_monsters, level.total_monsters, level.found_secrets,
			level.total_secrets, level.found_items, level.total_items, e.args[0]));
	}

	override void NetworkProcess(ConsoleEvent e)
	{
		if (e.Name.Left(4) != "orb_" || !goobers || !OrbGame.Playing()) { return; }
		PlayerInfo p = players[e.Player];
		Actor mo = p.mo;
		if (!mo) { return; }
		let status = ODLPlayerStatus.Get(mo);

		if (e.Name == "orb_crystals")
		{
			let c = mo.FindInventory("ODLSoul");
			mo.GiveInventory("ODLSoul", (c ? c.MaxAmount : 20) - (c ? c.Amount : 0));
		}
		else if (e.Name == "orb_items")
		{
			mo.A_SetHealth(mo.GetMaxHealth(true));
			static const Class<Weapon> weapons[] = { "ODLMace", "ODLBoomStaff", "ODLInflictor", "ODLDeathWand", "ODLUnsummoner" };
			for (int w = 0; w < weapons.Size(); w++) { mo.GiveInventory(weapons[w], 1); }
			let m = mo.FindInventory("ODLMana");
			if (!m) { mo.GiveInventory("ODLMana", 1); m = mo.FindInventory("ODLMana"); }
			if (m) { m.MaxAmount = max(m.MaxAmount, 200); m.Amount = 200; }
		}
		else if (e.Name == "orb_keys")
		{
			mo.GiveInventory("ODLKey1", 1);
			mo.GiveInventory("ODLKey2", 1);
		}
		else if (e.Name == "orb_noclip") { p.cheats ^= CF_NOCLIP; }
		else if (e.Name == "orb_invincible" && status)
		{
			status.invincible = 2100;
			status.poisoned = false;
		}
		else if (e.Name == "orb_invisible" && status) { status.invisible = 2100; }
		else if (e.Name == "orb_nospawn") { noSpawning = !noSpawning; }
		else if (e.Name == "orb_ratios") { SendEnemyCounts(e.Player, "orb_ratio_counts"); }
		else if (e.Name == "orb_analysis") { showAnalysis[e.Player] = !!e.args[0]; }
		else if (e.Name == "orb_debug_morph" || e.Name == "orb_debug_reinforce")
		{
			let lv = OrbLevel.Get();
			ParsedMap pm = OrbGame.CurrentMap();
			int tag = e.args[0];
			if (!lv || !pm || tag < 1 || tag > 32000) { return; }
			if (e.Name == "orb_debug_morph") { lv.StartMorph(pm, tag, true); }
			else { lv.Reinforce(pm, tag); }
		}
	}
}

class OrbSlowMotion : ClassicMessageBox
{
	OrbCheats cheats;

	static void Open(OrbCheats cheats)
	{
		let box = new("OrbSlowMotion");
		box.cheats = cheats;
		box.fnt = SmallFont;
		box.alignment = 2;
		box.Init(Menu.GetCurrentMenu(), cheats.slow ? "Slow motion OFF" : "Slow motion ON", 1);
		box.ActivateMenu();
	}

	override bool MenuEvent(int key, bool fromcontroller)
	{
		let scale = CVar.FindCVar("i_timescale");
		if (scale)
		{
			// The engine allows changes to i_timescale from menu input.
			if (cheats.slow) { scale.SetFloat(cheats.normalTimeScale); }
			else
			{
				cheats.normalTimeScale = scale.GetFloat();
				scale.SetFloat(max(0.05, cheats.normalTimeScale * 0.25));
			}
			cheats.slow = !cheats.slow;
		}
		Close();
		return true;
	}
}

class OrbDebugTag : ClassicMessageBox
{
	String eventName;
	TextEnterMenu input;
	bool finished;

	static void Open(String prompt, String eventName)
	{
		let box = new("OrbDebugTag");
		box.fnt = SmallFont;
		box.eventName = eventName;
		box.Init(Menu.GetCurrentMenu(), prompt, 0);
		box.ActivateMenu();
		box.input = TextEnterMenu.OpenTextEnter(box, SmallFont, "", 40);
		box.input.DontDim = true;
		box.input.ActivateMenu();
	}

	override void Drawer()
	{
		DrawMessage(message .. "\n" .. input.GetText() .. ((gametic % 30 < 15) ? "_" : ""));
	}

	override bool MenuEvent(int key, bool fromcontroller)
	{
		if (key != MKEY_Input && key != MKEY_Abort) { return false; }
		if (key == MKEY_Input)
		{
			String text = input.GetText();
			bool number = text.Length() > 0;
			for (int i = 0; i < text.Length(); i++)
			{
				int ch = text.ByteAt(i);
				number = number && ch >= 48 && ch <= 57;
			}
			if (number) { EventHandler.SendNetworkEvent(eventName, text.ToInt()); }
		}
		finished = true;
		return true;
	}

	override void Ticker()
	{
		if (finished && Menu.GetCurrentMenu() == self) { Close(); }
	}
}
