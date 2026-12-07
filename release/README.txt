Orb of Dilaaria TC - Adam Biser's Orb of Dilaaria on the Wolf3D TC
====================================================================

Orb of Dilaaria (v1.06, 2006-2017), Adam Biser's fantasy total conversion
of Wolfenstein 3-D, running as a mod on AFADoomer's Wolf3D TC 3.0 in
UZDoom. All 65 maps, the six acts with their branching routes, the weather,
skies and menus of the DOS game.

Everything is in this folder, including UZDoom for Windows. Nothing to
install or build.

Windows
  Use the Windows download (UZDoom is included in the uzdoom folder).
  1. Extract the whole zip first (right-click > Extract All). It won't run
     from inside the zip. Extract it somewhere of your own, such as C:\Games
     or another drive, rather than C:\Program Files.
  2. Double-click play.bat.
  If Windows SmartScreen says it "protected your PC", click "More info" and
  then "Run anyway" (it does that for programs downloaded from the internet).

Linux
  Use the Linux download: it includes the UZDoom 5.0.3 AppImage. Extract the
  zip and run ./play.sh. Without FUSE the AppImage unpacks itself on each
  start. To use another UZDoom: UZDOOM=/path/to/uzdoom ./play.sh.

If it won't start
  play.bat tries again with OpenGL by itself if UZDoom stops while starting
  up (on basic laptop graphics, Vulkan is the usual reason), and keeps using
  it. If the game still won't start, or runs slowly, use play-safe.bat:
  OpenGL, no dynamic lights, no shading/fog and no clouds. Those stay set
  when play.bat is used again, and can be turned back on in the options.
  To report a problem, send play.log (and play-vulkan.log, if there is one)
  with your version of Windows.

Settings (orb.ini) and play.log are kept next to the game. Where Windows
won't let anything be written there, they go in %LOCALAPPDATA%\Orb-TC
instead (paste that into the File Explorer address bar to open it).

Options
  Orb's own Options menu (from the main menu) has the DOS game's choices:
  Shading/Fog, Textured Flats, Clouds, Sky, Wall Patches, Messages and Show
  FPS. The field of view starts at 80 degrees, as in DOS; change it in the
  engine's options if you like. F11 shows the map's name.
  The DOS game's debug keys work with the TC's "Wolf3D-style cheats" option
  on: press Left Shift + Alt + Backspace, then Tab + a key (C crystals,
  I items, K keys, G god, N no clipping, B invincible, V invisible, W warp).

What's in the folder
  play.bat, play.sh  start the game
  play-safe.bat      start it with OpenGL and the heavier effects off
  uzdoom\            UZDoom 5.0.3 for Windows, unchanged from its official
                     release (licences in uzdoom\licenses.zip; source at
                     https://github.com/UZDoom/UZDoom)
  Wolf3D-TC.ipk3     the Wolf3D TC (with the game-extension hooks from
                     AFADoomer/Wolf3D-TC-3.0#82 and later), loaded as the IWAD
  Orb.pk3            the Orb mod, loaded on top of the TC
  Orb-data.pk3       the game's music, sounds, pictures and texts, converted
                     from the original DATA.ORB and ORB.EXE
  VSWAP.ODL, GAMEMAPS.ODL, MAPHEAD.ODL, MAPEXTRA.ODL
                     the original game's art and maps, unpacked from DATA.ORB
  LICENSE.txt        the mod's licence (GPL-3.0)
  Orb-LICENSE.txt    Orb of Dilaaria's own licence (free to distribute, never
                     to sell); it covers the original game's files
  Credits-Wolf3D-TC.txt  the Wolf3D TC's credits

Source: https://github.com/ksavery/orb-tc (mod)
        https://github.com/ksavery/Wolf3D-TC-3.0, branch areyep-dev (TC)

Credits
  Orb of Dilaaria - Adam Biser; maps by Ack (and Adam); graphics by Ringman
  and Majik Monkee; testing by Arielus, AReyeP and Liza Walley; monk voices
  by Mirela. http://orb.moddb.com/
  Wolf3D TC 3.0 - AFADoomer; see Credits-Wolf3D-TC.txt
  UZDoom - the UZDoom team; https://github.com/UZDoom/UZDoom
  Wolfenstein 3-D - id Software
