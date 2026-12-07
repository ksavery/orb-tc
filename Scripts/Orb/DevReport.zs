// orb_report 1: once a parsed Orb map is built, log its name, the object codes
// spawned as placeholders, and wall textures that didn't resolve. For headless runs.
class OrbDevReport : EventHandler
{
	bool done;

	bool summoned;

	override void WorldThingDamaged(WorldEvent e)
	{
		if (orb_report && e.Thing && e.Thing.player)
		{
			console.printf("orb hurt: %d %s from %s/%s at %d", e.Damage, e.DamageType, e.DamageSource ? e.DamageSource.GetClassName() : 'none', e.Inflictor ? e.Inflictor.GetClassName() : 'none', level.time);
		}
	}

	override void InterfaceProcess(ConsoleEvent e)
	{
		if (e.Name == "orb_openmenu" && orb_openmenu.length()) { Menu.SetMenu(orb_openmenu); }
	}

	override void WorldTick()
	{
		if (orb_report && level.time == 31) { ReportInView(); }
		if (orb_report && level.time == 40)
		{
			ThinkerIterator mi = ThinkerIterator.Create("Actor");
			Actor m;
			while (m = Actor(mi.Next()))
			{
				if (!m.bMissile) { continue; }
				Vector2 mg = ParsedMap.CoordsToGrid(m.pos.xy);
				String from = "-";
				if (m.target) { from = m.target.GetClassName(); }
				console.printf("orb missile: %s at %d,%d z %.0f from %s", m.GetClassName(), mg.x, mg.y, m.pos.z, from);
			}
		}
		if (level.time == 30 && orb_openmenu.length()) { EventHandler.SendInterfaceEvent(consoleplayer, "orb_openmenu"); }
		if (!summoned && level.time == 8 && orb_summon.length() && players[consoleplayer].mo)
		{
			summoned = true;
			Actor pl = players[consoleplayer].mo;
			if (orb_god) { pl.bInvulnerable = true; }
			Array<String> names;
			orb_summon.Split(names, ",");
			for (int i = 0; i < names.Size(); i++)
			{
				double side = (i - (names.Size() - 1) / 2.0) * 56;
				Vector3 at = pl.Vec3Angle(160, pl.angle) + (Actor.RotateVector((0, side), pl.angle), 0);
				Actor mo = Actor.Spawn(names[i], at, ALLOW_REPLACE);
				if (!mo) { console.printf("orb_summon: no class %s", names[i]); continue; }
				mo.angle = mo.AngleTo(pl);
				if (!orb_summonlive) { mo.bDormant = true; mo.tics = -1; }
				else { mo.target = pl; mo.SetStateLabel("See"); }
			}
		}

		if (level.time == 20 && orb_goto.length() && players[consoleplayer].mo)
		{
			String destinations = orb_goto;
			int separator = destinations.IndexOf("|");
			String destination = separator < 0 ? destinations : destinations.Left(separator);
			Array<String> xy;
			destination.Split(xy, ",");
			if (xy.Size() == 2 || xy.Size() == 3)
			{
				let player = players[consoleplayer].mo;
				Vector2 to = ParsedMap.GridToCoords((xy[0].ToInt(), xy[1].ToInt()));
				player.SetOrigin((to, player.pos.z), false);
				if (xy.Size() == 3) { player.angle = xy[2].ToInt(); }
				console.printf("orb_goto: %s", destination);
			}
			CVar c = CVar.FindCVar("orb_goto");
			if (c) { c.SetString(separator < 0 ? "" : destinations.Mid(separator + 1)); }
		}

		if (orb_count.length() && level.time % 70 == 0)
		{
			ThinkerIterator ci = ThinkerIterator.Create(orb_count);
			int n = 0, dormant = 0;
			Actor a;
			while (a = Actor(ci.Next())) { n++; let w = ODLPossessedWall(a); if (w && w.dormant) { dormant++; } }
			console.printf("orb_count: %s %d (dormant %d) at %d", orb_count, n, dormant, level.time);
		}

		if (orb_killall && level.time == orb_killall)
		{
			ThinkerIterator ki = ThinkerIterator.Create("ODLEnemy");
			ODLEnemy e;
			int n = 0;
			while (e = ODLEnemy(ki.Next())) { if (e.health > 0) { e.DamageMobj(null, players[consoleplayer].mo, e.health + 100, 'None'); n++; } }
			console.printf("orb_killall: %d killed", n);
		}
		if (orb_killall && level.time == orb_killall + 140)
		{
			ThinkerIterator ki = ThinkerIterator.Create("Actor");
			Actor a;
			String left = "";
			while (a = Actor(ki.Next())) { if (a.bIsMonster && a.health > 0) { left.AppendFormat("%s ", a.GetClassName()); } }
			console.printf("orb_killall: alive after: %s  score %d", left, players[consoleplayer].mo ? players[consoleplayer].mo.score : -1);
		}

		if (done || level.time < 5 || !orb_report || !OrbGame.Playing()) { return; }
		done = true;

		ParsedMap pm = OrbGame.CurrentMap();
		console.printf("orb_report: map %d \"%s\" (slot %d)", pm.mapnum, pm.mapname, OrbGame.SlotOf(pm));

		Map<String, int> counts;
		ThinkerIterator it = ThinkerIterator.Create("Actor");
		Actor mo;
		int unknown = 0, bonus = 0, total = 0;
		while (mo = Actor(it.Next()))
		{
			total++;
			if (mo.GetClass() == "ODLUnknown") { unknown++; }
			if (mo is "ODLBonusPlaceholder") { bonus++; }
			String c = mo.GetClassName();
			counts.Insert(c, counts.CheckKey(c) ? counts.Get(c) + 1 : 1);
		}
		console.printf("orb_report: %d actors, %d unknown-code markers, %d bonus placeholders", total, unknown, bonus);

		MapIterator<String, int> mi;
		mi.Init(counts);
		String line = "";
		while (mi.Next())
		{
			line.AppendFormat("%s=%d ", mi.GetKey(), mi.GetValue());
		}
		console.printf("orb_report: classes %s", line);

		int missing = 0;
		for (int i = 0; i < level.sides.Size(); i++)
		{
			TextureID t = level.sides[i].GetTexture(Side.mid);
			if (t.IsValid() && TexMan.GetName(t) == "-") { missing++; }
		}
		console.printf("orb_report: player at %.0f,%.0f", players[consoleplayer].mo ? players[consoleplayer].mo.pos.x : 0, players[consoleplayer].mo ? players[consoleplayer].mo.pos.y : 0);
	}

	// Visible actors in front of the player (within 45 degrees, 640 units)
	void ReportInView()
	{
		PlayerPawn pl = players[consoleplayer].mo;
		if (!pl) { console.printf("orb inview: no player"); return; }
		console.printf("orb inview: from %.0f,%.0f angle %.0f", pl.pos.x, pl.pos.y, pl.angle);
		ThinkerIterator it = ThinkerIterator.Create("Actor");
		Actor mo;
		while (mo = Actor(it.Next()))
		{
			if (mo == pl || mo.bInvisible || mo.sprite == mo.GetSpriteIndex("TNT1") || mo is "Inventory" && Inventory(mo).owner) { continue; }
			Vector2 d = mo.pos.xy - pl.pos.xy;
			double dist = d.Length();
			if (dist > 640) { continue; }
			if (dist > 200 && abs(Actor.DeltaAngle(pl.angle, VectorAngle(d.x, d.y))) > 45) { continue; }
			Vector2 g = ParsedMap.CoordsToGrid(mo.pos.xy);
			console.printf("orb inview: %s at %d,%d z %.0f height %.0f dist %.0f sprite %s", mo.GetClassName(), g.x, g.y, mo.pos.z, mo.height, dist, mo.sprite ? String.Format("%d", mo.sprite) : "-");
		}
	}
}
