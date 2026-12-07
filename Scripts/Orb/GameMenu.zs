// The TC's game picker (MenuDef GameMenu). Escape never leaves it, which would drop into
// the TC's own Wolf3D instead of a game from the list; the list stays up until one is picked.
class OrbGameMenu : GameMenu
{
	override bool MenuEvent(int mkey, bool fromcontroller)
	{
		if (mkey == MKEY_Back) { return true; }
		return Super.MenuEvent(mkey, fromcontroller);
	}
}
