import AppKit
import BBCController
import BBCFrame
import simd
import PlanetoidCore

@inline(__always) func v2(_ v: Vec2) -> SIMD2<Float> { SIMD2(Float(v.x), Float(v.y)) }

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

struct Banner {
    var title: String
    var subtitle: String
    var time: Double
    var duration: Double
    var tint: RGBA
}

/// Owns the session, screens, camera, effects, audio and HUD, and builds each frame.
final class GameScene {
    enum Screen { case title, playing, paused, initials }
    /// The title page's extra pages, on F5, F6 and F7.
    enum Page { case none, scores, controls, scoring }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let scores = HighScoreStore()
    let world: World
    weak var host: GameSceneHost?

    private(set) var screen: Screen = .title
    var displayMode: DisplayMode = .modern
    private var game: Game?
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // Camera. `camX` is unwrapped (it keeps counting past the planet's width) so parallax never jumps.
    private var camX: Double = 600
    private var lastCoreCamX: Double = 600
    // The picture (4:3, 768 points high) has a 44-point score line along the top with the 60-point scanner
    // band under it, and a 24-point band along the bottom for the spare ships. The play field between them
    // (points 24 to 664) shows world heights 4 to 580: the ground, and the sky up to above the ceiling (540).
    private static let fieldBottomPt: Float = 24
    private static let fieldTopPt: Float = 664
    private let camY: Float = 4 + (384 - 24) * 0.9
    private let viewWorldHeight: Float = 768 * 0.9
    /// The title page looks higher, so only the hilltops show under the scores and the key hint.
    private let titleLift: Float = 150
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800

    // UI state
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var initials: [Character] = ["A", "A", "A"]
    private var initialsCursor = 0
    private var lastPlacedRank: Int?
    private var muted = false
    /// F8: keyboard only (the default), or the mouse or a joystick as well; kept between runs.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }
    private var musicOn = true
    private let musicLevel: Double
    private var page: Page = .none
    /// The last game's score and wave, for the score line on the title page.
    private var lastScore = 0
    private var lastWave = 1
    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    private var isTitle: Bool { screen == .title }
    private var isEntry: Bool { screen == .initials }
    private var isRetro: Bool { displayMode != .modern }

    static let palette = (
        rockA: color(0.36, 0.24, 0.2), rockB: color(0.5, 0.34, 0.24), rockC: color(0.66, 0.5, 0.3),
        edge: color(0.3, 1.0, 0.5), skyTop: color(0.0, 0.01, 0.04), skyBottom: color(0.1, 0.06, 0.2),
        cave: color(0.05, 0.04, 0.05), moon: color(0.75, 0.88, 1.0)
    )

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .mouse, .joystick])
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        musicLevel = audio.musicVolume
        world = World()
        renderer.setWorld(world)
        effects.world = world
        audio.startSong(Song.title, loop: true)
    }

    private var viewHalfWidth: Double {
        Double(viewWorldHeight / 2) * Double(viewPoints.width / max(1, viewPoints.height))
    }

    /// Screen-space x for a wrapped world x.
    @inline(__always) private func ux(_ x: Double) -> Float {
        Float(camX + World.delta(World.wrap(camX), x))
    }

    @inline(__always) private func up(_ p: Vec2) -> SIMD2<Float> { SIMD2(ux(p.x), Float(p.y)) }

    // MARK: Screens

    func startGame() {
        controllerSession.clearPauseBanner()
        input.dropStartKeys()
        let g = Game(seed: UInt64(Date().timeIntervalSince1970), world: world)
        g.viewHalfWidth = viewHalfWidth
        game = g
        screen = .playing
        input.clearAll()
        effects.reset()
        fade = 0
        camX = g.cameraX
        lastCoreCamX = g.cameraX
        audio.startSong(nil, loop: false)
        handle(g.drainEvents())
        page = .none
    }

    private func returnToTitle() {
        controllerSession.clearPauseBanner()
        if let g = game { lastScore = g.score; lastWave = g.wave }
        game = nil
        screen = .title
        page = .none
        audio.thrustLevel = 0
        audio.alarmOn = false
        effects.reset()
        audio.startSong(Song.title, loop: true)
        fade = 0
    }

    func pauseIfPlaying() {
        if screen == .playing {
            screen = .paused
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func toggleMusic() {
        musicOn.toggle()
        audio.musicVolume = musicOn ? musicLevel : 0
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(DisplayMode.init(rawValue:)) ?? .micro
    }

    private func resume() {
        controllerSession.clearPauseBanner()
        if screen == .paused { screen = .playing }
    }

    /// Leaves a game for the title page, by way of the high-score table if the score earns a place.
    private func abandonGame() {
        if let g = game, scores.qualifies(g.score) { beginInitials() } else { returnToTitle() }
    }

    // MARK: Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let paused = screen == .paused
        let playing = !isTitle && !isEntry
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (paused ? "RESUME" : "PLAYING"),
                     state: isTitle || paused ? .normal : (isEntry ? .dim : .on)),
            StripKey(label: "F2", title: "PAUSE", status: paused ? "ON" : "", state: playing ? (paused ? .on : .normal) : .dim),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "HI-SCORES", state: isTitle ? (page == .scores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS", state: isTitle ? (page == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "SCORING", state: isTitle ? (page == .scoring ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title,
                     state: isTitle || paused ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim),
            .unused(9),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: playing, state: playing ? .normal : .dim),
            StripKey(label: "F12", title: "HI-RES", status: isRetro ? "OFF" : "ON", state: isRetro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle { page = .none; audio.menuSelect(); startGame() } else if screen == .paused { resume() }
        case 2: if screen == .paused { resume() } else { pauseIfPlaying() }
        case 3: toggleMute()
        case 4: toggleMusic()
        case 5: page = page == .scores ? .none : .scores; audio.menuMove()
        case 6: page = page == .controls ? .none : .controls; audio.menuMove()
        case 7: page = page == .scoring ? .none : .scoring; audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 10: host?.toggleFullscreen()
        case 11:
            resume()
            abandonGame()
        case 12: cycleDisplayMode()
        default: break
        }
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)
        game?.viewHalfWidth = viewHalfWidth

        let isPausedState = (screen == .paused)
        let isActivePlaying = (screen == .playing)
        let ctrlTick = controllerSession.tick(dt: dt, isPlaying: isActivePlaying, isPaused: isPausedState, allowBatteryPopup: isActivePlaying || isTitle)
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }
        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

        switch screen {
        case .title: updateTitle(dt)
        case .playing: updatePlaying(dt)
        case .paused: updatePaused(dt)
        case .initials: updateInitials(dt)
        }

        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        effects.update(dt: Float(dt))
        let thrust = Float(game?.ship.thrust ?? 0)
        input.updateFeedback(thrust: thrust, fuelFraction: Float(min(1, Double(game?.smartBombs ?? 3) / 3)),
                             alarm: false, time: time, active: screen == .playing)
        input.endFrame()
    }

    private func updateTitle(_ dt: Double) {
        camX += 90 * dt
        let m = input.menu()
        // A click counts only with MOUSE chosen on F8.
        if page != .none, m.back || input.mouseClicked { page = .none; audio.menuMove(); return }
        if m.confirm || input.mouseClicked {
            page = .none
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused(_ dt: Double) {
        audio.thrustLevel = 0
        let m = input.menu()
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || (controllerSession.pauseBanner == .disconnected && m.confirm) { resume() }
    }

    private func beginInitials() {
        screen = .initials
        initials = ["A", "A", "A"]
        initialsCursor = 0
        audio.thrustLevel = 0
        audio.startSong(Song.title, loop: true)
    }

    private func updateInitials(_ dt: Double) {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .")
        for ch in input.typedCharacters {
            let upc = Character(ch.uppercased())
            if letters.contains(upc) && upc != " " {
                initials[initialsCursor] = upc
                initialsCursor = min(2, initialsCursor + 1)
                audio.menuMove()
            }
        }
        if input.wasPressed(InputManager.K.delete) { initialsCursor = max(0, initialsCursor - 1) }
        let m = input.menu()
        func shift(_ d: Int) {
            let i = letters.firstIndex(of: initials[initialsCursor]) ?? 0
            initials[initialsCursor] = letters[(i + d + letters.count) % letters.count]
            audio.menuMove()
        }
        if m.up { shift(1) }
        if m.down { shift(-1) }
        if m.left { initialsCursor = max(0, initialsCursor - 1) }
        if m.right { initialsCursor = min(2, initialsCursor + 1) }
        let enter = input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.keypadEnter)
        if enter || (m.confirm && !input.wasPressed(InputManager.K.space)) {
            if initialsCursor < 2 && !enter && input.lastDevice.isController {
                initialsCursor += 1
                audio.menuMove()
                return
            }
            if let g = game {
                lastPlacedRank = scores.insert(HighScoreEntry(initials: String(initials), score: g.score, planet: g.wave))
            }
            audio.menuSelect()
            returnToTitle()
        }
    }

    private func updatePlaying(_ dt: Double) {
        guard let g = game else { return }
        let m = input.menu()
        if m.pause {
            screen = .paused
            return
        }
        let state = input.gameplay(pointer: { [unowned self] p in
            let scale = Double(self.viewWorldHeight) / Double(self.viewPoints.height)
            let alt = Double(self.camY) + (Double(p.y) - Double(self.viewPoints.height) / 2) * scale
            let dxNorm = (Double(p.x) - Double(self.viewPoints.width) / 2) / max(1, Double(self.viewPoints.width) * 0.26)
            let dead = 0.19 // ~5% of window width each side of centre for calm hovering
            let mag = max(0, min(1, (abs(dxNorm) - dead) / (1 - dead)))
            let thrust = (dxNorm >= 0 ? 1.0 : -1.0) * pow(mag, 1.15)
            return (alt, thrust)
        })
        accumulator += dt
        var steps = 0
        while accumulator >= fixedStep && steps < 12 {
            g.step(state, dt: fixedStep)
            accumulator -= fixedStep
            steps += 1
        }
        if steps == 12 { accumulator = 0 }
        syncCamera(g)
        handle(g.drainEvents())
        continuousEffects(g, dt: dt)
        audio.thrustLevel = g.ship.alive ? 0.12 + 0.35 * g.ship.thrust : 0

        if g.phase == .gameOver {
            gameOverTime += dt
            if gameOverTime > 4.5 {
                gameOverTime = 0
                if scores.qualifies(g.score) { beginInitials() } else { returnToTitle() }
            }
        }
    }

    private func syncCamera(_ g: Game) {
        let d = World.delta(lastCoreCamX, g.cameraX)
        // A hyperspace jump moves the camera a long way: follow it without dragging parallax across the planet.
        camX += d
        lastCoreCamX = g.cameraX
    }

    private func continuousEffects(_ g: Game, dt: Double) {
        if g.ship.alive && g.ship.thrust > 0.05 && g.phase == .playing {
            let p = up(g.ship.position) + SIMD2(Float(-22 * g.ship.facing), -3)
            effects.exhaust(at: p, dir: SIMD2(Float(-g.ship.facing), 0), shipVel: SIMD2(Float(g.ship.velocityX), 0),
                            amount: Float(g.ship.thrust), dt: Float(dt))
        }
    }

    // MARK: Events

    private func pan(_ p: Vec2) -> Double {
        Double(max(-0.8, min(0.8, Float(World.delta(World.wrap(camX), p.x)) / (viewWorldHeight * 0.9))))
    }

    private func handle(_ events: [GameEvent]) {
        guard let g = game else { return }
        for e in events {
            switch e {
            case let .laserFired(p, _):
                audio.laser()
                effects.muzzle(at: up(p), angle: 0, tint: color(0.6, 1, 0.8))
                input.rumble(intensity: 0.15, sharpness: 0.9)
            case let .enemyFired(p):
                audio.enemyShot(pan: pan(p))
            case let .enemyDestroyed(p, kind):
                let tint: RGBA
                switch kind {
                case .snatcher: tint = color(0.5, 1, 0.3)
                case .husk: tint = color(1, 0.35, 0.95)
                case .minelayer: tint = color(1, 0.6, 0.2)
                case .hive: tint = color(1, 0.3, 0.4)
                case .stinger: tint = color(1, 0.85, 0.2)
                case .hunter: tint = color(1, 0.2, 0.15)
                }
                effects.explosion(at: up(p), size: kind == .hive ? 1.0 : 0.65, tint: tint, debris: 5, gravity: 200)
                audio.explosion(big: false, pan: pan(p))
                input.rumble(intensity: 0.4, sharpness: 0.5, duration: 0.08)
            case .hiveBurst:
                audio.hiveBurst()
            case let .colonistGrabbed(p):
                audio.abduction(pan: pan(p))
            case let .colonistDropped(p):
                audio.colonistFall()
                banner = Banner(title: "COLONIST FALLING", subtitle: "Catch them before they hit the ground", time: 0, duration: 1.8,
                                tint: color(1, 0.85, 0.4))
                _ = p
            case let .colonistCaught(p):
                audio.rescue()
                effects.add(Particle(p: up(p), v: .zero, life: 0.5, maxLife: 0.5, size0: 16, size1: 90,
                                     c0: glow(color(0.4, 1, 0.6), 2), c1: glow(color(0.4, 1, 0.6), 0), sprite: Effects.S.ring))
                input.rumble(intensity: 0.5, sharpness: 0.4, duration: 0.12)
            case let .colonistLanded(p):
                effects.sparks(at: up(p), normal: SIMD2(0, 1), count: 8, tint: color(0.4, 1, 0.6), speed: 90)
            case let .colonistLost(p):
                effects.explosion(at: up(p), size: 0.4, tint: color(1, 0.8, 0.6), debris: 0, gravity: 200)
                audio.warning()
            case let .huskBorn(p):
                audio.huskBorn(pan: pan(p))
                effects.add(Particle(p: up(p), v: .zero, life: 0.4, maxLife: 0.4, size0: 10, size1: 70,
                                     c0: glow(color(1, 0.3, 0.95), 2), c1: glow(color(1, 0.3, 0.95), 0), sprite: Effects.S.ring))
            case let .smartBomb(p):
                audio.smartBomb()
                effects.screenFlash = RGBA(2.4, 2.4, 2.6, 0)
                effects.shake = 14
                effects.add(Particle(p: up(p), v: .zero, life: 0.6, maxLife: 0.6, size0: 40, size1: Float(viewHalfWidth) * 2.6,
                                     c0: glow(color(1, 1, 1), 2.5), c1: glow(color(0.6, 0.9, 1), 0), sprite: Effects.S.ring))
                input.rumble(intensity: 1, sharpness: 0.2, duration: 0.5)
            case let .hyperspace(from, _):
                audio.hyperspace()
                effects.add(Particle(p: up(from), v: .zero, life: 0.4, maxLife: 0.4, size0: 60, size1: 4,
                                     c0: glow(color(0.6, 0.9, 1), 3), c1: glow(color(0.6, 0.9, 1), 0), sprite: Effects.S.flare))
                effects.reset()
                fade = 0.2
            case let .shipDestroyed(p):
                effects.explosion(at: up(p), size: 1.4, tint: color(0.6, 0.95, 1), debris: 16, gravity: 200)
                effects.screenFlash = color(1, 0.6, 0.3) * 0.5
                audio.explosion(big: true, pan: pan(p))
                input.rumble(intensity: 1, sharpness: 0.3, duration: 0.6)
            case .planetDestroyed:
                effects.screenFlash = RGBA(2.5, 1.8, 1.2, 0)
                effects.shake = 24
                audio.explosion(big: true)
                audio.smartBomb()
                banner = Banner(title: "PLANET LOST", subtitle: "Every snatcher has turned. Survive until the planet is rebuilt.",
                                time: 0, duration: 4, tint: color(1, 0.35, 0.2))
                for k in 0..<12 {
                    let x = camX + Double.random(in: -viewHalfWidth...viewHalfWidth)
                    effects.explosion(at: SIMD2(Float(x), Float(world.groundAt(x)) - Float(k)), size: 1.2, tint: color(1, 0.6, 0.3),
                                      debris: 6, gravity: 120)
                }
            case .planetRestored:
                banner = Banner(title: "PLANET RESTORED", subtitle: "Ten new colonists have landed", time: 0, duration: 3,
                                tint: color(0.4, 1, 0.6))
            case let .waveStarted(n):
                banner = Banner(title: "WAVE \(n)", subtitle: n == 1 ? "Protect the colonists" : "Stand by", time: 0, duration: 2.6,
                                tint: Self.palette.edge)
            case let .waveComplete(n, bonus):
                audio.startSong(Song.waveClear, loop: false)
                banner = Banner(title: "WAVE \(n) COMPLETE", subtitle: "\(g.aliveColonists) colonists saved  ·  bonus \(bonus)", time: 0,
                                duration: 3.4, tint: color(1, 0.9, 0.4))
            case .hunterAppeared:
                if banner == nil {
                    banner = Banner(title: "HUNTER INBOUND", subtitle: "Finish the wave", time: 0, duration: 1.6, tint: color(1, 0.3, 0.2))
                }
            case .extraLife:
                audio.extraLife()
                banner = Banner(title: "EXTRA SHIP  +  SMART BOMB", subtitle: "", time: 0, duration: 2, tint: color(0.5, 1, 0.6))
            case .gameOver:
                audio.startSong(Song.gameOver, loop: false)
                gameOverTime = 0
            case let .scored(p, pts):
                effects.score(pts, at: up(p) + SIMD2(0, 20))
            }
        }
    }

    // MARK: Frame building

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let aspect = Float(viewPoints.width / max(1, viewPoints.height))
        let viewH = viewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        if effects.shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * effects.shake }
        let c = SIMD2(Float(camX), camY + (screen == .title ? titleLift : 0)) + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = terrainUniforms(cam: c, viewW: viewW, viewH: viewH)

        var worldBatch = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        if let g = game, screen != .title {
            drawWorld(g, into: &worldBatch)
        }
        effects.draw(into: &worldBatch)
        effects.drawTexts(into: &worldBatch)

        switch screen {
        case .title: drawTitle(into: &hud, W: W, H: H)
        case .playing: if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
        case .paused:
            if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
            drawPaused(into: &hud, W: W, H: H)
        case .initials:
            if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
            drawInitials(into: &hud, W: W, H: H)
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(percent: controllerSession.lowBatteryToastPercent, time: time, viewWidth: W, viewHeight: H, into: &hud)
        }
        frame.world = worldBatch.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        let bloomAmt: Float = displayMode == .micro ? 0.0 : 0.85
        frame.composite.a = SIMD4(Float(displayMode.rawValue), bloomAmt, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func terrainUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = Self.palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), 1.0, viewH / max(1, pixelHeight), 5.1)
        let destroyed: Float = (game?.planetDestroyed ?? false) && screen != .title ? 1 : 0
        u.level = SIMD4(Float(World.width), Float(World.sdfY1 - World.sdfY0), Float(World.sdfY0), destroyed)
        u.rockA = pal.rockA; u.rockB = pal.rockB; u.rockC = pal.rockC; u.edge = pal.edge
        u.skyTop = pal.skyTop; u.skyBottom = pal.skyBottom
        let isRetro: Float = displayMode == .modern ? 0 : 1
        u.cave = SIMD4(pal.cave.x, pal.cave.y, pal.cave.z, isRetro)
        u.planet = pal.moon

        typealias L = (SIMD4<Float>, SIMD4<Float>)
        func light(_ p: SIMD2<Float>, _ radius: Float, _ k: Float, _ col: RGBA) -> L { (SIMD4(p.x, p.y, radius, k), col) }
        var lights: [L] = []
        var others: [L] = []
        if let g = game, screen != .title {
            if g.ship.alive {
                let p = up(g.ship.position)
                lights.append(light(p + SIMD2(Float(-26 * g.ship.facing), 0), 240, 0.6 + Float(g.ship.thrust), color(1, 0.6, 0.3)))
                lights.append(light(p + SIMD2(Float(80 * g.ship.facing), -40), 280, 0.4, color(0.75, 0.88, 1)))
            }
            for l in g.lasers { others.append(light(up(l.head), 160, 0.8, color(0.6, 1, 0.8))) }
            for e in g.enemies where e.kind == .snatcher && e.carrying { others.append(light(up(e.position) - SIMD2(0, 10), 160, 0.8, color(0.4, 1, 0.3))) }
        }
        for l in effects.lights {
            let k = l.life / l.maxLife
            others.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        others.sort { a, b in
            let da = abs(a.0.x - c.x), db = abs(b.0.x - c.x)
            return a.0.w / (1 + da / 400) > b.0.w / (1 + db / 400)
        }
        lights.append(contentsOf: others)
        for (i, l) in lights.prefix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: World drawing

    private func visible(_ x: Double, margin: Double = 120) -> Bool {
        abs(World.delta(World.wrap(camX), x)) < viewHalfWidth + margin
    }

    private func drawWorld(_ g: Game, into b: inout SpriteBatch) {
        let t = Float(time)
        let retro = displayMode != .modern

        // Colonists
        for c in g.colonists where c.state != .dead && visible(c.position.x) {
            let p = up(c.position)
            let name: String
            switch c.state {
            case .walking: name = Int(c.walkPhase) % 2 == 0 ? (retro ? "retroColonist0" : "colonist0") : (retro ? "retroColonist1" : "colonist1")
            default: name = retro ? "retroColonistArms" : "colonistArms"
            }
            let flip: Float = c.vx < 0 ? -1 : 1
            b.sprite(name, x: p.x, y: p.y + 10.5, w: 13 * flip, h: 21)
            if c.state == .falling && !retro {
                b.sprite("dot", x: p.x, y: p.y + 8, w: 26, h: 26, color: glow(color(1, 0.85, 0.4), 0.5 + 0.3 * sinf(t * 12)))
            }
        }

        // Mines
        for m in g.mines where visible(m.position.x) {
            let p = up(m.position)
            let blink: Float = Int(time * 4 + Double(p.x) * 0.01) % 2 == 0 ? 1.6 : 0.4
            b.sprite(retro ? "retroMine" : "mine", x: p.x, y: p.y, w: 11, h: 11, rotation: retro ? 0 : t * 2)
            if !retro {
                b.sprite("dot", x: p.x, y: p.y, w: 16, h: 16, color: glow(color(1, 0.4, 0.15), blink))
            }
        }

        // Enemies
        for e in g.enemies where e.alive && visible(e.position.x) {
            let p = up(e.position)
            let bob = retro ? 0 : sinf(Float(e.phase) * 3) * 0.08
            switch e.kind {
            case .snatcher:
                if e.carrying || e.target != nil, let ti = e.target {
                    let cp = up(g.colonists[ti].position) + SIMD2(0, 10)
                    if e.carrying || simd_distance(cp, p) < 60 {
                        b.segment("beam", from: p - SIMD2(0, 10), to: cp, thickness: retro ? 6 : 14, color: glow(color(0.4, 1, 0.3), 0.6 + 0.3 * sinf(t * 20)))
                    }
                }
                b.sprite(retro ? "retroSnatcher" : "snatcher", x: p.x, y: p.y, w: 30, h: 30, rotation: bob)
                if !retro { b.sprite("snatcherGlow", x: p.x, y: p.y, w: 30, h: 30, rotation: bob, color: glow(color(0.5, 1, 0.35), 1.6)) }
            case .husk:
                let r = t * 1.5 + Float(e.phase)
                b.sprite(retro ? "retroHusk" : "husk", x: p.x, y: p.y, w: 30, h: 30, rotation: retro ? 0 : sinf(r) * 0.3)
                if !retro {
                    b.sprite("huskGlow", x: p.x, y: p.y, w: 30, h: 30, rotation: sinf(r) * 0.3,
                             color: glow(color(1, 0.35, 0.95), 1.6 + 0.6 * sinf(t * 9 + Float(e.phase))))
                }
            case .minelayer:
                let flip: Float = e.velocity.x < 0 ? -1 : 1
                b.sprite(retro ? "retroMinelayer" : "minelayer", x: p.x, y: p.y, w: 40 * flip, h: 25)
                if !retro { b.sprite("dot", x: p.x + 24 * flip * -1, y: p.y + 10, w: 10, h: 10, color: glow(color(1, 0.6, 0.2), 1.5)) }
            case .hive:
                b.sprite(retro ? "retroHive" : "hive", x: p.x, y: p.y, w: 36, h: 36, rotation: retro ? 0 : t * 0.4 + Float(e.phase))
                if !retro {
                    b.sprite("hiveGlow", x: p.x, y: p.y, w: 36, h: 36, rotation: t * 0.4 + Float(e.phase),
                             color: glow(color(1, 0.3, 0.45), 1.2 + 0.5 * sinf(t * 3)))
                }
            case .stinger:
                let ang = atan2f(Float(e.velocity.y), Float(e.velocity.x))
                b.sprite(retro ? "retroStinger" : "stinger", x: p.x, y: p.y, w: 18, h: 9.6, rotation: retro ? 0 : ang)
            case .hunter:
                let flip: Float = e.velocity.x < 0 ? -1 : 1
                b.sprite(retro ? "retroHunter" : "hunter", x: p.x, y: p.y, w: 40 * flip, h: 18)
                if !retro { b.sprite("hunterGlow", x: p.x, y: p.y, w: 40 * flip, h: 18, color: glow(color(1, 0.15, 0.1), 2 + sinf(t * 14))) }
            }
        }

        // Enemy shots
        for s in g.shots where visible(s.position.x) {
            let p = up(s.position)
            let flick = 0.7 + 0.3 * sinf(t * 40 + p.x)
            b.sprite("dot", x: p.x, y: p.y, w: retro ? 7 : 12, h: retro ? 7 : 12, color: glow(color(1, 0.5, 0.9), retro ? 1.0 : 2.4 * flick))
            b.sprite("dot", x: p.x, y: p.y, w: 4, h: 4, color: glow(color(1, 1, 1), retro ? 1.0 : 2))
        }

        // Ship
        if g.ship.alive {
            let s = g.ship
            let p = up(s.position)
            let dir = Float(s.facing)
            let flipW = Float(s.turn)
            if s.thrust > 0.05 {
                let e = p + SIMD2(-22 * dir, -3)
                let flick = 0.85 + 0.15 * sinf(t * 60)
                b.segment("bolt", from: e, to: e - SIMD2(dir * Float(16 + 20 * s.thrust) * flick, 0), thickness: retro ? 5 : 9,
                          color: glow(color(0.6, 0.9, 1), retro ? 1.0 : 2.5))
                b.segment("bolt", from: e, to: e - SIMD2(dir * 9, 0), thickness: 4, color: glow(color(1, 1, 1), retro ? 1.0 : 2.4))
            }
            b.sprite(retro ? "retroShip" : "ship", x: p.x, y: p.y, w: 48 * flipW, h: 20)
            if !retro {
                b.sprite("shipLights", x: p.x, y: p.y, w: 48 * flipW, h: 20, color: glow(color(0.5, 0.9, 1), 1.3))
            }
        }

        // Lasers: a white-hot core with a colour-cycling sheath
        for l in g.lasers {
            let head = up(l.head)
            let tail = SIMD2(head.x - Float(l.head.x - l.tailX), head.y)
            let hue = Int(time * 30) % 4
            let sheath = [color(0.4, 1, 0.6), color(0.4, 0.8, 1), color(1, 0.4, 0.9), color(1, 0.9, 0.3)][hue]
            b.segment("beam", from: tail, to: head, thickness: 7, color: glow(sheath, 1.6))
            b.segment("beam", from: tail + (head - tail) * 0.3, to: head, thickness: 2.5, color: glow(color(1, 1, 1), 2.6))
        }
    }

    // MARK: HUD

    /// The score line along the top of the picture, as on the BBC: SCORE, HIGH and WAVE, on its own black band.
    private func drawScoreLine(score: Int, wave: Int, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let style: FontStyle = isRetro ? .mono : .display
        let size = (isRetro ? 19 : 24) * s, track = (isRetro ? 1 : 3) * s
        let y = H - 32 * s
        let value = color(0.97, 0.98, 1.0)
        h.rect(x: 0, y: H - 44 * s, w: W, h: 44 * s, color: RGBA(0, 0, 0, 1))
        func pair(_ label: String, _ v: String, _ x: Float, _ align: TextAlign, _ lc: RGBA) {
            let lw = h.textWidth(label + "  ", size: size, style: style, tracking: track)
            let total = lw + h.textWidth(v, size: size, style: style, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: size, style: style, color: lc, tracking: track)
            h.text(v, x: x0 + lw, y: y, size: size, style: style, color: value, tracking: track)
        }
        let high = max(score, scores.entries.first?.score ?? 0)
        pair("SCORE", String(format: "%07d", score), 32 * s, .left, color(0.4, 1, 0.6))
        pair("HIGH", String(format: "%07d", high), W / 2, .center, color(1.0, 0.85, 0.43))
        pair("WAVE", "\(wave)", W - 32 * s, .right, color(0.4, 1, 0.6))
    }

    private func drawHUD(_ g: Game, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let pal = Self.palette
        let label = color(0.62, 0.72, 0.85)
        let bright = color(0.95, 0.97, 1)

        drawScoreLine(score: g.score, wave: g.wave, into: &h, W: W, H: H)

        // The long-range scanner (the whole planet, centred on the ship) on a black band under the score line.
        let bandTop = H - 44 * s, bandBottom = Self.fieldTopPt * s
        h.rect(x: 0, y: bandBottom, w: W, h: bandTop - bandBottom, color: RGBA(0, 0, 0, 1))
        let sw = min(W * 0.62, 640 * s), sh = 48 * s
        let sx = W / 2 - sw / 2, sy = bandBottom + (bandTop - bandBottom - sh) / 2
        h.rect(x: sx, y: sy, w: sw, h: sh, color: color(0.02, 0.05, 0.04, 0.9))
        let frameCol = glow(pal.edge, 0.5)
        h.rect(x: sx, y: sy, w: sw, h: 1.2 * s, color: frameCol)
        h.rect(x: sx, y: sy + sh - 1.2 * s, w: sw, h: 1.2 * s, color: frameCol)
        h.rect(x: sx, y: sy, w: 1.2 * s, h: sh, color: frameCol)
        h.rect(x: sx + sw - 1.2 * s, y: sy, w: 1.2 * s, h: sh, color: frameCol)
        let centreX = g.ship.position.x
        func scan(_ p: Vec2) -> SIMD2<Float> {
            let fx = (World.delta(centreX, p.x) + World.width / 2) / World.width
            let fy = p.y / Double(World.ceiling + 20)
            return SIMD2(sx + Float(fx) * sw, sy + 3 * s + Float(fy) * (sh - 6 * s))
        }
        if !g.planetDestroyed {
            var prev: SIMD2<Float>?
            for k in 0...120 {
                let x = centreX - World.width / 2 + World.width * Double(k) / 120
                let q = scan(Vec2(World.wrap(x), g.world.groundAt(x)))
                if let pr = prev { h.segment("beam", from: pr, to: q, thickness: 2 * s, color: glow(color(0.7, 0.45, 0.25), 0.9)) }
                prev = q
            }
        }
        // View bracket
        let vw = Float(viewHalfWidth * 2 / World.width) * sw
        let vc = scan(Vec2(g.cameraX, 0)).x
        h.rect(x: vc - vw / 2, y: sy + 2 * s, w: vw, h: 1.5 * s, color: glow(color(1, 1, 1), 0.5))
        h.rect(x: vc - vw / 2, y: sy + sh - 3.5 * s, w: vw, h: 1.5 * s, color: glow(color(1, 1, 1), 0.5))
        for c in g.colonists where c.state != .dead {
            let q = scan(c.position)
            h.rect(x: q.x - 1.5 * s, y: q.y, w: 3 * s, h: 3 * s, color: glow(color(0.4, 1, 0.6), 1.4))
        }
        for e in g.enemies where e.alive {
            let q = scan(e.position)
            let col: RGBA
            switch e.kind {
            case .snatcher: col = color(0.5, 1, 0.3)
            case .husk: col = color(1, 0.35, 0.95)
            case .minelayer: col = color(1, 0.6, 0.2)
            case .hive: col = color(1, 0.3, 0.45)
            case .stinger: col = color(1, 0.85, 0.2)
            case .hunter: col = color(1, 0.2, 0.15)
            }
            h.rect(x: q.x - 1.5 * s, y: q.y - 1.5 * s, w: 3.5 * s, h: 3.5 * s, color: glow(col, 1.6))
        }
        let sq = scan(g.ship.position)
        h.rect(x: sq.x - 3 * s, y: sq.y - 1 * s, w: 6 * s, h: 3 * s, color: glow(color(1, 1, 1), 2))

        // Along the bottom, on its own black band: spare ships and smart bombs on the left,
        // colonists and hostiles on the right.
        h.rect(x: 0, y: 0, w: W, h: Self.fieldBottomPt * s, color: RGBA(0, 0, 0, 1))
        let n = min(g.lives, 8)
        for i in 0..<n {
            h.sprite(isRetro ? "retroShip" : "ship", x: (50 + Float(i) * 38) * s, y: 12 * s, w: 32 * s, h: 13 * s)
        }
        for i in 0..<min(g.smartBombs, 8) {
            let x = (50 + Float(n) * 38 + Float(i) * 16) * s
            h.sprite("dot", x: x, y: 12 * s, w: 14 * s, h: 14 * s, color: glow(color(1, 0.85, 0.3), isRetro ? 1 : 1.2))
            h.sprite("dot", x: x, y: 12 * s, w: 5 * s, h: 5 * s, color: glow(color(1, 1, 1), isRetro ? 1 : 1.5))
        }
        let col = g.aliveColonists > 3 ? color(0.4, 1, 0.6) : color(1, 0.4, 0.2)
        var x = W - 32 * s
        func right(_ t: String, _ c: RGBA, gap: Float) {
            h.text(t, x: x, y: 6 * s, size: 14 * s, style: .body, align: .right, color: c, tracking: 2 * s)
            x -= h.textWidth(t, size: 14 * s, style: .body, tracking: 2 * s) + gap * s
        }
        right("HOSTILES  \(g.enemiesRemaining)", label, gap: 30)
        right("\(g.aliveColonists)", col, gap: 10)
        right("COLONISTS", label, gap: 0)

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }

        if g.phase == .gameOver {
            let a = Float(min(1, g.phaseTime))
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 72 * s, style: .display, color: color(1, 0.35, 0.2) * a, glowStrength: 0.8,
                       tracking: 10 * s)
            h.text("FINAL SCORE  \(g.score)", x: W / 2, y: H / 2 - 50 * s, size: 22 * s, style: .body, align: .center, color: bright * a,
                   tracking: 2 * s)
        }
    }

    /// The pause screen: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let y0 = Self.fieldBottomPt * s, y1 = Self.fieldTopPt * s
        h.rect(x: 0, y: y0, w: W, h: y1 - y0, color: RGBA(0, 0, 0, 0.6))
        h.glowText("PAUSED", x: W / 2, y: H * 0.56, size: 56 * s, style: .display, color: color(0.85, 1, 0.9), glowStrength: 0.5,
                   tracking: 10 * s)
        switch controllerSession.pauseBanner {
        case .disconnected:
            h.text("CONTROLLER DISCONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(1.0, 0.38, 0.24))
            h.text("RECONNECT OR PRESS SPACE / F1 FOR KEYS", x: W / 2, y: H * 0.44, size: 14 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        case .reconnected:
            h.text("CONTROLLER RECONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(0.45, 0.96, 0.44))
            h.text("F1, F2, ESC OR OPTIONS TO RESUME", x: W / 2, y: H * 0.44, size: 14 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        case .none:
            h.text("F2 OR ESC TO CARRY ON", x: W / 2, y: H * 0.46, size: 15 * s, style: .body, align: .center, color: color(0.75, 0.85, 0.9), tracking: 1.5 * s)
        }
        h.text("F11 TO END GAME (RETURN TO TITLE)", x: W / 2, y: H * 0.39, size: 14 * s, style: .mono, align: .center, color: color(1, 0.85, 0.45))
        h.text("F8: \(controllerSession.statusText(showNoController: false))", x: W / 2, y: H * 0.34, size: 14 * s, style: .mono, align: .center, color: color(0.37, 0.82, 1.0))
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.64
        h.segment("vignetteBar", from: SIMD2(W * 0.2, y - 18 * s), to: SIMD2(W * 0.8, y - 18 * s), thickness: 1.2 * s,
                  color: glow(bn.tint, 0.8 * a))
        h.glowText(bn.title, x: W / 2, y: y, size: 34 * s, style: .display, color: bn.tint * a, glowStrength: 0.5, tracking: 4 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 44 * s, size: 19 * s, style: .body, align: .center, color: color(0.85, 0.9, 1) * a,
                   tracking: 1 * s)
        }
    }

    // MARK: Title and its pages

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let t = Float(time)
        let gold = color(1, 0.85, 0.35), grey = color(0.5, 0.58, 0.64)
        let below = H - 44 * s
        if page == .none {
            h.rect(x: 0, y: 0, w: W, h: below, color: RGBA(0, 0, 0, 0.3))
        } else {
            // The F5-F7 pages have a solid background of their own, so the planet doesn't show through.
            h.rect(x: 0, y: 0, w: W, h: below, color: color(0.01, 0.025, 0.03))
        }
        drawScoreLine(score: lastScore, wave: lastWave, into: &h, W: W, H: H)
        switch page {
        case .scores: drawScoresPage(into: &h, W: W, H: H); return
        case .controls: drawControlsPage(into: &h, W: W, H: H); return
        case .scoring: drawScoringPage(into: &h, W: W, H: H); return
        case .none: break
        }

        let logoW = min(W * 0.72, 720 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.64
        if !isRetro { h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.2, 0.9, 0.5), 0.18)) }
        if isRetro {
            let w = BBCTitle.white, c = BBCTitle.cyan, g = BBCTitle.green, y = BBCTitle.yellow
            BBCTitle.draw("PLANETOID", into: &h, cx: W / 2, cy: ly, width: logoW, maxPixel: 13 * s, rows: [w, c, c, g, g, g, y, y])
        } else {
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        // Each line of text on its own translucent black, so the stars and mountains don't run through it.
        let textStyle: FontStyle = isRetro ? .mono : .body
        let tag = "DEFEND THE COLONY  ·  SAVE THE FALLEN  ·  HOLD THE SKY", tagY = ly - logoH * 0.62
        TitlePanel.line(into: &h, cx: W / 2, y: tagY, width: h.textWidth(tag, size: 16 * s, style: textStyle, tracking: 4 * s), size: 16 * s, scale: s, style: panel)
        h.text(tag, x: W / 2, y: tagY, size: 16 * s, style: textStyle, align: .center, color: color(0.75, 0.95, 0.85), tracking: 4 * s)

        // A warden chasing a snatcher across the top
        let retro = isRetro
        let span = W + 300 * s
        let px = fmodf(t * 190 * s, span) - 150 * s
        let py = ly + logoH * 0.75 + sinf(t * 1.4) * 8 * s
        h.sprite(retro ? "retroSnatcher" : "snatcher", x: px + 150 * s, y: py + sinf(t * 3) * 6 * s, w: 40 * s, h: 40 * s)
        if !retro {
            h.sprite("snatcherGlow", x: px + 150 * s, y: py + sinf(t * 3) * 6 * s, w: 40 * s, h: 40 * s, color: glow(color(0.5, 1, 0.35), 1.4))
        }
        h.segment("bolt", from: SIMD2(px - 26 * s, py - 3 * s), to: SIMD2(px - 60 * s, py - 3 * s), thickness: 10 * s,
                  color: glow(color(0.6, 0.9, 1), retro ? 1.0 : 2))
        h.sprite(retro ? "retroShip" : "ship", x: px, y: py, w: 72 * s, h: 30 * s)
        if !retro {
            h.sprite("shipLights", x: px, y: py, w: 72 * s, h: 30 * s, color: glow(color(0.5, 0.9, 1), 1.2))
        }
        if Int(time * 3) % 3 == 0 {
            let hue = Int(time * 30) % 4
            let sheath = [color(0.4, 1, 0.6), color(0.4, 0.8, 1), color(1, 0.4, 0.9), color(1, 0.9, 0.3)][hue]
            h.segment("beam", from: SIMD2(px + 40 * s, py - 1 * s), to: SIMD2(px + 120 * s, py - 1 * s), thickness: 6 * s, color: glow(sheath, 1.6))
        }

        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        let press = controllerSession.isMouseActive ? "PRESS SPACE, F1 OR CLICK TO PLAY" : "PRESS SPACE OR F1 TO PLAY"
        let pressStyle: FontStyle = isRetro ? .mono : .display
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.40, width: h.textWidth(press, size: 25 * s, style: pressStyle, tracking: 3 * s), size: 25 * s, scale: s, style: panel)
        h.glowText(press, x: W / 2, y: H * 0.40, size: 25 * s, style: pressStyle, color: gold * blink,
                   glowStrength: retro ? 0 : 0.3, tracking: 3 * s)
        let shown = min(scores.entries.count, 3)
        if shown > 0 { TitlePanel.rows(into: &h, cx: W / 2, first: H * 0.31, last: H * 0.31 - Float(shown - 1) * 28 * s, width: 308 * s, scale: s, style: panel) }
        for (i, e) in scores.entries.prefix(3).enumerated() {
            let y = H * 0.31 - Float(i) * 28 * s
            let c = lastPlacedRank == i ? color(1, 0.9, 0.4) : color(0.85, 0.92, 0.95)
            h.text("\(i + 1).", x: W / 2 - 130 * s, y: y, size: 18 * s, style: .mono, color: color(0.4, 1, 0.6))
            h.text(e.initials, x: W / 2 - 90 * s, y: y, size: 18 * s, style: .mono, color: c)
            h.text("\(e.score)", x: W / 2 + 130 * s, y: y, size: 18 * s, style: .mono, align: .right, color: c)
        }
        let hint = "F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 SCORING"
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.07, width: h.textWidth(hint, size: 14 * s, style: textStyle, tracking: 1 * s), size: 14 * s, scale: s, style: panel)
        h.text(hint, x: W / 2, y: H * 0.07, size: 14 * s, style: textStyle, align: .center,
               color: grey, tracking: 1 * s)
    }

    /// Behind title text: 70% black in Hi-Res; solid black in the BBC Micro picture, whose field is already
    /// black, so stars and mountains stop cleanly at the panel's edge.
    private var panel: TitlePanel.Style { .standard(bbc: isRetro) }

    private func pageTitle(_ title: String, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.glowText(title, x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: color(1, 0.85, 0.35),
                   glowStrength: isRetro ? 0 : 0.4, tracking: 6 * s)
    }

    private func pageFooter(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.text("ESC TO CLOSE   ·   SPACE TO PLAY", x: W / 2, y: H * 0.07, size: 14 * s, style: .body, align: .center,
               color: color(0.5, 0.58, 0.64), tracking: 1 * s)
    }

    /// F5: the whole high-score table.
    private func drawScoresPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let grey = color(0.55, 0.64, 0.7), ink = color(0.88, 0.94, 0.96)
        pageTitle("HIGH SCORES", into: &h, W: W, H: H)
        let top = H * 0.70
        h.text("NAME", x: W / 2 - 150 * s, y: top, size: 14 * s, style: .body, color: grey, tracking: 2 * s)
        h.text("SCORE", x: W / 2 + 70 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        h.text("WAVE", x: W / 2 + 170 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        for (i, e) in scores.entries.prefix(8).enumerated() {
            let y = top - 44 * s - Float(i) * 40 * s
            let c = lastPlacedRank == i ? color(1, 0.9, 0.4) : ink
            h.text("\(i + 1).", x: W / 2 - 200 * s, y: y, size: 22 * s, style: .mono, color: color(0.4, 1, 0.6))
            h.text(e.initials, x: W / 2 - 150 * s, y: y, size: 22 * s, style: .mono, color: c)
            h.text("\(e.score)", x: W / 2 + 70 * s, y: y, size: 22 * s, style: .mono, align: .right, color: c)
            h.text("\(e.planet)", x: W / 2 + 170 * s, y: y, size: 22 * s, style: .mono, align: .right, color: grey)
        }
        pageFooter(into: &h, W: W, H: H)
    }

    /// F6: the keyboard, mouse and controller.
    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageTitle("CONTROLS", into: &h, W: W, H: H)
        let pad: (String, [(String, String)])
        switch input.lastDevice {
        case .playstation:
            pad = ("DUALSENSE", [("Fly", "Left stick (left / right to turn and thrust)"), ("Fire", "R2  or  ✕  or  R1"),
                                 ("Smart bomb", "L2  or  ○"), ("Hyperspace", "△  or  L1"), ("Pause", "Options")])
        case .xbox:
            pad = ("XBOX CONTROLLER", [("Fly", "Left stick (left / right to turn and thrust)"), ("Fire", "RT  or  A  or  RB"),
                                       ("Smart bomb", "LT  or  B"), ("Hyperspace", "Y  or  LB"), ("Pause", "Menu")])
        default:
            pad = ("CONTROLLER", [("Fly", "Left stick (left / right to turn and thrust)"), ("Fire", "Right trigger  or  A"),
                                  ("Smart bomb", "Left trigger  or  B"), ("Hyperspace", "Y"), ("Pause", "Menu")])
        }
        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [("Fly", "← → turn and thrust,  ↑ ↓ climb and dive  (or W A S D)"), ("Fire", "Space    or    Return / J"),
                          ("Smart bomb", "Shift    or    B"), ("Hyperspace", "H    or    X / Tab"), ("Pause", "F2  Esc  P")]),
            ("MOUSE / TRACKPAD", [("Fly", "Pointer height = altitude;  left / right of centre = thrust"), ("Fire", "Click and hold"),
                                  ("Smart bomb", "Right click  /  two-finger click"), ("Hyperspace", "Force Click or middle button")]),
            pad,
        ]
        var y = H * 0.71
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 16 * s, style: .display, align: .center, color: color(0.4, 1, 0.6), tracking: 3 * s)
            y -= 26 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 150 * s, y: y, size: 13 * s, style: .body, align: .right, color: color(0.6, 0.7, 0.76),
                       tracking: 1.5 * s)
                h.text(r.1, x: W / 2 - 130 * s, y: y, size: 15 * s, style: .body, color: color(0.92, 0.96, 1))
                y -= 21 * s
            }
            y -= 14 * s
        }
        h.text("F8 CHOOSES KEYS, MOUSE OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.105, size: 15 * s, style: .body,
               align: .center, color: color(1, 0.85, 0.45), tracking: 1.5 * s)
        pageFooter(into: &h, W: W, H: H)
    }

    /// F7: the threats and what each is worth.
    private func drawScoringPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let retro = isRetro
        pageTitle("SCORING", into: &h, W: W, H: H)
        let items: [(String, String, String, Float, Float, RGBA?, String)] = [
            ("snatcher", "retroSnatcher", "Snatcher", 30, 30, color(0.5, 1, 0.35), "150"),
            ("husk", "retroHusk", "Husk", 30, 30, color(1, 0.35, 0.95), "150"),
            ("minelayer", "retroMinelayer", "Minelayer", 40, 25, nil, "250"),
            ("hive", "retroHive", "Hive", 34, 34, color(1, 0.3, 0.45), "1000"),
            ("stinger", "retroStinger", "Stinger", 22, 12, nil, "150"),
            ("hunter", "retroHunter", "Hunter", 40, 18, color(1, 0.15, 0.1), "200")
        ]
        for (i, it) in items.enumerated() {
            let y = H * 0.68 - Float(i) * 50 * s
            let x = W / 2 - 150 * s
            h.sprite(retro ? it.1 : it.0, x: x, y: y + 7 * s, w: it.3 * s * 1.2, h: it.4 * s * 1.2)
            if !retro, let gcol = it.5 {
                let glowName = it.0 == "minelayer" ? it.0 : it.0 + "Glow"
                h.sprite(glowName, x: x, y: y + 7 * s, w: it.3 * s * 1.2, h: it.4 * s * 1.2, color: glow(gcol, 1.4))
            }
            h.text(it.2, x: W / 2 - 100 * s, y: y, size: 20 * s, style: .body, color: color(0.90, 0.95, 1))
            h.text(it.6, x: W / 2 + 170 * s, y: y, size: 20 * s, style: .mono, align: .right, color: color(1, 0.85, 0.4))
        }
        h.text("Snatchers carry colonists skyward. Shoot them, then catch", x: W / 2, y: H * 0.26, size: 16 * s, style: .body,
               align: .center, color: color(0.75, 0.85, 0.92))
        h.text("the colonist before they fall too far.", x: W / 2, y: H * 0.26 - 24 * s, size: 16 * s, style: .body,
               align: .center, color: color(0.75, 0.85, 0.92))
        pageFooter(into: &h, W: W, H: H)
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.5))
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: 52 * s, style: .display, color: color(1, 0.85, 0.35),
                   glowStrength: 0.6, tracking: 8 * s)
        h.text("\(game?.score ?? 0)", x: W / 2, y: H * 0.6, size: 34 * s, style: .mono, align: .center, color: color(1, 1, 1))
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == initialsCursor
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s, color: glow(color(0.4, 1, 0.6), 1.5 * pulse))
            h.glowText(String(initials[i]), x: x, y: H * 0.42, size: 64 * s, style: .display, color: sel ? color(1, 1, 1) : color(0.7, 0.8, 0.85),
                       glowStrength: sel ? 0.5 : 0.1)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to save.", x: W / 2, y: H * 0.3, size: 18 * s, style: .body,
               align: .center, color: color(0.75, 0.85, 0.9))
    }

    // MARK: Screenshot harness hooks

    var currentGame: Game? { game }

    func debugPump(input state: InputState, seconds: Double) {
        guard let g = game else { return }
        var t = 0.0
        while t < seconds {
            g.step(state, dt: fixedStep)
            syncCamera(g)
            handle(g.drainEvents())
            continuousEffects(g, dt: fixedStep)
            effects.update(dt: Float(fixedStep))
            time += fixedStep
            t += fixedStep
        }
        fade = 1
    }

    func debugSetScreen(_ s: Screen) { screen = s }
    func debugSetView(_ size: CGSize, pixelHeight: CGFloat) {
        viewPoints = size
        self.pixelHeight = Float(pixelHeight)
        game?.viewHalfWidth = viewHalfWidth
    }
    func debugAdvanceTitle(_ seconds: Double) {
        var t = 0.0
        while t < seconds { update(dt: 1.0 / 60, viewPoints: viewPoints, pixelHeight: CGFloat(pixelHeight)); t += 1.0 / 60 }
    }
}
