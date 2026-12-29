# Planetoid (for macOS and the web) — v1.8

A remake of the Acornsoft BBC Micro classic **Planetoid** (itself inspired by the arcade classic *Defender*), written in Swift. There are two versions, made from the same source:

- **macOS:** a native Mac app, ready to [download](https://github.com/Redbreva/Planetoid/releases/latest), built to current standards: Retina Metal rendering with HDR bloom, dynamic lighting, particle effects, haptics, and full controller support.
- **Web:** the same game in a browser, on a Mac, Windows or Linux computer. You build it yourself: see [Web/README.md](Web/README.md).

Patrol a planet whose surface wraps all the way round. Snatcher craft drop from orbit to carry the colonists
away. Shoot a snatcher and its colonist falls, so catch them before they hit the ground. A snatcher that reaches
the top of the sky turns into a husk. Lose every colonist and the planet breaks apart.

## Gallery

| Title page | Combat (Hi-Res) |
|---|---|
| ![Title page](docs/00_title.png) | ![Combat (Hi-Res)](docs/03_combat.png) |
| **BBC Micro** | **Paused** |
| ![BBC Micro](docs/11_micro.png) | ![Paused](docs/12_pause.png) |
| **High scores (F5)** | **Controls (F6)** |
| ![High scores](docs/01_high_scores.png) | ![Controls](docs/06_controls.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.8** | Engine rumble only with the controller (this code) | `Planetoid-v1.8-macOS-arm64.dmg`, `Planetoid-v1.8-macOS-arm64.zip` |
| **v1.7** | Click to start with the mouse | `Planetoid-v1.7-macOS-arm64.dmg`, `Planetoid-v1.7-macOS-arm64.zip` |
| **v1.6** | Clearer title page and a clean start | `Planetoid-v1.6-macOS-arm64.dmg`, `Planetoid-v1.6-macOS-arm64.zip` |
| **v1.5** | Remembered display | `Planetoid-v1.5-macOS-arm64.dmg`, `Planetoid-v1.5-macOS-arm64.zip` |
| **v1.4** | Controller pause and low-battery warning | `Planetoid-v1.4-macOS-arm64.dmg`, `Planetoid-v1.4-macOS-arm64.zip` |
| **v1.3** | The BBC frame and function-key strip | `Planetoid-v1.3-macOS-arm64.dmg`, `Planetoid-v1.3-macOS-arm64.zip` |
| **v1.2** | Earlier release (BBC Micro art, warm synth) | `Planetoid-v1.2-macOS-arm64.dmg`, `Planetoid-v1.2-macOS-arm64.zip` |
| **v1.1** | Earlier release (renamed to Planetoid) | `Planetoid-v1.1-macOS-arm64.dmg`, `Planetoid-v1.1-macOS-arm64.zip` |
| **v1.0** | First release, as Skywarden | `Skywarden-v1.0-macOS-arm64.dmg`, `Skywarden-v1.0-macOS-arm64.zip` |

1. Download `Planetoid-v1.8-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Planetoid/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Planetoid** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Planetoid.app` in Terminal.

## What's New in v1.8

- **No engine rumble with KEYS or MOUSE**: a connected controller kept its faint engine rumble going while you thrust, whatever was chosen on `F8`. Now you feel it only with JOYSTICK.
- **A web version**: the game can now also be built to play in a browser (see [Web/README.md](Web/README.md)), with the same engine rumble.

## What Was New in v1.7

- **Click to start**: with MOUSE chosen on `F8`, a click on the picture now starts the game, and closes the High scores, Controls and Scoring pages. The title page says so. With KEYS or JOYSTICK, a click still does nothing.

## What Was New in v1.6

- **A clearer title page**: the lettering stands on dark panels, so the scene no longer shows through it.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.5

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v1.4

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.
- **A BBC Micro title page**: in the BBC Micro picture, the title is built from blocky character cells in BBC colours.

## Key Features

- **The BBC frame**: a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys, in a
  1024 × 832 window that keeps its shape and letterboxes when resized or full screen. The score line (SCORE, HIGH,
  WAVE) runs along the top, the spare ships and smart bombs sit at the bottom left, and there are no side panels or
  in-game menus. Click a key on the strip or press its F-key: keys that can't be used are dimmed, and a key that is on
  is blue.
- **Title page**: the logo, PRESS SPACE OR F1 TO PLAY and the top three scores, with full pages for the high scores
  (`F5`), the controls (`F6`) and the scoring (`F7`).
- **Enemies**:

  | Enemy | Points | Behaviour |
  |---|---|---|
  | **Snatchers** | 150 | Hunt colonists, fire at you |
  | **Husks** | 150 | Erratic weaving attackers (pursuit balanced for fair counter-play) |
  | **Minelayers** | 250 | Leave drifting mines |
  | **Hives** | 1000 | Burst into **stingers** (150) when shot |
  | **Hunters** | 200 | Arrive if you take too long over a wave |

- **Rules**: ten colonists. Catch a falling colonist for 500, then set them down for another 500. The colonist
  bonus is paid at the end of each wave. Smart bombs clear the screen and hyperspace jumps you to a random spot.
  You get an extra ship and smart bomb every 10,000. Every fifth wave lands new colonists and rebuilds a
  destroyed planet.
- **Long-range scanner** under the score line, centred on your ship, shows the whole planet: terrain, colonists,
  every enemy and your current view.
- **Renderer** (Metal, everything drawn in code):
  - Jagged wrap-around distance-field mountain spires, crags, and valley basins with strata and a glowing outline.
  - Parallax ranges, stars and a moon.
  - Colour-cycling laser streaks and dynamic lights.
  - HDR bloom with ACES tone mapping.
  - Two pictures (`F12`): **Hi-Res** (vector art, bloom and lighting) and **BBC Micro** (crisp 1982 BBC Micro 8-bit pixel art, orange mountain ridgeline on jet-black space, and a calm sparse starfield).
- **Art**: high-resolution Core Graphics vector art (`Art.swift`) for **Hi-Res**, paired with authentic 1982 BBC Micro pixel-art sprites (`RetroArt.swift`) for **BBC Micro**.
- **Sound**: a real-time warm chip synthesiser (triangle, sine, and warm-saw oscillators with LFSR noise, filtering, and reverb). It plays laser chirps, abduction warbles, smart-bomb blasts, hyperspace sweeps, a slow spacious D-Dorian deep-space title and wave theme, and softened retro jingles.
- **High scores**: top 8 with initials (`F5`), saved to `~/Library/Application Support/Planetoid/highscores.json`.

## Controls

The keyboard always works. The mouse and a game controller only play when chosen with `F8` (CONTROL: KEYS, MOUSE
or JOYSTICK) on the title page or while paused; it is keyboard only at first, and the choice is remembered between runs.
The pointer always stays visible. `Space`, `Return` or `F1` start a game. With MOUSE chosen, so does a click on the picture;
with KEYS or JOYSTICK, a click never does.

| Action | Keyboard | Mouse / trackpad (`F8` MOUSE) | DualSense (`F8` JOYSTICK) | Xbox (`F8` JOYSTICK) |
|---|---|---|---|---|
| Turn and thrust | `←` / `→` or `A` / `D` | Pointer left or right of centre | Left stick or D-pad | Left stick or D-pad |
| Climb and dive | `↑` / `↓` or `W` / `S` | Pointer height | Left stick or D-pad | Left stick or D-pad |
| Fire | `Space`, `Return` or `J` | Click and hold | `R2`, `✕`, `□` or `R1` | `RT`, `A`, `X` or `RB` |
| Smart bomb | `Shift` or `B` | Right click / two-finger click | `L2` or `○` | `LT` or `B` |
| Hyperspace | `H`, `X` or `Tab` | Force Click or middle button | `△` or `L1` | `Y` or `LB` |
| Pause | `F2`, `Esc` or `P` | | Options | Menu |

The function keys, on the keyboard or clicked on the strip:

| Key | Strip | What it does |
|---|---|---|
| `F1` | PLAY | Starts a game from the title page (blue PLAYING in a game; RESUME when paused) |
| `F2` | PAUSE | Pauses the game, or carries on |
| `F3` | SOUND | Sound on or off |
| `F4` | MUSIC | Music on or off |
| `F5` | HI-SCORES | The high-score table (title page) |
| `F6` | CONTROLS | The controls page (title page) |
| `F7` | SCORING | The enemies and their points (title page) |
| `F8` | CONTROL | KEYS, MOUSE or JOYSTICK (title page or paused) |
| `F10` | FULLSCRN | Full screen on or off |
| `F11` | TITLE | Ends the game and goes back to the title page |
| `F12` | HI-RES | Hi-Res picture on, or off for the BBC Micro picture |

`M` (mute), `G` (Hi-Res / BBC Micro) and `F` or `⌃⌘F` (full screen) still work too.

**Air-brake turn control**: flicking the stick or keyboard opposite your travel direction brakes hard into a brief forward-facing hover before turning around, making it easy to stop cleanly and engage an incoming alien.

## User Guide

The illustrated user guide, `Planetoid_UserGuide.pdf`, is packed beside the app in the release downloads.

It is built from `docs/guide/Planetoid_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Planetoid` (`PLANETOID_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open ~/Developer/Builds/Planetoid/Planetoid.app
```

Run the tests (wrap-around maths, terrain, lasers, hives, abductions, husks, rescues, smart bombs, wave bonus, air-brake stop-before-turn):

```zsh
./run_tests.sh
```

Render the screenshot set without opening a window:

```zsh
~/Developer/Builds/Planetoid/.build/release/PlanetoidApp --snapshot ~/Developer/Builds/Planetoid/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Planetoid/dist/`):

```zsh
./package_release.sh 1.8
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `Sources/PlanetoidCore/World.swift` | Wrap-around ground profile and distance field |
| `Sources/PlanetoidCore/Game.swift` | Ship, lasers, enemies, colonists, waves and scoring |
| `Sources/PlanetoidApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and shaders |
| `Sources/PlanetoidApp/Art.swift`, `RetroArt.swift`, `Atlas.swift`, `IconRenderer.swift` | Vector & BBC Micro sprite art, glyphs, app icon |
| `Sources/PlanetoidApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, pages, camera, scanner, score line, particles |
| `Sources/PlanetoidApp/BBCFrame.swift` | The 4:3 picture and the function-key strip |
| `Sources/PlanetoidApp/Audio.swift` | Chip synthesiser and music |
| `Sources/PlanetoidApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers (F8 choice), window |

## History

- **v1.8** — A connected controller no longer rumbles with the engine when KEYS or MOUSE is chosen on `F8`. A web version, built from the same source.
- **v1.7** — With MOUSE chosen on `F8`, a click on the picture starts the game; with KEYS or JOYSTICK it does nothing.
- **v1.6** — Clearer title page and a clean start: A clearer title page: the lettering stands on dark panels, so the scene no longer shows through it. A clean start: the key or button that starts a game is no longer also taken as your first move or shot in it.
- **v1.5** — The game starts in the BBC Micro picture the first time and remembers the display last chosen with `F12`.
- **v1.4** — The game pauses when the controller disconnects, a low-battery warning, and a clearer pause screen.
- **v1.3** — The BBC frame: a fixed 4:3 picture over a strip of twelve red BBC function keys, a score line along the top and spare ships at the bottom left, with no side panels or in-game menus; new title page and F5/F6/F7 pages for high scores, controls and scoring; F8 chooses keyboard, mouse or joystick (keyboard only by default, remembered); a plain PAUSED screen; F12 toggles Hi-Res / BBC Micro (the Arcade CRT mode is gone); the pointer always stays visible; solid page backgrounds; refreshed User Guide and screenshots.
- **v1.2** — Authentic 1982 BBC Micro 8-bit pixel-art sprites and rebuilt Arcade CRT mode; warm D-Dorian deep-space chip synth; arcade-paced flight physics with opposite-flick air-brake hover before turning; jagged mountain spires and valleys; calmer Husks; refreshed User Guide and screenshots.
- **v1.1** — Renamed from Skywarden to Planetoid, refined HUD and scanner, and added the illustrated PDF User Guide generator.
- **v1.0** — Initial release (as Skywarden).
