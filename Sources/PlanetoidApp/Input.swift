import AppKit
import BBCController
import CoreHaptics
import GameController
import PlanetoidCore
import simd

enum InputDevice {
    case keyboard, mouse, playstation, xbox, gamepad

    var isController: Bool { self == .playstation || self == .xbox || self == .gamepad }
}

typealias ControlMode = BBCControlMode

/// Edge-triggered menu commands.
struct MenuInput {
    var up = false, down = false, left = false, right = false
    var confirm = false, back = false, pause = false
}

/// Merges keyboard, mouse/trackpad and game controllers into one InputState each frame.
final class InputManager {
    private(set) var lastDevice: InputDevice = .keyboard
    private(set) var controllerName: String?

    // Keyboard
    private var keys = Set<UInt16>()
    private var pressedThisFrame = Set<UInt16>()
    var typedCharacters: [Character] = []

    // Mouse / trackpad (view points, origin bottom-left)
    var mousePoint: CGPoint?
    var mouseLeft = false
    var mouseRight = false
    var mouseMiddle = false
    var forceClick = false
    /// A left click on the picture since the last frame; only ever true with MOUSE chosen on F8. It starts a game.
    private(set) var mouseClicked = false
    /// The mouse and the controller only count when the player has switched them on (F8).
    private(set) var mouseEnabled = false
    private(set) var controllerEnabled = false
    private var mouseAimActive = false

    // Controller
    let controllerMonitor = BBCControllerMonitor()
    private weak var controller: GCController?
    var hasController: Bool { controllerMonitor.hasController }
    var controllerBattery: BBCControllerBattery? { controllerMonitor.battery }
    private var prevButtons: [String: Bool] = [:]
    private var haptics: CHHapticEngine?
    private var thrustPlayer: CHHapticAdvancedPatternPlayer?
    private var lastLight = SIMD3<Float>(-1, -1, -1)
    private var lastTriggerMode = -1

    init() {
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            self?.pickController()
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.pickController()
        }
        GCController.shouldMonitorBackgroundEvents = false
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        pickController()
    }

    private func pickController() {
        controllerMonitor.refreshController()
        let pick = controllerMonitor.controller
        if pick !== controller {
            controller = pick
            controllerName = pick?.vendorName
            setupHaptics()
            lastLight = SIMD3(-1, -1, -1)
            lastTriggerMode = -1
            if let p = pick {
                lastDevice = Self.kind(of: p)
            }
        }
    }

    private static func kind(of c: GCController) -> InputDevice {
        if c.extendedGamepad is GCDualSenseGamepad || c.extendedGamepad is GCDualShockGamepad { return .playstation }
        if c.extendedGamepad is GCXboxGamepad { return .xbox }
        let name = (c.vendorName ?? "").lowercased()
        if name.contains("dualsense") || name.contains("dualshock") || name.contains("wireless controller") { return .playstation }
        if name.contains("xbox") { return .xbox }
        return .gamepad
    }

    // MARK: Events from the view

    func keyDown(_ code: UInt16, characters: String?) {
        if !keys.contains(code) { pressedThisFrame.insert(code) }
        keys.insert(code)
        if let c = characters { typedCharacters.append(contentsOf: c) }
        if Self.gameplayKeys.contains(code) {
            lastDevice = .keyboard
            mouseAimActive = false
        }
    }

    func keyUp(_ code: UInt16) { keys.remove(code) }

    func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        let shift = flags.contains(.shift), ctrl = flags.contains(.control)
        if shift { if !keys.contains(K.shift) { pressedThisFrame.insert(K.shift) }; keys.insert(K.shift); lastDevice = .keyboard }
        else { keys.remove(K.shift) }
        if ctrl { if !keys.contains(K.ctrl) { pressedThisFrame.insert(K.ctrl) }; keys.insert(K.ctrl) }
        else { keys.remove(K.ctrl) }
    }

    func mouseMoved(to p: CGPoint, delta: CGFloat) {
        guard mouseEnabled else { return }
        mousePoint = p
        if delta > 2 {
            mouseAimActive = true
            lastDevice = .mouse
        }
    }

    func mouseButton(_ which: Int, down: Bool) {
        guard mouseEnabled || !down else { return }
        switch which {
        case 0: mouseLeft = down
        case 1: mouseRight = down
        default: mouseMiddle = down
        }
        if down {
            if which == 0 { mouseClicked = true }
            mouseAimActive = true
            lastDevice = .mouse
        }
        if !down && which == 0 { forceClick = false }
    }

    func pressure(stage: Int) { forceClick = mouseLeft && stage >= 2 }

    /// Switches the mouse and the controller on or off (F8); the keyboard always works.
    func setDevices(mouse: Bool, controller enable: Bool) {
        guard mouse != mouseEnabled || enable != controllerEnabled else { return }
        mouseEnabled = mouse
        controllerEnabled = enable
        clearAll()
        mousePoint = nil
        lastDevice = enable ? (controller.map(Self.kind(of:)) ?? .gamepad) : (mouse ? .mouse : .keyboard)
    }

    /// Space, Return, A or a click has just started the game, and must be let go before it does anything in it.
    func dropStartKeys() {
        for k in [K.space, K.enter, K.keypadEnter] {
            keys.remove(k)
            pressedThisFrame.remove(k)
        }
        mouseLeft = false
        forceClick = false
        startHeld = true
    }

    private var startHeld = false
    private func padA(_ pad: GCExtendedGamepad) -> Bool {
        if !pad.buttonA.isPressed { startHeld = false }
        return pad.buttonA.isPressed && !startHeld
    }

    func clearAll() {
        keys.removeAll()
        mouseLeft = false
        mouseRight = false
        mouseMiddle = false
        forceClick = false
        mouseClicked = false
        mouseAimActive = false
    }

    // MARK: Per-frame sampling

    enum K {
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
        static let z: UInt16 = 6, x: UInt16 = 7, a: UInt16 = 0, d: UInt16 = 2, w: UInt16 = 13, s: UInt16 = 1
        static let space: UInt16 = 49, enter: UInt16 = 36, keypadEnter: UInt16 = 76, esc: UInt16 = 53, p: UInt16 = 35
        static let j: UInt16 = 38, k: UInt16 = 40, slash: UInt16 = 44, b: UInt16 = 11, h: UInt16 = 4
        static let m: UInt16 = 46, g: UInt16 = 5, f: UInt16 = 3, tab: UInt16 = 48, delete: UInt16 = 51
        static let shift: UInt16 = 900, ctrl: UInt16 = 901
    }

    static let gameplayKeys: Set<UInt16> = [K.left, K.right, K.up, K.down, K.z, K.x, K.a, K.d, K.w, K.s, K.space, K.enter, K.j, K.k, K.slash, K.b, K.h, K.tab]

    func isDown(_ k: UInt16) -> Bool { keys.contains(k) }
    func wasPressed(_ k: UInt16) -> Bool { pressedThisFrame.contains(k) }

    /// Call once per frame after reading everything.
    func endFrame() {
        pressedThisFrame.removeAll()
        typedCharacters.removeAll()
        mouseClicked = false
    }

    /// Builds the gameplay input. `pointer` gives the mouse position as (altitude in world units, -1...1 thrust).
    func gameplay(pointer: (CGPoint) -> (Double, Double)) -> InputState {
        var s = InputState()
        // Keyboard: ←/→ (A/D) face and thrust, ↑/↓ (W/S) climb and dive,
        // Space/Return/J fire, Shift/B smart bomb, H/X/Tab hyperspace.
        var mx = 0.0, my = 0.0
        if isDown(K.left) || isDown(K.a) { mx -= 1 }
        if isDown(K.right) || isDown(K.d) { mx += 1 }
        if isDown(K.up) || isDown(K.w) { my += 1 }
        if isDown(K.down) || isDown(K.s) { my -= 1 }
        s.move = Vec2(mx, my)
        if isDown(K.space) || isDown(K.enter) || isDown(K.keypadEnter) || isDown(K.j) || isDown(K.ctrl) { s.fire = true }
        if isDown(K.shift) || isDown(K.b) || isDown(K.k) { s.smartBomb = true }
        if isDown(K.h) || isDown(K.x) || isDown(K.tab) { s.hyperspace = true }

        // Mouse / trackpad: pointer height sets altitude; pointer left/right of centre thrusts that way.
        if mouseAimActive, mx == 0, my == 0, let m = mousePoint {
            let (alt, thrust) = pointer(m)
            s.targetY = alt
            s.move.x = thrust
        }
        if mouseLeft && !forceClick { s.fire = true }
        if mouseRight { s.smartBomb = true }
        if forceClick || mouseMiddle { s.hyperspace = true }

        // Controller
        if controllerEnabled, let pad = controllerMonitor.extendedGamepad {
            var used = false
            var v = Vec2(Double(pad.leftThumbstick.xAxis.value), Double(pad.leftThumbstick.yAxis.value))
            let len = v.length
            if len < 0.15 {
                v = .zero
            } else {
                let mag = (len - 0.15) / 0.85
                let curved = pow(min(1, mag), 1.5)
                v = v.normalized * curved
                used = true
            }
            if pad.dpad.left.isPressed { v.x = -1; used = true }
            if pad.dpad.right.isPressed { v.x = 1; used = true }
            if pad.dpad.up.isPressed { v.y = 1; used = true }
            if pad.dpad.down.isPressed { v.y = -1; used = true }
            if used { s.move = v; s.targetY = nil }
            if pad.rightTrigger.value > 0.25 || padA(pad) || pad.rightShoulder.isPressed { s.fire = true; used = true }
            if pad.leftTrigger.value > 0.5 || pad.buttonB.isPressed { s.smartBomb = true; used = true }
            if pad.buttonY.isPressed || pad.leftShoulder.isPressed { s.hyperspace = true; used = true }
            if pad.buttonX.isPressed { s.fire = true; used = true }
            if used {
                lastDevice = controller.map(Self.kind(of:)) ?? .gamepad
                mouseAimActive = false
            }
        }
        return s
    }

    /// Edge-triggered navigation for menus.
    func menu() -> MenuInput {
        var m = MenuInput()
        m.up = wasPressed(K.up) || wasPressed(K.w)
        m.down = wasPressed(K.down) || wasPressed(K.s)
        m.left = wasPressed(K.left) || wasPressed(K.a)
        m.right = wasPressed(K.right) || wasPressed(K.d)
        m.confirm = wasPressed(K.enter) || wasPressed(K.keypadEnter) || wasPressed(K.space)
        m.back = wasPressed(K.esc)
        m.pause = wasPressed(K.esc) || wasPressed(K.p)

        if controllerEnabled, let pad = controllerMonitor.extendedGamepad {
            func edge(_ key: String, _ now: Bool) -> Bool {
                let was = prevButtons[key] ?? false
                prevButtons[key] = now
                return now && !was
            }
            let ly = pad.leftThumbstick.yAxis.value, lx = pad.leftThumbstick.xAxis.value
            if edge("up", pad.dpad.up.isPressed || ly > 0.6) { m.up = true }
            if edge("down", pad.dpad.down.isPressed || ly < -0.6) { m.down = true }
            if edge("left", pad.dpad.left.isPressed || lx < -0.6) { m.left = true }
            if edge("right", pad.dpad.right.isPressed || lx > 0.6) { m.right = true }
            if edge("a", pad.buttonA.isPressed) { m.confirm = true; lastDevice = controller.map(Self.kind(of:)) ?? .gamepad }
            if edge("b", pad.buttonB.isPressed) { m.back = true }
            if edge("menu", pad.buttonMenu.isPressed) { m.pause = true; lastDevice = controller.map(Self.kind(of:)) ?? .gamepad }
            _ = edge("x", pad.buttonX.isPressed)
        }
        return m
    }

    // MARK: Controller feedback

    private func setupHaptics() {
        thrustPlayer = nil
        haptics?.stop()
        haptics = nil
        guard let c = controller, let h = c.haptics?.createEngine(withLocality: .default) else { return }
        h.isAutoShutdownEnabled = false
        h.resetHandler = { [weak h] in try? h?.start() }
        do {
            try h.start()
            haptics = h
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)
            ], relativeTime: 0, duration: 100)
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try h.makeAdvancedPlayer(with: pattern)
            player.loopEnabled = true
            thrustPlayer = player
            try player.start(atTime: CHHapticTimeImmediate)
            try player.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0, relativeTime: 0)],
                                      atTime: CHHapticTimeImmediate)
        } catch {
            haptics = nil
        }
    }

    func rumble(intensity: Float, sharpness: Float, duration: Double = 0) {
        guard controllerEnabled, let h = haptics else { return }
        let type: CHHapticEvent.EventType = duration > 0 ? .hapticContinuous : .hapticTransient
        let e = CHHapticEvent(eventType: type, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        ], relativeTime: 0, duration: duration)
        if let p = try? CHHapticPattern(events: [e], parameters: []), let player = try? h.makePlayer(with: p) {
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }

    private var lastThrustRumble: Float = -1

    /// Per-frame feedback: engine rumble, light bar colour, adaptive trigger resistance.
    func updateFeedback(thrust: Float, fuelFraction: Float, alarm: Bool, time: Double, active: Bool) {
        let rumble = active && controllerEnabled ? thrust * 0.12 : 0
        if abs(rumble - lastThrustRumble) > 0.02, let p = thrustPlayer {
            lastThrustRumble = rumble
            try? p.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: rumble, relativeTime: 0)],
                                  atTime: CHHapticTimeImmediate)
        }
        guard let c = controller else { return }
        // Light bar: fuel green → amber → red; flashing red during meltdown.
        var col: SIMD3<Float>
        if alarm {
            col = Int(time * 6) % 2 == 0 ? SIMD3(1, 0, 0) : SIMD3(0.2, 0, 0)
        } else if fuelFraction > 0.5 {
            col = SIMD3(0.1, 0.9, 0.6)
        } else if fuelFraction > 0.2 {
            col = SIMD3(1, 0.6, 0)
        } else {
            col = SIMD3(1, 0.05, 0)
        }
        if simd_distance(col, lastLight) > 0.05, let light = c.light {
            light.color = GCColor(red: col.x, green: col.y, blue: col.z)
            lastLight = col
        }
        // DualSense adaptive trigger: R2 gets a crisp gun-trigger break; goes slack when the tanks are dry.
        if let ds = c.extendedGamepad as? GCDualSenseGamepad {
            let mode = !active ? 0 : (fuelFraction > 0 ? 1 : 2)
            if mode != lastTriggerMode {
                lastTriggerMode = mode
                switch mode {
                case 1: ds.rightTrigger.setModeWeaponWithStartPosition(0.15, endPosition: 0.35, resistiveStrength: 0.55)
                case 2: ds.rightTrigger.setModeVibrationWithStartPosition(0.1, amplitude: 0.3, frequency: 0.2)
                default: ds.rightTrigger.setModeOff()
                }
            }
        }
    }
}
