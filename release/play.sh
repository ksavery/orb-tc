#!/bin/bash
# Orb of Dilaaria on the Wolf3D TC.
# Uses $UZDOOM if set, else the UZDoom AppImage next to this file (the Linux
# download), else uzdoom from PATH.
cd "$(dirname "$(readlink -f "$0")")" || exit 1
if [ -z "$UZDOOM" ] && [ -x ./UZDoom-x86_64.AppImage ]; then
	UZDOOM=./UZDoom-x86_64.AppImage
	# Without FUSE the AppImage can still run by unpacking itself on each start
	[ -e /dev/fuse ] || export APPIMAGE_EXTRACT_AND_RUN=1
fi
# OpenAL Soft's own PipeWire backend can crash as UZDoom quits, before it has
# saved its settings; its PulseAudio one (served by PipeWire too) doesn't
export ALSOFT_DRIVERS=${ALSOFT_DRIVERS:-pulse}
# The DOS game's field of view (80 degrees) the first time; yours after that
first=()
grep -q '^orb_fovset=true' orb.ini 2>/dev/null || first=(+set fov 80 +set orb_fovset true)
exec "${UZDOOM:-uzdoom}" -iwad Wolf3D-TC.ipk3 -file Orb.pk3 Orb-data.pk3 \
	VSWAP.ODL GAMEMAPS.ODL MAPHEAD.ODL MAPEXTRA.ODL +set g_initial 0 \
	-config orb.ini "${first[@]}" "$@"
