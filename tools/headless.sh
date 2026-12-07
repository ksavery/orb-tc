#!/bin/bash
# Build the test packs and run UZDoom offscreen (SDL offscreen driver + OpenGL).
#
# usage: tools/headless.sh SECONDS [uzdoom args...]
#   e.g. tools/headless.sh 15 +orb_report 1 +orb_startmap The_Dungeons +map Level
# Output goes to run/log.txt; the filtered log is printed. NOBUILD=1 reuses the packs.
set -u
# Test runs are stopped by timeout with SIGKILL: SIGTERM makes the engine abort on
# shutdown, which systemd-coredump records (and the desktop toasts). RLIMIT_CORE=1 also
# tells the kernel to skip the core dump.
ulimit -c 1
root=$(cd "$(dirname "$0")/.." && pwd)
secs=${1:-60}
shift || true

cd "$root/run" || exit 1
# The engine: $UZDOOM, else uzdoom on PATH, else a run/engine link
engine=${UZDOOM:-$(command -v uzdoom || echo "$PWD/engine")}
# Tests use their own packs so they never rewrite the live ones while someone is playing
[ -n "${NOBUILD:-}" ] || python3 -I "$root/tools/build.py" -test >/dev/null || exit 1
. "$root/tools/args.sh"
orb_args -test
audio_args=(-nosound)
if [ "${ORB_TEST_MUSIC:-}" = 1 ]; then
	audio_args=(-nosfx)
fi
SDL_VIDEODRIVER=offscreen ALSOFT_DRIVERS=null timeout -s KILL "$secs" stdbuf -o0 -e0 \
	"$engine" "${args[@]}" "${audio_args[@]}" -stdout -config "$root/run/uzdoom-test.ini" -savedir "$root/run/test-saves" \
	+vid_preferbackend 0 +use_joystick 0 +use_mouse 0 "$@" </dev/null >log.txt 2>&1
rc=$?
sed 's/\x1b\[[0-9;]*m//g' log.txt | grep -av '[░║═]' | sed -n '/^LoadActors/,$p'
[ $rc -eq 124 ] && echo "(timed out after ${secs}s)"
exit 0
