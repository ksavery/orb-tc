#!/bin/bash
# Start Orb of Dilaaria (the live packs in run/).
#   tools/play.sh [uzdoom args...]
tools=$(dirname "$(readlink -f "$0")")
cd "$tools/../run" || exit 1
# The engine: $UZDOOM, else uzdoom on PATH, else a run/engine link
# (a uzdoom on PATH that is a dangling link doesn't count)
sys=$(command -v uzdoom); [ -n "$sys" ] && [ -x "$(readlink -f "$sys")" ] || sys=
engine=${UZDOOM:-${sys:-$PWD/engine}}
. "$tools/args.sh"
orb_args ""
# Settings of its own, apart from the stock TC's and other mods'
config=${XDG_CONFIG_HOME:-$HOME/.config}/uzdoom/orb.ini
# The field of view nearer the DOS game's (about 80 degrees at 4:3: its first
# doorway measured against UZDoom's 90), set once; it stays yours after
grep -q '^orb_fovset=true' "$config" 2>/dev/null || args+=(+set fov 80 +set orb_fovset true)
# OpenAL Soft's PipeWire backend can crash as UZDoom quits, before it saves settings
export ALSOFT_DRIVERS=${ALSOFT_DRIVERS:-pulse}
exec "$engine" "${args[@]}" -config "$config" +logfile play.log "$@"
