**Speed Trap 2.4.3**: traffic law for GTA VI single player (VODKA + VISE 0.9.7, build 1.0.2.1).

### What changed
- **Wanted stars work.** GTA VI ignores the old way of setting stars, so Speed Trap now uses the game's own `VI_RAISE_PLAYER_WANTED_LEVEL`.
  - Witness calls and reckless driving give 1 star. Fleeing a stop gives 2. During a chase the game can add more on its own.
  - Pull over and take the ticket, or pass the sobriety test, and the stars are cleared.
  - Lose the police and the stars fade as usual. The witness lookout and its map area end with them.
- **New setting:** Wanted stars (Options tab and F10). It's on by default.

2.4.2 changes, in case you skipped it: notices use the game's own phone notification above the minimap, work zones are stricter, and the app's tab names no longer overlap.

### Install
Extract the zip and double-click `Install.cmd`. Updating works the same way: your config is backed up first. For a VODKA folder outside `%LOCALAPPDATA%\VODKA`, drag that folder onto `Install.cmd`, or run `Install.cmd "D:\Games\VODKA"`. To remove the mod, run `Install.cmd /uninstall`. The phone app needs the VISE phone extensions shipped with Leonida Exchange's runtime.

### Highlights
- Police radar and traffic stops, mailed bills and cameras, licence points, suspensions and warrants.
- Witnesses who call you in, wanted stars, and a patrol car that comes after you.
- Court, traffic school and car insurance.
- The Traffic Court phone app (page 2 of the home screen) with Licence, Tickets, Notices, Road, Zones, Shop and Options tabs.
- Pauses during missions and cutscenes, so you never get stars mid-mission.

### Known limitations
- The app tile is on page 2 of the phone home screen.
- Some game functions are called with guessed arguments. Each is crash-guarded and switches itself off if it ever fails.
