# Speed Trap

**Traffic law for GTA VI single player.** Police run radar and pull you over, cameras bill you by mail, bystanders call your driving in, and every fine comes out of your bank account. Rack up points and you lose your licence. Ignore your tickets and a warrant goes out.

Speed Trap is a Luau script for the [VISE](https://github.com/letilav0/VISE) script hook on VODKA. It also adds **Traffic Court**, an app on the in-game phone with your licence, tickets, notices, court and settings.

![Version](https://img.shields.io/badge/version-2.6.1-blue) ![Game build](https://img.shields.io/badge/game%20build-1.0.2.1-lightgrey) ![VISE](https://img.shields.io/badge/VISE-0.9.7-lightgrey) ![License](https://img.shields.io/badge/license-MIT-green)

> Fan-made mod for single player. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive.

<p align="center">
  <img src="docs/images/app-licence.png" alt="Traffic Court app, Licence tab" width="240">
  <img src="docs/images/app-tickets.png" alt="Traffic Court app, Tickets tab" width="240">
  <img src="docs/images/app-road.png" alt="Traffic Court app, Road tab" width="240">
</p>

---

## Contents

- [Quick start](#quick-start)
- [How it plays](#how-it-plays)
- [The Traffic Court app](#the-traffic-court-app)
- [Fines and points](#fines-and-points)
- [Settings](#settings)
- [Requirements and compatibility](#requirements-and-compatibility)
- [Install, update, uninstall](#install-update-uninstall)
- [Known limitations](#known-limitations)
- [Troubleshooting and FAQ](#troubleshooting-and-faq)
- [Building a release](#building-a-release)
- [Credits and license](#credits-and-license)

---

## Quick start

1. Download `Speed-Trap-v2.6.0.zip` from **[Releases](../../releases)** and extract it.
2. Run **`Install.cmd`**.
3. Start the game and drive. Speed past a police car and see what happens.

`vise.log` in your VODKA folder should show `[SpeedTrap] Speed Trap 2.6.0 loaded`.

---

## How it plays

### Police radar
Patrol cars within radar range (55 m, or 95 m on freeways) clock you once they have a clear view of you.

| How far over the limit | What happens |
|---|---|
| 1–5 mph | Warning, no fine |
| 6+ mph | Ticket |
| 40+ mph | Reckless driving: a bigger fine and 5 points |

- **Rain:** police ticket you 4 mph sooner.
- **Not every car runs radar.** Each patrol car gets its own speed gear, much like Florida agencies, where radar and laser are both in use and gear is spread unevenly:

  | Gear | Sheriff | City / state | The detector |
  |---|---|---|---|
  | No radar running | 40% | 30% | Nothing to detect |
  | Constant-on radar | 25% | 35% | Warns you early, from well outside radar range |
  | Instant-on radar | 25% | 25% | Silent until the officer fires a short burst at traffic, or at you |
  | Laser (lidar) | 10% | 10% | Can't see it at all |

  On freeways some radar cars switch to laser. Shares are in the config (`radar_setups`).
- **Night (22:00–05:00):** fewer than half of patrol cars run radar.
- **Hidden radar:** on freeways it can occasionally clock you with no police car in sight.
- **Officer mood:** sometimes the officer lets you off with a warning, more often when your record is clean.

### Traffic stops or mailed bills
When you're clocked, it's either a **traffic stop** (60% of the time, 70% on freeways) or a **bill** taken from your bank.

- **The stop:** the officer turns on the lights and follows you, and their car is marked on your map. Stop within 30 seconds, stay in the car, and they walk up and write the ticket. If you seem drunk, there's a sobriety test first.
- **Fleeing:** if you get more than 220 m away or don't stop, it's **evading**: a $1,500 fine, 3 points, and your car goes on file.
- **Wanted stars:** reckless driving gives 1 star and fleeing a stop gives 2. While the police chase you, the game can add more. Pull over and take the ticket and the stars are cleared. Lose the police instead and the stars fade as usual.
- **Grace period:** after a citation, other police leave you alone for 5 minutes, unless you go 15+ mph faster than what you were cited for, or do something serious.

### Licence, repeat offenders and warrants
- **Points** expire after 14 game days. **12 points** suspend your licence for 3 game days (5 for drunk driving).
- **Suspended licence:** police who recognise you while you're suspended stop you on sight.
- **Repeat offenders:** each ticket within 7 days raises your fines by 25%, up to 2.5×.
- **Warrant:** owing $3,000 or more in unpaid tickets brings a warrant, and police stop you on sight.
- **Car on file:** a car you fled in stays "known" for 2 game days.

### More than speeding
- **Other offences:** red lights, driving on the pavement, wrong-way driving, weaving through traffic and drunk driving.
- **School zones:** 20 mph limit, 07:00–09:00 and 14:00–16:00 on school days, double fines and an extra point.
- **Work zones:** detected from real road cones, drums and barricades. It takes 5 or more within 15 m of you, at road level, for about 5 seconds, so a few stray cones don't count. The limit is 10 mph lower, with double fines.
- **Speed and red-light cameras:** flash and bill you by mail. You can place your own from the app.
- **Tolls:** toll points ($3) and toll roads (charged by distance on turnpikes and expressways).

### Witnesses
Bystanders you blast past may **call the police**. A witness never fines you; they report you:
- **1 wanted star.** Lose the police and the lookout for your car ends with it.
- **A patrol car is sent.** The nearest police car within 400 m comes after you with lights on. It has 90 seconds to catch up before fleeing counts as evading.
- **Police look out for your car** for 4 minutes. They recognise it from farther away and twice as fast, and pull you over when they do.
- **The search area shows on your map.**

After a call comes in, there are no other witness calls for 3 minutes, and none while police are already looking for your car.

### BG-RADAR detector

Buy the radar detector ($600) on the app's Shop tab. While it's on and you're driving, the **BG-RADAR** dash unit shows on screen and alerts you to police radar before it can clock you. It hears constant-on radar from up to 350 m in town and 550 m on freeways, and follows a car it has picked up so the alert fades as you pull away.

<p align="center">
  <img src="docs/images/radar-ready.png" alt="BG-RADAR idle: speed 38 MPH, READY" width="480"><br>
  <img src="docs/images/radar-ka-ahead.png" alt="BG-RADAR alert: Ka band 34.700 GHz ahead, strong signal" width="480"><br>
  <img src="docs/images/radar-k-behind.png" alt="BG-RADAR alert: K band 24.150 GHz behind, medium signal" width="480"><br>
  <img src="docs/images/radar-ka-left.png" alt="BG-RADAR alert: Ka band 35.500 GHz to the left, weak signal" width="480">
</p>

| Part | Shows |
|---|---|
| Speed box | Your speed in mph or km/h (follows the Units setting). Grey when quiet, red during an alert. |
| Arrow | Where the radar car is: ahead, behind, left or right of your car. It flashes when the signal is strong. |
| Band and frequency | **K** 24.150 GHz for county sheriffs. **Ka** 34.700 or 35.500 GHz for city and state police. |
| Signal meter | 10 bars, green to red, filling as you get closer. |
| READY | No radar in range. |

**Sounds.** Ka band alerts with a fast two-tone warble, and K band with a softer pulsed tone. You hear 1, 2 or 3 pulses depending on the signal strength, and they repeat faster as you get closer. To use your own sounds, replace these files in `scripts/speed_trap/` (22 kHz mono WAV): `alert_ka_1.wav` to `alert_ka_3.wav` and `alert_k_1.wav` to `alert_k_3.wav` (1 = weak, 3 = strong).

**Bands by agency.** The band comes from the officer driving the car: the area code in their model name says which agency they belong to. Leonard County and Kelly County sheriffs run K band; Vice City, Vice Beach, Port Gellhorn and the other city and state police run Ka. Change which codes count as sheriff with `sheriff_codes` in the config.

**In a chase or a mission.** Tickets pause while you have wanted stars or are on a story mission, but the detector keeps working. It only shows while you're driving: not on foot, in a passenger seat or during cutscenes.

**What it can't see.** Laser guns, instant-on radar until it fires, cars with no radar running, and unmarked police cars (about 15% of them). A quiet detector doesn't mean you're safe.

**It's illegal.** If an officer finds it at a traffic stop, you're fined $400 and may lose it.

#### Moving the display and the sign

Pick **MOVE DETECTOR** or **MOVE SIGN** on the app's Options tab, or the matching button in F10. The phone closes and a preview shows where it is now:

| Key / pad | Does |
|---|---|
| Arrow keys / D-pad | Move it |
| Shift (held) | Move faster |
| Page Up / Page Down, or RB / LB | Bigger / smaller |
| Enter / A | Save |
| Backspace / B | Cancel |

The position is saved and kept between sessions. Turn the display off with **DETECTOR DISPLAY** on the Options tab; the beeps keep working.

### Extras
- **Speed-limit sign** in the corner of the minimap. It shows the limit only, not your speed, coloured like a navigation app's: white when you're fine, orange when you're over, red when a ticket is likely. US style, or round metric style.

  <img src="docs/images/sign-45.png" alt="Speed limit 45, under the limit" width="80"> <img src="docs/images/sign-45-orange.png" alt="Speed limit 45, over the limit" width="80"> <img src="docs/images/sign-45-red.png" alt="Speed limit 45, ticket likely" width="80"> <img src="docs/images/sign-work.png" alt="Work zone 25" width="80"> <img src="docs/images/sign-school.png" alt="School zone 20" width="80"> <img src="docs/images/sign-metric-70.png" alt="Metric round sign, 70" width="80">

- **Unmarked police cars:** about 15% of police cars carry no markings.
- **Parked radar units** on freeway shoulders (optional).
- **Court:** contest a ticket within 7 game days. You pay a $150 fee either way. Win and the fine is refunded and the points removed. Lose and you pay $250 in costs on top. Your chances depend on the offence and your record.
- **Traffic school:** $500 to remove 3 points, once a week.
- **Car insurance:** taken from your bank every game week. It's $60 plus $35 per licence point, and doubled while you're suspended.
- **Notices** use the game's own phone notification above the minimap, with its notification sound. Notices that arrive together are merged into one per sender. Set **Notices** to Quiet (no tolls or insurance) or Police (police only) to cut the rest. Everything still goes to the app's Notices tab. If the phone notification isn't available, the mod falls back to the notice card.
- **Pauses** during story missions and cutscenes, so you never get pulled over mid-mission.

---

## The Traffic Court app

<img src="docs/images/app-icon.png" alt="Traffic Court app icon" width="64" align="left">

The tile is on **page 2** of the phone's home screen. Page 1 holds the 14 stock apps and two mod apps. Move the selection **down past the last row** to reach page 2.
<br clear="left">

| Tab | What's on it |
|---|---|
| **Licence** | Valid or suspended, points, unpaid total, warrant, insurance rate, lifetime stats, pay unpaid tickets |
| **Tickets** | Your last 40 tickets. Open one for the details, and contest it if you're still in time |
| **Notices** | The last 20 notices in full |
| **Road** | The current road, limit, your speed, zone, conditions and detector status |
| **Zones** | Mark a school or work zone, speed or red-light camera, or toll point where you stand, or remove the nearest |
| **Shop** | Radar detector, traffic school, mod on or off |
| **Options** | The in-game settings ([see below](#settings)) |

<p align="center">
  <img src="docs/images/app-notices.png" alt="Notices tab" width="190">
  <img src="docs/images/app-zones.png" alt="Zones tab" width="190">
  <img src="docs/images/app-shop.png" alt="Shop tab" width="190">
  <img src="docs/images/app-options.png" alt="Options tab" width="190">
</p>

| Action | Keyboard | Controller |
|---|---|---|
| Change tab | ← / → | D-pad ← / → |
| Move | ↑ / ↓ | D-pad ↑ / ↓ |
| Select, open, contest, change a setting | Enter | A |
| Back or close | Backspace | B |
| Open the app from the home screen (shortcut) | T | Right stick click |

---

## Fines and points

| Offence | Fine | Points |
|---|---|---|
| Speeding | $150 + $12 per mph over | 2 (3 at 16+ over, 4 at 26+ over) |
| Reckless driving (40+ over) | Speeding fine × 2, + $500 | 5 |
| Red light | $250 | 3 |
| Driving on the pavement | $300 | 3 |
| Wrong way | $750 | 4 |
| Weaving | $200 | 2 |
| Drunk driving | $2,500 | 8 |
| Driving while suspended | $2,000 | 4 |
| Evading police | $1,500 | 3 |
| Illegal radar detector | $400 | 0 |

- **Zones:** fines are doubled in school and work zones, with +1 point.
- **Mailed bills:** add a $25 fee.
- **Cap:** no single fine goes above $15,000.
- Every number here can be changed in the config.

---

## Settings

**In game:** use the Traffic Court app's **Options** tab, or the **Speed Trap** window in the VISE menu (**F10**). Both change the same saved settings.

| Setting | Default |
|---|---|
| Speed Trap on/off | On |
| Traffic stop chance (rest are mailed bills) | 60% |
| Ticket from (mph over) | +6 |
| Witness calls send a patrol car | On |
| Witnesses and fleeing give wanted stars | On |
| Notices on screen: All, Quiet (no tolls or insurance) or Police | All |
| Speed-limit sign on/off | On |
| Radar detector display | On |
| Move sign / Move detector | Puts it anywhere on screen ([how](#moving-the-display-and-the-sign)) |
| Units: game setting, mph (US sign) or km/h (round sign) | Game setting |
| Parked radar units on freeways | Off |
| Sign: show only on limit changes or when over | Off |
| Sign: pulse when red | On |
| Sign size and position | Minimap corner (change with Move sign) |

**Resets** (Options tab or F10, press twice within 3 seconds):

| Reset | Clears | Keeps |
|---|---|---|
| Reset licence | Points, suspension, unpaid tickets, warrant, cars on file | Ticket history, stats |
| Fix stuck stop | Any traffic stop, witness lookout, Speed Trap's stars, officer marker, the mod's parked radar cars | Your whole record |
| Reset everything | All of the above, ticket history, stats, traffic school timer | Marked zones, the detector |

**Everything else** is in [`scripts/lib/speed_trap_config.luau`](scripts/lib/speed_trap_config.luau), with a comment on every value: speed limits per road type, fines, points, suspensions, zones and hours, camera and toll prices, witness chances, court odds, insurance rates and more. Save the file and VISE reloads it, no restart needed.

---

## Requirements and compatibility

| | |
|---|---|
| Game | GTA VI build **1.0.2.1** on **VODKA** |
| Script hook | **VISE 0.9.7** (Luau) |
| Phone app | VISE's phone extensions (`vise.gameui.phone`, `picture_rgba`), shipped with the VISE runtime from [Leonida Exchange](https://github.com/Geovannisz/leonida-exchange) |

- **Without the phone extensions,** everything except the app still works, and the log says the app is off.
- **Other mods:** Speed Trap plays fine with Leonida Exchange and RydeME. It uses its own file names (`speed_trap*`) and doesn't replace anyone else's.

---

## Install, update, uninstall

**Install:** extract the zip and double-click **`Install.cmd`**. It looks for VODKA in `%LOCALAPPDATA%\VODKA`. If yours is elsewhere, give the folder, from a command prompt in the extracted folder or by dragging your VODKA folder onto `Install.cmd`:

```
Install.cmd "D:\Games\VODKA"
```

`Install.cmd` is a plain batch file you can read in Notepad. It only copies files with Windows' built-in `robocopy`. It doesn't run PowerShell, change settings or download anything.

**Manual install:** copy everything in `scripts\` into VODKA's `scripts\` folder.

**Update:** run the installer again. If your config differs from the new default, it's saved as `speed_trap_config.luau.bak` first. In-game settings, your record, tickets and notices are kept, because VISE stores them.

**Uninstall:** run this from a command prompt in the extracted folder, adding your VODKA folder after it if it's not in the default place:

```
Install.cmd /uninstall
```

or delete `scripts\speed_trap.luau`, `scripts\lib\speed_trap_*.luau` and `scripts\speed_trap\`.

---

## Known limitations

- **Wanted stars** use `PLAYER::VI_RAISE_PLAYER_WANTED_LEVEL`, which VISE doesn't list by name, so Speed Trap calls it by its hash. Speed Trap is paused during missions, so it gives no stars then.
- **App location:** the app sits on page 2 of the phone, because page 1 holds only two mod apps.
- **Messages app:** notices use the phone notification, not the Messages app. In VISE 0.9.7, opening a mod chat in Messages stops the stock chats from opening.
- **Guessed natives:** some game functions are called with guessed arguments. Each is crash-guarded: if the game stops during its first call, that function stays off from the next start, and the log names it. **F10 → Re-enable guessed natives** turns them back on.

---

## Troubleshooting and FAQ

**Nothing happens.** Check `vise.log` for `[SpeedTrap]`. Without a `loaded` line, the files aren't in VODKA's `scripts` folder. Also check the mod isn't switched off (Options tab or F10).

**I can't find the app.** It's on page 2 of the phone home screen: move down past the last row. Or press T / right stick click on the home screen.

**I never get tickets.** Police need a clear line of sight within radar range, and the mod pauses during missions and cutscenes. You may also be inside the 5-minute grace period after your last citation.

**The limit on a road looks wrong.** Limits come from the game's road data, with a road-type fallback (residential 30, city 40, highway 55, freeway 70). You can change the fallbacks and street-name rules in the config. When reporting it, include the road name from the Road tab.

**Something is stuck** (a stop that never ends, stars that won't clear, a marker left on the map): use **Fix stuck stop** on the Options tab or in F10.

**The game crashed.** Send the `[SpeedTrap]` lines from `vise.log`. If a guessed native caused it, it switches itself off on the next start.

**Reporting a bug:** open an issue with your game build, VISE version, what you did, and the `[SpeedTrap]` lines from `vise.log`.

---

## Building a release

To package your live install, run this from the repository folder:

```powershell
.\tools\build-release.ps1 -Sync
```

This is a maintainer tool, not shipped in the zip. Run it from your own clone; Windows may ask you to allow local scripts first (`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`).

`-Sync` first copies the current files from `%LOCALAPPDATA%\VODKA\scripts` into the repository. The script then builds `dist\Speed-Trap-v<version>.zip` and a SHA-256 checksum. The version is read from `scripts/speed_trap.luau`.

**Layout:**

```
scripts/
  speed_trap.luau           main script: radar, stops, outcomes, menu
  lib/speed_trap_*.luau     config, record, zones, violations, witnesses, HUD sign, BG-RADAR display,
                            phone app, helpers
  lib/speed_trap_agencies.luau  police officer models and their area codes (for detector bands)
  speed_trap/               icon, detector alerts and other sounds
tools/build-release.ps1     builds the release zip
tools/make_alerts.js        makes the detector alert sounds
tools/make_agencies.js      rebuilds the officer model table from a ped name list
tools/render_radar.js       renders the BG-RADAR images in docs/images
Install.cmd                 installer (plain batch, robocopy)
```

---

## Credits and license

- The phone screen method, the phone control lists and the mission checks follow **[Leonida Exchange](https://github.com/Geovannisz/leonida-exchange)** by Geovannisz (MIT). See [NOTICE.md](NOTICE.md).
- Road-cone model names come from Kerosene's object list; police officer model names come from Kerosene's ped list.
- BG-RADAR is an original design. Its alert sounds are generated by `tools/make_alerts.js`; no recorded samples are used.
- Built on VISE and VODKA.

Released under the **MIT License**. See [LICENSE](LICENSE).
