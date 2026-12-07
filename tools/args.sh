# Engine arguments for Orb of Dilaaria: the TC as the IWAD, the mod and the
# player's staged data on top. Sourced by the launch scripts; run from run/.
#   orb_args SUFFIX   ("" for the live packs, "-test" for test builds)
orb_args() {
	local suffix=$1
	args=(-iwad "Wolf3D-TC$suffix.ipk3" -file "Orb$suffix.pk3" Orb-data.pk3
		VSWAP.ODL GAMEMAPS.ODL MAPHEAD.ODL MAPEXTRA.ODL
		+set g_initial 0) # the TC's WW2 notice isn't Orb's
}
