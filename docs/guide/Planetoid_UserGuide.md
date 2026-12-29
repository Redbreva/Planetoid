---
title: Planetoid
subtitle: macOS Native Edition — Version 1.8
cover: ../03_combat.png
cover_alt: Planetoid combat in Hi-Res
palette: 5D1F2E 9E3A52 F7E2E8
---
Patrol a wrap-around alien planet as **Snatcher** craft descend from orbit to abduct your colonists. Shoot each snatcher and catch its falling colonist before impact — lose them all and the planet shatters into chaos.

Play in sharp **2027 Hi-Res** with glowing mountain ridges, HDR bloom, and dynamic lighting, or switch live (**F12**) to the authentic **1982 BBC Micro** 8-bit pixel picture. Supports keyboard, mouse, and DualSense / Xbox game controllers.

# Background

Acornsoft's 1982 classic **Planetoid** brought the lightning-fast intensity of Williams' arcade hit *Defender* to the BBC Micro. Combining a full wrap-around long-range scanner with high-speed thrust, smart bombs, and desperate mid-air colonist rescues, it remains one of the defining action games of the 8-bit era.

This native macOS edition wraps crisp wrap-around combat inside the standard BBC function-key frame, adding an intuitive air-brake hover turn, warm D-Dorian deep-space audio, and instant switching between Hi-Res and BBC Micro modes.

# Gallery

| ![Title page](../00_title.png) | ![Combat (Hi-Res)](../03_combat.png) |
|---|---|
| ![BBC Micro](../11_micro.png) | ![Patrol](../02_patrol.png) |

# How to Play

- **Goal:** Protect your **10 colonists** and clear every enemy wave. Catch a falling colonist for **500 pts**, then set them gently back on the surface for another **500 pts** (colonist survival bonuses pay out at the end of every wave).
- **Smart Bombs & Hyperspace:** Smart bombs clear every visible enemy on screen; hyperspace jumps you instantly to a random spot on the planet.
- **Extra Lives & Rebuilding:** Earn an extra ship and smart bomb every **10,000 points**. Every fifth wave lands fresh colonists and rebuilds a destroyed planet.
- **Long-Range Scanner:** Centered directly beneath the top score line, the scanner tracks the entire planet — terrain, colonists, every enemy, and your current screen view.

## Enemies & Scoring

| Enemy | Points | Behaviour |
|---|---|---|
| **Snatchers** | 150 | Hunt colonists and fire at your ship |
| **Husks** | 150 | Erratic weaving attackers |
| **Minelayers** | 250 | Leave drifting mines across the sky |
| **Hives** | 1,000 | Burst into **Stingers** (150 pts) when destroyed |
| **Hunters** | 200 | Arrive if you linger too long over a wave |

| ![High scores (F5)](../01_high_scores.png) | ![Controls (F6)](../06_controls.png) |
|---|---|
| ![Scoring (F7)](../07_scoring.png) | ![Paused](../12_pause.png) |

# The Screen & Function Keys

The game fills a fixed **4:3 picture (1024 × 768)** above a strip of twelve red BBC function keys, inside an aspect-locked window that letterboxes cleanly in full screen.

- **Top bar:** your **SCORE** (left), the **HIGH** score (centre), and the current **WAVE** (right).
- **Scanner:** full wrap-around tactical view sitting just beneath the score line.
- **Bottom bar:** spare ships and smart bombs (left); colonists and hostiles remaining (right).
- **Function-key strip:** press a function key or click it directly. Blue keys are active; dimmed keys are unavailable right now.

## Function Keys

| Key | What It Does |
|---|---|
| F1 | **PLAY** from the title screen; **RESUME** when paused |
| F2 | **PAUSE** and resume gameplay |
| F3 | **SOUND** effects on / off (also **M**) |
| F4 | **MUSIC** on / off |
| F5 | **HI-SCORES:** view the top 8 scores (title screen) |
| F6 | **CONTROLS:** view keyboard, mouse, and controller bindings (title screen) |
| F7 | **SCORING:** view enemy values and rules (title screen) |
| F8 | **CONTROL:** switch between **KEYS**, **MOUSE**, and **JOYSTICK** (title screen or paused) |
| F9 | Not used |
| F10 | **FULLSCRN:** toggle full screen (also **F** or **⌃⌘F**) |
| F11 | **END GAME / TITLE:** end the current run and return to the title screen |
| F12 | **HI-RES:** switch live between **2027 Hi-Res** and **1982 BBC Micro** modes (also **G**) |

\pagebreak

# Controls & Game Controllers

The keyboard always works. On the title screen or while paused, press **F8** to choose **KEYS**, **MOUSE**, or **JOYSTICK** (DualSense / Xbox). With **JOYSTICK**, a controller that can rumble does so faintly with the engine, and harder for shots and explosions. Flicking opposite your travel direction performs an **air-brake hover** before turning around so you can engage attackers cleanly. If a controller disconnects or runs flat mid-game, **Planetoid pauses automatically** — reconnect to resume on controller, or keep playing on keyboard. A non-blocking low-battery banner appears at **20% or below**. You can also pause or end a game from the **Game** menu in the macOS menu bar.

| Action | Keyboard | Mouse / Trackpad (F8 MOUSE) | DualSense / Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Start | Space, Return, or F1 | Click the picture | ✕ / A |
| Turn & thrust | ← / → or A / D | Pointer left or right of centre | Left stick or D-pad |
| Climb & dive | ↑ / ↓ or W / S | Pointer height | Left stick or D-pad |
| Fire | Space, Return, or J | Click and hold | R2, ✕, □, or R1 / RT, A, X, or RB |
| Smart bomb | Shift or B | Right-click / two-finger click | L2 or ○ / LT or B |
| Hyperspace | H, X, or Tab | Force Click or middle button | △ or L1 / Y or LB |
| Pause / Resume | F2, Esc, or P | — | Options / Menu |

# Display, Audio & Saves

- **Display Modes:** Press **F12** (or **⌘G**) at any time to switch between **Hi-Res** (jagged wrap-around mountain spires, parallax ranges, colour-cycling laser streaks, HDR bloom, dynamic lighting) and **BBC Micro** (authentic 1982 8-bit pixel sprites and orange mountain ridgeline on jet-black space). The first time you play, the game starts in the BBC Micro picture; after that it starts in whichever you used last.
- **Audio:** Real-time warm chip synthesis with triangle, sine, warm-saw, and LFSR-noise voices through reverb, featuring a spacious D-Dorian deep-space theme.
- **High Scores:** Top 8 scores with initials are saved automatically to `~/Library/Application Support/Planetoid/highscores.json`.

# Credits

- **Original game:** *Planetoid* (1982, Acornsoft, BBC Micro), inspired by *Defender* (1981, Williams).
- **macOS Edition:** Native Swift, AppKit, Metal, AVFoundation, GameController, and CoreHaptics build with zero external runtime dependencies.
