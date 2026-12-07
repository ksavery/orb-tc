// Orb of Dilaaria's pickups: one base class per statinfo bonus type, as
// GetBonus (ORB.EXE 0x17ee1) handles them. Statics.zs (generated) gives each
// placed item its art.
class ODLItem : Inventory
{
	int bonustype;
	Property BonusType: bonustype;

	Default
	{
		Inventory.PickupMessage "";
	}

	virtual bool Apply(Actor toucher) { return false; }

	override bool CanPickup(Actor toucher)
	{
		// Clear stale +ALWAYSPICKUP serialized in older saves.
		bAlwaysPickup = false;
		return Super.CanPickup(toucher);
	}

	override bool TryPickup(in out Actor toucher)
	{
		if (!toucher || !toucher.player || !Apply(toucher)) { return false; }
		GoAwayAndDie();
		return true;
	}
}

// 2 bread (4), 15 mutton (10), 3 health sphere (25): only when hurt or poisoned
class ODLFood : ODLItem
{
	int heal;
	Property Heal: heal;
	Default
	{
		Inventory.PickupSound "orb/snd17";
	}
	override bool Apply(Actor toucher) { return ODLPlayerStatus.Heal(toucher, heal); }
}
class ODLBread : ODLFood { Default { ODLFood.Heal 4; ODLItem.BonusType 2; } }
class ODLMutton : ODLFood { Default { ODLFood.Heal 10; ODLItem.BonusType 15; } }
class ODLHealthSphere : ODLFood { Default { ODLFood.Heal 25; ODLItem.BonusType 3; Inventory.PickupSound "orb/snd18"; } }

// 4/5: keys 1 and 2 (locks 4 and 5)
class ODLKey1 : YellowKey { Default { Inventory.PickupSound "orb/snd08"; } }
class ODLKey2 : BlueKey { Default { Inventory.PickupSound "orb/snd08"; } }

// 6-9: coin 100, gem 500, pendant 1000, ruby encrusted skull 5000
class ODLTreasure : Score
{
	Default
	{
		+COUNTITEM
		+Inventory.NEVERLOCAL
		Inventory.PickupMessage "";
	}
}
class ODLCoin : ODLTreasure { Default { Inventory.Amount 100; Inventory.PickupSound "orb/snd19"; } }
class ODLGem : ODLTreasure { Default { Inventory.Amount 500; Inventory.PickupSound "orb/snd1a"; } }
class ODLPendant : ODLTreasure { Default { Inventory.Amount 1000; Inventory.PickupSound "orb/snd1b"; } }
class ODLRubySkull : ODLTreasure { Default { Inventory.Amount 5000; Inventory.PickupSound "orb/snd23"; } }

// 10 mana pouch (8), 11 the pouch an enemy drops (4): only below the maximum
class ODLManaItem : ODLItem
{
	int mana;
	Property Mana: mana;
	Default { Inventory.PickupSound "orb/snd15"; }
	override bool Apply(Actor toucher)
	{
		let m = toucher.FindInventory("ODLMana");
		int maxm = m ? m.MaxAmount : 100;
		if (m && m.Amount >= maxm) { return false; }
		toucher.GiveInventory("ODLMana", mana);
		return true;
	}
}
class ODLManaPouch : ODLManaItem { Default { ODLManaItem.Mana 8; ODLItem.BonusType 10; } }
class ODLManaDrop : ODLManaItem
{
	Default { ODLManaItem.Mana 4; ODLItem.BonusType 11; }
	States { Spawn: O001 B -1; Stop; } // sprite 27
}

// 18 boom staff, 12 inflictor, 13 death wand, 14 unsummoner: taken unless
// already owned with full magic (or crystals)
class ODLWeaponItem : ODLItem
{
	Class<Weapon> weapon;
	Property Weapon: weapon;
	Default { Inventory.PickupSound "orb/snd14"; }
	override bool Apply(Actor toucher)
	{
		if (toucher.FindInventory(weapon))
		{
			let w = GetDefaultByType(weapon);
			let a = toucher.FindInventory(w.AmmoType1);
			if (a && a.Amount >= a.MaxAmount) { return false; }
			toucher.GiveInventory(w.AmmoType1, w.AmmoGive1);
			return true;
		}
		toucher.GiveInventory(weapon, 1);
		if (!ODLPlayerStatus.IsBrewed(toucher)) { toucher.player.PendingWeapon = Weapon(toucher.FindInventory(weapon)); }
		return true;
	}
}
class ODLBoomStaffItem : ODLWeaponItem { Default { ODLWeaponItem.Weapon "ODLBoomStaff"; ODLItem.BonusType 18; } }
class ODLStaffDrop : ODLBoomStaffItem { States { Spawn: O001 C -1; Stop; } } // sprite 28
class ODLInflictorItem : ODLWeaponItem { Default { ODLWeaponItem.Weapon "ODLInflictor"; ODLItem.BonusType 12; } }
class ODLDeathWandItem : ODLWeaponItem { Default { ODLWeaponItem.Weapon "ODLDeathWand"; ODLItem.BonusType 13; Inventory.PickupSound "orb/snd1c"; } }
class ODLUnsummonerItem : ODLWeaponItem { Default { ODLWeaponItem.Weapon "ODLUnsummoner"; ODLItem.BonusType 14; Inventory.PickupSound "orb/snd1c"; } }

// 16 life scroll: +1 life, +99 health (up to 200), +25 magic; counts as treasure
class ODLLifeScroll : ODLItem
{
	Default { +COUNTITEM ODLItem.BonusType 16; Inventory.PickupSound "orb/snd17"; }
	override bool Apply(Actor toucher)
	{
		ODLPlayerStatus.Heal(toucher, 99);
		toucher.GiveInventory("ODLMana", 25);
		LifeHandler.GiveLife(toucher);
		return true;
	}
}

// 17 poison mushroom: poisons whoever treads on it
class ODLPoisonMushroom : ODLItem
{
	Default { ODLItem.BonusType 17; Inventory.PickupSound "orb/snd19"; }
	override bool Apply(Actor toucher) { ODLPlayerStatus.Poison(toucher); return true; }
}

// 19 heroic brew, 20 invisibility ring, 23 mermaid artefact: 30 s each, cumulative
class ODLArtefact : ODLItem
{
	Default { Inventory.PickupSound "orb/snd1c"; }
}
class ODLHeroicBrew : ODLArtefact
{
	Default { ODLItem.BonusType 19; }
	override bool Apply(Actor toucher)
	{
		let s = ODLPlayerStatus.Get(toucher);
		s.invincible += ODLPlayerStatus.ARTEFACT;
		toucher.player.PendingWeapon = Weapon(toucher.FindInventory("ODLMace"));
		return true;
	}
}
class ODLInvisibilityRing : ODLArtefact
{
	Default { ODLItem.BonusType 20; }
	override bool Apply(Actor toucher) { ODLPlayerStatus.Get(toucher).invisible += ODLPlayerStatus.ARTEFACT; return true; }
}
class ODLMermaidArtefact : ODLArtefact
{
	Default { ODLItem.BonusType 23; Inventory.PickupSound "orb/snd15"; }
	override bool Apply(Actor toucher) { ODLPlayerStatus.Get(toucher).air += ODLPlayerStatus.ARTEFACT; return true; }
}

// 21 skull pack: magic maximum 200, +25 magic, +50 health (up to 200)
class ODLSkullPack : ODLItem
{
	Default { ODLItem.BonusType 21; Inventory.PickupSound "orb/snd15"; }
	override bool Apply(Actor toucher)
	{
		let m = ODLMana(toucher.FindInventory("ODLMana"));
		if (m && m.MaxAmount >= 200 && m.Amount >= 200 && toucher.health >= 200) { return false; }
		if (!m) { m = ODLMana(toucher.GiveInventoryType("ODLMana")); m.Amount = 0; }
		m.MaxAmount = 200;
		toucher.GiveInventory("ODLMana", 25);
		ODLPlayerStatus.Heal(toucher, 50);
		return true;
	}
}

// 22 soul crystal: Unsummoner ammunition, up to 20
class ODLSoulCrystal : ODLItem
{
	Default { ODLItem.BonusType 22; Inventory.PickupSound "orb/snd15"; }
	override bool Apply(Actor toucher)
	{
		let c = toucher.FindInventory("ODLSoul");
		if (c && c.Amount >= c.MaxAmount) { return false; }
		toucher.GiveInventory("ODLSoul", 1);
		return true;
	}
}
