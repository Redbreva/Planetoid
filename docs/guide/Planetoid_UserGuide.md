---
title: Planetoid
subtitle: Classic BBC Micro & Arcade remake for macOS, version 1.3
cover: ../11_micro.png
cover_alt: BBC Micro mode
palette: 5D1F2E 9E3A52 F7E2E8
---
A native macOS remake of the Acornsoft BBC Micro classic **Planetoid** (itself inspired by the arcade classic *Defender*), built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You patrol a planet whose surface wraps all the way round, while snatcher craft drop from orbit to carry the colonists away. Shoot a snatcher and catch its colonist before they hit the ground: lose every colonist and the planet breaks apart. Play on the **Hi-Res** picture, or press F12 at any time for the authentic **BBC Micro** picture.

# Gallery

| ![Title page](../00_title.png) | ![Combat (Hi-Res)](../03_combat.png) |
|---|---|
| ![BBC Micro](../11_micro.png) | ![Patrol](../02_patrol.png) |

# Features
- **Enemies**:

| Enemy      | Points | Behaviour                           |
|---|---|---|
| **Snatchers**  | 150        | Hunt colonists, fire at you             |
| **Husks**      | 150        | Erratic weaving attackers (balanced pursuit) |
| **Minelayers** | 250        | Leave drifting mines                    |
| **Hives**      | 1000       | Burst into **stingers** (150) when shot |
| **Hunters**    | 200        | Arrive if you take too long over a wave |
- **Rules**: ten colonists. Catch a falling colonist for 500, then set them down for another 500. The colonist bonus is paid at the end of each wave. Smart bombs clear the screen and hyperspace jumps you to a random spot. You get an extra ship and smart bomb every 10,000. Every fifth wave lands new colonists and rebuilds a destroyed planet.
- **Long-range scanner** under the score line, centred on your ship, shows the whole planet: terrain, colonists, every enemy and your current view.
- **Renderer** (Metal, everything drawn in code):
  - Jagged wrap-around distance-field mountain spires, crags, and valley basins with strata and a glowing outline.
  - Parallax ranges, stars and a moon.
  - Colour-cycling laser streaks and dynamic lights.
  - HDR bloom with ACES tone mapping.
  - Two pictures (F12): **Hi-Res** (vector art, bloom and lighting) and **BBC Micro** (crisp 1982 BBC Micro 8-bit pixel art, orange mountain ridgeline on jet-black space, calm sparse starfield).
- **Art**: high-resolution Core Graphics vector art (`Art.swift`) for **Hi-Res**, paired with authentic 1982 BBC Micro pixel-art sprites (`RetroArt.swift`) for **BBC Micro**.
- **Sound**: a real-time warm chip synthesiser (triangle, sine, and warm-saw oscillators with LFSR noise, filtering, and reverb). It plays laser chirps, abduction warbles, smart-bomb blasts, hyperspace sweeps, a slow spacious D-Dorian deep-space title and wave theme, and softened retro jingles.
- **High scores**: top 8 with initials (F5), saved to `~/Library/Application Support/Planetoid/highscores.json`.

# The screen

The game is a fixed 4:3 picture (1024 × 768) above a strip of twelve red BBC function keys, like the strip above the keys of a BBC Micro. The window opens at 1024 × 832, or larger if the screen has room, and keeps that shape: resize it or go full screen and the picture is letterboxed with black bars. There are no side panels, no grid and no in-game menus.

- **Score line**, along the top: SCORE, HIGH and WAVE.
- **Long-range scanner**, under the score line, centred on your ship.
- **Spare ships and smart bombs**, at the bottom left; colonists left and hostiles, at the bottom right.
- **The key strip**, under the picture: press a function key or click its key on the strip. A key that can't be used just now is dimmed, and a key that is on is blue.

# Function keys

| Key | Strip | What it does |
|---|---|---|
| F1 | PLAY | Starts a game from the title page (blue PLAYING in a game; RESUME when paused) |
| F2 | PAUSE | Pauses the game, or carries on |
| F3 | SOUND | Sound on or off |
| F4 | MUSIC | Music on or off |
| F5 | HI-SCORES | The high-score table (title page) |
| F6 | CONTROLS | The controls page (title page) |
| F7 | SCORING | The enemies and their points (title page) |
| F8 | CONTROL | KEYS, MOUSE or JOYSTICK (title page or paused) |
| F9 | | Not used |
| F10 | FULLSCRN | Full screen on or off |
| F11 | TITLE | Ends the game and goes back to the title page |
| F12 | HI-RES | Hi-Res picture on, or off for the BBC Micro picture |

M (mute), G (Hi-Res / BBC Micro) and F or ⌃⌘F (full screen) still work too.

# Controls

The keyboard always works. The mouse and a game controller only play when you choose them with **F8** (CONTROL), on the title page or while the game is paused: each press moves on from **KEYS** (keyboard only, the first setting) to **MOUSE** and then **JOYSTICK**. The choice is remembered the next time you play. The pointer always stays visible, and a click never starts a game: Space, Return or F1 do.

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|---|
| Turn and thrust | ← / → or A / D | Pointer left or right of centre | Left stick or D-pad | Left stick or D-pad |
| Climb and dive | ↑ / ↓ or W / S | Pointer height | Left stick or D-pad | Left stick or D-pad |
| Fire | Space, Return or J | Click and hold | R2, ✕, □ or R1 | RT, A, X or RB |
| Smart bomb | Shift or B | Right click / two-finger click | L2 or ○ | LT or B |
| Hyperspace | H, X or Tab | Force Click or middle button | △ or L1 | Y or LB |
| Pause | F2, Esc or P |  | Options | Menu |

**Air-brake turn control**: flicking the stick or keyboard opposite your travel direction brakes hard into a brief forward-facing hover before turning around, making it easy to stop cleanly and engage an incoming alien.

# The title page and its pages

The title page shows the logo, **PRESS SPACE OR F1 TO PLAY** and the top three scores. F5 opens the full high-score table, F6 the controls and F7 the scoring, each on its own page; press the key again or Esc to close it, or Space to play.

| ![High scores (F5)](../01_high_scores.png) | ![Controls (F6)](../06_controls.png) |
|---|---|
| ![Scoring (F7)](../07_scoring.png) | ![Paused](../12_pause.png) |

# Pausing

Press F2, Esc or P (Options or Menu on a controller) to pause. The game stops under a plain **PAUSED** screen: F2 or Esc carries on (F1 RESUME too), F11 goes back to the title page, and F8 changes the controls.

# Installing a release
1. Download Planetoid-v1.3-macOS-arm64.dmg (or the .zip) from the [Releases](https://github.com/Redbreva/Planetoid/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Planetoid** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Planetoid.app` in Terminal.

# Building and running

Everything builds outside iCloud Drive, in `~/Developer/Builds/Planetoid` (`PLANETOID_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```
./bundle_app.sh
open ~/Developer/Builds/Planetoid/Planetoid.app
```

Run the tests (wrap-around maths, terrain, lasers, hives, abductions, husks, rescues, smart bombs, wave bonus, air-brake stop-before-turn):

```
./run_tests.sh
```

Render the screenshot set without opening a window:

```
~/Developer/Builds/Planetoid/.build/release/PlanetoidApp --snapshot ~/Developer/Builds/Planetoid/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Planetoid/dist/`):

```
./package_release.sh 1.3
```

# Layout

| Path | What |
|---|---|
| `Sources/PlanetoidCore/World.swift` | Wrap-around ground profile and distance field |
| `Sources/PlanetoidCore/Game.swift` | Ship, lasers, enemies, colonists, waves and scoring |
| `Sources/PlanetoidApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and shaders |
| `Sources/PlanetoidApp/Art.swift`, `RetroArt.swift`, `Atlas.swift`, `IconRenderer.swift` | Vector & BBC Micro sprite art, glyphs, app icon |
| `Sources/PlanetoidApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, pages, camera, scanner, score line, particles |
| `Sources/PlanetoidApp/BBCFrame.swift` | The 4:3 picture and the function-key strip |
| `Sources/PlanetoidApp/Audio.swift` | Chip synthesiser and music |
| `Sources/PlanetoidApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers (F8 choice), window |

# History

- **v1.3** — The BBC frame: a fixed 4:3 picture over a strip of twelve red BBC function keys, a score line along the top and spare ships at the bottom left, with no side panels or in-game menus; new title page and F5/F6/F7 pages for high scores, controls and scoring; F8 chooses keyboard, mouse or joystick (keyboard only by default, remembered); a plain PAUSED screen; F12 toggles Hi-Res / BBC Micro (the Arcade CRT mode is gone); the pointer always stays visible; solid page backgrounds; refreshed User Guide and screenshots.
- **v1.2** — Authentic 1982 BBC Micro 8-bit pixel-art sprites and rebuilt Arcade CRT mode; warm D-Dorian deep-space chip synth; arcade-paced flight physics with opposite-flick air-brake hover before turning; jagged mountain spires and valleys; calmer Husks; refreshed User Guide and screenshots.
- **v1.1** — Renamed from Skywarden to Planetoid, refined HUD and scanner, and added the illustrated PDF User Guide generator.
- **v1.0** — Initial release (as Skywarden).
