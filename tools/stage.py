"""Stage Orb of Dilaaria's data for the TC from the player's own copy.

Reads DATA.ORB and ORB.EXE from the v1.06 release (orb-v106.zip, or an
installed game folder) and writes Wolf3D-style files with the .ODL extension:

  MAPHEAD.ODL GAMEMAPS.ODL   the 65 maps (planes 0-2), read by the TC
  MAPEXTRA.ODL               full map names + plane 3 (floor/ceiling textures)
  VSWAP.ODL                  walls, sprites, digitized sounds
  AUDIOHED.ODL AUDIOT.ODL    AdLib/PC sounds and music (tools/assets.py)
  VGAHEAD.ODL VGADICT.ODL VGAGRAPH.ODL   pictures, fonts, texts
  ORB.ODL                    ORB.EXE's unpacked load image (tables, palette)

usage: stage.py OUTDIR [--source DIR-OR-ZIP ...]
"""
import argparse
import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import orbdata
import unlzexe
import wolfdata

ARCHIVE = "orb-v106.zip"
DATA_MD5 = "011ae5d9"
# Slot 65 is the editor's BLANK map
LEVELS = 65


def find_source(roots):
    """A zip ('path::' prefix for wolfdata.read) or a folder holding DATA.ORB."""
    for root in map(Path, roots):
        if root.is_file() and root.suffix.lower() == ".zip":
            return f"{root}::"
        if (root / "DATA.ORB").is_file():
            return f"{root}/"
        for p in root.rglob("*"):
            if p.name.lower() == ARCHIVE:
                return f"{p}::"
            if p.name.upper() == "DATA.ORB" and (p.parent / "ORB.EXE").is_file():
                return f"{p.parent}/"
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("outdir")
    ap.add_argument("--source", action="append", default=[],
                    help=f"{ARCHIVE}, or a folder with it or with DATA.ORB + ORB.EXE (default: the current folder)")
    args = ap.parse_args()
    src = find_source(args.source or ["."])
    if not src:
        sys.exit(f"no {ARCHIVE} or DATA.ORB found under {', '.join(args.source or ['.'])}")

    data = wolfdata.read(src + "DATA.ORB")
    if not hashlib.md5(data).hexdigest().startswith(DATA_MD5):
        print(f"warning: DATA.ORB is not the v1.06 release ({DATA_MD5})")
    orb = orbdata.OrbData(data)
    image = unlzexe.unpack(wolfdata.read(src + "ORB.EXE"))
    orbdata.palette(image)  # checks it's the expected EXE

    maphead, gamemaps, extra = orb.wolf_maps(LEVELS)
    audiohed, audiot = orb.audio()
    vgahead, vgadict, vgagraph = orb.graphics()
    files = {
        "MAPHEAD.ODL": maphead, "GAMEMAPS.ODL": gamemaps, "MAPEXTRA.ODL": extra,
        "VSWAP.ODL": orb.vswap_file(),
        "AUDIOHED.ODL": audiohed, "AUDIOT.ODL": audiot,
        "VGAHEAD.ODL": vgahead, "VGADICT.ODL": vgadict, "VGAGRAPH.ODL": vgagraph,
        "ORB.ODL": image,
    }
    out = Path(args.outdir)
    out.mkdir(parents=True, exist_ok=True)
    for name, blob in files.items():
        (out / name).write_bytes(blob)
        print(f"{name:14} {len(blob):8} bytes")
    print(f"from {src.rstrip(':/')}")


if __name__ == "__main__":
    main()
