#!/bin/bash
# start.sh [ORB args]: original Orb in DOSBox Staging on Xvfb :99 (offscreen).
# EXE=ORBU runs the unpacked (patchable) copy.
D=$(dirname "$(readlink -f "$0")")
# Only this instance: other sessions run their own DOSBox and Xvfb displays
pkill -f -- "-conf $D/cmp.conf" 2>/dev/null; sleep 1
pgrep -f "^Xvfb :99( |$)" >/dev/null || { (Xvfb :99 -screen 0 1024x768x24 >/dev/null 2>&1 &); sleep 1; }
exe=${EXE:-ORB}
python3 - "$D/cmp.conf" "$exe $*" <<'PY'
import sys
p, cmd = sys.argv[1], sys.argv[2].strip()
lines = open(p).read().split('\n')
lines[-2 if lines[-1] == '' else -1] = cmd
open(p, 'w').write('\n'.join(lines))
PY
(DISPLAY=:99 WAYLAND_DISPLAY= flatpak run --user --nosocket=wayland --socket=x11 --filesystem=$D --env=SDL_VIDEODRIVER=x11 io.github.dosbox-staging -conf "$D/cmp.conf" --noprimaryconf -c "mount c \"$D\"" >"$D/dosbox.log" 2>&1 &)
sleep 10
