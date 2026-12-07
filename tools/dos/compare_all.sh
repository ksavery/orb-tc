#!/bin/bash
# compare_all.sh DOSDIR OUTDIR [slot...]: each map's start in DOS v1.06 (left)
# and in the port (right), as OUTDIR/cmp_NN.png. DOSDIR holds the unpacked
# game plus these scripts and ORBU.EXE (see README.md). Offscreen throughout.
root=$(cd "$(dirname "$0")/../.." && pwd)
dos=$(readlink -f "$1"); out=$(readlink -f "$2"); shift 2
mkdir -p "$out"
slots=("$@"); [ ${#slots[@]} -eq 0 ] && slots=($(seq 0 64))
names=$("$root/tools/.venv/bin/python" -I - "$root/run/MAPEXTRA.ODL" <<'PY'
import sys
d = open(sys.argv[1], 'rb').read()
for slot in range(65):
    o = 6 + slot * (32 + 8192)
    print(d[o:o + 32].split(b'\0')[0].decode('latin1').replace(' ', '_'))
PY
)
mapfile -t mapnames <<<"$names"
for s in "${slots[@]}"; do
	n=$(printf %02d "$s")
	"$dos/level.sh" "$s" "dos_$n" >/dev/null 2>&1
	cp "$dos/dos_$n.png" "$out/dos_$n.png" 2>/dev/null
	pkill -f -- "-conf $dos/cmp.conf" 2>/dev/null
	"$root/tools/levelshot.sh" "$out/port_$n.png" "${mapnames[$s]}" 40 +set fov 80 >/dev/null 2>&1
	magick "$out/dos_$n.png" "$out/port_$n.png" +append "$out/cmp_$n.png" 2>/dev/null
	echo "slot $s ${mapnames[$s]}: $( [ -f "$out/cmp_$n.png" ] && echo ok || echo missing)"
done
pkill -f "^Xvfb :99( |$)"
