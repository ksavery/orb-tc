#!/bin/bash
# k.sh KEY... [-- shotname]: send keys to DOSBox on :99, then optionally screenshot
export DISPLAY=:99
D=$(dirname "$0")
W=$(xdotool search --class dosbox | tail -1)
[ -z "$W" ] && W=$(xdotool search --name "DOSBox" | tail -1)
xdotool windowfocus --sync $W 2>/dev/null
shot=""
while [ $# -gt 0 ]; do
  if [ "$1" = "--" ]; then shot=$2; break; fi
  xdotool keydown --window $W "$1"; sleep 0.15; xdotool keyup --window $W "$1"; sleep 0.6; shift
done
if [ -n "$shot" ]; then sleep ${WAIT:-1.5}; import -window root "$D/full.png"; magick "$D/full.png" -crop 640x400+192+184 +repage "$D/$shot.png"; echo "$D/$shot.png"; fi
