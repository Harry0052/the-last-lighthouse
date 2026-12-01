# The Last Lighthouse

**[Play it in your browser](https://harry0052.github.io/the-last-lighthouse/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original story-adventure mobile game built with **Godot 4.7** and GDScript.

You keep the last working lighthouse on a stormy coast. Each night, ships
call for your light: drag to turn the beam onto them, hold BEAM to throw it
further and through fog, and guide them past the reefs to the harbour.
Each traveller has a story, every night you win writes a page in the
keeper's diary, and one choice on the radio changes how it all ends.

Portrait, fully offline. No accounts, ads, analytics or purchases.

| Harbour | A flare | Found her | Reef ahead | Night won | Through the fog | The radio | The diary | The workshop |
|---|---|---|---|---|---|---|---|---|
| ![](store/screenshots/01_harbour.png) | ![](store/screenshots/02_a_flare_in_the_dark.png) | ![](store/screenshots/03_found_her.png) | ![](store/screenshots/04_reef_ahead.png) | ![](store/screenshots/05_night_won.png) | ![](store/screenshots/06_through_the_fog.png) | ![](store/screenshots/07_a_voice_on_the_radio.png) | ![](store/screenshots/08_the_diary.png) | ![](store/screenshots/09_the_workshop.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:**
  - Automated tests of the lighthouse rules, covering:
    - the beam: thousands of random points are lit exactly when they fall inside the polygon the screen draws;
    - ships brought home counted and paid once;
    - every wreck touches the reef it is wrecked on and is warned about first;
    - drift, fog and oil;
    - the choice made once;
    - diary pages and endings following what happened;
    - save repair;
    - twenty nights of random play.
  - An automated play-through that drives every screen with real touch input at four screen sizes, with larger text and on a notched phone. It:
    - finds the first ship with a sideways drag and a second finger on BEAM;
    - checks that pause freezes every ship;
    - measures on real pixels that "Brighter sea" lifts the dark;
    - finishes the story.
  - A 20-minute random-input soak.
  - A balance report:
    - a reference keeper finishes the story both ways;
    - a lamp left still loses.
  - A debug Android build.

  Numbers and raw evidence are in [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:** play on a physical phone, whether the sea is readable in daylight on a real screen, how two-finger play (drag and BEAM) feels on glass, frame rate on real hardware, and how the sound actually sounds. See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md).
- **Needs you:** developer accounts, signing keys, a final bundle identifier and the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

- **Turn the beam:** drag sideways anywhere on the sea, or tap the sea to point the beam at that spot.
- **A ship in the beam** sails at full speed and steers back onto its course.
- **A ship left in the dark** slows down and drifts with the wind.
  - When a ship is about to touch a reef, a ring and a warning triangle appear around it, with a line to the reef. The warning comes about two seconds ahead, whatever you do next.
  - The result says exactly why each ship was lost.
- **Hold BEAM** for a longer, wider beam. It also shows ships inside fog, which nothing else can.
  - BEAM burns lamp oil; the oil creeps back while the beam rests.
  - BEAM works with any finger, so you can steer with one hand and boost with the other.
- **Win a night** by bringing home enough ships.
  - Ships pay coins. Spend them in the Workshop on a wider lens or a bigger oil tank.
  - A lost night costs nothing. Every page, coin and upgrade is kept, and the night can be tried again at once.
- **Story and diary:**
  - Before the third night the Grey Gull, a smuggling schooner, asks you to keep your light off her. You choose once.
  - The diary's pages depend on who you brought home and on that choice. So does the ending.
  - Any night can be watched again from the diary.
- **Brighter sea** in the settings raises the darkest things on the water to a readable brightness.

| Night | Ships | Need | New |
|---|---|---|---|
| 1 First Watch | 2 | 1 | the Merry Wren; one reef |
| 2 Fog Bank | 3 | 2 | fog; Post Boat Juniper |
| 3 The Offer | 3 | 2 | the radio choice; the Lantern Ferry |
| 4 Crosswinds | 4 | 3 | Seabird, sailing alone |
| 5 Two Flares | 4 | 3 | two flares at once on opposite sides |
| 6 The Admiral | 4 | 3 | Admiral Hale |
| 7 The Last Night | 6 | 5 | every traveller at once; the ending |

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. The automated
play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/lighthouse-shots 390x844
```

`tools/collect_evidence.sh` runs everything and refreshes `docs/evidence/`;
`tools/make_test_report.py` then rebuilds `docs/TEST_REPORT.md` from it.

## Project layout

```text
main.tscn               boot scene
scenes/                 home (the harbour), watch (a night), diary, workshop
scripts/core/           boot, palette, content loading, the save model
scripts/game/           the night (beam, ships, reefs, fog), the keeper's progress, the reference keeper
scripts/ui/             screens, the sea view, HUD, panels and all drawing code
kit/                    shared foundation: save file, audio, screen flow, clock, widgets, test tools
data/                   tuning.json, ships.json, nights.json, story.json
assets/                 fonts (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (audio, icons, balance report, evidence, report)
docs/                   test report, device test plan, export steps, store listing, bugs
```

The rules never touch nodes: `scripts/game/night.gd` steps a night at a fixed
1/60 s and holds the one polygon that is both drawn on screen and used to
decide what is lit; `scripts/game/keeper.gd` keeps the story between nights.

## Tuning and content

- Nights, reefs, fog and routes are in `data/nights.json`; the vessels and the six travellers in `data/ships.json`; the choice, diary pages and endings in `data/story.json`; numbers in `data/tuning.json`.
- After changing them, check that every route clears the reefs, that the story can still be finished, and that a still lamp cannot win:

```bash
godot --headless --path . --script res://tools/night_report.gd
```

- Sound is rendered by `tools/make_audio.py`; icons by `tools/make_icons.gd`.

## Browser preview

The playable page linked at the top is the game's real web export (Godot,
single-threaded, so it runs on plain static hosting) inside a phone-frame page.
It lives on the `gh-pages` branch and is served by GitHub Pages. To rebuild it:

```bash
tools/make_web_preview.sh /tmp/preview
```

Then commit the contents of that folder to `gh-pages`. Progress in the browser
is saved in the browser's own storage.

## Credits and licences

Game design, story, code, art and audio in this repository are original to
this project. See [LICENSE.md](LICENSE.md) for terms and third-party notices
(Godot Engine, and the Nunito and Lora fonts under the SIL Open Font
License). The design brief this was built from is kept as
[GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).
