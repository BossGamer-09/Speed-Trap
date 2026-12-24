**Speed Trap 2.4.1**: traffic law for GTA VI single player (VODKA + VISE 0.9.7, build 1.0.2.1).

### What changed
- **New installer.** `Install.cmd` is now a plain batch file that only copies files with Windows' built-in `robocopy`. There's no PowerShell and no execution-policy bypass, and you can read the whole thing in Notepad.
- The mod itself is the same as 2.4.0.

### Install
Extract the zip and double-click `Install.cmd`. For a VODKA folder outside `%LOCALAPPDATA%\VODKA`, drag that folder onto `Install.cmd`, or run `Install.cmd "D:\Games\VODKA"`. To remove the mod, run `Install.cmd /uninstall`. The phone app needs the VISE phone extensions shipped with Leonida Exchange's runtime.

### Highlights
- Police radar and traffic stops, mailed bills and cameras, licence points, suspensions and warrants.
- Witnesses who call you in, and a patrol car that comes after you.
- Court, traffic school and car insurance.
- The Traffic Court phone app (page 2 of the home screen) with Licence, Tickets, Notices, Road, Zones, Shop and Options tabs.
- Pauses during missions and cutscenes.

### Known limitations
- The game hasn't applied wanted stars from scripts in testing, so witness calls send a patrol car instead.
- The app tile is on page 2 of the phone home screen.
