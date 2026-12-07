version "5.0.0"

// Orb of Dilaaria, a mod for the Wolf3D TC. It hooks into the TC through
// GameExtension (OrbExtension).
#include "Scripts/Orb/Extension.zs"		// The TC's hooks, map data from MAPEXTRA.ODL
#include "Scripts/Orb/Actors.zs"			// Base classes for Orb's objects
#include "Scripts/Orb/Items.zs"			// Pickups (GetBonus)
#include "Scripts/Orb/Statics.zs"		// statinfo[] statics (generated)
#include "Scripts/Orb/Player.zs"			// The player: magic, crystals, timed states
#include "Scripts/Orb/Weapons.zs"		// Mace, staff, inflictor, wand, unsummoner
#include "Scripts/Orb/EnemyBase.zs"		// Enemy behaviour and projectiles
#include "Scripts/Orb/Enemies.zs"		// Enemies (generated)
#include "Scripts/Orb/StatusBar.zs"		// Orb's status bar
#include "Scripts/Orb/Menus.zs"			// Manual and ending articles
#include "Scripts/Orb/Messages.zs"		// Messages, the ending
#include "Scripts/Orb/Level.zs"			// Triggers, exits, teleports, morphing walls, hazards
#include "Scripts/Orb/Flats.zs"			// Per-tile floors and ceilings (plane 3)
#include "Scripts/Orb/Lights.zs"		// Dynamic lights for flames, magic items, projectiles, lava/slime
#include "Scripts/Orb/Weather.zs"		// Rain and lightning
#include "Scripts/Orb/Cheats.zs"		// Debug keys
#include "Scripts/Orb/DevReport.zs"
#include "Scripts/Orb/DevTests.zs"		// Dev-only feature checks		// Dev-only map reports for headless runs
#include "Scripts/Orb/GameMenu.zs"
