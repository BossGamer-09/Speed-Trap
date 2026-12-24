**Speed Trap 2.6.0**: traffic law for GTA VI single player (VODKA + VISE 0.9.7, build 1.0.2.1).

![BG-RADAR alert: Ka band ahead, strong signal](https://raw.githubusercontent.com/BossGamer-09/Speed-Trap/main/docs/images/radar-ka-ahead.png)

### What's new: the BG-RADAR detector
With the radar detector bought and switched on, the **BG-RADAR** dash unit shows on screen while you drive:
- **Speed box:** your speed in mph or km/h. It turns red during an alert.
- **Arrow:** points to the radar car (ahead, behind, left or right of your car) and flashes when the signal is strong.
- **Band and frequency:** **K** 24.150 GHz for county sheriffs, **Ka** 34.700 or 35.500 GHz for city and state police. The band comes from the officer driving the car.
- **Signal meter:** 10 bars, green to red, filling as you get closer.
- **New alert sounds** replace the old beep: a fast two-tone warble for Ka and a softer pulsed tone for K, with 1 to 3 pulses by signal strength. They're original sounds; replace the `alert_*.wav` files to use your own.
- **Works in chases:** tickets pause while you have wanted stars, but the detector keeps showing where the police are.

### Move mode
Put the detector display or the speed-limit sign anywhere on screen. Pick **MOVE DETECTOR** or **MOVE SIGN** on the Options tab (or in F10), then:
- **Arrows / D-pad:** move it (hold Shift to move faster).
- **Page Up / Page Down or RB / LB:** resize it.
- **Enter / A:** save. **Backspace / B:** cancel.

### Also in this release (2.5.0 was never published on its own)
- **Officer on the map:** the patrol car pulling you over is marked on your map and minimap until the stop ends.
- **Quieter notifications:** new **Notices** setting with All, Quiet or Police only. Hidden notices still go to the Notices tab.
- **Sign and units settings:** turn the speed-limit sign on or off, and pick game setting, mph or km/h.
- **Witness cooldown:** no other witness calls for 3 minutes after one comes in, and none while police are already looking for your car.
- The Options tab scrolls when its rows don't fit.
- **Fixed:** a witness star could be reported as lost a moment after it was given, ending the lookout.

### Install
Extract the zip and double-click `Install.cmd`. Updating works the same way: your config is backed up first. For a VODKA folder outside `%LOCALAPPDATA%\VODKA`, drag that folder onto `Install.cmd`, or run `Install.cmd "D:\Games\VODKA"`. To remove the mod, run `Install.cmd /uninstall`. The phone app needs the VISE phone extensions shipped with Leonida Exchange's runtime.

### Known limitations
- The app tile is on page 2 of the phone home screen.
- Which officer area codes count as sheriff (K band) is set in the config (`sheriff_codes`). Leonard County and Kelly County are on K by default.
- Unmarked police cars don't show up on the detector.
- Some game functions are called with guessed arguments. Each is crash-guarded and switches itself off if it ever fails.

Full details in the [README](https://github.com/BossGamer-09/Speed-Trap#bg-radar-detector) and [CHANGELOG](https://github.com/BossGamer-09/Speed-Trap/blob/main/CHANGELOG.md).
