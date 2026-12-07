#!/bin/bash
# Screenshot a menu offscreen: opens it once from inside a level (orb_openmenu)
# and keeps the last frame (an open menu holds the level's tic, so the
# screenshot command repeats every frame until the timeout; the last one has
# finished fading in).
#   tools/menushot.sh OUT.png MenuName [map]
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(readlink -f "$1"); menu=$2; map=${3:-The_Dungeons}
d=$(mktemp -d)
NOBUILD=${NOBUILD:-1} timeout -k 5 25 "$root/tools/headless.sh" 20 +orb_startmap "$map" +map Level +orb_openmenu "$menu" \
	+set screenshot_dir "$d" +set screenshot_type png -cmdat "31=screenshot|32=screenshot" >/dev/null 2>&1
last=$(ls -t "$d"/*.png 2>/dev/null | head -1)
[ -n "$last" ] && cp "$last" "$out" && echo "$out" || echo "no screenshot"
rm -rf "$d"
