# Comparing with the DOS original (offscreen)

Runs Orb v1.06 in DOSBox Staging (user flatpak `io.github.dosbox-staging`) on
`Xvfb :99`, so nothing opens on the real screen. Copy these files into a
folder holding the unpacked `orb-v106.zip` (DATA.ORB, ORB.EXE, ...):

- `start.sh [ORB args]` - start it (EXE=ORBU / ORBW for the unpacked copies).
- `k.sh KEY... [-- name]` - send keys, optionally screenshot `name.png`
  (the 640x400 picture cropped out of the 1024x768 screen).
- `warp.py DIR N` - write ORBW.EXE, an unpacked ORB.EXE whose New Game starts
  on map slot N (NewGame 0x48d5 patched to set mapon). Needs ORBU.EXE:
  `tools/.venv/bin/python -I tools/unlzexe.py ORB.EXE ORBU.EXE --exe`.
- `level.sh SLOT NAME [secs]` - warp, start a game, screenshot the start.

Debug keys: start with the parameter `BUTCHER`, press Left Shift + Alt +
Backspace, then Tab + key (E ends the level, for the intermission).
Our side at the same framing: `tools/levelshot.sh OUT.png Map_Name [tic]`
(add `+set fov 80`). For screens -cmdat can't reach (intermission), run the
engine on Xvfb :99 with SDL_VIDEODRIVER=x11 and capture with `import`.
Stop DOSBox when done (`pkill -f -- "-conf DIR/cmp.conf"`, never `flatpak kill`: other sessions run their own) and only ever touch display :99.
