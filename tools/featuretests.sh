#!/bin/bash
# Run the dev feature checks (Scripts/Orb/DevTests.zs) offscreen, each on a map
# that has the feature; prints one ORBTEST line per check.
#   tools/featuretests.sh [name...]
root=$(cd "$(dirname "$0")/.." && pwd)
declare -A MAPS=(
	[pickup]=The_Dungeons [keydrop]=The_Dungeons [invisible]=The_Dungeons
	[lava]=Eidolon [teleport]=The_Inner_Sanctum [reinforce]=The_Catacombs_of_Anguish
	[morph]=The_Catacombs_of_Anguish [lockdoor]=The_Catacombs_of_Anguish
	[book]=The_Pit_of_Despair [orb]=Fatum_Nefas
	[saveload]=The_Catacombs_of_Anguish [death]=The_Catacombs_of_Anguish [splitdoor]=The_Hidden_Fortress [clouds]=The_Dark_Forest
	[wersin]=The_Dungeons [ferox]=The_Dungeons [unsummon]=The_Dungeons [hidden]=The_Dungeons
	[effects]=The_Dungeons [brew]=The_Dungeons [drown]=Last_Gasp [quake]=The_Demonic_Cathedral
	[sound]=The_Keep [crush]=The_Catacombs_of_Anguish [options]=The_Keep [ambient]=Nevermore [cheats]=The_Dungeons
	[blocker]=The_Catacombs_of_Anguish [doorflats]=The_Catacombs_of_Anguish
)
tests=("$@")
[ ${#tests[@]} -eq 0 ] && tests=(pickup keydrop invisible lava teleport reinforce morph lockdoor book orb saveload death splitdoor clouds wersin ferox unsummon hidden effects brew drown quake sound crush options ambient cheats blocker doorflats)
python3 -I "$root/tools/build.py" -test >/dev/null || exit 1
for t in "${tests[@]}"; do
	if [ "$t" = saveload ]; then
		# Two runs: spend triggers and save, then a fresh run loads and checks
		# (a load scheduled after the save tic would load again and again)
		rm -f "$root/run/test-saves/orbtest.zds"
		NOBUILD=1 "$root/tools/headless.sh" 25 +orb_startmap "${MAPS[$t]}" +map Level +orb_test save1 -cmdat '150=save orbtest' >/dev/null 2>&1
		NOBUILD=1 "$root/tools/headless.sh" 30 +orb_startmap "${MAPS[$t]}" +map Level +orb_test save2 -cmdat '60=load orbtest' >/dev/null 2>&1
		t=save2
	else
		NOBUILD=1 "$root/tools/headless.sh" 40 +orb_startmap "${MAPS[$t]}" +map Level +goobers 1 +orb_test "$t" >/dev/null 2>&1
	fi
	line=$(grep -a "^ORBTEST $t" "$root/run/log.txt" | head -1)
	err=$(grep -a -m1 "Script error\|VM abort" "$root/run/log.txt")
	echo "${line:-ORBTEST $t FAIL no result} ${err:+[$err]}"
done
