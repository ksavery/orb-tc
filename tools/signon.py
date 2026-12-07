#!/usr/bin/env python3
"""Orb's sign-on screen: ORB.EXE copies a 320x200 picture from segment
0x38a7 (load image offset 0x38a70) to the screen at start-up
(VL_MemToScreen call at 0x587b), as Wolf3D does with its linked-in
SIGNON. Writes it as a PNG in Orb's palette.

usage: signon.py RUNDIR OUT.png [--planar]
"""
import sys
import zipfile
from pathlib import Path

from PIL import Image

OFFSET = 0x38A70


def palette(run):
    pal_path = run / "ODL.pal"
    if pal_path.is_file():
        text = pal_path.read_text()
    else:
        text = zipfile.ZipFile(run / "Orb-data.pk3").read("Data/Palettes/ODL.pal").decode()
    rows = text.split("\n")[3:259]
    out = []
    for row in rows:
        out += [int(v) for v in row.split()]
    return out


def signon(run, linear=True):
    data = (run / "ORB.ODL").read_bytes()[OFFSET:OFFSET + 64000]  # stored linear, not planar
    if linear:
        pixels = bytes(data)
    else:
        # VGA unchained: plane p holds the pixels with x % 4 == p
        px = bytearray(64000)
        for p in range(4):
            for y in range(200):
                for xb in range(80):
                    px[y * 320 + xb * 4 + p] = data[p * 16000 + y * 80 + xb]
        pixels = bytes(px)
    img = Image.new("P", (320, 200))
    img.putpalette(palette(run))
    img.putdata(pixels)
    return img


if __name__ == "__main__":
    run = Path(sys.argv[1])
    signon(run, linear="--planar" not in sys.argv).save(sys.argv[2])
