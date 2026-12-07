#!/bin/bash
# Offscreen screenshot of a map's start, framed like DOSBox's 640x400
# (the 4:3 picture squeezed back to 320x200 proportions), for comparing with
# the original.   tools/levelshot.sh OUT.png Map_Name [tic] [extra args]
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(readlink -f "$1"); map=$2; tic=${3:-40}; shift 3 2>/dev/null
d=$(mktemp -d)
NOBUILD=${NOBUILD:-1} timeout -k 5 40 "$root/tools/headless.sh" 35 +orb_startmap "$map" +map Level \
	+set screenshot_dir "$d" +set screenshot_type png -cmdat "$tic=screenshot" "$@" >/dev/null 2>&1
last=$(ls -tr "$d"/*.png 2>/dev/null | head -1) # the first (a lost life replays the tics)
[ -n "$last" ] && magick "$last" -resize 640x400\! "$out" && echo "$out" || echo "no screenshot"
rm -rf "$d"
