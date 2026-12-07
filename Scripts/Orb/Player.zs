// The player in Orb of Dilaaria: health 100 (some items push it to 200),
// magic points for the magic weapons (max 100, 200 after a skull pack), soul
// crystals for the Unsummoner (max 20), and timed states (ORB.EXE NewGame
// 0x48d0, GetBonus 0x17ee1; timers count 70 Hz tics as the original does).
class ODLPlayer : WolfPlayer
{
	const DeathColor = 0x282828; // palette entry 4 in DOS Died (0xddbd)
	bool deathFizzle;
	int fatalHazard;

	Default
	{
		Player.DisplayName "Royal Guard";
		Player.SoundClass "orb";
		Player.MaxHealth 100;
		Player.StartItem "ODLMace";
		Player.WeaponSlot 1, "ODLMace";
		Player.WeaponSlot 2, "ODLBoomStaff";
		Player.WeaponSlot 3, "ODLInflictor";
		Player.WeaponSlot 4, "ODLDeathWand";
		Player.WeaponSlot 5, "ODLUnsummoner";
	}

	override void GiveDefaultInventory()
	{
		Super.GiveDefaultInventory();
		// WolfPlayer's own start items: Orb starts with the mace and nothing else
		TakeInventory("WolfPistol", 1);
		TakeInventory("WolfKnife", 1);
		TakeInventory("WolfClip", 999);
		// A lost life starts the scene over with nothing (0xdf90): the timed
		// states, poison and the extra magic capacity go too
		let status = ODLPlayerStatus(FindInventory("ODLPlayerStatus"));
		if (status) { status.Reset(); }
		else { GiveInventoryType("ODLPlayerStatus"); }
		GiveInventoryType("ODLMace");
		Weapon m = Weapon(FindInventory("ODLMace"));
		if (m && player) { player.ReadyWeapon = null; player.PendingWeapon = m; }
	}

	// Keep give all / give weapons / idkfa / idfa restricted to Orb's own
	// weapons, ammo, and keys instead of Wolf3D's arsenal.
	override void CheatGive(String name, int amount)
	{
		if (!player || player.mo == null || player.health <= 0) { return; }

		int giveall = ALL_NO;
		if (name ~== "all") { giveall = ALL_YES; }
		else if (name ~== "everything") { giveall = ALL_YESYES; }

		if (giveall || name ~== "health")
		{
			if (amount > 0) { health += amount; player.health = health; }
			else { player.health = health = GetMaxHealth(true); }
			if (!giveall) { return; }
		}

		if (giveall == ALL_YESYES || name ~== "backpack")
		{
			let m = FindInventory("ODLMana");
			if (!m) { GiveInventory("ODLMana", 1, true); m = FindInventory("ODLMana"); }
			if (m) { m.MaxAmount = max(m.MaxAmount, 200); }
			if (!giveall) { return; }
		}

		if (giveall || name ~== "lives")
		{
			LifeHandler.SetLives(self, 9);
			if (!giveall) { return; }
		}

		if (giveall || name ~== "ammo")
		{
			static const Class<Ammo> ammos[] = { "ODLMana", "ODLSoul" };
			for (int i = 0; i < ammos.Size(); i++)
			{
				let item = FindInventory(ammos[i]);
				if (!item) { GiveInventory(ammos[i], 1, true); item = FindInventory(ammos[i]); }
				if (item && item.Amount < item.MaxAmount) { item.Amount = item.MaxAmount; }
			}
			if (!giveall) { return; }
		}

		if (giveall || name ~== "keys")
		{
			GiveInventory("ODLKey1", 1, true);
			GiveInventory("ODLKey2", 1, true);
			if (!giveall) { return; }
		}

		if (giveall || name ~== "weapons")
		{
			let savedpending = player.PendingWeapon;
			static const Class<Weapon> weapons[] = { "ODLMace", "ODLBoomStaff", "ODLInflictor", "ODLDeathWand", "ODLUnsummoner" };
			for (int i = 0; i < weapons.Size(); i++) { GiveInventory(weapons[i], 1, true); }
			player.PendingWeapon = savedpending;
			if (!giveall) { return; }
		}

		if (giveall || name ~== "armor" || name ~== "artifacts" || name ~== "puzzlepieces") { return; }

		Super.CheatGive(name, amount);
	}

	override void DeathThink()
	{
		let orb = OrbLevel.Get();
		if (multiplayer || !orb || !OrbGame.Playing())
		{
			Super.DeathThink();
			return;
		}
		if (sv_norespawn) { return; }

		if (!deathFizzle)
		{
			player.Uncrouch();
			TickPSprites();
			if (player.attacker && player.attacker != self && abs(deltaangle(angle, AngleTo(player.attacker))) > 4)
			{
				A_Face(player.attacker, 4, 6, 0, 0, FAF_BOTTOM);
				return;
			}
			player.SetPSprite(PSP_WEAPON, null);
			deathFizzle = true;
			EventHandler.SendInterfaceEvent(PlayerNumber(), "fizzle", DeathColor, 0, 1920);
		}

		respawntick++;
		if (respawntick < GameTicRate) { return; }
		if (respawntick < GameTicRate + 50 && !(player.cmd.buttons & (BT_ATTACK | BT_USE))) { return; }
		if (respawn) { return; }
		respawn = true;

		if (LifeHandler.CheckLives(self) >= 0)
		{
			orb.RetryScene(self);
		}
		else
		{
			LifeHandler.JustDied(self, PlayerNumber());
			EventHandler.SendInterfaceEvent(PlayerNumber(), "orb_gameover", CountInv("Score"));
		}
	}
}

class ODLMana : Ammo
{
	Default
	{
		Inventory.MaxAmount 100;
		Ammo.BackpackMaxAmount 200;
		Inventory.Icon "TNT1A0";
		+Inventory.IGNORESKILL
	}
}

class ODLSoul : Ammo
{
	Default
	{
		Inventory.MaxAmount 20;
		Inventory.Icon "TNT1A0";
		+Inventory.IGNORESKILL
	}
}

// Timed and lasting states. Each tic: poison takes 1 hit point a second until
// food heals it; paralysis (webs) stops movement; slowness (Slug's axes)
// slows it; Heroic Brew makes the player invincible with a quadruple-strength
// mace only; the invisibility ring hides the player from sight; the mermaid
// artefact holds their breath under water.
class ODLPlayerStatus : Inventory
{
	const SECOND = 70;
	const ARTEFACT = 0x834; // 2100 tics: 30 s, added on top (cumulative)

	bool poisoned;
	int poisontic;
	int paralyzed, slowed, invincible, invisible, air;
	double basespeed;

	Default
	{
		+Inventory.UNDROPPABLE
		+Inventory.UNTOSSABLE
		+Inventory.UNCLEARABLE
		Inventory.MaxAmount 1;
	}

	void Reset()
	{
		poisoned = false;
		poisontic = paralyzed = slowed = invincible = invisible = air = 0;
		if (owner) { owner.bInvulnerable = false; }
	}

	static ODLPlayerStatus Get(Actor mo)
	{
		if (!mo || !mo.player) { return null; }
		let s = ODLPlayerStatus(mo.FindInventory("ODLPlayerStatus"));
		if (!s) { s = ODLPlayerStatus(mo.GiveInventoryType("ODLPlayerStatus")); }
		return s;
	}

	static void Poison(Actor mo) { let s = Get(mo); if (s && !s.invincible) { s.poisoned = true; } }
	static void Slow(Actor mo) { let s = Get(mo); if (s && !s.invincible) { s.slowed = 400; } }
	static void Entangle(Actor mo) { let s = Get(mo); if (s && !s.invincible) { s.paralyzed = 400; } }
	static bool IsInvisible(Actor mo) { let s = Get(mo); return s && s.invisible > 0; }
	static bool IsBrewed(Actor mo) { let s = Get(mo); return s && s.invincible > 0; }

	static bool HasWeapon(Actor mo, Class<Weapon> w)
	{
		if (!mo) { return false; }
		for (int i = 0; i < MAXPLAYERS; i++)
		{
			if (playeringame[i] && players[i].mo && players[i].mo.FindInventory(w)) { return true; }
		}
		return false;
	}

	override void DoEffect()
	{
		Super.DoEffect();
		if (!owner || !owner.player || owner.health <= 0) { return; }

		if (!basespeed) { basespeed = owner.speed ? owner.speed : 1.0; }

		// Poison, drowning and hazard floors: OrbLevel.Hazards

		paralyzed = max(0, paralyzed - 2);
		slowed = max(0, slowed - 2);
		invisible = max(0, invisible - 2);
		air = max(0, air - 2);
		if (invincible > 0)
		{
			invincible = max(0, invincible - 2);
			owner.bInvulnerable = invincible > 0;
		}

		owner.speed = paralyzed ? 0.0 : slowed ? basespeed * 0.4 : basespeed;
		if (paralyzed) { owner.vel.xy = (0, 0); }
	}

	override Color GetBlend()
	{
		if (!owner) { return 0; }
		int kind = OrbArea.Kind(OrbGame.CurrentMap(), owner.pos.xy);
		switch (kind)
		{
			case 6: return 0x38205CA8;
			case 7: return 0x384C701C;
			case 8: return 0x38C03810;
		}
		return 0;
	}

	// Food and scrolls heal and cure poison (0x17a1d): small amounts only up to
	// the maximum, big ones (over 25) up to 200
	static bool Heal(Actor mo, int amount)
	{
		let s = Get(mo);
		int maxh = mo.GetMaxHealth(true);
		if (amount > 25) { mo.health = mo.player.health = min(200, mo.health + amount); }
		else if (mo.health < maxh) { mo.health = mo.player.health = min(maxh, mo.health + amount); }
		else if (!s || !s.poisoned) { return false; }
		if (s) { s.poisoned = false; }
		return true;
	}

	// A life scroll restart (lives > 0) or a new game: mace only, nothing else
	override void Travelled()
	{
		Super.Travelled();
	}
}
