#!/bin/bash
# level.sh SLOT NAME [SECS]: original Orb started on map SLOT (patched ORBW.EXE),
# screenshot at the level start as NAME.png
D=$(dirname "$(readlink -f "$0")")
python3 "$D/warp.py" "$D" "$1" >/dev/null
EXE=ORBW "$D/start.sh"
K=$D/k.sh
export DISPLAY=:99
WAIT=3 $K space >/dev/null; WAIT=2 $K space >/dev/null
# Up until the blue ball is beside New Game (x 343, y 108 of the 640x400 picture)
for i in $(seq 1 14); do
	import -window root "$D/full.png"
	px=$(magick "$D/full.png" -crop 640x400+192+184 +repage -format "%[hex:p{343,108}]" info:)
	echo "try $i $px" >&2
	case $px in 0000FF) break ;; esac
	$K Up >/dev/null
done
$K Return >/dev/null; $K Return >/dev/null
sleep ${3:-10}; import -window root "$D/full.png"; magick "$D/full.png" -crop 640x400+192+184 +repage "$D/$2.png"; echo "$D/$2.png"
