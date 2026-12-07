"""Generate Orb of Dilaaria's enemies (Scripts/Orb/Enemies.zs) from ORB.EXE.

Every number comes from the EXE (tools/actors.py documents where); this file
holds the per-class wiring the switches encode, and turns the state chains
into ZScript on the TC's Wolf3D AI (ClassicNazi: A_NaziChase, A_NaziShoot,
patrols, doors). Sprite pages get per-creature names (sprite_names(), used by
tools/gendefs.py for Data/GraphicMaps/ODL.txt).

Tics: the EXE's 70 Hz tics are halved for the engine's 35 Hz.
Speed: Wolf3D units / 512 (the TC's own guards: 512*3 → Speed 3).

usage: genactors.py   (needs run/ORB.ODL; tools/.venv for unicorn)
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import actors
import emu

ROOT = Path(__file__).resolve().parent.parent
DSB = 0x52400
HP = DSB + 0x1524  # starthitpoints[4][21]
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]"


def hitpoints(img, cls):
    if cls == 23:  # Wersin's second form: twice his first form's (0x1bcae)
        return [2 * struct.unpack_from("<h", img, HP + 42 * s + 2 * 17)[0] for s in range(4)]
    return [struct.unpack_from("<h", img, HP + 42 * s + 2 * cls)[0] for s in range(4)]


# Per creature: class, variant, sprite prefix, and what the EXE's switches give it.
#  speed: SpawnStand/SpawnPatrol base (512, 1500 for classes 8/9, 0x300 monks,
#  0x600 rats); mult: FirstSighting's chase multiplier; sight/death: SD sound numbers
#  (FirstSighting 0x16e0a, A_DeathScream 0x1b9f3); points: KillActor 0x1671a.
#  attack/melee/stand/chase: state offsets (T_Chase 0x1c090 / 0x1be4b);
#  pain: DamageActor sprite; deathframes/dead: KillActor + 0x1c793;
#  missile: projectile class for A_Missile (0x1cb46); bite: (chance out of 256,
#  damage = random >> shift, or random / -shift when negative, effect 1 = poison)
#  for A_Bite (0x1cf61); drop: KillActor drop (0x16293).
CREATURES = [
    dict(cls=0, var=0, name="Warrior", prefix="OWAR", points=100, mult=3, sight=0x0d, death=0x13,
         attack=0x16ec, pain=148, deathframes=6, dead=155, drop="Staff"),
    dict(cls=1, var=0, name="Karkass", prefix="OKAR", points=400, mult=5, sight=0x38, death=0x39,
         attack=0x19dc, pain=317, deathframes=4, dead=322, missile="ODLQuickFireball", drop="Mana"),
    dict(cls=2, var=0, name="Guardian", prefix="OGUA", points=500, mult=4, sight=0x29, death=0x2e,
         attack=0x1a4c, pain=230, deathframes=4, dead=235, missile="ODLQuickFireball", drop="Mana"),
    dict(cls=2, var=8, name="Paishkyn", prefix="OPAI", points=500, mult=4, sight=0x29, death=0x2e,
         attack=0x1a4c, pain=759, deathframes=4, dead=764, missile="ODLQuickFireball", drop="Mana"),
    dict(cls=3, var=0, name="Sentry", prefix="OSEN", points=200, mult=2, sight=0x1f, death=0x06,
         melee=0x198c, bite=(180, 4, 0), deathframes=3, dead=194, drop="Sentry"),
    dict(cls=3, var=6, name="Ferox", prefix="OFER", points=0, mult=2, sight=0x1f, death=0x06,
         melee=0x183c, bite=(180, 6, 0), deathframes=5, dead=688),
    dict(cls=4, var=0, name="Serpa", prefix="OSER", points=700, mult=3, sight=0x48, death=0x2a,
         attack=0x1a0c, pain=271, deathframes=8, dead=280, drop="Mana"),
    dict(cls=6, var=0, name="Araknemon", prefix="OARA", points=200, mult=3, sight=0x32, death=0x1e,
         attack=0x18fc, melee=0x191c, farattack=True, bite=(180, 4, 1), deathframes=5, dead=366,
         missile="ODLWeb"),
    dict(cls=6, var=7, name="WebLord", prefix="OWEB", points=200, mult=3, sight=0x32, death=0x1e,
         attack=0x18fc, melee=0x191c, farattack=True, bite=(180, 4, 1), pain=405, deathframes=3,
         dead=404, missile="ODLWeb", missile2="ODLQuickFireball"),
    dict(cls=7, var=0, name="Wraith", prefix="OWRA", points=300, mult=2, sight=0x64, death=0x65,
         stand=0x1d4c, chase=0x1d5c, attack=0x1dfc, wraith=True),
    dict(cls=8, var=0, name="Wyvern", prefix="OWYV", points=300, mult=2, sight=0x4a, death=0x4b,
         speed=1500, chase=0x1ccc, attack=0x1c9c, painstate=0x1d0c, deathframes=5, dead=448,
         missile="ODLFireball"),
    dict(cls=9, var=0, name="Kirapter", prefix="OKIR", points=200, mult=2, sight=0x4c, death=0x06,
         speed=1500, chase=0x1ccc, melee=0x1d1c, bite=(180, 4, 1), deathframes=6, dead=482),
    dict(cls=10, var=4, name="Flamus", prefix="OFLA", points=200, hidden=5, death=0x06,
         deathframes=6, dead=584, missile="ODLFireball"),
    dict(cls=10, var=5, name="Wippen", prefix="OWIP", points=200, hidden=1, death=0x06,
         bite=(180, 4, 0), deathframes=4, dead=597),
    dict(cls=11, var=0, name="Slug", prefix="OSLU", points=300, mult=4, sight=0x52, death=0x13,
         attack=0x18bc, melee=0x188c, farattack=True, bite=(210, -12, 0), pain=515, deathframes=6,
         dead=522, missile="ODLAxe"),
    dict(cls=12, var=0, name="Reccah", prefix="OREC", points=500, mult=6, sight=0x53, death=0x39,
         stand=0x193c, chase=0x196c, attack=0x194c, deathframes=4, dead=572, missile="ODLGreenFireball"),
    dict(cls=13, var=0, name="Orcus", prefix="OORC", points=15000, mult=0.5, sight=0x3d, death=0x3d,
         chase=0x1bfc, melee=0x1c3c, bite=(255, 2, 0), deathframes=4, dead=778, nokill=True),
    dict(cls=14, var=0, name="Yserbnira", prefix="OYSE", points=5000, mult=3, sight=0x2d, death=0x28,
         stand=0x1b5c, chase=0x1b6c, attack=0x1bcc, deathframes=5, dead=795, drop="Key1", boss=True,
         missile="ODLFireball"),
    dict(cls=15, var=0, name="Zaehylos", prefix="OZAE", points=5000, mult=3, sight=0x36, death=0x35,
         stand=0x1b5c, chase=0x1b6c, attack=0x1e7c, deathframes=3, dead=805, drop="Key1", boss=True,
         missile="ODLHammer", chance=8),
    dict(cls=16, var=0, name="Nekrodaemon", prefix="ONEK", points=2000, mult=3, sight=0x34, death=0x37,
         stand=0x1b5c, chase=0x1f1c, attack=0x1f3c, deathframes=6, dead=825, boss=True,
         missile="ODLNekroOrb", chance=2),
    dict(cls=17, var=0, name="Wersin", prefix="OWE1", points=5000, mult=3, sight=0x2b, death=0x2f,
         stand=0x1b5c, chase=0x1f6c, attack=0x1fcc, deathstate=0x17cc, deathframes=8, boss=True,
         becomes="ODLWersin2", missile="ODLFireball"),
    dict(cls=18, var=0, name="Somondre", prefix="OSOM", points=5000, mult=3, sight=0x42, death=0x43,
         stand=0x1b5c, chase=0x1b6c, attack=0x1e3c, deathframes=4, dead=900, drop="Key2", boss=True,
         missile="ODLSomondreOrb"),
    dict(cls=19, var=0, name="Mallus", prefix="OMAL", points=5000, mult=3, sight=0x40, death=0x3f,
         stand=0x1b5c, chase=0x1b6c, attack=0x1eac, deathframes=7, dead=868, drop="Key1", boss=True,
         missile="ODLFireball", chance=8),
    dict(cls=20, var=0, name="Dreko", prefix="ODRE", points=5000, mult=3, sight=0x41, death=0x44,
         stand=0x1b5c, chase=0x1b6c, attack=0x1efc, attack2=0x1ecc, deathstate=0x17dc, deathframes=15,
         dead=936, boss=True, missile="ODLFireball", chance=8),
    dict(cls=23, var=0, name="Wersin2", prefix="OWE2", points=5000, mult=3, sight=0x2b, death=0x2c,
         stand=0x1f6c, chase=0x1f6c, attack=0x1fec, deathstate=0x17bc, deathframes=6, dead=854,
         boss=True, victory=True, missile="ODLFireball"),
    dict(cls=5, var=2, name="Monk", prefix="OMON", points=0, speed=0x300, death=0x06, critter="monk",
         stand=0x1afc, chase=0x1a9c, deathframes=3, dead=641),
    dict(cls=5, var=3, name="Rat", prefix="ORAT", points=0, speed=0x600, death=0x06, critter="rat",
         stand=0x1b0c, chase=0x1b0c, deathframes=5, dead=726),
]

CHASE_DEFAULT = 0x171c
STAND_DEFAULT = 0x177c


class Frames:
    """Distinct (page, rotated) frames of one creature, lettered in order."""

    def __init__(self):
        self.order = []

    def letter(self, page, rotated):
        key = (page, rotated)
        if key not in self.order:
            self.order.append(key)
        i = self.order.index(key)
        if i >= len(LETTERS):
            raise SystemExit("too many frames")
        return LETTERS[i]


def resolve(exe, c, shape, temp=0):
    return shape + emu.sprite_offset(exe, c["cls"] + 3, c["var"], temp, shape)


def chain(img, start):
    return actors.chain(img, start, 16)


def tics(t):
    return max(1, round(t / 2)) if t > 0 else -1


def frame_lines(exe, c, fr, states, stop_offs, label_for_next, think_call, action_call):
    """ZScript lines for a chain; stops when 'next' reaches a state in stop_offs."""
    out = []
    for s in states:
        spr = resolve(exe, c, s["shape"])
        L = fr.letter(spr, bool(s["rot"]))
        n = tics(s["tics"])
        think = think_call(s["think"])
        act = action_call(s["action"])
        if think and n > 0:
            for k in range(n):
                body = think if not (k == 0 and act) else f"{act} {think}"
                out.append(f'\t\t\t"{c["prefix"]}" {L} 1 {{ {body} }}')
        else:
            out.append(f'\t\t\t"{c["prefix"]}" {L} {n}' + (f" {{ {act} }}" if act else ";"))
        if s["next"] in stop_offs:
            out.append(f"\t\t\tGoto {label_for_next(s['next'])};")
            return out
        if s["next"] == s["off"]:
            out.append("\t\t\tLoop;" if n > 0 else "\t\t\tStop;")
            return out
    out.append("\t\t\tGoto Chase;")
    return out


def creature_zs(exe, c, fr):
    img = exe.image
    cls = c["cls"]
    hp = hitpoints(img, cls)
    speed = c.get("speed", 512)
    chase_speed = speed * c.get("mult", 1) / 512
    name = "ODL" + c["name"]
    lines = [f"// class {cls} variant {c['var']}: {c['name']}",
             f"class {name} : ODLEnemy", "{", "\tDefault", "\t{"]
    lines += [f"\t\tHealth {hp[0]};", f"\t\tClassicBase.SkillHealth {', '.join(map(str, hp))};",
              f"\t\tClassicBase.ScoreAmount {c['points']};",
              f"\t\tSpeed {max(1, round(chase_speed))};", f"\t\tODLEnemy.PatrolSpeed {speed / 512:.2f};",
              f'\t\tClassicBase.BaseSprite "{c["prefix"]}";']
    if c.get("sight"):
        lines.append(f'\t\tSeeSound "orb/snd{c["sight"]:02x}";')
    if c.get("death") is not None:
        lines.append(f'\t\tDeathSound "orb/snd{c["death"]:02x}";')
    lines.append(f'\t\tAttackSound "orb/snd{0x31 if cls in (14, 17, 20, 23) else 0x30:02x}";')
    if c.get("missile"):
        lines.append(f'\t\tODLEnemy.Missile "{c["missile"]}";')
    if c.get("missile2"):
        lines.append(f'\t\tODLEnemy.Missile2 "{c["missile2"]}";')
    if c.get("bite"):
        ch, sh, eff = c["bite"]
        lines.append(f"\t\tODLEnemy.Bite {ch}, {sh}, {eff};")
        lines.append("\t\tMeleeRange 84;")  # T_Chase's melee check: within 0x15000 (1.3 tiles)
    if c.get("farattack"):
        lines.append("\t\t+ODLEnemy.FarAttack;")
    if c.get("drop"):
        lines.append(f'\t\tODLEnemy.Drop "{c["drop"]}";')
    if c.get("boss"):
        lines += ["\t\t+BOSS", "\t\tPainChance 0;"]
    if c.get("nokill"):
        lines.append("\t\t-COUNTKILL")
    if c.get("chance"):
        lines.append(f"\t\tODLEnemy.AttackChance {2 * c['chance']};")  # rnd < tics << n per 70 Hz tic
    if c.get("becomes"):
        lines.append(f'\t\tODLEnemy.Becomes "{c["becomes"]}";')
    if c.get("victory"):
        lines.append("\t\t+ODLEnemy.Victory;")
    if cls in (8, 9):
        lines += ["\t\t+FLOAT", "\t\t+NOGRAVITY"]
    if c.get("hidden"):
        lines.append(f"\t\tODLEnemy.Hidden {c['hidden']};")
    if c.get("critter"):
        lines += ["\t\t-COUNTKILL", f'\t\tODLEnemy.Critter "{c["critter"]}";']
    if c.get("wraith"):
        lines.append("\t\t+ODLEnemy.Wraith;")
    lines += ["\t}", "", "\tStates", "\t{"]

    think = lambda f: {0x17ec: "A_NaziChase();", 0x169b: "A_NaziChase();", 0x168b: "",
                       0x2283: "", 0x1cd9: "A_OrbWander();", 0x1ebb: "A_OrbWander();",
                       0x1ca2: "A_OrbWander();"}.get(f, "")
    action = lambda f: {0x261a: "A_OrbShoot();", 0x2396: "A_OrbMissile();", 0x27b1: "A_OrbBite();",
                        0x09f7: "A_OrbStomp();", 0x088e: "", 0x0945: ""}.get(f, "")

    stand = c.get("stand", STAND_DEFAULT)
    chase = c.get("chase", CHASE_DEFAULT)
    chase_states = chain(img, chase)
    chase_offs = {s["off"] for s in chase_states}
    goto = lambda off: "Chase" if off in chase_offs else "Chase"

    # Stand: the stand state's own frame (rotated), looking for the player
    st = chain(img, stand)[0]
    L = fr.letter(resolve(exe, c, st["shape"]), bool(st["rot"]))
    lines += ["\t\tSpawn.Stand:", f'\t\t\t"{c["prefix"]}" {L} 4 A_OrbLook();', "\t\t\tLoop;"]

    if c.get("hidden"):
        lines += hidden_states(exe, c, fr)
    else:
        # Chase (also the patrol walk: ClassicNazi's Spawn.Patrol uses frames A-D)
        lines.append("\t\tChase:")
        lines.append(f'\t\t\t"{c["prefix"]}" {fr.letter(resolve(exe, c, chase_states[0]["shape"]), bool(chase_states[0]["rot"]))} 0 A_OrbChaseStart();')
        lines += frame_lines(exe, c, fr, chase_states, {chase}, goto, think, action)
        if len(chase_states) and chase_states[-1]["next"] == chase:
            lines[-1] = "\t\t\tLoop;"

    for key, label in (("attack", "Missile"), ("attack2", "Missile2"), ("melee", "Melee")):
        if key in c:
            lines.append(f"\t\t{label}:")
            lines.append(f'\t\t\t"{c["prefix"]}" # 0 A_Stop();')
            lines += frame_lines(exe, c, fr, chain(img, c[key]), chase_offs, goto, think, action)

    if "pain" in c:
        L = fr.letter(c["pain"], False)
        lines += ["\t\tPain:", f'\t\t\t"{c["prefix"]}" {L} 5 A_Pain();', "\t\t\tGoto Chase;"]
    elif "painstate" in c:
        s = chain(img, c["painstate"])[0]
        L = fr.letter(resolve(exe, c, s["shape"]), False)
        lines += ["\t\tPain:", f'\t\t\t"{c["prefix"]}" {L} {tics(s["tics"])} A_Pain();', "\t\t\tGoto Chase;"]

    lines += death_states(exe, c, fr)
    lines += ["\t}", "}", ""]
    return lines


def hidden_states(exe, c, fr):
    """Flamus and Wippen (class 10): hidden until the player is close (T_Hidden
    0x1b114), rise a frame every 8 tics (A_Emerge 0x1b03e), Flamus spits a
    fireball at frame 4 and sinks back (A_Hide 0x1b0f5), Wippen bites at 3."""
    p = c["prefix"]
    base = resolve(exe, c, 573)
    up = [fr.letter(base + k, False) for k in range(5 if c["var"] == 4 else 4)]
    lines = ["\t\tChase:", f'\t\t\t"{p}" {up[0]} 4 A_OrbHiddenLook();', "\t\t\tLoop;", "\t\tEmerge:"]
    lines += [f'\t\t\t"{p}" {L} 4;' for L in up]
    if c["var"] == 4:
        lines += [f'\t\t\t"{p}" {up[-1]} 4 A_OrbMissile();']
        lines += [f'\t\t\t"{p}" {L} 3;' for L in reversed(up)]
        lines += ["\t\t\tGoto Chase;"]
    else:
        bite = fr.letter(resolve(exe, c, 589), False)
        lines += [f'\t\t\t"{p}" {bite} 4 A_OrbBite();', f'\t\t\t"{p}" {bite} 4 A_OrbStayUp();', "\t\t\tLoop;"]
    return lines


def death_states(exe, c, fr):
    p = c["prefix"]
    lines = ["\t\tDeath:", f'\t\t\t"{p}" # 0 A_OrbDie();']
    if c.get("wraith"):
        # The wraith fades back into nothing (0x1dcc: 408, 407, 406)
        for s in chain(exe.image, 0x1dcc)[:3]:
            L = fr.letter(resolve(exe, c, s["shape"]), False)
            lines.append(f'\t\t\t"{p}" {L} {tics(s["tics"])};')
        lines += ["\t\t\tStop;"]
        return lines
    if "deathstate" in c:
        s = chain(exe.image, c["deathstate"])[0]
        L = fr.letter(resolve(exe, c, s["shape"]), False)
        lines.append(f'\t\t\t"{p}" {L} {tics(s["tics"])};')
    frames = [resolve(exe, c, 149, t) for t in range(c["deathframes"])]
    for k, spr in enumerate(frames):
        L = fr.letter(spr, False)
        lines.append(f'\t\t\t"{p}" {L} 4' + (" A_DeathScream();" if k == 0 else ";"))
    if c.get("becomes"):
        lines.append(f'\t\t\t"{p}" {fr.letter(frames[-1], False)} 0 A_OrbBecome();')
        lines.append("\t\t\tStop;")
        return lines
    if c.get("dead"):
        L = fr.letter(c["dead"], False)
        lines += ["\t\tDead:", f'\t\t\t"{p}" {L} -1 A_OrbDead();', "\t\t\tStop;"]
    else:
        lines += ["\t\t\tStop;"]
    return lines


def build():
    exe = emu.Exe()
    zs = ["// Generated by tools/genactors.py from ORB.EXE; do not edit by hand.",
          "// Orb of Dilaaria's enemies. Behaviour code: Scripts/Orb/EnemyBase.zs.", ""]
    names = {}
    for c in CREATURES:
        fr = Frames()
        zs += creature_zs(exe, c, fr)
        for i, (page, rot) in enumerate(fr.order):
            L = LETTERS[i]
            if rot:
                for r in range(8):
                    names.setdefault(page + r, []).append(f"{c['prefix']}{L}{r + 1}")
            else:
                names.setdefault(page, []).append(f"{c['prefix']}{L}0")
    return "\n".join(zs), names


PROJECTILES = {  # prefix: (first page, frames, rotated, step)
    "OFB1": (869, 1, True, 0), "OFB2": (881, 1, True, 0), "OHAM": (806, 4, False, 1),
    "ONKO": (814, 2, False, 1), "OSMO": (905, 4, False, 1), "OAXE": (526, 3, True, 8),
    "OWEB": None, "OEX1": (949, 5, False, 1), "OEX2": (877, 4, False, 1), "OEX3": (954, 3, False, 1),
    "OEX4": (889, 4, False, 1), "OEX5": (779, 4, False, 1), "OBLD": (107, 4, False, 1),
    # The player's: Inflictor bolt, Unsummoner orb (A_Remove 0x1a7b5 / A_Smoke frame counts)
    "OBLT": (937, 1, True, 0), "OUOR": (945, 4, False, 1),
    # Weapons in hand: ready + four attack frames each (attackinfo DS:0x1376)
    "OMAC": (957, 5, False, 1), "OSTF": (962, 5, False, 1), "OINF": (967, 5, False, 1),
    "OWND": (972, 5, False, 1), "OUNS": (977, 5, False, 1),
}


def projectile_names(names):
    names.setdefault(326, []).append("OWBPA0")
    for prefix, spec in PROJECTILES.items():
        if not spec:
            continue
        first, count, rot, step = spec
        for k in range(count):
            page = first + k * step
            if rot:
                for r in range(8):
                    names.setdefault(page + r, []).append(f"{prefix}{LETTERS[k]}{r + 1}")
            else:
                names.setdefault(page, []).append(f"{prefix}{LETTERS[k]}0")


def sprite_names():
    _, names = build()
    projectile_names(names)
    return names


if __name__ == "__main__":
    zs, names = build()
    (ROOT / "Scripts/Orb/Enemies.zs").write_text(zs)
    print(f"{len(CREATURES)} creatures, {sum(len(v) for v in names.values())} sprite names")
