// Orb's on-screen messages (ORB.EXE 0x107d:0x3a2b shows a message by number;
// the texts are in VGAGRAPH, read by tools/assets.py into LANGUAGE).
class ODLMessages
{
	static void Pickup(int bonustype)
	{
		String key = String.Format("ORB_PICKUP%02d", bonustype);
		String text = StringTable.Localize("$" .. key);
		if (text != key && text.length()) { console.MidPrint(null, text); }
	}
}

// Wersin's second form is dead: the game is won
class OrbVictory
{
	play static void Start()
	{
		OrbLevel handler = OrbLevel(EventHandler.Find("OrbLevel"));
		if (!handler || handler.victory) { return; }
		handler.victory = true;
		EventHandler.SendInterfaceEvent(consoleplayer, "orb_exit_article", 200);
		level.ExitLevel(0, false);
	}
}
