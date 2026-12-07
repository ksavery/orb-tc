// Orb of Dilaaria's weapons (ORB.EXE attackinfo DS:0x1376: 6 tics a frame;
// T_Attack 0x1971e, GunAttack 0x1947b, KnifeAttack 0x193a4). Magic weapons
// use one magic point a shot, the Unsummoner a soul crystal.
class ODLWeapon : ClassicWeapon
{
	Default
	{
		Weapon.AmmoUse 1;
		Weapon.AmmoGive 6; // GiveWeapon (0x17dce): 6 magic, the Unsummoner 3 crystals
		+Weapon.NOAUTOFIRE
		+ClassicWeapon.NOREFIRE
		Inventory.PickupSound "orb/snd14";
	}

	// Heroic Brew: only the mace (0x17b70)
	override bool CheckAmmo(int fireMode, bool autoSwitch, bool requireAmmo, int ammocount)
	{
		if (!(self is "ODLMace") && ODLPlayerStatus.IsBrewed(owner)) { return false; }
		return Super.CheckAmmo(fireMode, autoSwitch, requireAmmo, ammocount);
	}

	// The staff and the wand (GunAttack 0x19591): the enemy nearest the centre
	// of view; damage by distance in tiles, far shots can miss
	action void A_OrbHitscan(Sound snd)
	{
		A_StartSound(snd, CHAN_WEAPON);
		if (!invoker.DepleteAmmo(false, true)) { return; }
		A_AlertMonsters();

		FTranslatedLineTarget t;
		double slope = AimLineAttack(angle, 2048, t, 0, ALF_CHECK3D);
		Actor victim = t.linetarget;
		if (!victim) { return; }

		Vector2 d = Vec2To(victim);
		int dist = int(max(abs(d.x), abs(d.y)) / 64);
		int damage;
		if (dist < 2) { damage = GameHandler.WolfRandom() / 4; }
		else if (dist < 4) { damage = GameHandler.WolfRandom() / 6; }
		else
		{
			if (GameHandler.WolfRandom() / 12 < dist) { return; }
			damage = GameHandler.WolfRandom() / 6;
		}
		victim.DamageMobj(self, self, damage, 'Hitscan', DMG_THRUSTLESS);
	}

	action void A_OrbShootMissile(Class<Actor> missile, Sound snd)
	{
		A_StartSound(snd, CHAN_WEAPON);
		if (!invoker.DepleteAmmo(false, true)) { return; }
		A_AlertMonsters();
		SpawnPlayerMissile(missile, angle, 0, 0, -8, null, true, false);
	}

	// Rapid fire: back to the firing frame while fire is held and magic lasts
	action state A_OrbRepeat()
	{
		if (player && (player.cmd.buttons & BT_ATTACK) && invoker.CheckAmmo(PrimaryFire, false, true)) { return ResolveState("Hold"); }
		return null;
	}
}

class ODLMace : ODLWeapon
{
	Default
	{
		Tag "Mace";
		Weapon.AmmoUse 0;
		Weapon.AmmoGive 0;
		Weapon.SelectionOrder 5;
		Weapon.SlotNumber 1;
		+Weapon.MELEEWEAPON
		+Weapon.WIMPY_WEAPON
		+Weapon.NOALERT
	}

	// KnifeAttack (0x193a4): the nearest enemy in view within 1.5 tiles,
	// random >> 3, Heroic Brew random >> 1
	action void A_OrbMace()
	{
		FTranslatedLineTarget t;
		AimLineAttack(angle, 96, t);
		Actor victim = t.linetarget;
		if (!victim) { return; }
		int damage = GameHandler.WolfRandom() >> (ODLPlayerStatus.IsBrewed(self) ? 1 : 3);
		victim.DamageMobj(self, self, damage, 'Melee', DMG_THRUSTLESS);
		A_StartSound("orb/snd3e", CHAN_WEAPON);
	}

	States
	{
		Spawn:
			TNT1 A -1;
			Stop;
		Ready:
			OMAC A 1 A_WeaponReady();
			Loop;
		Fire:
			OMAC B 3;
			OMAC C 3 A_OrbMace();
			OMAC D 3;
			OMAC E 3;
			Goto Ready;
	}
}

class ODLBoomStaff : ODLWeapon
{
	Default
	{
		Tag "Boom Staff";
		Weapon.AmmoType "ODLMana";
		Weapon.SelectionOrder 4;
		Weapon.SlotNumber 2;
	}

	States
	{
		Spawn:
			O001 C -1; // sprite 28
			Stop;
		Ready:
			OSTF A 1 A_WeaponReady();
			Loop;
		Fire:
			OSTF B 3;
			OSTF C 3 Bright A_OrbHitscan("orb/snd10");
			OSTF D 3;
			OSTF E 3;
			Goto Ready;
	}
}

class ODLInflictor : ODLWeapon
{
	Default
	{
		Tag "The Inflictor";
		Weapon.AmmoType "ODLMana";
		Weapon.SelectionOrder 3;
		Weapon.SlotNumber 3;
	}

	States
	{
		Spawn:
			O001 D -1;
			Stop;
		Ready:
			OINF A 1 A_WeaponReady();
			Loop;
		Fire:
			OINF B 3;
		Hold:
			OINF C 3 A_OrbShootMissile("ODLBolt", "orb/snd11");
			OINF D 3 A_OrbRepeat();
			OINF E 3;
			Goto Ready;
	}
}

class ODLDeathWand : ODLWeapon
{
	Default
	{
		Tag "Death Wand";
		Weapon.AmmoType "ODLMana";
		Weapon.SelectionOrder 2;
		Weapon.SlotNumber 4;
	}

	States
	{
		Spawn:
			O001 E -1;
			Stop;
		Ready:
			OWND A 1 A_WeaponReady();
			Loop;
		Fire:
			OWND B 3;
		Hold:
			OWND C 3 Bright A_OrbHitscan("orb/snd07");
			OWND D 3 Bright { A_OrbHitscan("orb/snd07"); return A_OrbRepeat(); }
			OWND E 3;
			Goto Ready;
	}
}

class ODLUnsummoner : ODLWeapon
{
	Default
	{
		Tag "The Unsummoner";
		Weapon.AmmoType "ODLSoul";
		Weapon.AmmoGive 3;
		Weapon.SelectionOrder 1;
		Weapon.SlotNumber 5;
	}

	States
	{
		Spawn:
			O001 F -1;
			Stop;
		Ready:
			OUNS A 1 A_WeaponReady();
			Loop;
		Fire:
			OUNS B 3;
			OUNS C 3;
			OUNS D 3 Bright A_OrbShootMissile("ODLUnsummonOrb", "orb/snd50");
			OUNS E 3;
			Goto Ready;
	}
}

// The Inflictor's bolt (obclass 0x1e, speed 0x8000): random / 4 within ten
// tiles of the player, random / 5 beyond: hardly weaker with distance
class ODLBolt : Actor
{
	Default
	{
		PROJECTILE;
		Speed 64;
		Radius 8;
		Height 8;
		Damage 0;
		+BRIGHT
	}

	override int SpecialMissileHit(Actor victim)
	{
		if (victim == target || victim.player) { return 1; }
		if (!victim.bShootable) { return 1; }
		Vector2 dv = target ? Vec2To(target) : (0, 0);
		double dist = max(abs(dv.x), abs(dv.y)) / 64;
		victim.DamageMobj(self, target, GameHandler.WolfRandom() / (dist < 10 ? 4 : 5), 'Bolt', DMG_THRUSTLESS);
		return 0;
	}

	States
	{
		Spawn:
			OBLT A 3 Bright;
			Loop;
		Death:
			TNT1 A 0;
			Stop;
	}
}

// The Unsummoner's orb (obclass 0x1f): bursts on whatever it meets; everything
// within a tile takes (3 - distance in tiles) * 35 + random / 8 (0x1aae5), and
// lesser creatures killed so are unsummoned, gone without a corpse
class ODLUnsummonOrb : Actor
{
	Default
	{
		PROJECTILE;
		Speed 43;
		Radius 8;
		Height 16;
		Damage 0;
		DeathSound "orb/snd51";
		+BRIGHT
	}

	override int SpecialMissileHit(Actor victim)
	{
		// Bursts on the living only: corpses and things on the floor are solid
		// with no height in the TC and would set it off (as AReyeP's fireballs did)
		return victim == target || victim.player || !victim.bShootable || victim.health <= 0 ? 1 : 0;
	}

	void A_Unsummon()
	{
		Vector2 grid = ParsedMap.CoordsToGrid(pos.xy);
		BlockThingsIterator it = BlockThingsIterator.Create(self, 128);
		while (it.Next())
		{
			Actor mo = it.thing;
			if (!mo || !mo.bShootable || mo.player || mo.health <= 0) { continue; }
			Vector2 g = ParsedMap.CoordsToGrid(mo.pos.xy);
			int dist = int(max(abs(g.x - grid.x), abs(g.y - grid.y)));
			if (dist > 1) { continue; }
			int damage = (3 - dist) * 35 + (GameHandler.WolfRandom() >> 3);
			let e = ODLEnemy(mo);
			if (e && !e.bBoss) { e.unsummoned = true; }
			mo.DamageMobj(self, target, damage, 'Unsummon', DMG_THRUSTLESS);
			if (e && e.health > 0) { e.unsummoned = false; }
		}
	}

	States
	{
		Spawn:
			OUOR ABCD 3 Bright;
			Loop;
		Death:
			OEX3 A 3 Bright A_Unsummon();
			OEX3 BC 3 Bright;
			Stop;
	}
}
