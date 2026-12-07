# Orb of Dilaaria TC — porting notes

Goal: play Adam Biser's **Orb of Dilaaria** (2006, v1.06 2017) in UZDoom on
AFADoomer's Wolf3D TC 3.0, the way `areyep-tc` brings AReyeP's games in: this
repo is a mod (`Orb.pk3`) that plugs into an unmodified TC through its
`GameExtension` hooks, and the player supplies their own copy of the game.

Orb is a much heavier engine rework than AReyeP's mods: magic points and
mana weapons, poison/paralysis/slowness, underwater and under-lava areas,
portals, morphing maps, readable books and tombstones, touchplates,
earthquakes, six acts with branching exits. There is **no public source**;
everything below is read from `ORB.EXE` (LZEXE-packed Borland C++ 1991, no
debug symbols) by matching its code against id's Wolf3D source.

## Data (`tools/stage.py`, never committed)

The release (`orb-v106.zip` from orb.moddb.com, or an installed folder) has
one `DATA.ORB` (md5 011ae5d9) instead of Wolf3D's separate files. Its layout
is in `tools/orbdata.py`; every directory points at absolute file offsets:

| Offset | Holds |
|---|---|
| 0x00 / 0x04 | offsets of the audio directory / graphics block |
| 0x08 | MAPHEAD (RLEW tag 0xABCD, two words 4 and 32, 100 map offsets) |
| 0x19E | GAMEMAPS `TED6v1.1`: **four planes**, 64-byte map headers with 32-byte names |
| 0x5C156 | AUDIOHED (336 chunks + end) then AUDIOT |
| 0x9613E | VSWAP offset, VGAHEAD (3-byte offsets, 214 chunks + end), VGADICT, VGAGRAPH |
| 0x100000 | VSWAP: 1407 pages — 197 walls, 982 sprites, 228 sound pages |

Staged as `*.ODL`: `MAPHEAD`/`GAMEMAPS` rewritten as ordinary 3-plane
Wolf3D files (Carmack data copied unchanged) so the TC's parser reads them;
`MAPEXTRA.ODL` keeps what doesn't fit (full names, plane 3); `ORB.ODL` is the
unpacked EXE load image the tools read tables from. 65 maps (slot 65 is the
editor's BLANK map, dropped).

Planes: 0 walls/doors/floors (Wolf3D layout), 1 objects (codes up to 3012),
2 per-tile tags (exits, books, triggers, reinforcements) and the map header in
row zero, 3 floor
(low byte) and ceiling (high byte) VSWAP page per tile, ceiling 0xFF = sky.

## ORB.EXE facts (load-image offsets; DS = 0x52400)

| What | Where | Notes |
|---|---|---|
| Palette | DS:0x2514 | 6-bit VGA; ends (38,0,34) like Wolf3D's; → `Data/Palettes/ODL.pal` in `Orb-data.pk3` |
| statinfo[] | DS:0x13DA | 77 × (pic, type); types are Orb's own bonus enum |
| ScanInfoPlane | 0xC5F5 | jump table CS:0x803 (CS 0xC480), codes 1-928; `tools/scancases.py` prints it |
| Level setup (doors) | 0xD690 | doors 90-105: vertical = even, lock = (code-90)/2; wall 26 and object 1226 call 0x1a7b:0xf31 (possessed walls) |
| Wall page | 0x10EFE / 0x10FA5 | code n → page n-1 on every side (no light/dark pairs) |
| Animated walls | 0x10FBE | codes 24, 25, 57 (4 frames, 8 tics), 26 (32 tics), 49-51 (3 frames, 16 tics); extra frames from page 143 |
| Wall patches | 0x10D9A / 0x10E04 | object 1001-1024 on a wall: patch page 161+n drawn over the wall (0xFF transparent); 2001-2024 / 3001-3024 likewise (shown after a trigger? counted as secrets in ScanInfoPlane's default case) |
| Animated wall objects | 0x10F28 | object 1200 on a wall/door: pages 186-188 cycling; 1201-1264 the reverse; tied to the plane-2 tag in 0x7c92 |
| Door pages | 0x11503 | DOORWALL = sprite start - 8 = 189; jump table at 0x107d0+0xda5: locks 0-3 → 189-192, 4-5 → 196, 6 → 195 (the skull door that splits), 7 → 193 (the barred gate); frames 194 (0x112BF) |
| OperateDoor | 0x19F90 | locks 4/5 need keys 1/2; else "locked" message for that code + sound 3 |
| Area sets | 0x18ae0 | A touchplate tag's low byte matches a landing tile and its high byte selects header set 0–4. Words 10–19 repeat for each set. |
| Rain clipping | 0x13cb1, 0x11e19, 0x1214d | Header word 5 enables outdoor-tile and wall-height checks in the DOS rain spans for area set 0. Passage of the Doomed and Rancor set it. |
| Fog profiles | 0xf9f5 | Header word 13 selects the 16-step palette ramp. Profiles 6–8 also mark a submerged area. |
| Completion and bestiary | 0xb493, 0xbf0f | The scene selects the picture and layout. The bestiary opens after the completion screen is acknowledged. |
| Victory and ending | 0xb03e, 0x6935 | Victory draws picture 116, cumulative statistics and the HUD. A key opens article 200. Article counters use palette entry 0x2c at (235,183). |
| High scores | 0xc110, 0xc353 | The table draws separate act and scene columns. A tie on points ranks by furthest scene. |
| Death | 0xddbd, 0xe1e3 | Turn toward the attacker, dissolve the view to palette entry 4, then retry the scene or show scores. |
| Prepare Thyself | 0xbfce | The scene and full map name are centered at virtual y 2 and 10; picture 186 at (48,56) of the 320x200 screen, the bar along its foot from x 53 (TC hook DrawPsyched). |

ScanInfoPlane spawns (classes are Orb's own numbering):

| Codes | Call |
|---|---|
| 19-22 | player start |
| 23-88 | SpawnStatic(code-23); 1-8 → statinfo 66-73; 282/283 → 74/75 |
| 98-99 | pushwall (counts a secret) |
| 103 | sets plane 2 at the tile to 1 |
| 108-141, 144-213 | stand/patrol of classes 0-3, three difficulty tiers (Wolf3D's scheme) |
| 216-223 | class 4; 224-229 class 2 via 0x1a7b:0x1155 (ambushing?) |
| 260/261 | class 10 with extra args (8, 4/5) |
| 290-293, 396 | actorat = 396: invisible blocker |
| 310-321 / 330-341 | classes 8 / 9, patrol only |
| 350-353 | class 7; 480-511 class 11; 520-551 class 6; 560-571 class 12 |
| 580-611 | class 2 with arg 8; 820-851 class 6 with arg 7 |
| 900-928 (step 4) | SpawnBoss 13, 18, 16, 17, 14, 15, 20, 19 |
| > 928 | wall patches / markers (default case) |

Far calls: SpawnStatic 0x198d:0x12, SpawnDoor 0x198d:0x287, SpawnPlayer
0x1727:0x20bb, SpawnStand 0x1a7b:0xa2b, SpawnPatrol 0x1a7b:0xfb6, SpawnBoss
0x1a7b:0x1f51 (segment:offset as objdump prints them; linear = seg*16+off).

## Implementation

- `genactors.py` reads the EXE state tables and runs DrawScaleds under Unicorn
  to resolve creature sprites. All 27 creatures have definitions. Enemy behavior
  includes projectiles, bites, poison, webbing, slowing, drops, key carriers,
  Wersin's two forms, monks rising as Ferox, hidden Flamus and Wippen, and
  the Unsummoner's removal attack.
- `Player.zs`, `Weapons.zs`, and `Items.zs` implement mana, soul crystals,
  inventory and timers, the mace, boom staff, inflictor, death wand and
  unsummoner. `gendefs.py` generates the statinfo actors and pickup message
  references. DrawScaleds supplies the simple two- and four-frame static cycles.
- `Level.zs` handles tagged exits, teleport touchplates and area sets, dormant
  reinforcements, morphing walls, earthquakes, progress sounds, lava, slime,
  drowning, poison, overheal decay, book and tombstone windows, the Orb gargoyle
  and fire. Possessed walls fire in each open cardinal direction once per
  128 original tics, with the same phase as the wall thinker at 0x1b63a.
- During map preparation, each teleport destination and the player start seed a
  flood through passable tiles and doors. Fog and sky belong to the resulting
  regions, while drowning, screen tint and weather follow the player's tile.
  Where a dry and a submerged route share the same destination in Fatum Nefas
  or Thy Will be Done, the region uses the submerged set. The Last Gasp
  regression checks dry, underwater and fogged cloud regions in one build.
- `Extension.zs` keeps Orb's original pushwall codes with the parsed map while
  giving the TC code 98 to build the geometry. Code 99 and the 3000-series
  use the TC's collision check to stop at an obstacle. Code 98 and the
  2000-series have a two-tile limit. The map-preparation hook translates
  Orb's scenery codes 1–8 to actor aliases before the TC scans for player
  starts. The staged map files keep their DOS codes. `Flats.zs` applies
  plane-3 textures and sky panoramas. Header words 3 and 4 select the solid
  ceiling and floor colors, and word 13 (plus 10 per area set) selects the
  hazard and screen tint.
- `assets.py` exports 183 VGAGRAPH pictures, the help, ending, bestiary, book and
  message texts, 78 digitized and 103 AdLib effects, 26 songs, 65 MAPINFO entries,
  five sky panoramas and 245 wall patches. Header word 7 selects each map song.
- `StatusBar.zs` draws the Orb HUD using the EXE's layout. `Menus.zs` uses TC menus
  for the manual, bestiary, ending and scores. The black intermission uses the
  original VGAGRAPH pictures and lettering, including the layouts for secrets
  and act bosses. The Sentry bestiary was verified after the stats screen in
  DOSBox and in the port. The Prepare Thyself overlay uses the TC's backdrop hook.
- Wersin's defeat opens the black victory screen with picture 116 and song 21.
  The total time and average ratios use the TC's saved results for completed
  regular scenes. With no regular scene finished, DOS shows `999:99` and
  zero ratios. A key opens the four-page ending, and Escape from the article
  opens Orb's score table. The manual, bestiary and ending share the red
  `pg n of m` footer and the DOS article layout. The renderer reserves
  space for illustrations across all 15 text rows and wraps words into the
  next available row.
- The score table uses the original Name, Act Scene and Score artwork. A
  qualifying result accepts a name and returns to the title loop. Other
  results stay on the table for up to 500 DOS tics before the title returns.
  The seven score entries keep the same cvar storage as earlier port builds.
- After a death in single player, the gray dissolve keeps the old life count
  on the HUD. A retry rebuilds the same scene with the mace, full health and
  fresh triggers. It restores the scene-entry score and keeps the next
  extra-life threshold. Older saves use their saved score for the first
  retry when they have no recorded scene-entry score. Losing the last life
  submits the final score and returns to the title through the score table.
  New Game from that title starts in The Dungeons with three lives.
- DOS v1.06 starts music slot 6 for both the title loop and main menu
  (0x6144 and 0x62d7). The wiki's older music table lists separate tracks.
- The debug dispatch at 0xfdde assigns F to position, A to analysis, R to time
  and completion statistics, Q to quitting, L to wall triggers, O to
  reinforcements, S to slow motion, and Z to monster spawn suppression.
  The TC's cheat unlock gates them. Analysis reports actor counts, fog density
  and the current region. Q uses the TC's quit confirmation. S toggles
  UZDoom's time scale in single player and Z applies when building later scenes.

## Exit audit

The v1.06 map planes agree with all six
[published act charts](https://winwolf3d.dugtrio17.com/wiki/Orb_of_Dilaaria#Map_List).
The charts show 65 scenes and 91 distinct links within acts. The staged game
adds eight links between acts, including Babel advancing on Dreko's death.
All 65 scenes are reachable from The Dungeons. The 104 exit tiles include
duplicates that lead to the same scene.

| Act | Chart links found in v1.06 |
|---|---:|
| I | 8 |
| II | 13 |
| III | 18 |
| IV | 13 |
| V | 12 |
| VI | 27 |

Act VI scene 3g is The Wastelands in v1.06 and Descension in the chart's
table. Scene 3h is Shrine of a Lesser God in v1.06 and Shrine to a Lesser
God in the table. Both follow the chart's route from Realm of Hate to Rancor.
Fatum Nefas, Nevermore, Asunder, Cornered, Thy Will be Done and Journey's End
are all final scenes. Their ending comes from Wersin's defeat.

## Earlier port fixes

Later on 2026-11-27 (after taking back over):
- Lessons from areyep-tc applied: the level scripts keep their own copies of
  planes 0 and 2 (OrbLevel.walls/tags) instead of writing the TC's parsed map,
  which every restart rebuilds from and which no save holds; the Unsummoner's
  orb passes corpses and floor items (solid, zero height in the TC); hazard
  damage grunts as 0x17956 does (0x5c drowning, 0x5b slime/lava/fire); flats
  repaint when the TC's g_useflats repaints over them; Orb's own LOCKDEFS (TC
  locks match key classes exactly, and Orb's keys are subclasses).
- Locked doors say "You need a gold/silver key"; a lost life resets the timed
  states and poison; the invisibility ring hides the player from sight but not
  from noise; monks speak when used (sound 0x4d); books open on the first use
  (69-73, then 74/75) and are read on the second; the gargoyle dims once the
  Orb is taken; looping statics start their cycle by map position (0x132f0).
- Lock-6 doors (codes 102/103) open from the middle as in the original
  (SpawnDoor 0x19b57 split flag): `OrbSplitDoor` hides the TC polyobject's
  faces and moves two wall-sprite halves (DOORHALF A/B, page 195 split) out
  by half the polyobject's travel each.
- `tools/featuretests.sh` runs 27 offscreen checks: pickups, key drop,
  invisibility, lava, teleport, reinforcements and the shared map keeping its
  tags, morphing walls, locked doors, books, the Orb, save then load in a fresh
  run, a lost life restarting the scene, split doors, clouds, Wersin's two
  forms and the win, monks rising as Ferox, the Unsummoner, hidden Flamus and
  Wippen, timed effects, brews, drowning, earthquakes, progress sounds, walls
  crushing what stands where they appear, the Options menu toggles, ambient
  sounds, and debug controls. `orb_test` is a nosave
  cvar, since a load would otherwise bring back the saving run's test.

Since 2026-11-27: play border in Orb's dark grey
(DrawPlayBorder 0xd77e, palette 5); possessed walls follow 0x1b63a (volley of
four every 128 tics, heard within ten tiles; code 1226 sleeps until a morph
raises it as wall 26); all 65 maps load headless with no script errors and no
unidentified object codes (`orb_count` dev cvar counts a class every 70 tics).

- Clouds (header words 15–17, 0x13e03): the sky's pages become a ceiling
  flat (ODLCLD<page>) scrolled in two dimensions by speed/512 per tic in
  direction word 17. Distance shading uses UZDoom fog with the ramp's targets.
- Earthquake tiles (object 103) carry tag 1 as ScanInfoPlane gives them
  (0xc6d0); they never fired before. Wersin's second form and risen Ferox now
  come up chasing (the TC's PostBeginPlay used to send them to stand), and
  crushing finds sleeping reinforcements too.
- Menus checked offscreen (`tools/menushot.sh OUT.png MenuName`): Orb's main
  menu scales the church as a 320x200 backdrop behind the title and items.
  Orb's own Options menu has Shading/Fog, Textured Flats,
  Clouds, Sky, Wall Patches, Messages and Show FPS (0x382d2). Also checked
  Orb heading art on options, sound section headings 14–16, the default
  high score table (0x5466c), the one-line quit prompt (0x37d60), "Paused"
  (185) and "Prepare Thyself!" (186). The last two need the TC commit
  "Extensions can supply their own pause sign and Get Psyched art"
  (areyep-dev, branch extension-pause-psych). Orb's palette keeps Wolf's
  menu indices.

## Checked map by map against DOS v1.06 (2026-11-28)

`tools/dos/compare_all.sh` puts every map's start in DOS beside the port's.
Fixed from it:
- Sky panoramas (span mode 3, 0x1293c): the 64 rows stretch from the horizon
  to the top of the view and the 256-texel period steps 90 degrees, texel 128
  at the centre facing a cardinal direction, running rightward. The sky
  texture is the period four times round (UZDoom column j = DOS texel
  128 - j), 96 rows tall in a 128-row texture.
- Asunder's moon (page 93) keeps its northern window (0x12cf0). Its 66-row
  height in the generated sky brings its proportions closer to the DOS capture.
- Night skies: header word 10 leaves ceilings untextured (0x13f4f); with word
  11 too, 0x13062 draws a star field (0x11a09: the rain's 400 positions as
  directions, palette 0x1f + depth + twinkle, mostly reds) behind everything.
  `ODLSTARS` is that field at 4x the sky's resolution.
- Rain: header word 5 (area set 0) limits drops to open-sky tiles
  (0x13cb1 -> 0x111c, checked at 0x11e19); without it they fall under roofs
  and over walls too. Drops stay under the ceiling, since a cloud ceiling is
  a flat here.
- Wall patches and decorations are read from map row 0 too (only plane 2's
  row 0 is the header).
- The HUD shows act 0 / scene 0 on maps without header word 0.
- Shading profile 1 is light: within five tiles DOS v1.06 barely darkens.
- Prepare Thyself: picture 186 at (48,56) of the 320x200 screen, bar from x 53.
Engine differences left as they are: DOS shows the walls beside the player at
the view's edges (Wolf3D's focal-length camera offset); enemies that walk in
during DOS's longer start-up; DOS rain painted over the sky above walls.

## Rendering and scoring differences

- The original color targets for fog profiles 3–8 are `#3c3c3c`, `#004000`,
  `#400000`, `#000080`, `#006000` and `#600000`. The shipped v1.06 area
  headers use profiles 5–8. UZDoom uses continuous distance fog, so the
  density and submerged screen tint approximate the original palette ramps.
- UZDoom occludes rain against world geometry. Header word 5 restricts it
  to open-sky tiles. Span mode 2 (0x13f35) is not a floor shadow: it is
  the cloud layer drawn where a level has clouds but no sky page (Babel, The
  Forbidden Temple), which the cloud flats already cover and which matched
  DOS.
- Boss and secret intermissions show the original fixed bonus. The TC still
  computes the score awarded on the next map.

## Dev setup

- The 27 checks in `tools/featuretests.sh` passed after the victory and
  game-over changes. DOS v1.06 and the port were also compared offscreen
  through victory, ending, qualifying score entry and the last-life flow.
- Engine: UZDoom 5.x. `tools/headless.sh`/`shot.sh`/`play.sh` run `$UZDOOM`
  (default `uzdoom`); `shot.sh` needs `-shotat`/`-shotquit`, which the
  Nightfront fork of UZDoom has.
- `python3 tools/stage.py run --source orb-v106.zip` — stage the data.
- `python3 tools/gendefs.py run` — regenerate GraphicMaps/TileCodes/AnimDefs/Statics.
- `python3 tools/assets.py run` — build `run/Orb-data.pk3`.
- `python3 tools/build.py [-test]` — pack the TC and this mod into `run/`.
- `tools/headless.sh SECS +orb_report 1 +orb_startmap The_Keep +map Level`
  — run offscreen and log the map's spawns.
- `orb_report 2` also advances intermissions. To test a chain of exits, give
  `orb_goto` a quoted list such as `'42,6|28,52|16,17'`, one tile per map.
  An optional third coordinate specifies the player's angle in degrees.
- Set `ORB_TEST_MUSIC=1` to exercise music playback on the offscreen audio
  backend. The Nightfront engine option `-cmdat '40=currentmusic|58=quit'`
  logs the song after the map starts.
- `tools/shot.sh OUT.png TIC +orb_startmap The_Keep +map Level` — offscreen screenshot.
- `tools/menushot.sh OUT.png MenuName [map]` — offscreen screenshot of a menu.
- `python3 tools/scancases.py run/ORB.ODL` — ScanInfoPlane's cases.
- `python3 tools/sheet.py run/VSWAP.ODL walls|sprites out.png --palette run/ODL.pal` — contact sheets.
