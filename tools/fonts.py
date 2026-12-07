#!/usr/bin/env python3
"""Orb's VGAGRAPH fonts (chunks 1-3; the help text's ^F1-^F3 pick them, ^F3
being the runes of the manual's first heading) as Wolf3D-format glyphs:
height word, 256 glyph offsets, 256 widths, then a byte a pixel.

  glyphs(chunk) -> (height, {char: PIL image (L, 255 where set)})
"""
import struct
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
import vgagraph  # noqa: E402


def glyphs(data):
    height, = struct.unpack_from("<H", data, 0)
    offsets = struct.unpack_from("<256H", data, 2)
    widths = data[2 + 512:2 + 512 + 256]
    out = {}
    for c in range(256):
        w = widths[c]
        if not w:
            continue
        im = Image.new("L", (w, height), 0)
        o = offsets[c]
        for y in range(height):
            for x in range(w):
                if o + y * w + x < len(data) and data[o + y * w + x]:
                    im.putpixel((x, y), 255)
        out[c] = im
    return height, out


if __name__ == "__main__":
    run = Path(sys.argv[1])
    vg = vgagraph.VGAGraph(*((run / f"{n}.ODL").read_bytes() for n in ("VGAHEAD", "VGAGRAPH", "VGADICT")))
    h, g = glyphs(vg.chunk(int(sys.argv[2])))
    text = sys.argv[4] if len(sys.argv) > 4 else "THE ORB OF DILAARIA abc 123"
    w = sum(g[ord(c)].width for c in text if ord(c) in g)
    sheet = Image.new("L", (w + 4, h + 4))
    x = 2
    for c in text:
        if ord(c) in g:
            sheet.paste(g[ord(c)], (x, 2))
            x += g[ord(c)].width
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).save(sys.argv[3])
