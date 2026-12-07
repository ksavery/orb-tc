// Dev-only feature checks for headless runs: "+orb_test NAME" on a map that
// has the feature; prints "ORBTEST NAME PASS/FAIL detail". tools/featuretests.sh
// runs them all on their maps.
class OrbDevTests : EventHandler
{
	int step, n, value, value2;
	Vector2 tile, tile2;
	Actor subject;
	PolyobjectHandle po;
	Line doorline;

	void Report(bool ok, String detail)
	{
		console.printf("ORBTEST %s %s %s", orb_test, ok ? "PASS" : "FAIL", detail);
		step = 99;
	}

	bool Find(ParsedMap pm, int plane, int lo, int hi, bool tagged = false)
	{
		for (int i = pm.width; i < pm.planes[plane].Size(); i++)
		{
			int c = pm.planes[plane][i];
			if (c >= lo && c <= hi && (!tagged || pm.planes[2][i]))
			{
				tile = (i % pm.width, i / pm.width);
				value = pm.planes[2][i];
				return true;
			}
		}
		return false;
	}

	void PutAt(Actor pl, Vector2 grid)
	{
		pl.SetOrigin((ParsedMap.GridToCoords(grid), pl.floorz), false);
	}

	void FaceTile(Actor pl, Vector2 grid)
	{
		Vector2 d = ParsedMap.GridToCoords(grid) - pl.pos.xy;
		Vector2 g = ParsedMap.CoordsToGrid(pl.pos.xy);
		pl.angle = (abs(grid.x - g.x) > abs(grid.y - g.y)) ? (grid.x > g.x ? 0 : 180) : (grid.y > g.y ? 270 : 90);
	}

	// A floor tile next to a tile, to stand on
	Vector2 Beside(ParsedMap pm, Vector2 grid)
	{
		static const int dx[] = { 1, -1, 0, 0 };
		static const int dy[] = { 0, 0, 1, -1 };
		for (int k = 0; k < 4; k++)
		{
			int i = int(grid.y + dy[k]) * pm.width + int(grid.x + dx[k]);
			if (i > 0 && i < pm.planes[0].Size() && pm.planes[0][i] >= 106) { return (grid.x + dx[k], grid.y + dy[k]); }
		}
		return grid;
	}

	int CountDormant(int tag)
	{
		OrbLevel lv = OrbLevel.Get();
		int c = 0;
		for (int d = 0; lv && d < lv.dormant.Size(); d++) { if (lv.dormanttag[d] == tag) { c++; } }
		return c;
	}

	// A win ends the level in the tic it happens: report then
	override void WorldUnloaded(WorldEvent e)
	{
		OrbLevel lv = OrbLevel.Get();
		if (orb_test == "wersin" && step != 99 && lv) { Report(value2 == 2 * value && lv.victory, String.Format("form one %d hp, form two %d hp (chasing), victory %d", value, value2, lv.victory)); }
	}

	override void WorldTick()
	{
		if (!orb_test.length() || step == 99 || level.time < 30) { return; }
		ParsedMap pm = OrbGame.CurrentMap();
		PlayerPawn pl = players[consoleplayer].mo;
		if (!pm || !pl) { return; }
		static const String hurtable[] = { "death", "lava", "drown", "effects", "brew" };
		bool canhurt = false;
		for (int h = 0; h < hurtable.Size(); h++) { if (orb_test == hurtable[h]) { canhurt = true; } }
		if (!canhurt) { pl.bInvulnerable = true; }
		OrbLevel lv = OrbLevel.Get();
		int t = level.time - 30;

		if (orb_test == "pickup")
		{
			if (t == 0)
			{
				pl.health = pl.player.health = pl.GetMaxHealth(true);
				Actor bread = Actor.Spawn("ODLStatic46", pl.pos);
				if (bread) { bread.Touch(pl); }
				if (!bread || !bread.bSpecial) { Report(false, "bread gone at full health"); return; }
				pl.health = pl.player.health = 50;
				bread.Touch(pl); // bread +4
				{ Actor it = Actor.Spawn("ODLStatic49", pl.pos); if (it) { it.Touch(pl); } } // mana pouch +8
				{ Actor it = Actor.Spawn("ODLStatic50", pl.pos); if (it) { it.Touch(pl); } } // boom staff +6 magic
				{ Actor it = Actor.Spawn("ODLStatic43", pl.pos); if (it) { it.Touch(pl); } } // gold key
				{ Actor it = Actor.Spawn("ODLStatic95", pl.pos); if (it) { it.Touch(pl); } } // soul crystal
			}
			if (t == 10)
			{
				int mana = pl.CountInv("ODLMana");
				bool ok = pl.health == 54 && mana == 14 && pl.FindInventory("ODLBoomStaff") && pl.FindInventory("ODLStatic43", true) && pl.CountInv("ODLSoul") == 1;
				Report(ok, String.Format("health %d mana %d staff %d key %d souls %d", pl.health, mana, !!pl.FindInventory("ODLBoomStaff"), !!pl.FindInventory("ODLStatic43", true), pl.CountInv("ODLSoul")));
			}
		}
		else if (orb_test == "lava")
		{
			if (t == 0)
			{
				OrbMapData data = OrbMapData.Get(pm);
				bool found = false;
				for (int i = pm.width; data && i < data.flats.Size(); i++)
				{
					if ((data.flats[i] & 0xFF) == 0x43 && pm.planes[0][i] >= 106) { tile = (i % pm.width, i / pm.width); found = true; break; }
				}
				if (!found) { Report(false, "no lava here"); return; }
				PutAt(pl, tile);
				value = pl.health;
			}
			if (t == 150) { Report(pl.health < value, String.Format("health %d -> %d on %d,%d", value, pl.health, tile.x, tile.y)); }
		}
		else if (orb_test == "options")
		{
			// Options menu: flats and patches off put the TC's textures back, on paints again
			CVar flats = CVar.FindCVar("orb_flats");
			CVar patches = CVar.FindCVar("orb_patches");
			if (t == 0)
			{
				Sector here = pl.CurSector;
				if (TexMan.GetName(here.GetTexture(Sector.floor)).Left(8) ~== "ODL/Wall") { value = here.Index(); subject = pl; }
				value2 = lv.patchside.Size();
				flats.SetBool(false);
				patches.SetBool(false);
			}
			if (t == 80)
			{
				step = TexMan.GetName(level.sectors[value].GetTexture(Sector.floor)).Left(8) ~== "ODL/Wall" ? 1 : 0;
				step |= lv.patchside.Size() ? 2 : 0;
				flats.SetBool(true);
				patches.SetBool(true);
			}
			if (t == 160)
			{
				bool flatback = TexMan.GetName(level.sectors[value].GetTexture(Sector.floor)).Left(8) ~== "ODL/Wall";
				Report(subject && value2 > 0 && step == 0 && flatback && lv.patchside.Size() == value2,
					String.Format("sector %d: off %s, on again %d; patches %d -> %d -> %d", value, step & 1 ? "still painted" : "plain", flatback, value2, step & 2 ? -1 : 0, lv.patchside.Size()));
			}
		}
		else if (orb_test == "ambient")
		{
			// Header word 19: a sound from somewhere near every 5-13 seconds
			if (t > 0 && t < 600 && !value)
			{
				ThinkerIterator si = ThinkerIterator.Create("OrbSoundSpot");
				Actor spot = Actor(si.Next());
				if (spot) { value = t; value2 = int(spot.Distance2D(pl)); }
			}
			if (t == 600) { Report(value > 0 && value2 <= 10 * 64 * 1.5, String.Format("first sound at tic %d, %d units away", value, value2)); }
		}
		else if (orb_test == "cheats")
		{
			// Orb's debug keys' effects (needs +goobers 1)
			if (t == 0)
			{
				pl.CheatGive("all", 0);
				static const String nets[] = { "orb_crystals", "orb_items", "orb_keys", "orb_invincible", "orb_invisible" };
				for (int n = 0; n < nets.Size(); n++) { EventHandler.SendNetworkEvent(nets[n]); }
			}
			if (t == 10)
			{
				let st = ODLPlayerStatus.Get(pl);
				let m = pl.FindInventory("ODLMana");
				bool noWolf = !pl.FindInventory("WolfKnife") && !pl.FindInventory("WolfPistol")
					&& !pl.FindInventory("WolfMachineGun") && !pl.FindInventory("WolfChaingun")
					&& !pl.FindInventory("WolfFlameThrower") && !pl.FindInventory("WolfRocketLauncher")
					&& !pl.FindInventory("WolfClip");
				bool ok = noWolf && pl.CountInv("ODLSoul") >= 20 && pl.CountInv("ODLUnsummoner") && pl.CountInv("ODLKey1") && pl.CountInv("ODLKey2")
					&& m && m.Amount == 200 && st && st.invincible > 2000 && st.invisible > 2000;
				Report(ok, String.Format("noWolf %d souls %d unsummoner %d keys %d/%d magic %d invincible %d invisible %d", noWolf, pl.CountInv("ODLSoul"), pl.CountInv("ODLUnsummoner"), pl.CountInv("ODLKey1"), pl.CountInv("ODLKey2"), m ? m.Amount : -1, st ? st.invincible : -1, st ? st.invisible : -1));
			}
		}
		else if (orb_test == "intermission")
		{
			// Not a check: ends the level for tools/menushot-style screenshots
			if (t == 0) { lv.Exit(pm, 0); }
		}
		else if (orb_test == "teleport")
		{
			if (t == 0)
			{
				if (!Find(pm, 1, 280, 283, true)) { Report(false, "no touchplate"); return; }
				PutAt(pl, tile);
			}
			if (t == 10)
			{
				Vector2 g = ParsedMap.CoordsToGrid(pl.pos.xy);
				int code = pm.planes[1][int(g.y) * pm.width + int(g.x)];
				Report(code >= 290 && code <= 293, String.Format("touchplate %d,%d tag %d -> %d,%d (code %d)", tile.x, tile.y, value, g.x, g.y, code));
			}
		}
		else if (orb_test == "reinforce")
		{
			if (t == 0)
			{
				if (!Find(pm, 1, 300, 300, true)) { Report(false, "no code 300"); return; }
				value2 = CountDormant(value);
				subject = null;
				for (int d = 0; lv && d < lv.dormant.Size(); d++)
				{
					if (lv.dormanttag[d] == value && lv.dormant[d]) { subject = lv.dormant[d]; break; }
				}
				PutAt(pl, tile);
			}
			if (t == 10)
			{
				// The TC's shared map must keep the tag, so a restart gets the trigger again
				int kept = pm.planes[2][int(tile.y) * pm.width + int(tile.x)];
				bool linked = false;
				if (subject)
				{
					BlockThingsIterator bit = BlockThingsIterator.Create(subject, 16);
					while (bit.Next()) { if (bit.thing == subject) { linked = true; break; } }
				}
				Report(value2 > 0 && CountDormant(value) == 0 && kept == value && linked && subject && subject.bShootable,
					String.Format("tag %d waiting %d -> %d, shared map keeps tag %d, linked %d", value, value2, CountDormant(value), kept, linked));
			}
		}
		else if (orb_test == "morph")
		{
			if (t == 0)
			{
				if (!Find(pm, 1, 305, 306, true)) { Report(false, "no code 305/306"); return; }
				tile2 = tile;
				int tag = value;
				bool found = false;
				for (int i = pm.width; i < pm.planes[1].Size(); i++)
				{
					if (pm.planes[1][i] > 1200 && pm.planes[1][i] <= 1264 && pm.planes[2][i] == tag) { tile = (i % pm.width, i / pm.width); found = true; break; }
				}
				if (!found) { Report(false, "no 1201-1264 tile for the tag"); return; }
				Sector sec = level.PointInSector(ParsedMap.GridToCoords(tile));
				value2 = int(sec.CenterCeiling() - sec.CenterFloor());
				PutAt(pl, tile2);
			}
			if (t == 40)
			{
				Sector sec = level.PointInSector(ParsedMap.GridToCoords(tile));
				int h = int(sec.CenterCeiling() - sec.CenterFloor());
				Report(value2 > 0 && h == 0, String.Format("tile %d,%d open height %d -> %d", tile.x, tile.y, value2, h));
			}
		}
		else if (orb_test == "lockdoor")
		{
			if (t == 0)
			{
				if (!Find(pm, 0, 98, 101)) { Report(false, "no locked door"); return; }
				Sector sec = level.PointInSector(ParsedMap.GridToCoords(tile));
				for (int i = 0; i < level.lines.Size() && !doorline; i++)
				{
					Line ln = level.lines[i];
					if (ln.special != Polyobj_DoorSlide || !ln.locknumber) { continue; }
					Vector2 mid = ln.v1.p + ln.delta / 2;
					if (ParsedMap.CoordsToGrid(mid) == tile || (mid - ParsedMap.GridToCoords(tile)).Length() < 48) { doorline = ln; }
				}
				if (!doorline) { Report(false, String.Format("no lock line at %d,%d", tile.x, tile.y)); return; }
				po = PolyobjectHandle.FindPolyobj(doorline.args[0]);
				PutAt(pl, Beside(pm, tile));
				FaceTile(pl, tile);
				doorline.Activate(pl, 0, SPAC_Use);
			}
			if (t == 30)
			{
				value = po && po.IsAtOrigin();
				pl.GiveInventory(doorline.locknumber == 60 ? "ODLStatic43" : "ODLStatic44", 1);
				doorline.Activate(pl, 0, SPAC_Use);
			}
			if (t == 60)
			{
				bool moved = po && !po.IsAtOrigin();
				Report(value && moved, String.Format("lock %d: shut without key %d, opened with key %d", doorline.locknumber, value, moved));
			}
		}
		else if (orb_test == "book")
		{
			if (t == 0)
			{
				if (!Find(pm, 1, 82, 82)) { Report(false, "no book"); return; }
				subject = OrbAnim.At(tile, "ODLStatic82");
				PutAt(pl, Beside(pm, tile));
				FaceTile(pl, tile);
				lv.Use(pm, pl, ParsedMap.CoordsToGrid(pl.pos.xy));
			}
			if (t == 5)
			{
				bool opened = subject && subject.InStateSequence(subject.CurState, subject.FindState("Open"));
				lv.Use(pm, pl, ParsedMap.CoordsToGrid(pl.pos.xy)); // reads it
				Report(opened, String.Format("book at %d,%d tag %d opened %d", tile.x, tile.y, value, opened));
			}
		}
		else if (orb_test == "orb")
		{
			if (t == 0)
			{
				if (!Find(pm, 1, 77, 77)) { Report(false, "no gargoyle"); return; }
				subject = OrbAnim.At(tile, "ODLStatic77");
				PutAt(pl, Beside(pm, tile));
				FaceTile(pl, tile);
				lv.Use(pm, pl, ParsedMap.CoordsToGrid(pl.pos.xy));
			}
			if (t == 5)
			{
				bool taken = subject && subject.InStateSequence(subject.CurState, subject.FindState("Taken"));
				Report(lv.orb && taken && lv.storm, String.Format("orb %d gargoyle dim %d quake %d storm %d", lv.orb, taken, lv.quake > 0, lv.storm));
			}
		}
		else if (orb_test == "invisible")
		{
			if (t == 0)
			{
				ODLPlayerStatus.Get(pl).invisible = 2100;
				// Somewhere in sight of the player
				for (int k = 0; k < 16 && !subject; k++)
				{
					Actor e = Actor.Spawn("ODLWarrior", pl.Vec3Angle(128, k * 22.5));
					if (e && e.CheckSight(pl) && e.TestMobjLocation()) { subject = e; }
					else if (e) { e.Destroy(); }
				}
				if (subject) { subject.angle = subject.AngleTo(pl); }
				else { Report(false, "nowhere in sight to put a warrior"); return; }
			}
			if (t == 100)
			{
				value = subject && subject.target == null;
				ODLPlayerStatus.Get(pl).invisible = 0;
			}
			if (t == 199 && subject) { console.printf("invisible: state %d target %s dormant %d", subject.CurState ? subject.CurState.DistanceTo(subject.SpawnState) : -1, subject.target ? subject.target.GetClassName() : 'none', subject.bDormant); }
			if (t == 200) { Report(value && subject && subject.target == pl, String.Format("unseen while invisible %d, seen after %d", value, subject && subject.target == pl)); }
		}
		else if (orb_test == "save1")
		{
			// Spend a reinforcement trigger, raise a morphing wall; tools/featuretests.sh
			// saves at tic 150 and a second run ("save2") loads and checks
			if (t == 0)
			{
				if (!Find(pm, 1, 305, 306, true)) { Report(false, "no morph trigger"); return; }
				PutAt(pl, tile);
			}
			if (t == 40 && Find(pm, 1, 300, 300, true)) { PutAt(pl, tile); }
		}
		else if (orb_test == "save2")
		{
			if (level.time < 140) { return; } // still the fresh start, before the load
			if (step == 0)
			{
				step = 1;
				Find(pm, 1, 300, 300, true);
				int i = int(tile.y) * pm.width + int(tile.x);
				int tag = value;
				int waiting = CountDormant(tag);
				// The morph tile for the 305/306 trigger's tag
				Find(pm, 1, 305, 306, true);
				int mtag = value;
				int h = -1;
				for (int k = pm.width; k < pm.planes[1].Size(); k++)
				{
					if (pm.planes[1][k] > 1200 && pm.planes[1][k] <= 1264 && pm.planes[2][k] == mtag)
					{
						Sector sec = level.PointInSector(ParsedMap.GridToCoords((k % pm.width, k / pm.width)));
						h = int(sec.CenterCeiling() - sec.CenterFloor());
						break;
					}
				}
				Report(lv.tags[i] == 0 && waiting == 0 && h == 0, String.Format("after load at %d: 300 tag %d, waiting %d, morphed wall height %d", level.time, lv.tags[i], waiting, h));
			}
		}
		else if (orb_test == "death")
		{
			// A lost life restarts the scene with fresh triggers and nothing but the mace
			let lh = LifeHandler(StaticEventHandler.Find("LifeHandler"));
			int lives = lh ? lh.lives[pl.PlayerNumber()] : 3;
			if (lives >= 3 && t == 0)
			{
				pl.GiveInventory("Score", 1234);
				pl.GiveInventory("ODLBoomStaff", 1);
				pl.GiveInventory("ODLMana", 40);
				ODLPlayerStatus.Poison(pl);
				if (Find(pm, 1, 300, 300, true)) { PutAt(pl, tile); }
			}
			if (lives >= 3 && t == 20) { pl.bInvulnerable = false; pl.DamageMobj(null, null, 1000, 'None'); }
			if (lives < 3 && t == 20)
			{
				Find(pm, 1, 300, 300, true);
				let st = ODLPlayerStatus.Get(pl);
				int score = pl.CountInv("Score");
				bool ok = lives == 2 && score == 0 && pl.health == 100 && CountDormant(value) > 0 &&
					!pl.FindInventory("ODLBoomStaff") && pl.CountInv("ODLMana") == 0 && pl.FindInventory("ODLMace") && st && !st.poisoned;
				Report(ok, String.Format("restart: lives %d, score %d, health %d, waiting again %d, staff %d, mana %d, mace %d, poisoned %d", lives, score, pl.health, CountDormant(value), !!pl.FindInventory("ODLBoomStaff"), pl.CountInv("ODLMana"), !!pl.FindInventory("ODLMace"), st && st.poisoned));
			}
		}
		else if (orb_test == "splitdoor")
		{
			// Lock-6 doors: two halves that slide apart with the door (OrbSplitDoor)
			if (t == 0)
			{
				if (!Find(pm, 0, 102, 103)) { Report(false, "no split door"); return; }
				Vector2 stand = Beside(pm, Beside(pm, tile) * 2 - tile);
				int dx = pm.planes[0][int(tile.y) * pm.width + int(tile.x)] == 102 ? 2 : 0;
				stand = (tile.x - dx, tile.y + (dx ? 0 : 2));
				PutAt(pl, stand);
				FaceTile(pl, tile);
				ThinkerIterator it = ThinkerIterator.Create("OrbSplitDoor", Thinker.STAT_DEFAULT);
				let d = OrbSplitDoor(it.Next());
				subject = d && d.halves[0] ? d.halves[0] : null;
				if (subject) { tile2 = subject.pos.xy; }
			}
			if (t == 20)
			{
				for (int i = 0; i < level.lines.Size(); i++)
				{
					Line ln = level.lines[i];
					if (ln.special != Polyobj_DoorSlide) { continue; }
					Vector2 mid = ln.v1.p + ln.delta / 2;
					if ((mid - ParsedMap.GridToCoords(tile)).Length() < 48) { ln.Activate(pl, 0, SPAC_Use); break; }
				}
			}
			if (t == 80)
			{
				double moved = subject ? (subject.pos.xy - tile2).Length() : -1;
				Report(subject && moved > 20, String.Format("door %d,%d: half moved %.0f units as it opened", tile.x, tile.y, moved));
			}
		}
		else if (orb_test == "clouds")
		{
			// Cloud maps scroll their sky ceilings in two dimensions (header words 15-17)
			if (t == 70)
			{
				let fl = OrbFlats(EventHandler.Find("OrbFlats"));
				Sector sec = null;
				let cloud = fl && fl.clouds.Size() ? fl.clouds[0] : null;
				if (cloud && cloud.sectors.Size()) { sec = level.sectors[cloud.sectors[0]]; }
				double x = sec ? sec.GetXOffset(Sector.ceiling) : 0;
				double y = sec ? sec.GetYOffset(Sector.ceiling) : 0;
				Report(cloud && abs(x) > 1 && abs(y) > 0.01, String.Format("cloud offset %.2f,%.2f after 100 tics", x, y));
			}
		}
		else if (orb_test == "wersin")
		{
			// Form one dies into form two (twice form one's hit points); form two's death wins
			if (t == 0)
			{
				subject = Actor.Spawn("ODLWersin", pl.Vec3Angle(160, pl.angle));
				if (subject) { value = subject.health; }
			}
			if (t == 2 && subject)
			{
				value = subject.health;
				subject.DamageMobj(pl, pl, subject.health + 10, 'None');
				subject = null;
			}
			if (t > 2 && t <= 200)
			{
				if (!subject)
				{
					ThinkerIterator it = ThinkerIterator.Create("ODLWersin2");
					subject = Actor(it.Next());
				}
				// Fatum Nefas can damage the second form while it chases.
				if (subject) { value2 = max(value2, subject.health); }
			}
			if (t == 200)
			{
				let w2 = ODLEnemy(subject);
				bool chasing = w2 && (w2.InStateSequence(w2.CurState, w2.FindState("Chase")) || w2.InStateSequence(w2.CurState, w2.FindState("Missile")));
				if (w2) { w2.DamageMobj(pl, pl, w2.health + 10, 'None'); }
				if (!chasing) { value2 = -value2; } // form two must come up chasing
			}
			if ((t > 200 && lv.victory) || t == 330) { Report(value2 == 2 * value && lv.victory, String.Format("form one %d hp, form two %d hp, victory %d", value, value2, lv.victory)); }
		}
		else if (orb_test == "ferox")
		{
			// A dead monk rises as a ferox one time in four
			if (t == 0)
			{
				for (int k = 0; k < 40; k++)
				{
					Actor m = Actor.Spawn("ODLMonk", pl.Vec3Angle(96 + (k % 4) * 8, k * 9));
					if (m) { m.DamageMobj(pl, pl, 1000, 'None'); }
				}
			}
			if (t == 20)
			{
				int f = 0;
				ThinkerIterator it = ThinkerIterator.Create("ODLFerox");
				while (it.Next()) { f++; }
				Report(f >= 3 && f <= 20, String.Format("%d of 40 dead monks rose as ferox", f));
			}
		}
		else if (orb_test == "unsummon")
		{
			// Lesser creatures caught in the Unsummoner's burst vanish: no corpse, no drop
			if (t == 0)
			{
				subject = Actor.Spawn("ODLKarkass", pl.Vec3Angle(128, pl.angle));
				Actor orb = Actor.Spawn("ODLUnsummonOrb", subject ? subject.pos : pl.pos);
				if (orb) { orb.target = pl; orb.SetStateLabel("Death"); }
			}
			if (t == 30)
			{
				int drops = 0, vanish = 0;
				ThinkerIterator it = ThinkerIterator.Create("ODLManaDrop");
				while (it.Next()) { drops++; }
				it = ThinkerIterator.Create("ODLVanish");
				while (it.Next()) { vanish++; }
				Report(!subject && drops == 0, String.Format("karkass gone %d, vanish effect %d, drops %d", !subject, vanish, drops));
			}
		}
		else if (orb_test == "hidden")
		{
			// Flamus rises for a player within five tiles, Wippen only within one
			if (t == 0)
			{
				for (int k = 0; k < 16 && !subject; k++)
				{
					Actor e = Actor.Spawn("ODLFlamus", pl.Vec3Angle(112, k * 22.5));
					if (e && e.CheckSight(pl) && e.TestMobjLocation()) { subject = e; } else if (e) { e.Destroy(); }
				}
				value = 0;
				if (!subject) { Report(false, "nowhere in sight for a flamus"); return; }
				Actor w = Actor.Spawn("ODLWippen", subject.pos + (8, 0, 0));
				tile2 = w ? w.pos.xy : (0, 0);
				doorline = null;
				if (w) { w.target = pl; value2 = 1; }
			}
			if (t > 0 && t < 60 && subject && subject.InStateSequence(subject.CurState, subject.FindState("Emerge"))) { value = 1; }
			if (t % 10 == 0 && t < 60 && subject) { console.printf("hidden trace %d: frame %d tics %d target %s dist %.0f sight %d chase %d", t, subject.frame, subject.tics, subject.target ? subject.target.GetClassName() : 'none', subject.Distance2D(pl), subject.CheckSight(pl), subject.InStateSequence(subject.CurState, subject.FindState("Chase"))); }
			if (t == 60)
			{
				bool flamusup = value == 1;
				ThinkerIterator it = ThinkerIterator.Create("ODLWippen");
				Actor w = Actor(it.Next());
				bool wippendown = w && w.InStateSequence(w.CurState, w.FindState("Chase"));
				Report(flamusup && wippendown, String.Format("flamus rose at 3 tiles %d, wippen stayed down %d", flamusup, wippendown));
			}
		}
		else if (orb_test == "effects")
		{
			// Webs entangle, Slug's axes slow, Kirapter's bite poisons
			let st = ODLPlayerStatus.Get(pl);
			if (t == 0)
			{
				pl.bInvulnerable = false;
				pl.health = pl.player.health = 100;
				Actor web = Actor.Spawn("ODLWeb", pl.pos + (0, 0, 24));
				if (web) { web.SpecialMissileHit(pl); web.Destroy(); }
				Actor axe = Actor.Spawn("ODLAxe", pl.pos + (0, 0, 24));
				if (axe) { axe.SpecialMissileHit(pl); axe.Destroy(); }
				let k = ODLEnemy(Actor.Spawn("ODLKirapter", pl.Vec3Angle(40, pl.angle)));
				if (k) { k.target = pl; k.bitechance = 256; k.A_OrbBite(); k.Destroy(); }
			}
			if (t == 2) { Report(st.paralyzed > 0 && st.slowed > 0 && st.poisoned, String.Format("paralyzed %d slowed %d poisoned %d", st.paralyzed, st.slowed, st.poisoned)); }
		}
		else if (orb_test == "brew")
		{
			// Heroic Brew: invincible, mace only; skull pack: magic 200, +50 health that drains
			let st = ODLPlayerStatus.Get(pl);
			if (t == 0)
			{
				pl.bInvulnerable = false;
				pl.GiveInventory("ODLBoomStaff", 1);
				pl.GiveInventory("ODLMana", 20);
				Actor b = Actor.Spawn("ODLStatic81", pl.pos); if (b) { b.Touch(pl); }
				Actor s = Actor.Spawn("ODLStatic80", pl.pos); if (s) { s.Touch(pl); }
				value = pl.health;
			}
			if (t == 140)
			{
				let staff = Weapon(pl.FindInventory("ODLBoomStaff"));
				let mana = pl.FindInventory("ODLMana");
				bool maceonly = staff && !staff.CheckAmmo(Weapon.PrimaryFire, false, true);
				Report(st.invincible > 0 && pl.bInvulnerable && maceonly && mana && mana.MaxAmount == 200 && value == 150 && pl.health < value,
					String.Format("invincible %d, staff refused %d, magic max %d, health %d then %d", st.invincible, maceonly, mana ? mana.MaxAmount : 0, value, pl.health));
			}
		}
		else if (orb_test == "drown")
		{
			// Last Gasp's water and dry regions must work even without a warp.
			let st = ODLPlayerStatus.Get(pl);
			if (t == 0)
			{
				ThinkerIterator ki = ThinkerIterator.Create("ODLEnemy");
				Actor e;
				while (e = Actor(ki.Next())) { e.Destroy(); }
				pl.bInvulnerable = false;
				tile = ParsedMap.CoordsToGrid(pl.pos.xy);
				if (OrbArea.At(pm, pl.pos.xy) != 0) { Report(false, "start is not dry"); return; }
				let flats = OrbFlats(EventHandler.Find("OrbFlats"));
				let cloud = flats && flats.clouds.Size() > 2 ? flats.clouds[2] : null;
				if (!cloud || !cloud.sectors.Size() || flats.clouds[0])
				{
					Report(false, "cloud layer must already be present in area 2 only");
					return;
				}
				Sector outdoor = level.sectors[cloud.sectors[0]];
				if (!outdoor.ColorMap.FogDensity || pl.CurSector.ColorMap.FogDensity)
				{
					Report(false, "area 2 must be fogged while the start stays clear");
					return;
				}
				PutAt(pl, (3, 42)); // area 1 landing tile, reached from the dry touchplate at 3,51
				if (OrbArea.Kind(pm, pl.pos.xy) != 6) { Report(false, "landing tile is not underwater"); return; }
				value = pl.health;
			}
			if (t == 150) { value2 = pl.health; st.air = 2100; }
			if (t == 300)
			{
				step = pl.health;
				st.air = 0;
				PutAt(pl, tile);
			}
			if (t == 410)
			{
				Report(value2 < value && step == value2 && pl.health == step,
					String.Format("health %d -> %d without air -> %d with air -> %d on dry land", value, value2, step, pl.health));
			}
		}
		else if (orb_test == "quake")
		{
			// Code 103 shakes once; code 104 plays its sound once (tags spent)
			if (t == 0)
			{
				if (!Find(pm, 1, 103, 103)) { Report(false, "no code 103"); return; }
				PutAt(pl, tile);
			}
			if (t == 5)
			{
				int i = int(tile.y) * pm.width + int(tile.x);
				Report(lv.quake > 0 && lv.tags[i] == 0, String.Format("quake %d, tile tag after %d", lv.quake, lv.tags[i]));
			}
		}
		else if (orb_test == "sound")
		{
			if (t == 0)
			{
				if (!Find(pm, 1, 104, 104, true)) { Report(false, "no code 104"); return; }
				PutAt(pl, tile);
			}
			if (t == 5)
			{
				int i = int(tile.y) * pm.width + int(tile.x);
				Report(lv.tags[i] == 0, String.Format("sound %d played, tag spent %d", value, lv.tags[i] == 0));
			}
		}
		else if (orb_test == "crush")
		{
			// A wall that appears crushes whatever stands there
			if (t == 0)
			{
				if (!Find(pm, 1, 305, 306, true)) { Report(false, "no morph trigger"); return; }
				tile2 = tile;
				int tag = value;
				for (int i = pm.width; i < pm.planes[1].Size(); i++)
				{
					if (pm.planes[1][i] > 1200 && pm.planes[1][i] <= 1264 && pm.planes[2][i] == tag) { tile = (i % pm.width, i / pm.width); break; }
				}
				subject = Actor.Spawn("ODLWarrior", (ParsedMap.GridToCoords(tile), 0));
				if (subject) { subject.speed = 0; subject.bNoTarget = true; }
				PutAt(pl, tile2);
			}
			if (t == 40) { Report(subject && subject.health <= 0, String.Format("warrior at %d,%d health %d", tile.x, tile.y, subject ? subject.health : -999)); }
		}
		else if (orb_test == "keydrop")
		{
			if (t == 0)
			{
				let e = ODLEnemy(Actor.Spawn("ODLWarrior", pl.Vec3Angle(128, pl.angle)));
				if (e) { e.carrykey = 1; e.DamageMobj(pl, pl, 1000, 'None'); }
			}
			if (t == 40)
			{
				ThinkerIterator it = ThinkerIterator.Create("ODLStatic43");
				Report(it.Next() != null, "gold key dropped");
			}
		}
		else if (orb_test == "blocker")
		{
			// Code 396 stops enemies without blocking the player
			if (t == 0)
			{
				if (!Find(pm, 1, 396, 396)) { Report(false, "no code 396"); return; }
				Vector2 adj = Beside(pm, tile);
				Sector sec = level.PointInSector(ParsedMap.GridToCoords(tile));
				bool linesSet = sec && sec.lines.Size() > 0;
				for (int l = 0; sec && l < sec.lines.Size(); l++)
				{
					if (!(sec.lines[l].flags & Line.ML_BLOCKMONSTERS)) { linesSet = false; }
				}
				ThinkerIterator it = ThinkerIterator.Create("ODLBlocker");
				bool noActor = it.Next() == null;

				PutAt(pl, adj);
				bool plPass = pl.TryMove(ParsedMap.GridToCoords(tile), 0);

				Actor foe = Actor.Spawn("ODLWarrior", (ParsedMap.GridToCoords(adj), 0));
				bool foeBlocked = false;
				if (foe)
				{
					foeBlocked = !foe.TryMove(ParsedMap.GridToCoords(tile), 0);
					foe.Destroy();
				}
				Report(linesSet && noActor && plPass && foeBlocked,
					String.Format("tile %d,%d lines=%d noActor=%d playerPass=%d enemyBlocked=%d",
						tile.x, tile.y, linesSet, noActor, plPass, foeBlocked));
			}
		}
		else if (orb_test == "doorflats")
		{
			// Doorways and pushwalls receive Orb's floor and ceiling textures
			if (t == 0)
			{
				OrbMapData data = OrbMapData.Get(pm);
				if (!data) { Report(false, "no mapdata"); return; }
				int doorIdx = -1, pwIdx = -1;
				for (int i = pm.width; i < pm.planes[0].Size(); i++)
				{
					int p0 = pm.planes[0][i];
					int p1 = pm.planes[1][i];
					if (doorIdx < 0 && p0 >= 90 && p0 < 106) { doorIdx = i; }
					if (pwIdx < 0 && p0 > 0 && p0 < 90 && p1 == 98) { pwIdx = i; }
				}
				if (doorIdx < 0 || pwIdx < 0) { Report(false, String.Format("missing door(%d) or pushwall(%d)", doorIdx, pwIdx)); return; }

				Sector dsec = level.PointInSector(ParsedMap.GridToCoords((doorIdx % pm.width, doorIdx / pm.width)));
				Sector psec = level.PointInSector(ParsedMap.GridToCoords((pwIdx % pm.width, pwIdx / pm.width)));
				String df = dsec ? TexMan.GetName(dsec.GetTexture(Sector.floor)) : "";
				String dc = dsec ? TexMan.GetName(dsec.GetTexture(Sector.ceiling)) : "";
				String pf = psec ? TexMan.GetName(psec.GetTexture(Sector.floor)) : "";
				String pc = psec ? TexMan.GetName(psec.GetTexture(Sector.ceiling)) : "";
				bool notBlank = !(df ~== "ODL/Wall0129" || df ~== "ODL/Wall0130" || df ~== "ODL/Wall0131" || df ~== "ODL/Wall0132")
					&& !(dc ~== "ODL/Wall0129" || dc ~== "ODL/Wall0130" || dc ~== "ODL/Wall0131" || dc ~== "ODL/Wall0132");
				bool ok = notBlank && df.Left(8) ~== "ODL/Wall" && dc.Left(8) ~== "ODL/Wall"
					&& pf.Left(8) ~== "ODL/Wall" && pc.Left(8) ~== "ODL/Wall";
				Report(ok, String.Format("door=(%s,%s) pushwall=(%s,%s)", df, dc, pf, pc));
			}
		}
	}
}
