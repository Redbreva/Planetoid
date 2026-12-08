# Planetoid — v1.2

A native macOS remake of the Acornsoft BBC Micro classic **Planetoid** (itself inspired by the arcade classic *Defender*), built to current standards: Retina Metal rendering with HDR bloom, dynamic lighting, particle effects, haptics, and full controller support.

Patrol a planet whose surface wraps all the way round. Snatcher craft drop from orbit to carry the colonists
away. Shoot a snatcher and its colonist falls, so catch them before they hit the ground. A snatcher that reaches
the top of the sky turns into a husk. Lose every colonist and the planet breaks apart.

## Gallery

| Title screen | Combat (Modern HD) |
|---|---|
| ![Title screen](docs/00_title.png) | ![Combat (Modern HD)](docs/03_combat.png) |
| **Arcade CRT** | **BBC Micro** |
| ![Arcade CRT](docs/10_crt.png) | ![BBC Micro](docs/11_micro.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.2** | Current version (this code) | `Planetoid-v1.2-macOS-arm64.dmg`, `Planetoid-v1.2-macOS-arm64.zip` |
| **v1.1** | Previous release (renamed to Planetoid) | `Planetoid-v1.1-macOS-arm64.dmg`, `Planetoid-v1.1-macOS-arm64.zip` |
| **v1.0** | First release, as Skywarden | `Skywarden-v1.0-macOS-arm64.dmg`, `Skywarden-v1.0-macOS-arm64.zip` |

1. Download `Planetoid-v1.2-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Planetoid/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Planetoid** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Planetoid.app` in Terminal.

## Key Features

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
- **Long-range scanner** across the top, centred on your ship, shows the whole planet: terrain, colonists,
  every enemy and your current view.
- **Renderer** (Metal, everything drawn in code):
  - Jagged wrap-around distance-field mountain spires, crags, and valley basins with strata and a glowing outline.
  - Parallax ranges, stars and a moon.
  - Colour-cycling laser streaks and dynamic lights.
  - HDR bloom with ACES tone mapping.
  - Three display modes (`G`): **Modern HD**, **Arcade CRT** (authentic 8-bit pixel art with CRT scanlines, phosphor bloom, and subtle curvature), and **BBC Micro** (crisp 1982 BBC Micro 8-bit pixel art, orange mountain ridgeline on jet-black space, and a calm sparse starfield).
- **Art**: high-resolution Core Graphics vector art (`Art.swift`) for **Modern HD**, paired with authentic 1982 BBC Micro pixel-art sprites (`RetroArt.swift`) for **BBC Micro** and **Arcade CRT** modes.
- **Sound**: a real-time warm chip synthesiser (triangle, sine, and warm-saw oscillators with LFSR noise, filtering, and reverb). It plays laser chirps, abduction warbles, smart-bomb blasts, hyperspace sweeps, a slow spacious D-Dorian deep-space title and wave theme, and softened retro jingles.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Planetoid/highscores.json`.

## Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Turn and thrust | `←` / `→` or `A` / `D` | Pointer left or right of centre | Left stick or D-pad | Left stick or D-pad |
| Climb and dive | `↑` / `↓` or `W` / `S` | Pointer height | Left stick or D-pad | Left stick or D-pad |
| Fire | `Space`, `Return` or `J` | Click and hold | `R2`, `✕`, `□` or `R1` | `RT`, `A`, `X` or `RB` |
| Smart bomb | `Shift` or `B` | Right click / two-finger click | `L2` or `○` | `LT` or `B` |
| Hyperspace | `H`, `X` or `Tab` | Force Click or middle button | `△` or `L1` | `Y` or `LB` |
| Pause | `Esc` or `P` | | Options | Menu |

Also: `M` mute, `G` display mode, `F` (or `⌃⌘F`) full screen.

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
./package_release.sh 1.2
```

## Project Structure

| Path | What |
|---|---|
| `Sources/PlanetoidCore/World.swift` | Wrap-around ground profile and distance field |
| `Sources/PlanetoidCore/Game.swift` | Ship, lasers, enemies, colonists, waves and scoring |
| `Sources/PlanetoidApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and shaders |
| `Sources/PlanetoidApp/Art.swift`, `RetroArt.swift`, `Atlas.swift`, `IconRenderer.swift` | Vector & BBC Micro sprite art, glyphs, app icon |
| `Sources/PlanetoidApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, camera, scanner, HUD, particles |
| `Sources/PlanetoidApp/Audio.swift` | Chip synthesiser and music |
| `Sources/PlanetoidApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

- **v1.2** — Authentic 1982 BBC Micro 8-bit pixel-art sprites and rebuilt Arcade CRT mode; warm D-Dorian deep-space chip synth; arcade-paced flight physics with opposite-flick air-brake hover before turning; jagged mountain spires and valleys; calmer Husks; refreshed User Guide and screenshots.
- **v1.1** — Renamed from Skywarden to Planetoid, refined HUD and scanner, and added the illustrated PDF User Guide generator.
- **v1.0** — Initial release (as Skywarden).
