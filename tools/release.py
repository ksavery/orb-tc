#!/usr/bin/env python3
"""Build the release zip: the live packs (tools/build.py), the staged game
files, the launchers and readme in release/, the licences, and the official
UZDoom for Windows (unchanged).

usage: release.py UZDOOM_WINDOWS_DIR ORIGINAL_ZIP_OR_DIR [OUT.zip]
  e.g. release.py path/to/uzdoom-windows path/to/orb-v106.zip
"""
import datetime
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOP = "Orb of Dilaaria TC"
FROM_RUN = ["Wolf3D-TC.ipk3", "Orb.pk3", "Orb-data.pk3",
            "VSWAP.ODL", "GAMEMAPS.ODL", "MAPHEAD.ODL", "MAPEXTRA.ODL"]
FROM_RELEASE = ["play.sh", "play.bat", "play-safe.bat", "README.txt"]


def original_licence(source):
    source = Path(source)
    if source.is_dir():
        return (source / "LICENSE.TXT").read_bytes()
    with zipfile.ZipFile(source) as z:
        name = next(n for n in z.namelist() if n.upper().endswith("LICENSE.TXT"))
        return z.read(name)


def main():
    uzdoom = Path(sys.argv[1])
    if not (uzdoom / "uzdoom.exe").is_file():
        sys.exit(f"no uzdoom.exe in {uzdoom}")
    stamp = datetime.date.today().isoformat()
    out = Path(sys.argv[3]) if len(sys.argv) > 3 else ROOT / "run" / f"Orb-TC-{stamp}.zip"
    run = ROOT / "run"
    for name in FROM_RUN:
        if not (run / name).is_file():
            sys.exit(f"missing run/{name}: stage the data and run tools/build.py first")

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name in FROM_RUN:
            z.write(run / name, f"{TOP}/{name}")
        for name in FROM_RELEASE:
            info = zipfile.ZipInfo.from_file(ROOT / "release" / name, f"{TOP}/{name}")
            if name.endswith(".sh"):
                info.external_attr = 0o100755 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, (ROOT / "release" / name).read_bytes())
        z.write(ROOT / "LICENSE", f"{TOP}/LICENSE.txt")
        z.writestr(f"{TOP}/Orb-LICENSE.txt", original_licence(sys.argv[2]))
        tc = Path.home() / "Projects/Wolf3D-TC-3.0/Credits.txt"
        z.write(tc, f"{TOP}/Credits-Wolf3D-TC.txt")
        for p in sorted(uzdoom.rglob("*")):
            if p.is_file():
                z.write(p, f"{TOP}/uzdoom/{p.relative_to(uzdoom)}")
    print(f"{out} ({out.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
