// Orb of Dilaaria's status bar (VGAGRAPH 117, drawn with ORB.EXE's own
// positions: StatusDrawPic 0x174ae and LatchNumber 0x17896 calls, x in 8-pixel
// columns, y from the bar's top). Pictures are tools/assets.py's ODLV<chunk>.
class OrbStatusBar ui
{
	const BAR = 117;
	const BLANKDIGIT = 147; // LatchNumber pads with it; '0'-'9' are 148-157
	const BLANKICON = 137;
	const FACES = 158;      // three per health step of 16 (0x17505)
	const DEADFACE = 179;
	const BREWFACE = 180;
	const WEAPONPIC = 122;  // + weapon, at column 33
	const TOP = 160;

	static void Pic(ClassicStatusBar sb, int pic, int col, int y)
	{
		sb.DrawImage(String.Format("ODLV%04d", pic), (col * 8, TOP + y), StatusBarCore.DI_SCREEN_CENTER_BOTTOM | StatusBarCore.DI_ITEM_LEFT_TOP);
	}

	static void Number(ClassicStatusBar sb, int col, int y, uint width, int value)
	{
		String s = String.Format("%d", max(0, value));
		while (s.length() > width) { s = s.Mid(1); }
		int c = col;
		for (uint k = s.length(); k < width; k++) { Pic(sb, BLANKDIGIT, c++, y); }
		for (uint k = 0; k < s.length(); k++) { Pic(sb, 148 + s.ByteAt(k) - 0x30, c++, y); }
	}

	static void Draw(ClassicStatusBar sb, ParsedMap pm, int points, int lives)
	{
		PlayerInfo player = sb.CPlayer;
		if (!player || !player.mo) { return; }
		Actor mo = player.mo;
		if (points < 0) { points = sb.GetAmount("Score"); }
		if (lives < 0)
		{
			lives = LifeHandler.GetLives(mo);
			// DOS subtracts the life after the death dissolve.
			if (!multiplayer && mo.health <= 0) { lives++; }
		}

		sb.DrawImage(String.Format("ODLV%04d", BAR), (160, 200), StatusBarCore.DI_SCREEN_CENTER_BOTTOM | StatusBarCore.DI_ITEM_CENTER_BOTTOM);

		// Act and scene (0x17a6d); a scene number of 0 (the alternate maps
		// past slot 30 with no header word 0) shows 0 and 0, as in DOS
		int act = OrbHeader.ActScene(pm);
		Number(sb, 3, 4, 1, act > 0 ? (act - 1) / 5 + 1 : 0);
		Number(sb, 3, 20, 1, act > 0 ? (act - 1) % 5 + 1 : 0);

		// Face: changes every so often, one row per 16 health lost
		int facecount = (level.maptime / 70) % 3;
		let status = ODLPlayerStatus(mo.FindInventory("ODLPlayerStatus"));
		int face;
		if (mo.health <= 0)
		{
			// StatusDrawFace (0x17557): drowning, slime, lava, poison.
			static const int hazardFaces[] = { DEADFACE, 182, 183, 184, 183 };
			let guard = ODLPlayer(mo);
			face = hazardFaces[guard ? guard.fatalHazard : 0];
		}
		else if (status && status.invincible) { face = BREWFACE; }
		else { face = FACES + 3 * clamp((100 - mo.health) / 16, 0, 6) + facecount; }
		Pic(sb, face, 5, 4);

		Number(sb, 11, 4, 3, mo.health);          // health / maximum (0x1791e)
		Number(sb, 15, 4, 3, mo.GetMaxHealth(true));
		let mana = mo.FindInventory("ODLMana");
		Number(sb, 11, 20, 3, mana ? mana.Amount : 0); // magic / maximum (0x17e27)
		Number(sb, 15, 20, 3, mana ? mana.MaxAmount : 100);
		Number(sb, 21, 4, 7, points);             // score (0x17b24)
		Number(sb, 31, 4, 1, clamp(lives, 0, 9)); // life scrolls (0x17ae3)
		Number(sb, 30, 20, 2, mo.CountInv("ODLSoul")); // soul crystals (0x17e91)

		// Keys (0x17b89)
		Pic(sb, mo.FindInventory("ODLKey1", true) || mo.FindInventory("YellowKey", true) ? 138 : BLANKICON, 19, 20);
		Pic(sb, mo.FindInventory("ODLKey2", true) || mo.FindInventory("BlueKey", true) ? 139 : BLANKICON, 20, 20);

		// Timed states blink in their last 200 tics (0x17bde)
		if (status)
		{
			Icon(sb, status.air, 140, 21);
			Icon(sb, status.invincible, 141, 22);
			Icon(sb, status.invisible, 142, 23);
			Pic(sb, status.poisoned ? 143 : BLANKICON, 24, 20);
			Icon(sb, status.paralyzed, 144, 25);
			Icon(sb, status.slowed, 145, 26);
		}
		OrbLevel lv = OrbLevel.Get();
		Pic(sb, lv && lv.orb ? 146 : BLANKICON, 27, 20);

		// Weapon in hand and the owned weapons' numbers (0x17b70, 0x17d7b)
		static const Class<Weapon> weapons[] = { "ODLMace", "ODLBoomStaff", "ODLInflictor", "ODLDeathWand", "ODLUnsummoner" };
		Weapon w = player.ReadyWeapon;
		for (int n = 0; n < 5; n++)
		{
			if (w && w.GetClass() == weapons[n]) { Pic(sb, WEAPONPIC + n, 33, 4); }
			Pic(sb, (mo.FindInventory(weapons[n]) ? 132 : 127) + n, 33 + n, 28);
		}
	}

	static void Icon(ClassicStatusBar sb, int timer, int pic, int col)
	{
		bool on = timer > 0 && (timer >= 200 || (level.maptime / 4) % 2);
		Pic(sb, on ? pic : BLANKICON, col, 20);
	}
}
