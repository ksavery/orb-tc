# Orb of Dilaaria TC

**[The Orb of Dilaaria](https://www.moddb.com/mods/the-orb-of-dilaaria)** (v1.06, 2006–2017), Adam Biser's dark-fantasy total conversion of Wolfenstein 3D, playable in UZDoom as a mod for AFADoomer's [Wolf3D TC 3.0](https://github.com/AFADoomer/Wolf3D-TC-3.0).

**Quick links:** [Story & Features](#story--features) · [Setup on Windows](#setup-on-windows) · [Setup on Linux](#setup-on-linux) · [Screenshots](#screenshots) · [Options & Cheats](#options-controls--cheats)

<table>
<tr>
<td width="50%"><img src="docs/images/orb-title.png" alt="The Orb of Dilaaria title screen"></td>
<td width="50%"><img src="docs/images/orb-signon.png" alt="The Orb of Dilaaria DOS sign-on screen"></td>
</tr>
<tr>
<td align="center"><sub>Title screen (Adam Biser, 2006)</sub></td>
<td align="center"><sub>Classic DOS sign-on screen</sub></td>
</tr>
<tr>
<td><img src="docs/images/tc-dungeons.png" alt="Act 1, Scene 1: The Dungeons"></td>
<td><img src="docs/images/tc-dark-forest.png" alt="Act 5, Scene 1: The Dark Forest"></td>
</tr>
<tr>
<td align="center"><sub>Act 1, Scene 1 — <i>The Dungeons</i></sub></td>
<td align="center"><sub>Act 5, Scene 1 — <i>The Dark Forest</i> (drifting crimson clouds)</sub></td>
</tr>
</table>

---

## Story & Features

> *The Land of the Seven Kingdoms was once the peaceful creation of Eilior, the Great Being. Among the nine lesser beings of the Nonacyclus was Wersin, the deceiver, who left the council to descend upon the world and shatter its peace. For protection, Eilior gifted mankind the Orb, which strengthens the weapons of the Seven Kingdoms. Kept within the castle of Dilaaria, it held Wersin's hordes at bay—until the Dark Army breached the gates, slew the royal guards, and seized the Orb. You awaken battered in a bone-littered cell deep inside Zaehylos' dungeon, armed only with a stolen mace...*

Built over three years as an ambitious DOS Wolf3D engine overhaul, **The Orb of Dilaaria** features:

- **65 maps across 6 Acts** with branching routes and secret areas (*The Catacombs*, *The Demonic Cathedral*, *Dreko's Fortress*, *The Watch Tower*, *The Forest of Death*, and *Wersin's Lair*).
- **5 fantasy weapons** — Mace, Crossbow, Inflictor, Wand of Flames, and the Unsummoner — powered by Magic Points (MP) and Soul Crystals.
- **Full DOS engine features ported to UZDoom**: textured floors and ceilings, open skies with moving cloud layers, distance shading and colored fog, rain/snow/storm weather, morphing walls, teleporters, swimming/drowning, poison, readable books and tombstones, wall patches, custom menus, bestiary articles, and original AdLib/MIDI soundtrack.
- **Optional modern enhancements**: dynamic lighting for torches, braziers, projectiles, magic items, and lava/slime floors, a live **Distance Shading** slider, a **Field of View** slider, and textured automap markers.

---

## How it fits together

Three pieces make up a working install. This repo is only the second one:

| Piece | Where it comes from | Built into |
|---|---|---|
| **The Wolf3D TC** (the base game) | AFADoomer's repo (with `GameExtension` hooks), cloned next to this one | `run/Wolf3D-TC.ipk3`, loaded as the IWAD |
| **The Orb mod** (this repo) | this repo | `run/Orb.pk3`, loaded on top of the TC |
| **The game data** | your own free copy of [Orb of Dilaaria v1.06](https://www.moddb.com/mods/the-orb-of-dilaaria) | `VSWAP.ODL`, `GAMEMAPS.ODL`, `MAPHEAD.ODL`, `MAPEXTRA.ODL`, plus `run/Orb-data.pk3` |

No copyrighted game data is stored in this repository. If you just want to play without building anything, grab the ready-to-run release zip from the [GitHub Releases](https://github.com/ksavery/orb-tc/releases) page (includes UZDoom for Windows).

When built from source, the folders look like this:

```
some-folder/
├── Wolf3D-TC-3.0/            ← the TC (branch areyep-dev)
└── orb-tc/                   ← this repo
    ├── run/                  ← the game folder (not in git; created during setup)
    │   ├── VSWAP.ODL  GAMEMAPS.ODL  MAPHEAD.ODL  MAPEXTRA.ODL
    │   ├── Orb-data.pk3      ← music, SFX, pictures, fonts, books & articles (step 3)
    │   ├── Wolf3D-TC.ipk3    ← built from ../Wolf3D-TC-3.0 (step 4)
    │   └── Orb.pk3           ← built from this repo (step 4)
    ├── Scripts/ Data/ ZScript.zs …   ← the mod's source
    └── tools/ docs/ release/
```

### Where the build looks for the TC

`tools/tcpath.py` decides, in this order:

1. the `WOLF3D_TC` environment variable, if set: on Windows
   `$env:WOLF3D_TC = "D:\src\Wolf3D-TC-3.0"` before `py tools\build.py`; on
   Linux `WOLF3D_TC=~/src/Wolf3D-TC-3.0 python3 tools/build.py`;
2. otherwise `../Wolf3D-TC-3.0`, a folder of that name next to this repo.

---

## Setup on Windows

### Quickest way (Release Zip)
1. Download the latest `Orb-TC-*.zip` from [Releases](https://github.com/ksavery/orb-tc/releases).
2. Extract the entire zip to a folder of your own (e.g. `C:\Games\Orb-TC`, not inside the zip or `Program Files`).
3. Double-click `play.bat` (or `play-safe.bat` if your GPU has trouble with Vulkan or heavy effects).

### Building from source

| Tool | Used for | Where to get it |
|---|---|---|
| [UZDoom](https://github.com/UZDoom/UZDoom) 5.x | the engine (the TC needs ZScript 5.0) | the release zip; put `uzdoom.exe` on `PATH`, or set `$env:UZDOOM` |
| Git | cloning the TC and this repo | [Git for Windows](https://git-scm.com/download/win) |
| Python 3 (3.11+) | staging, asset conversion and building | [python.org](https://www.python.org/downloads/); run as `py` |
| Pillow | converting pictures, fonts and clouds | `py -m pip install pillow` |

Optional, for rendering the AdLib sound effects (without them they're skipped with a warning):
- MinGW-w64 `g++` ([MSYS2](https://www.msys2.org/) `pacman -S mingw-w64-ucrt-x86_64-gcc`) and Kyle Albert's [eod4sdl](https://github.com/kalbert312/eod4sdl) (`fmopl.cpp`).

In PowerShell:

**1. Clone the TC and the mod side by side**

```powershell
git clone -b areyep-dev https://github.com/ksavery/Wolf3D-TC-3.0.git
git clone https://github.com/ksavery/orb-tc.git
cd orb-tc
```

**2. Stage your Orb of Dilaaria v1.06 download**

Get `orb-v106.zip` (free from [ModDB](https://www.moddb.com/mods/the-orb-of-dilaaria)) and unpack `DATA.ORB` / `ORB.EXE`:

```powershell
py tools\stage.py run --source C:\path\to\orb-v106.zip
```

**3. Convert music, sounds, pictures, fonts and texts**

```powershell
py tools\assets.py run
```

**4. Build and play**

```powershell
py tools\build.py
release\play.bat
```

---

## Setup on Linux

### What you need

| Tool | Used for | Where to get it |
|---|---|---|
| [UZDoom](https://github.com/UZDoom/UZDoom) 5.x | the engine | your distro package, AUR `uzdoom-bin`, or official AppImage (`uzdoom` on `PATH` or `UZDOOM=/path/to/uzdoom`) |
| `git`, `bash`, `python3` | cloning, scripts and building | your distro |
| Pillow | converting pictures, fonts and clouds | `python-pillow` or `pip install pillow` |
| `g++` + [eod4sdl](https://github.com/kalbert312/eod4sdl) *(optional)* | rendering AdLib sound effects | your distro's `gcc` |

### Steps

**1. Clone the TC and the mod side by side**

```bash
git clone -b areyep-dev https://github.com/ksavery/Wolf3D-TC-3.0.git
git clone https://github.com/ksavery/orb-tc.git
cd orb-tc
```

**2. Stage your Orb of Dilaaria v1.06 download**

```bash
python3 tools/stage.py run --source /path/to/orb-v106.zip
```

**3. Convert music, sounds, pictures, fonts and texts**

```bash
python3 tools/assets.py run
```

**4. Build and play**

```bash
python3 tools/build.py
tools/play.sh
```

Settings on Linux are stored in `~/.config/uzdoom/orb.ini`. Rerun `python3 tools/build.py` after pulling updates to either repo.

---

## Screenshots

### In game

<table>
<tr>
<td width="50%"><img src="docs/images/tc-dungeons.png" alt="The Dungeons"></td>
<td width="50%"><img src="docs/images/tc-catacombs.png" alt="The Catacombs of Anguish"></td>
</tr>
<tr>
<td align="center"><sub>Act 1, Scene 1 — <i>The Dungeons</i></sub></td>
<td align="center"><sub>Act 1, Scene 2 — <i>The Catacombs of Anguish</i></sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/images/tc-dark-forest.png" alt="The Dark Forest"><br><sub>Act 5, Scene 1 — <i>The Dark Forest</i></sub></td>
</tr>
</table>

### Settings, before and after

Each setting can be toggled live from the in-game **Options** menu. Each pair shows the exact same spot with only that option changed:

<table>
<tr><th width="50%">On</th><th width="50%">Off</th></tr>
<tr>
<td><img src="docs/images/set-flats-on.png" alt="Textured Flats on"></td>
<td><img src="docs/images/set-flats-off.png" alt="Textured Flats off"></td>
</tr>
<tr><td colspan="2"><b>Textured Flats</b>: renders Orb's per-tile floor and ceiling textures instead of plain flat colors.</td></tr>
<tr>
<td><img src="docs/images/set-clouds-on.png" alt="Drifting Clouds on"></td>
<td><img src="docs/images/set-clouds-off.png" alt="Drifting Clouds off"></td>
</tr>
<tr><td colspan="2"><b>Clouds</b>: animated cloud layers drifting overhead on outdoor scenes; off reveals the panoramic sky behind them.</td></tr>
</table>

---

## Options, Controls & Cheats

- **Orb's Options menu** (Main Menu → *Options*): *Shading/Fog*, *Textured Flats*, *Clouds*, *Sky*, *Wall Patches*, *Messages*, and *Show FPS*.
- **TC Options** (*Wolf3D TC Options*): *Use Dynamic Lights*, **Distance Shading** slider (`0.0` brightest – `2.0` darkest), and **Field of View** slider (`75`–`120`, defaulting to `80` like DOS).
- **Useful keys**:
  - `F1` — in-game *Read This!* manual
  - `F11` — display the current map's name
  - `Use` (`E` / `Space`) — open doors/pushwalls, read books and tombstones, speak to monks, take the Orb
- **Classic DOS debug cheats** (with *Wolf3D-style cheats* enabled in TC Options): press `Left Shift + Alt + Backspace` to activate debug mode, then `Tab` + a key:
  - `Tab+G` God mode · `Tab+N` No clipping · `Tab+I` Items/weapons/magic · `Tab+K` Keys · `Tab+C` Soul crystals · `Tab+B` Invincibility · `Tab+V` Invisibility · `Tab+W` Warp to level

---

## What's in this repo

- **Mod source** (packed into `Orb.pk3`): `ZScript.zs`, `Scripts/Orb/` (`Extension.zs`, `Level.zs`, `Flats.zs`, `Lights.zs`, `Weapons.zs`, `EnemyBase.zs`, `Enemies.zs`, `Items.zs`, `Weather.zs`, `Menus.zs`, `StatusBar.zs`, `Cheats.zs`), `Data/TileCodes/ODL.txt`, `Data/GraphicMaps/ODL.txt`, `MapInfo.txt`, `MenuDef.txt`, `AnimDefs.Orb.txt`, `SndInfo.Orb.txt`, `CVarInfo.txt`.
- **`tools/`**: staging (`stage.py`), asset extraction (`assets.py`), building (`build.py`), offscreen screenshot/feature testing (`headless.sh`, `shot.sh`, `featuretests.sh`), and release packaging (`release.py`). Test builds use a `-test` suffix so they never overwrite your live packs.
- **`docs/`**: [PORTING.md](docs/PORTING.md) documents the binary reverse-engineering and porting architecture in detail.

---

## License

The mod and its tools (everything in this repo) are licensed under the [GNU General Public License v3.0](LICENSE).

That covers this repo only. The Wolf3D TC it plugs into is AFADoomer's, under the MIT license in its source files, and the original *Orb of Dilaaria* game data belongs to Adam Biser under its own free-to-distribute, non-commercial license (not included in this repo; you supply your own copy of v1.06).

## Credits

- **The Orb of Dilaaria** (2006–2017) — Adam Biser (concept, story, code, music, maps); maps by Ack & Adam; graphics by Ringman & Majik Monkee; testing by Arielus, AReyeP & Liza Walley; monk voices by Mirela ([ModDB](https://www.moddb.com/mods/the-orb-of-dilaaria)).
- **Wolf3D TC 3.0** — AFADoomer; see `Credits.txt` in the TC.
- **UZDoom** — the UZDoom team ([github.com/UZDoom/UZDoom](https://github.com/UZDoom/UZDoom)).
- **Wolfenstein 3D** — id Software.
