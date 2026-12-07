#!/usr/bin/env python3
"""Orb's cloud maps, made by ORB.EXE's own code under unicorn.

The cloud ceiling (span mode 6, 0x1293c) doesn't draw the sky's pages: it
samples a 256x256 map at segment 0x27d6, 64 texels a tile, that 0x126a8
builds per level: srand(header word 15), a midpoint-displacement plasma
(0x1229b), two 3x3 smoothing passes, then a colour ramp picked by header
word 18 from the table at DS:0x124a. Texel 0xff is a gap (the sky shows).
The header words are read from plane 2 (segment at DS:-0x79b8), area set k
being words +10k (the byte at DS:0x7980 holds 10k).

  clouds(header, area=0) -> 65536 palette indices (row-major, y then x)
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import emu  # noqa: E402

CS = 0x107D          # 0x126a8 = CS:0x1ED8
GEN = 0x1ED8
PLANE2 = 0x8000      # a scratch segment for plane 2's header row
CLOUDSEG = 0x27D6
RET_CS, RET_IP = 0x0F00, 0x0000   # a far return address that stops the run


def clouds(header, area=0, exe=None):
    exe = exe or emu.Exe()
    exe.reset_data()
    uc = exe.uc
    words = list(header[:64]) + [0] * max(0, 64 - len(header))
    uc.mem_write(PLANE2 * 16, struct.pack("<64H", *[w & 0xFFFF for w in words[:64]]))
    exe.w(-0x79B8, PLANE2)
    exe.b(0x7980, 10 * area)
    uc.mem_write(CLOUDSEG * 16, bytes(65536))
    # far call: push the stop address as the return CS:IP
    sp = 0xFFF0 - 4
    uc.mem_write(0x9000 * 16 + sp, struct.pack("<2H", RET_IP, RET_CS))
    from unicorn.x86_const import UC_X86_REG_SP
    exe.run(CS, GEN, (RET_CS * 16 + RET_IP) - CS * 16, {UC_X86_REG_SP: sp}, limit=400_000_000)
    return uc.mem_read(CLOUDSEG * 16, 65536)


if __name__ == "__main__":
    import sys
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).parent))
    import wolfdata
    import orbdata
    from PIL import Image
    run = Path(sys.argv[1])
    slot, area, out = int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    maps = wolfdata.read_maps((run / "MAPHEAD.ODL").read_bytes(), (run / "GAMEMAPS.ODL").read_bytes())
    m = maps[slot]
    data = clouds(m.planes[2][:64], area)
    image = (run / "ORB.ODL").read_bytes()
    pal6 = orbdata.palette(image)
    pal = [v * 4 for v in pal6]
    im = Image.new("P", (256, 256))
    im.putpalette(pal)
    im.putdata(bytes(data))
    im.save(out)
    print(m.name, "gaps", sum(1 for b in data if b == 0xFF))
