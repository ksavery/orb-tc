#!/bin/bash
# Screenshot the test build offscreen (never on the real display):
#   tools/shot.sh OUT.png TIC [uzdoom args...]
# Needs an engine with -shotat/-shotquit (the Nightfront UZDoom fork; set $UZDOOM).
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(readlink -f "$1") tic=$2
shift 2
dir=$(mktemp -d)
NOBUILD=${NOBUILD:-} "$root/tools/headless.sh" 90 -shotat "$tic" -shotquit \
	+set screenshot_dir "$dir" +set screenshot_type png "$@" >/dev/null
shot=$(ls "$dir"/*.png 2>/dev/null | head -1)
[ -n "$shot" ] && mv "$shot" "$out" && echo "$out" || echo "no screenshot (see run/log.txt)"
rm -rf "$dir"
