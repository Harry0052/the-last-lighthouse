# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never run on a physical phone. | The blueprint's top risk is "too dark to play". The sea's brightness was measured on screenshots, not on a real phone in a lit room. Two-finger play (drag and BEAM) was tested with scripted touches only. | Run `docs/MANUAL_TEST.md` on real devices, indoors and outdoors. |
| 2 | Whether new players understand the strategy is untested with people. | The guide is three touches: the briefing, a drag towards the flare, BEAM. The bot does them in a few seconds. Whether players then understand that ships in the dark drift needs watching real players. The reef warnings and the result's explanations are the safety net. | Watch five new players. |
| 3 | Audio has not been listened to by a person. | All sounds and both music loops are synthesised by code and checked only numerically. | Listen on a phone speaker and headphones; tune `tools/make_audio.py`. |
| 4 | Bundle identifier is a placeholder (`com.harry0052.thelastlighthouse`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 5 | Only a debug-signed APK was built. | Store builds need a release keystore and a Mac with Xcode for iOS. | Follow `docs/EXPORT.md`. |

## P2

| # | Issue | Notes |
|---|---|---|
| 6 | The balance has only been played by a script. | `docs/night_report.txt`:<br>- The reference keeper finishes the story both ways, buying upgrades as it goes.<br>- Night 6 needs at least one upgrade.<br>- The best ending (every traveller home on the last night) was not reached by the script. That is intended to be hard, and is unproven with people. |
| 7 | "A voice cue" is a radio crackle and chime with the traveller's words in a card, not recorded speech. | The blueprint excludes full voice acting. |
| 8 | Once the story is told, nights can be replayed from the diary for coins, but nothing new unlocks. | |
| 9 | Ship sizes are small on a 360-pt-wide phone. | The flare, the lantern glow and the warning ring help find them. Brighter sea helps more. |
| 10 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 11 | English only. | All text is in code and data. |
| 12 | The debug APK manifest lists `android.permission.DUMP` (from Godot's debug template). | Confirm it is absent from the release build's manifest. |
| 13 | Safe-area insets were only exercised with simulated values. | Check on a notched device. |
