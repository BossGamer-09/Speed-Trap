**Speed Trap 2.6.1**: traffic law for GTA VI single player (VODKA + VISE 0.9.7, build 1.0.2.1).

![BG-RADAR alert: Ka band to the left, weak signal](https://raw.githubusercontent.com/BossGamer-09/Speed-Trap/main/docs/images/radar-ka-left.png)

### Detector
- **Longer range:** 350 m in town and 550 m on freeways (was about 120 m and 210 m).
- **Fades out properly:** once the detector picks up a car, it follows that car until it's out of range, so the alert fades as you pull away instead of cutting off. It keeps alerting up close, through a traffic stop, and even if the officer gets out.
- **Radar variety:** not every patrol car runs radar. Each car has no radar, constant-on radar (early warning), instant-on radar (silent until the officer fires a burst) or laser (the detector can't see it). Shares differ for sheriffs and city/state police.
- **One row of 10 LEDs** for the signal meter.
- **Works in missions** while you drive. It hides on foot, in passenger seats and during cutscenes.

### Resets
New on the Options tab and in F10. Press twice within 3 seconds to confirm.
- **Reset licence:** clears points, suspension, unpaid tickets, warrant and cars on file. Keeps your ticket history.
- **Fix stuck stop:** for when something breaks. Ends any stop, the lookout and Speed Trap's stars, and clears the officer marker and the mod's police cars. Keeps your record.
- **Reset everything:** a full wipe of record, history and stats. Marked zones and the detector are kept.

### Performance
- About 0.13 ms per frame in normal play (was 0.21 ms).
- Fewer stutters: saves are written one at a time instead of several in one frame, and the phone app no longer redraws its screen on frames where the picture can't be sent.

### Install
Extract the zip and double-click `Install.cmd`. Updating works the same way: your config is backed up first. For a VODKA folder outside `%LOCALAPPDATA%\VODKA`, drag that folder onto `Install.cmd`, or run `Install.cmd "D:\Games\VODKA"`. To remove the mod, run `Install.cmd /uninstall`. The phone app needs the VISE phone extensions shipped with Leonida Exchange's runtime.

### Known limitations
- The app tile is on page 2 of the phone home screen.
- Which officer area codes count as sheriff (K band) is set in the config (`sheriff_codes`).
- Some game functions are called with guessed arguments. Each is crash-guarded and switches itself off if it ever fails.

Full details in the [README](https://github.com/BossGamer-09/Speed-Trap#bg-radar-detector) and [CHANGELOG](https://github.com/BossGamer-09/Speed-Trap/blob/main/CHANGELOG.md).
