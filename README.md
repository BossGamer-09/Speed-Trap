# Speed Trap

Traffic law for GTA VI single player, as a Luau script for the VISE script hook on VODKA.

Police run radar and pull you over. Cameras bill you by mail. Witnesses call your driving in. You pay the fines from your bank, collect licence points, and can lose your licence. A "Traffic Court" app on the in-game phone shows your record, tickets and notices, and lets you contest tickets.

> Fan-made mod. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive.

## Features

- **Police radar.** Patrol cars run radar, with more reach on freeways, fewer at night and stricter in rain. 1–5 mph over is a warning, 6+ is a ticket, and 40+ is reckless driving.
- **Traffic stops or bills.** An officer pulls you over (lights, approach, sobriety test if you seem drunk), or the fine is billed to your bank. If you flee, you get an evading fine and your car goes on file.
- **Licence points.** 12 points suspend your licence for 3 game days. Repeat offenders pay more. Unpaid tickets lead to a warrant.
- **Other offences.** Red lights, driving on the pavement, wrong way, weaving and drunk driving.
- **Zones and cameras.** School zones (on school days), work zones (detected from real road cones), speed cameras, red-light cameras, toll points and toll roads. You can mark your own from the phone app.
- **Witnesses.** Bystanders call in speeding or reckless driving. A patrol car is sent, police look out for your car for 4 minutes, and the search area shows on the map. Witnesses never fine you.
- **Grace period.** After a citation, other police leave you alone for 5 minutes unless you go much faster.
- **Unmarked cars.** About 15% of police cars, which a radar detector can't pick up.
- **Speed-limit sign** in the minimap corner: white when OK, orange when over, red when a ticket is likely. Optional smart-show and pulse.
- **Radar detector.** Beeps near police radar. It is illegal, so you're fined if an officer finds it.
- **Court, school and insurance.** Contest tickets in court, take traffic school to remove points, and pay weekly car insurance that rises with your points.
- **Notices.** Uses the game's notice card. Long notices split into parts, and notices that arrive together are merged.
- **Pauses** during story missions and cutscenes.

## The Traffic Court phone app

The app's tile is on **page 2** of the phone's home screen. Page 1 holds the 14 stock apps plus two mod apps. To reach page 2, move the selection down past the last row of apps.

Tabs: **Licence**, **Tickets**, **Notices**, **Road**, **Zones**, **Shop**, **Options**.

| Action | Keyboard | Controller |
|---|---|---|
| Change tab | Left / Right | D-pad left / right |
| Move | Up / Down | D-pad up / down |
| Select, contest a ticket, change a setting | Enter | A |
| Back or close | Backspace | B |
| Open the app from the home screen (shortcut) | T | Right stick click |

## Requirements

- **VODKA** with **VISE 0.9.7** (Luau) for game build **1.0.2.1**.
- The phone app needs VISE's phone extensions (`vise.gameui.phone`, `picture_rgba`). Those come with the VISE runtime shipped by [Leonida Exchange](https://github.com/Geovannisz/leonida-exchange). Without them everything else still works, but the app is off and the log says so.

## Install

1. Download `Speed-Trap-vX.Y.Z.zip` from the Releases page and extract it.
2. Run `Install.cmd`. It finds VODKA in `%LOCALAPPDATA%\VODKA` and copies the scripts into its `scripts` folder. If VODKA is somewhere else, run this in PowerShell from the extracted folder, using your own VODKA path:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Install.ps1 -GameDir "D:\Games\VODKA"
   ```

3. Start the game. `vise.log` should show `[SpeedTrap] Speed Trap X.Y.Z loaded`.

**Manual install:** copy the contents of `scripts\` into VODKA's `scripts\` folder.

**Updating:** run the installer again. If your `speed_trap_config.luau` differs from the new one, the installer saves your copy as `speed_trap_config.luau.bak` first. Settings changed in the app or the F10 menu are kept, because they're saved by VISE rather than in the config file.

**Uninstall:** run `Install.ps1 -Uninstall`, or delete `scripts\speed_trap.luau`, `scripts\lib\speed_trap_*.luau` and `scripts\speed_trap\`.

## Settings

- **In game:** the Traffic Court app's Options tab, or the "Speed Trap" window in the VISE menu (F10).
- **Everything else:** `scripts\lib\speed_trap_config.luau`, which covers fines, points, thresholds, zone times, witness chances, court odds, insurance rates and more. Each value has a comment. VISE reloads scripts when you save.

## Known limitations

- **Wanted stars:** the game hasn't applied wanted stars set by scripts in testing so far (all tests were during a mission). Witness calls send a patrol car instead.
- **App location:** the app sits on page 2 of the phone because page 1 is full.
- **Messages app:** notices use the notice card, not the Messages app. Opening a mod chat in Messages stops the stock chats from opening (VISE 0.9.7 bug).
- **Guessed natives:** some natives have guessed arguments. Each one is crash-guarded: if the game stops during its first call, it stays off on the next start and the log says which. The F10 menu has a button to re-enable them.

## Troubleshooting

Look for `[SpeedTrap]` lines in `vise.log` in your VODKA folder. Include them when you report a problem.

## Credits

- The phone screen method and the phone control lists follow **Leonida Exchange** by Geovannisz (MIT). See [NOTICE.md](NOTICE.md).
- Built on [VISE](https://github.com/letilav0/VISE) and VODKA.

## License

MIT. See [LICENSE](LICENSE).
