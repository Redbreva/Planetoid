import Foundation

// MARK: - Input

public struct InputState: Sendable {
    /// x: thrust direction/amount (-1...1), y: climb/dive (-1...1).
    public var move: Vec2 = .zero
    /// When set (mouse / trackpad), the ship climbs or dives towards this altitude.
    public var targetY: Double?
    public var fire = false
    public var smartBomb = false
    public var hyperspace = false

    public init(move: Vec2 = .zero, targetY: Double? = nil, fire: Bool = false, smartBomb: Bool = false, hyperspace: Bool = false) {
        self.move = move
        self.targetY = targetY
        self.fire = fire
        self.smartBomb = smartBomb
        self.hyperspace = hyperspace
    }
}

// MARK: - Entities

public struct Ship: Sendable {
    public var position: Vec2
    public var velocityX: Double = 0
    public var facing: Double = 1
    public var alive = true
    public var thrust: Double = 0
    public var turn: Double = 1  // -1...1 animates the flip
    public var fireCooldown: Double = 0
    public var nose: Vec2 { position + Vec2(24 * facing, -1) }
}

public struct Laser: Sendable {
    public var head: Vec2
    public var tailX: Double
    public var direction: Double
    public var life: Double
}

public enum ColonistState: Sendable, Equatable {
    case walking, carried, falling, rescued, dead
}

public struct Colonist: Sendable {
    public var position: Vec2
    public var vx: Double
    public var state: ColonistState = .walking
    public var fallStart: Double = 0
    public var vy: Double = 0
    public var walkPhase: Double = 0
    public var targeted = false
}

public enum EnemyKind: Sendable, Equatable {
    case snatcher, husk, minelayer, hive, stinger, hunter

    public var points: Int {
        switch self {
        case .snatcher, .husk, .stinger: return 150
        case .minelayer: return 250
        case .hive: return 1000
        case .hunter: return 200
        }
    }
}

public struct Enemy: Sendable {
    public var kind: EnemyKind
    public var position: Vec2
    public var velocity: Vec2
    public var alive = true
    public var phase: Double = 0
    public var fireClock: Double
    /// Index of the colonist a snatcher is going for or carrying.
    public var target: Int?
    public var carrying = false
    public var cruiseY: Double
    public var radius: Double {
        switch kind {
        case .snatcher: return 15
        case .husk: return 15
        case .minelayer: return 17
        case .hive: return 18
        case .stinger: return 9
        case .hunter: return 16
        }
    }
}

public struct Mine: Sendable {
    public var position: Vec2
    public var life: Double
}

public struct Shot: Sendable {
    public var position: Vec2
    public var velocity: Vec2
    public var life: Double
}

public enum Phase: Sendable, Equatable {
    case playing, dying, waveComplete, gameOver
}

public enum GameEvent: Sendable {
    case laserFired(Vec2, Double)
    case enemyFired(Vec2)
    case enemyDestroyed(Vec2, EnemyKind)
    case hiveBurst(Vec2)
    case colonistGrabbed(Vec2)
    case colonistDropped(Vec2)
    case colonistCaught(Vec2)
    case colonistLanded(Vec2)
    case colonistLost(Vec2)
    case huskBorn(Vec2)
    case smartBomb(Vec2)
    case hyperspace(Vec2, Vec2)
    case shipDestroyed(Vec2)
    case planetDestroyed
    case planetRestored
    case waveStarted(Int)
    case waveComplete(Int, Int)
    case hunterAppeared
    case extraLife
    case gameOver
    case scored(Vec2, Int)
}

// MARK: - Game

public final class Game {
    public static let colonistCount = 10
    public static let extraLifeEvery = 10_000

    public let world: World
    public private(set) var phase: Phase = .playing
    public private(set) var phaseTime: Double = 0
    public private(set) var time: Double = 0
    public private(set) var wave = 1
    public private(set) var waveTime: Double = 0
    public private(set) var score = 0
    public private(set) var lives = 3
    public private(set) var smartBombs = 3
    private var nextExtraLife = Game.extraLifeEvery

    public private(set) var ship: Ship
    public private(set) var cameraX: Double
    public private(set) var colonists: [Colonist] = []
    public private(set) var enemies: [Enemy] = []
    public private(set) var mines: [Mine] = []
    public private(set) var shots: [Shot] = []
    public private(set) var lasers: [Laser] = []
    public private(set) var planetDestroyed = false
    public private(set) var events: [GameEvent] = []
    private var snatchersToSpawn = 0
    private var spawnClock: Double = 0
    private var hunterClock: Double = 0
    private var prevSmart = false
    private var prevHyper = false
    private var hyperCooldown: Double = 0
    private var brakeHold: Double = 0
    private var rng: GameRNG

    /// Half the visible width in world units (set by the app from the window shape).
    public var viewHalfWidth: Double = 512

    public var aliveColonists: Int { colonists.filter { $0.state != .dead }.count }
    public var enemiesRemaining: Int { snatchersToSpawn + enemies.filter { $0.alive && $0.kind != .hunter }.count }

    public init(seed: UInt64 = 1983, world: World? = nil) {
        self.world = world ?? World()
        rng = GameRNG(seed: seed)
        ship = Ship(position: Vec2(400, 360))
        cameraX = 400
        resetColonists()
        startWave(1)
    }

    public func drainEvents() -> [GameEvent] {
        let e = events
        events.removeAll(keepingCapacity: true)
        return e
    }

    // MARK: Waves

    private func resetColonists() {
        colonists = (0..<Game.colonistCount).map { i in
            let x = World.wrap(Double(i) * World.width / Double(Game.colonistCount) + rng.range(-300, 300))
            return Colonist(position: Vec2(x, world.groundAt(x)), vx: rng.chance(0.5) ? 14 : -14, walkPhase: rng.range(0, 6))
        }
    }

    private func startWave(_ n: Int) {
        wave = n
        waveTime = 0
        brakeHold = 0
        snatchersToSpawn = 15 + 5 * min(n - 1, 4)
        spawnClock = 1.5
        hunterClock = 0
        enemies.removeAll()
        mines.removeAll()
        shots.removeAll()
        lasers.removeAll()
        // Minelayers and hives join from wave 1 and 2.
        for _ in 0..<min(4, 1 + n / 2) { spawn(.minelayer, awayFromShip: true) }
        if n >= 2 { for _ in 0..<min(4, n / 2) { spawn(.hive, awayFromShip: true) } }
        phase = .playing
        phaseTime = 0
        events.append(.waveStarted(n))
    }

    private func randomXAwayFromShip() -> Double {
        var x = 0.0
        for _ in 0..<20 {
            x = rng.range(0, World.width)
            if abs(World.delta(ship.position.x, x)) > viewHalfWidth + 200 { break }
        }
        return x
    }

    @discardableResult
    private func spawn(_ kind: EnemyKind, at pos: Vec2? = nil, awayFromShip: Bool = false) -> Int {
        let x = pos?.x ?? (awayFromShip ? randomXAwayFromShip() : rng.range(0, World.width))
        let ground = world.groundAt(x)
        let y: Double
        switch kind {
        case .snatcher: y = World.ceiling - 10
        case .minelayer, .hive: y = rng.range(max(ground + 110, 260), 500)
        default: y = pos?.y ?? rng.range(ground + 100, 500)
        }
        var v = Vec2.zero
        switch kind {
        case .snatcher: v = Vec2(rng.chance(0.5) ? 55 : -55, -40)
        case .minelayer: v = Vec2(rng.chance(0.5) ? 85 : -85, 0)
        case .hive: v = Vec2(rng.range(-40, 40), rng.range(-20, 20))
        case .stinger: v = Vec2(rng.range(-160, 160), rng.range(-160, 160))
        default: break
        }
        enemies.append(Enemy(kind: kind, position: Vec2(World.wrap(x), pos?.y ?? y), velocity: v,
                             phase: rng.range(0, 6), fireClock: rng.range(1.5, 4),
                             cruiseY: rng.range(max(ground + 130, 240), 440)))
        return enemies.count - 1
    }

    // MARK: Step

    public func step(_ input: InputState, dt: Double) {
        time += dt
        phaseTime += dt
        switch phase {
        case .playing:
            waveTime += dt
            updateShip(input, dt: dt)
            updateSpawning(dt: dt)
            updateEnemies(dt: dt)
            updateColonists(dt: dt)
            updateProjectiles(dt: dt)
            if phase == .playing { checkShip() }
            if phase == .playing && enemiesRemaining == 0 { completeWave() }
        case .dying:
            updateEnemies(dt: dt)
            updateColonists(dt: dt)
            updateProjectiles(dt: dt)
            if phaseTime > 2.5 { afterDeath() }
        case .waveComplete:
            updateColonists(dt: dt)
            updateCamera(dt: dt)
            if phaseTime > 3.5 {
                if planetDestroyed && wave % 5 == 0 {
                    planetDestroyed = false
                    resetColonists()
                    events.append(.planetRestored)
                } else if wave % 5 == 0 {
                    resetColonists()
                }
                startWave(wave + 1)
            }
        case .gameOver:
            updateEnemies(dt: dt)
            updateProjectiles(dt: dt)
        }
        prevSmart = input.smartBomb
        prevHyper = input.hyperspace
    }

    private func updateCamera(dt: Double) {
        let lead = ship.facing * viewHalfWidth * 0.42
        let target = World.wrap(ship.position.x + lead)
        let d = World.delta(cameraX, target)
        cameraX = World.wrap(cameraX + d * min(1, dt * 2.4))
    }

    private func updateShip(_ input: InputState, dt: Double) {
        // Horizontal: pulling opposite current motion brakes aggressively while keeping nose forward,
        // holding briefly at zero so a thumbstick flick stops facing your target before turning around.
        let mx = clamp(input.move.x, -1, 1)
        if abs(mx) > 0.02 {
            let dir = mx > 0 ? 1.0 : -1.0
            if dir * ship.velocityX < 0 && abs(ship.velocityX) > 15 {
                let prevSign = ship.velocityX > 0 ? 1.0 : -1.0
                ship.velocityX += dir * 2400 * abs(mx) * dt
                if ship.velocityX * prevSign <= 0 { ship.velocityX = 0 }
                brakeHold = 0.22
                ship.thrust = 0
            } else if dir != ship.facing && brakeHold > 0 {
                brakeHold = max(0, brakeHold - dt)
                ship.velocityX = 0
                ship.thrust = 0
            } else {
                brakeHold = 0
                ship.facing = dir
                ship.thrust = abs(mx)
                ship.velocityX += dir * 820 * abs(mx) * dt
            }
        } else {
            brakeHold = 0
            ship.thrust = 0
            ship.velocityX *= exp(-2.2 * dt)
        }
        ship.velocityX = clamp(ship.velocityX, -430, 430)
        ship.turn += clamp(ship.facing - ship.turn, -dt * 9, dt * 9)
        ship.position.x = World.wrap(ship.position.x + ship.velocityX * dt)

        // Vertical
        var vy = clamp(input.move.y, -1, 1) * 230
        if let ty = input.targetY, abs(input.move.y) < 0.05 {
            let dy = ty - ship.position.y
            vy = abs(dy) < 3 ? 0 : clamp(dy * 4.5, -230, 230)
        }
        ship.position.y += vy * dt
        let floorY = world.groundAt(ship.position.x) + 20
        ship.position.y = clamp(ship.position.y, planetDestroyed ? 20 : floorY, World.ceiling)
        updateCamera(dt: dt)

        // Laser
        ship.fireCooldown -= dt
        if input.fire && ship.fireCooldown <= 0 && lasers.count < 4 {
            let n = ship.nose
            lasers.append(Laser(head: n, tailX: n.x, direction: ship.facing, life: 0.42))
            ship.fireCooldown = 0.11
            events.append(.laserFired(n, ship.facing))
        }
        // Smart bomb (edge triggered)
        if input.smartBomb && !prevSmart && smartBombs > 0 {
            smartBombs -= 1
            events.append(.smartBomb(ship.position))
            for i in enemies.indices where enemies[i].alive && abs(World.delta(cameraX, enemies[i].position.x)) < viewHalfWidth + 20 {
                destroyEnemy(i, bySmartBomb: true)
            }
            shots.removeAll { abs(World.delta(cameraX, $0.position.x)) < viewHalfWidth }
        }
        // Hyperspace (edge triggered)
        hyperCooldown -= dt
        if input.hyperspace && !prevHyper && hyperCooldown <= 0 {
            hyperCooldown = 1.0
            let from = ship.position
            let x = rng.range(0, World.width)
            ship.position = Vec2(x, rng.range(world.groundAt(x) + 80, 500))
            ship.velocityX = 0
            brakeHold = 0
            cameraX = World.wrap(ship.position.x + ship.facing * viewHalfWidth * 0.42)
            shots.removeAll()
            events.append(.hyperspace(from, ship.position))
        }
    }

    private func updateSpawning(dt: Double) {
        spawnClock -= dt
        if spawnClock <= 0 && snatchersToSpawn > 0 {
            let group = min(5, snatchersToSpawn)
            for _ in 0..<group {
                let i = spawn(planetDestroyed ? .husk : .snatcher, awayFromShip: true)
                if planetDestroyed { enemies[i].position.y = rng.range(220, 500) }
            }
            snatchersToSpawn -= group
            spawnClock = max(7, 14 - Double(wave))
        }
        // Hunters punish dawdling.
        if waveTime > max(40, 75 - 5 * Double(wave)) {
            hunterClock -= dt
            if hunterClock <= 0 {
                hunterClock = max(6, 14 - Double(wave))
                let side = rng.chance(0.5) ? 1.0 : -1.0
                spawn(.hunter, at: Vec2(World.wrap(ship.position.x + side * (viewHalfWidth + 80)), rng.range(220, 500)))
                events.append(.hunterAppeared)
            }
        }
    }

    private func toShip(_ p: Vec2) -> Vec2 { Vec2(World.delta(p.x, ship.position.x), ship.position.y - p.y) }

    private func onScreen(_ p: Vec2) -> Bool { abs(World.delta(cameraX, p.x)) < viewHalfWidth + 40 }

    private func fire(from p: Vec2, speed: Double, spread: Double) {
        guard ship.alive, phase == .playing else { return }
        let d = toShip(p)
        // Lead the target a little.
        let lead = Vec2(ship.velocityX * d.length / speed * 0.5, 0)
        let dir = (d + lead).normalized.rotated(rng.range(-spread, spread))
        shots.append(Shot(position: p, velocity: dir * speed, life: 3))
        events.append(.enemyFired(p))
    }

    private func updateEnemies(dt: Double) {
        let aggression = 1 + 0.12 * Double(wave - 1)
        for i in enemies.indices where enemies[i].alive {
            var e = enemies[i]
            e.phase += dt
            let ground = world.groundAt(e.position.x)
            switch e.kind {
            case .snatcher:
                if e.carrying, let t = e.target {
                    e.velocity = Vec2(0, 42 + 4 * Double(wave))
                    if e.position.y > World.ceiling - 4 {
                        // Made it to the top: the colonist is lost and the snatcher turns.
                        colonists[t].state = .dead
                        events.append(.colonistLost(e.position))
                        e.kind = .husk
                        e.carrying = false
                        e.target = nil
                        events.append(.huskBorn(e.position))
                        checkPlanet()
                    }
                } else if let t = e.target, colonists[t].state == .walking {
                    let c = colonists[t].position
                    let dx = World.delta(e.position.x, c.x)
                    let targetY = c.y + 24
                    e.velocity.x = clamp(dx * 2, -110, 110)
                    e.velocity.y = abs(dx) < 40 ? clamp((targetY - e.position.y) * 2, -90, 60) : clamp((e.cruiseY - e.position.y), -60, 60)
                    if abs(dx) < 10 && abs(e.position.y - targetY) < 8 {
                        e.carrying = true
                        colonists[t].state = .carried
                        events.append(.colonistGrabbed(c))
                    }
                } else {
                    if e.target != nil, let t = e.target { colonists[t].targeted = false }
                    e.target = nil
                    e.velocity.y = clamp((e.cruiseY - e.position.y) * 0.8, -60, 60)
                    if abs(e.velocity.x) < 20 { e.velocity.x = rng.chance(0.5) ? 55 : -55 }
                    // Pick the nearest unclaimed colonist.
                    if !planetDestroyed && rng.chance(dt * 0.6) {
                        var best: (Int, Double)?
                        for (ci, c) in colonists.enumerated() where c.state == .walking && !c.targeted {
                            let d = abs(World.delta(e.position.x, c.position.x))
                            if d < 1400 && (best == nil || d < best!.1) { best = (ci, d) }
                        }
                        if let (ci, _) = best {
                            e.target = ci
                            colonists[ci].targeted = true
                        }
                    }
                }
                e.fireClock -= dt
                if e.fireClock <= 0 {
                    e.fireClock = rng.range(2, 4) / aggression
                    if onScreen(e.position) { fire(from: e.position, speed: 200, spread: 0.12) }
                }
            case .husk:
                let d = toShip(e.position)
                let offset = Vec2(sin(e.phase * 4.2) * 55, sin(e.phase * 2.1) * 75)
                let want = (d + offset).normalized * (135 + 8 * Double(min(wave, 6)))
                e.velocity += (want - e.velocity) * min(1, dt * 1.6)
                e.fireClock -= dt
                if e.fireClock <= 0 {
                    e.fireClock = rng.range(1.9, 3.6) / aggression
                    if onScreen(e.position) { fire(from: e.position, speed: 205, spread: 0.14) }
                }
            case .minelayer:
                e.velocity.y = sin(e.phase * 0.8) * 40
                e.fireClock -= dt
                if e.fireClock <= 0 {
                    e.fireClock = 1.3
                    mines.append(Mine(position: e.position, life: 9))
                }
            case .hive:
                if e.position.y < ground + 110 || e.position.y > 510 { e.velocity.y = -e.velocity.y }
            case .stinger:
                let d = toShip(e.position)
                e.velocity += d.normalized * 380 * dt
                let sp = e.velocity.length
                if sp > 255 { e.velocity = e.velocity * (255 / sp) }
                e.fireClock -= dt
                if e.fireClock <= 0 {
                    e.fireClock = rng.range(2.5, 4.5) / aggression
                    if onScreen(e.position) { fire(from: e.position, speed: 220, spread: 0.2) }
                }
            case .hunter:
                let d = toShip(e.position)
                let want = Vec2(d.x * 3, d.y * 3 + sin(e.phase * 4) * 120)
                let sp = want.length
                let capped = sp > 0 ? want * (min(sp, 340) / sp) : want
                e.velocity += (capped - e.velocity) * min(1, dt * 3)
                e.fireClock -= dt
                if e.fireClock <= 0 {
                    e.fireClock = rng.range(0.8, 1.6) / aggression
                    if onScreen(e.position) { fire(from: e.position, speed: 265, spread: 0.05) }
                }
            }
            e.position.x = World.wrap(e.position.x + e.velocity.x * dt)
            e.position.y = clamp(e.position.y + e.velocity.y * dt, planetDestroyed ? 20 : ground + 18, World.ceiling)
            if e.carrying, let t = e.target {
                colonists[t].position = e.position + Vec2(0, -20)
            }
            enemies[i] = e
        }
        enemies.removeAll { !$0.alive }

        for i in mines.indices { mines[i].life -= dt }
        mines.removeAll { $0.life <= 0 }
    }

    private func updateColonists(dt: Double) {
        for i in colonists.indices {
            var c = colonists[i]
            switch c.state {
            case .walking:
                c.walkPhase += dt * 6
                if rng.chance(dt * 0.15) { c.vx = -c.vx }
                c.position.x = World.wrap(c.position.x + c.vx * dt)
                c.position.y = world.groundAt(c.position.x)
            case .falling:
                c.vy -= 230 * dt
                c.position.y += c.vy * dt
                let g = world.groundAt(c.position.x)
                if c.position.y <= g {
                    c.position.y = g
                    if c.fallStart - g > 230 {
                        c.state = .dead
                        events.append(.colonistLost(c.position))
                        colonists[i] = c
                        checkPlanet()
                        continue
                    }
                    c.state = .walking
                    events.append(.colonistLanded(c.position))
                    addScore(250, at: c.position)
                }
                if ship.alive && phase == .playing && World.delta(c.position.x, ship.position.x).magnitude < 28
                    && abs(c.position.y - ship.position.y) < 26 {
                    c.state = .rescued
                    events.append(.colonistCaught(c.position))
                    addScore(500, at: c.position)
                }
            case .rescued:
                c.position = ship.position + Vec2(-4 * ship.facing, -18)
                if !ship.alive {
                    c.state = .falling
                    c.fallStart = c.position.y
                    c.vy = 0
                } else if c.position.y - world.groundAt(c.position.x) < 12 {
                    c.state = .walking
                    c.position.y = world.groundAt(c.position.x)
                    events.append(.colonistLanded(c.position))
                    addScore(500, at: c.position)
                }
            case .carried, .dead:
                break
            }
            colonists[i] = c
        }
    }

    private func checkPlanet() {
        guard !planetDestroyed, aliveColonists == 0 else { return }
        planetDestroyed = true
        events.append(.planetDestroyed)
        for i in enemies.indices where enemies[i].kind == .snatcher {
            enemies[i].kind = .husk
            enemies[i].carrying = false
            enemies[i].target = nil
        }
    }

    private func updateProjectiles(dt: Double) {
        // Lasers: a streak that races out from the nose, hitting the first thing in its path.
        var i = 0
        while i < lasers.count {
            var l = lasers[i]
            l.life -= dt
            let advance = 2300 * dt
            let oldHead = l.head.x
            l.head.x += advance * l.direction
            if abs(l.head.x - l.tailX) > 380 { l.tailX = l.head.x - 380 * l.direction }
            var hit = false
            for j in enemies.indices where enemies[j].alive {
                let e = enemies[j]
                let ex = oldHead + World.delta(oldHead, e.position.x)
                let lo = min(oldHead, l.head.x) - e.radius, hi = max(oldHead, l.head.x) + e.radius
                if ex >= lo && ex <= hi && abs(e.position.y - l.head.y) < e.radius + 3 {
                    destroyEnemy(j, bySmartBomb: false)
                    hit = true
                    break
                }
            }
            if hit || l.life <= 0 || abs(World.delta(cameraX, l.head.x)) > viewHalfWidth + 60 {
                lasers.remove(at: i)
            } else {
                lasers[i] = l
                i += 1
            }
        }
        for k in shots.indices {
            shots[k].position.x = World.wrap(shots[k].position.x + shots[k].velocity.x * dt)
            shots[k].position.y += shots[k].velocity.y * dt
            shots[k].life -= dt
        }
        shots.removeAll { $0.life <= 0 || $0.position.y < world.groundAt($0.position.x) - 4 || $0.position.y > 700 }
    }

    private func destroyEnemy(_ j: Int, bySmartBomb: Bool) {
        guard enemies[j].alive else { return }
        var e = enemies[j]
        e.alive = false
        if e.carrying, let t = e.target {
            colonists[t].state = .falling
            colonists[t].fallStart = colonists[t].position.y
            colonists[t].vy = 0
            events.append(.colonistDropped(colonists[t].position))
        } else if let t = e.target {
            colonists[t].targeted = false
        }
        enemies[j] = e
        events.append(.enemyDestroyed(e.position, e.kind))
        addScore(e.kind.points, at: e.position)
        if e.kind == .hive && !bySmartBomb {
            events.append(.hiveBurst(e.position))
            for _ in 0..<(4 + min(wave, 4)) { spawn(.stinger, at: e.position) }
        }
    }

    private func checkShip() {
        guard ship.alive else { return }
        let p = ship.position
        func near(_ q: Vec2, _ r: Double) -> Bool {
            let dx = World.delta(p.x, q.x), dy = q.y - p.y
            return abs(dx) < r + 18 && abs(dy) < r + 7
        }
        for e in enemies where e.alive && near(e.position, e.radius * 0.8) { killShip(); return }
        for m in mines where near(m.position, 5) { killShip(); return }
        for s in shots where near(s.position, 2) { killShip(); return }
    }

    private func killShip() {
        ship.alive = false
        ship.thrust = 0
        events.append(.shipDestroyed(ship.position))
        phase = .dying
        phaseTime = 0
    }

    private func afterDeath() {
        if lives <= 0 {
            phase = .gameOver
            phaseTime = 0
            events.append(.gameOver)
            return
        }
        lives -= 1
        // Clear the airspace around the respawn point.
        shots.removeAll()
        mines.removeAll()
        lasers.removeAll()
        for i in enemies.indices where abs(World.delta(ship.position.x, enemies[i].position.x)) < viewHalfWidth + 100 {
            enemies[i].position.x = randomXAwayFromShip()
        }
        ship.alive = true
        ship.velocityX = 0
        brakeHold = 0
        ship.position.y = max(ship.position.y, world.groundAt(ship.position.x) + 120)
        phase = .playing
        phaseTime = 0
    }

    private func completeWave() {
        let bonus = aliveColonists * 100 * min(wave, 5)
        events.append(.waveComplete(wave, bonus))
        addScore(bonus, at: ship.position)
        phase = .waveComplete
        phaseTime = 0
        lasers.removeAll()
        shots.removeAll()
        mines.removeAll()
        enemies.removeAll()
    }

    private func addScore(_ points: Int, at p: Vec2) {
        guard points > 0 else { return }
        score += points
        events.append(.scored(p, points))
        while score >= nextExtraLife {
            nextExtraLife += Game.extraLifeEvery
            lives += 1
            smartBombs += 1
            events.append(.extraLife)
        }
    }

    // MARK: Test and screenshot hooks

    public func debugPlaceShip(_ p: Vec2, facing: Double = 1) {
        ship.position = p
        ship.facing = facing
        ship.turn = facing
        cameraX = World.wrap(p.x + facing * viewHalfWidth * 0.42)
    }

    public func debugSpawn(_ kind: EnemyKind, at p: Vec2) {
        let i = spawn(kind, at: p)
        enemies[i].position = p
        enemies[i].velocity = .zero
    }

    public func debugClearEnemies() {
        enemies.removeAll()
        snatchersToSpawn = 0
    }

    public func debugSetSnatcherCarrying(colonist ci: Int, at p: Vec2) {
        let i = spawn(.snatcher, at: p)
        enemies[i].position = p
        enemies[i].target = ci
        enemies[i].carrying = true
        colonists[ci].state = .carried
        colonists[ci].position = p + Vec2(0, -20)
    }
}
