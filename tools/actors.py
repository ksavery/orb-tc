"""Orb of Dilaaria's enemies, read from ORB.EXE: state chains per class with
the sprites DrawScaleds really draws (tools/emu.py), so they can be named,
checked against the art and turned into ZScript (tools/genactors.py).

  actors.py report            text report of every class/variant
  actors.py sheet OUT.png     contact strips: one row per class/variant

Class = obclass - 3. Sources (load image offsets):
  SpawnStand 0x1b1db (stand state, speed), SpawnPatrol 0x1b766,
  FirstSighting 0x16e0a (chase state), T_Chase 0x1bf9c (attacks 0x1c090,
  melee 0x1be4b), DamageActor 0x16928 (pain sprite in ob->temp),
  KillActor 0x163bd (death frames in ob->temp2) + 0x1c793 (dead sprite).
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import emu

ROOT = Path(__file__).resolve().parent.parent
DSB = 0x52400

FUNCS = {  # think/action offsets in segment 0x1a7b
    0x168b: "T_Stand", 0x17ec: "T_Chase", 0x2283: "T_Path", 0x261a: "A_Shoot",
    0x2396: "A_Missile", 0x27b1: "A_Bite", 0x1fe3: "A_DeathFrame", 0x169b: "T_Melee",
    0x1cd9: "T_MonkWalk", 0x1ebb: "T_MonkStand", 0x1ca2: "T_RatRun", 0x0512: "T_Projectile",
    0x05a2: "T_Projectile2", 0x0498: "A_Smoke", 0x0005: "A_Remove", 0x1243: "A_BossDeath",
    0x0964: "T_Hidden", 0x088e: "A_Emerge", 0x0945: "A_Hide", 0x09f7: "A_Stomp", 0x0e8a: "T_Wraith",
}

# Per class (obclass-3): entry states and parameters decoded from the switches above.
# stand/chase/attack/melee are state offsets in DS; pain/dead absolute sprites;
# deathframes = ob->temp2 set by KillActor.
CLASSES = {
    0: dict(name="Warrior", chase=0x171c, attack=0x16ec, pain=0x94, deathframes=6, dead=0x9b),
    1: dict(name="Karkass", chase=0x171c, attack=0x19dc, pain=0x13d, deathframes=4, dead=0x142),
    2: dict(name="Guardian", chase=0x171c, attack=0x1a4c, pain=0xe6, deathframes=4, dead=None),
    3: dict(name="Sentry", chase=0x171c, melee=0x198c, deathframes=3, dead=None),
    4: dict(name="Serpa", chase=0x171c, attack=0x1a0c, pain=0x10f, deathframes=8, dead=0x118),
    5: dict(name="Monk/Rat"),
    6: dict(name="Araknemon", chase=0x171c, attack=0x18fc, melee=0x191c, deathframes=5, dead=None),
    7: dict(name="Wraith", stand=0x1d4c, chase=0x1d5c, attack=0x1dfc, deathstate=0x1dcc),
    8: dict(name="Wyvern", chase=0x1ccc, attack=0x1c9c, pain=None, deathframes=5, dead=0x1c0),
    9: dict(name="Kirapter", chase=0x1ccc, attack=0x1d1c, melee=0x1d1c, deathframes=6, dead=0x1e2),
    10: dict(name="Wippen", stand=0x17ec, deathframes=4, dead=None),
    11: dict(name="Slug", chase=0x196c, attack=0x18bc, melee=0x188c, pain=0x203, deathframes=6, dead=0x20a),
    12: dict(name="Reccah?", stand=0x193c, chase=0x196c, attack=0x194c, deathframes=4, dead=0x23c),
    13: dict(name="Orcus", chase=0x1bfc, melee=0x1c3c, deathframes=4, dead=0x30a),
    14: dict(name="Boss14", chase=0x1b6c, attack=0x1bcc, deathframes=5, dead=0x31b),
    15: dict(name="Boss15", chase=0x1b6c, attack=0x1e7c, deathframes=3, dead=0x325),
    16: dict(name="Nekrodaemon", chase=0x1f1c, attack=0x1f3c, deathframes=6, dead=0x339),
    17: dict(name="Boss17", chase=0x1f6c, attack=0x1fcc, deathstate=0x17cc, deathframes=8),
    18: dict(name="Boss18", chase=0x1b6c, attack=0x1e3c, deathframes=4, dead=0x384),
    19: dict(name="Boss19", chase=0x1b6c, attack=0x1eac, deathframes=7, dead=0x364),
    20: dict(name="Boss20", chase=0x1b6c, attack=0x1efc, attack2=0x1ecc, deathstate=0x17dc, deathframes=15, dead=0x3a8),
    23: dict(name="Boss23", chase=0x1f6c, attack=0x1fec, deathstate=0x17bc, deathframes=6, dead=0x356),
}
VARIANTS = {2: [0, 8], 3: [0, 6], 5: [2, 3], 6: [0, 7], 10: [4, 5], 12: [0]}


def state(img, off):
    rot, shape, tics, tho, ths, aco, acs, nxt = struct.unpack_from("<hhhHHHHH", img, DSB + off)
    return dict(off=off, rot=rot, shape=shape, tics=tics, think=tho if ths else 0,
                action=aco if acs else 0, next=nxt)


def chain(img, start, limit=24):
    out, seen, off = [], set(), start
    while off and off not in seen and len(out) < limit:
        seen.add(off)
        s = state(img, off)
        out.append(s)
        off = s["next"]
    return out


def fname(f):
    return FUNCS.get(f, "%04x" % f) if f else "-"


def resolve(exe, cls, variant, shape, temp=0):
    if shape <= 0:
        return shape
    return shape + emu.sprite_offset(exe, cls + 3, variant, temp, shape)


def report():
    exe = emu.Exe()
    img = exe.image
    for cls, info in sorted(CLASSES.items()):
        for var in VARIANTS.get(cls, [0]):
            print(f"== class {cls} variant {var}: {info['name']}")
            for key in ("stand", "chase", "attack", "attack2", "melee", "deathstate"):
                if key not in info and not (key == "stand"):
                    continue
                start = info.get(key, 0x177c if key == "stand" else None)
                if start is None:
                    continue
                parts = []
                for s in chain(img, start):
                    spr = resolve(exe, cls, var, s["shape"])
                    parts.append(f"{s['off']:x}:{'R' if s['rot'] else ''}{spr}/{s['tics']}"
                                 f"{'' if not s['think'] else ' t=' + fname(s['think'])}"
                                 f"{'' if not s['action'] else ' a=' + fname(s['action'])}")
                print(f"  {key:10} " + " | ".join(parts))
            if "deathframes" in info and "deathstate" not in info:
                frames = [resolve(exe, cls, var, 149, t) for t in range(info["deathframes"])]
                print(f"  death      {frames} dead {info.get('dead')}")


def sheet(out):
    from PIL import Image, ImageDraw
    import wolfdata
    vs = wolfdata.VSwap((ROOT / "run/VSWAP.ODL").read_bytes())
    pal = [tuple(map(int, l.split())) for l in (ROOT / "run/ODL.pal").read_text().split("\n")[3:259]]
    exe = emu.Exe()
    img = exe.image
    rows = []
    for cls, info in sorted(CLASSES.items()):
        for var in VARIANTS.get(cls, [0]):
            sprites = []
            for key in ("stand", "chase", "attack", "melee"):
                start = info.get(key, 0x177c if key == "stand" else None)
                if start:
                    sprites += [resolve(exe, cls, var, s["shape"]) for s in chain(img, start)][:6]
            if "deathframes" in info:
                sprites += [resolve(exe, cls, var, 149, t) for t in range(info["deathframes"])]
            rows.append((f"{cls}/{var} {info['name']}", sprites))
    cell = 48
    im = Image.new("RGB", (160 + cell * 26, cell * len(rows)), (40, 40, 56))
    d = ImageDraw.Draw(im)
    for r, (label, sprites) in enumerate(rows):
        d.text((4, r * cell + 18), label, fill=(255, 255, 0))
        for c, s in enumerate(sprites[:26]):
            if not (0 <= s < vs.sound_start - vs.sprite_start):
                continue
            px = vs.sprite(s)
            if not px:
                continue
            spr = Image.new("RGBA", (64, 64))
            for y in range(64):
                for x in range(64):
                    if px[y][x] is not None:
                        spr.putpixel((x, y), pal[px[y][x]] + (255,))
            im.paste(spr.resize((cell, cell)), (160 + c * cell, r * cell), spr.resize((cell, cell)))
            d.text((160 + c * cell + 2, r * cell + 2), str(s), fill=(255, 255, 255))
    im.save(out)
    print(out)


if __name__ == "__main__":
    if sys.argv[1] == "report":
        report()
    else:
        sheet(sys.argv[2])
