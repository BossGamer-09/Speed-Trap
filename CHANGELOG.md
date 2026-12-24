# Changelog

## Unreleased

- **Reset options** on the Options tab and in F10 (press twice within 3 seconds to confirm):
  - **Reset licence:** clears points, suspension, unpaid tickets, warrant, cars on file and owed evasion fines. Keeps your ticket history.
  - **Fix stuck stop:** ends any traffic stop, the witness lookout and the stars Speed Trap gave you, and clears the officer marker, the mod's parked radar cars and the detector's tracking. Keeps your record.
  - **Reset everything:** all of the above plus the ticket history, stats and traffic school timer. Your marked zones and the detector are kept.
- **Fewer stutters:** saves are queued and written one at a time (each write saves the whole data file, 1–2 ms), instead of several in one frame. The phone app no longer repaints its whole screen on frames where the picture can't be sent.
- The detector keeps alerting during a traffic stop, and keeps following a car it has heard even if the officer gets out. When an alert ends, the log says why.
- **Longer detector range:** 350 m in town and 550 m on freeways (was about 120 m and 210 m). New patrol cars are swept for once a second; a car the detector has picked up is followed until it's out of reach, so the alert fades as you pull away instead of cutting off. The meter eases down rather than dropping.
- Instant-on officers who fire at you keep transmitting for 6–10 seconds while they track you; their bursts at other traffic can be heard anywhere in range.
- **Performance:** about 40% less time per frame in normal play (0.21 ms to 0.13 ms on average). Game time is saved every 2 minutes instead of every 20 seconds (each save writes the data file), the on-foot path no longer makes new tables every frame, the detector and sign reuse their picture names, and detector pictures are built ahead of time, one per frame.
- **Radar variety.** Each patrol car rolls its speed gear by agency: no radar, constant-on radar, instant-on radar (silent until it fires a short burst) or laser (invisible to the detector). Shares are in radar_setups; freeways get more laser.
- The detector works during story missions (tickets still pause), but only while you drive: it hides in cutscenes and in passenger seats.
- Cutscenes are caught more reliably: the cutscene flag, a scripted camera in place of the gameplay camera, or a faded-out screen all hide the detector and the speed sign.
- The detector signal meter is one row of 10 LEDs (the slanted bars looked like two overlapping rows).

## 2.6.0

- **BG-RADAR detector display.** With the radar detector on, a dash unit sits at the top of the screen:
  - your speed, in a box that turns red during an alert
  - an arrow pointing to the radar car (front, rear, left or right of your car), flashing when the signal is strong
  - the band (K or Ka) and frequency; each patrol car keeps its own band
  - a 10-bar signal meter, green to red, that fills as you get closer

  Turn it on or off from the Options tab or F10. With the display on, the "police radar ahead" banner no longer shows.
- **New detector alert sounds** in place of the single beep: a fast two-tone warble for Ka band and a softer pulsed tone for K band, with 1 to 3 pulses by signal strength. They are original sounds, made by tools/make_alerts.js. To use your own, replace scripts/speed_trap/alert_ka_1..3.wav and alert_k_1..3.wav (22 kHz mono WAV).
- **Bands by agency.** County sheriffs run K band; city and state police run Ka (34.700 or 35.500 GHz). The agency comes from the officer driving the car (the area code in their model name). The sheriff codes are set in the config (sheriff_codes).
- **Move mode.** Place the detector display or the speed-limit sign anywhere on screen with a live preview: arrows or D-pad to move (Shift for faster), Page Up/Down or RB/LB to resize, Enter or A to save, Backspace or B to cancel. Start it from MOVE DETECTOR / MOVE SIGN on the Options tab or from F10.
- The Options tab scrolls when its rows don't fit.
- The detector (display and beeps) keeps working while you have wanted stars; only tickets pause in a chase.
- Detector arrows take the radar's position relative to your car from the game, so they point the right way.
- Fixed: a witness star could be reported as lost a moment after it was given, ending the lookout.

## 2.5.0

- **Officer on the map:** the patrol car pulling you over is marked on your map and minimap until the stop ends.
- **Witness cooldown:** after a witness call comes in, there are no other witness calls for 3 minutes (was 90 seconds from when the witness started calling), and none while police are already looking for your car.
- **Quieter notifications:** new **Notices** setting. All, Quiet (police, tickets, court and licence) or Police only. Hidden notices still go to the Notices tab.
- **Sign and units settings:** turn the speed-limit sign on or off, and pick units (game setting, mph with the US sign, or km/h with the round sign) from the app or F10.
- The Options tab fits all 12 settings.

## 2.4.3

- **Wanted stars work.** GTA VI ignores the old `SET_PLAYER_WANTED_LEVEL` call. Speed Trap now uses `VI_RAISE_PLAYER_WANTED_LEVEL`, and reads and clears stars with the player's ped, not the player ID. Witness calls and reckless driving give 1 star, and fleeing a stop gives 2.
- **Losing stars:** pull over and take the ticket (or pass the sobriety test) and the stars are cleared. Lose the police and the witness lookout and its map area end too.
- New setting: **Wanted stars** (Options tab and F10), on by default.

## 2.4.2

- **Native notifications:** notices now use the game's own phone notification above the minimap, with its sound, in place of the notice card. Long notices no longer need splitting. The card is kept as a fallback.
- **Work zones are stricter:** 5 or more cones, drums or barricades within 15 m of you and at road level, seen on 3 checks in a row (about 5 seconds). A zone ends after 3 checks without them. This stops stray cones from starting a work zone.
- **App fixes:** the seven tab names no longer overlap, and the footer's up arrow draws properly.
- README images are now renders of the app and the speed-limit sign.

## 2.4.1

- **Installer:** `Install.cmd` is now a plain batch file that copies the files with Windows' built-in robocopy. No PowerShell and no execution-policy bypass. It works the same way: default or custom VODKA folder, config backup, `/uninstall`. The mod itself is unchanged.

## 2.4.0

- **Options tab** in the Traffic Court app: mod on/off, stop chance, ticket threshold, witness patrol cars, parked radar units, sign smart-show, pulse and size. These are the same settings as the F10 menu.
- **Notice merging:** tickets, bills, tolls and court notices that arrive within a few seconds become one card per sender. Police instructions still show at once.

## 2.3.0

- **Missions:** Speed Trap pauses during story missions and cutscenes. A stop under way ends when a mission starts.
- **Witness calls** send the nearest manned patrol car after you, lights on. It has 90 seconds to catch up before evading counts.
- **Notices tab** in the app: the last 20 notices in full.
- Witness calls ask for 1 wanted star and never lower a higher level.

## 2.2.0

- **Work zones:** detected from the game's real road cone, drum and barricade models.
- **Parked radar units** on freeway shoulders rebuilt on a safe vehicle search (optional).
- **Sign options:** smart-show (only on limit changes or when over) and pulse when red.
- **Contest tickets in court:** a fee and a chance of winning; if you lose, you also pay costs.
- **Traffic school:** pay to remove points, once a week.
- **Car insurance:** a weekly premium that rises with licence points.
- **Unmarked police cars:** invisible to the radar detector.
- **Map:** the witness lookout search area.
- Long notices split into numbered cards. Notice cards show the Traffic Court icon.
- **Phone app:** the stock phone's controls are off while it's open, and Back no longer closes the whole phone. Screen hand-over reworked.
- **Removed:** the Messages-app texts option (VISE bug).

## 2.1.0

- Code clean-up and refactor.
- A **grace period** after a citation, so the next police car doesn't ticket you again.
- Witnesses only report to police (lookout); they never fine you.
- **Speed-limit sign** in the minimap corner (US or metric style, school and work variants).

## 2.0.0

- **Traffic Court phone app** (tile, plus T / right stick shortcut).
- **Witness call-ins.**
- Notices on the game's notice card.

## 1.x

- Police radar, traffic stops and bank-billed tickets, licence points and suspensions.
- Warrants, known cars, school and work zones, speed and red-light cameras, tolls.
- Red-light, pavement, wrong-way, weaving and drunk-driving offences, and a radar detector.
