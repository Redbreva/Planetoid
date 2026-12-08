import XCTest
@testable import PlanetoidCore

final class WorldTests: XCTestCase {
    static let world = World()

    func testWrapAndDelta() {
        XCTAssertEqual(World.wrap(-10), World.width - 10, accuracy: 1e-9)
        XCTAssertEqual(World.wrap(World.width + 5), 5, accuracy: 1e-9)
        XCTAssertEqual(World.delta(World.width - 10, 10), 20, accuracy: 1e-9)
        XCTAssertEqual(World.delta(10, World.width - 10), -20, accuracy: 1e-9)
    }

    func testGroundJoinsUpAroundThePlanet() {
        let w = Self.world
        XCTAssertEqual(w.groundAt(0), w.groundAt(World.width), accuracy: 1e-6)
        XCTAssertEqual(w.groundAt(-5), w.groundAt(World.width - 5), accuracy: 1e-6)
    }

    func testGroundLeavesRoomToFly() {
        let w = Self.world
        var x = 0.0
        while x < World.width {
            XCTAssertLessThan(w.groundAt(x), World.ceiling - 250)
            XCTAssertGreaterThan(w.groundAt(x), 20)
            x += 8
        }
    }

    func testDistanceFieldSigns() {
        let w = Self.world
        let sw = w.sdfWidth
        // Bottom row is underground, top row is sky.
        XCTAssertLessThan(w.sdf[(0 * sw + 10) * 4], 0)
        XCTAssertGreaterThan(w.sdf[((w.sdfHeight - 1) * sw + 10) * 4], 0)
    }
}

final class GameTests: XCTestCase {
    func newGame() -> Game { Game(seed: 3, world: WorldTests.world) }

    func testStartsWithColonistsAndEnemiesToCome() {
        let g = newGame()
        XCTAssertEqual(g.aliveColonists, Game.colonistCount)
        XCTAssertGreaterThan(g.enemiesRemaining, 10)
    }

    func testThrustTurnsAndMovesTheShip() {
        let g = newGame()
        let x0 = g.ship.position.x
        for _ in 0..<60 { g.step(InputState(move: Vec2(-1, 0)), dt: 1.0 / 120) }
        XCTAssertEqual(g.ship.facing, -1)
        XCTAssertLessThan(World.delta(x0, g.ship.position.x), 0)
    }

    func testOppositeFlickBrakesBeforeTurning() {
        let g = newGame()
        // Build strong rightward velocity.
        for _ in 0..<90 { g.step(InputState(move: Vec2(1, 0)), dt: 1.0 / 120) }
        XCTAssertEqual(g.ship.facing, 1)
        XCTAssertGreaterThan(g.ship.velocityX, 380)

        // Flick left (~0.25s): air-brakes smoothly to 0 while still facing right.
        for _ in 0..<30 { g.step(InputState(move: Vec2(-1, 0)), dt: 1.0 / 120) }
        XCTAssertEqual(g.ship.facing, 1)
        XCTAssertEqual(g.ship.velocityX, 0, accuracy: 1e-6)

        // Release stick back to neutral: stays stopped facing right so you can shoot ahead.
        for _ in 0..<20 { g.step(InputState(move: .zero), dt: 1.0 / 120) }
        XCTAssertEqual(g.ship.facing, 1)
        XCTAssertEqual(g.ship.velocityX, 0, accuracy: 1e-6)

        // Now push left deliberately from rest: flips immediately; and holding opposite continuously also flips after grace pause.
        g.step(InputState(move: Vec2(-1, 0)), dt: 1.0 / 120)
        XCTAssertEqual(g.ship.facing, -1)
        for _ in 0..<80 { g.step(InputState(move: Vec2(-1, 0)), dt: 1.0 / 120) }
        for _ in 0..<70 { g.step(InputState(move: Vec2(1, 0)), dt: 1.0 / 120) }
        XCTAssertEqual(g.ship.facing, 1)
        XCTAssertGreaterThan(g.ship.velocityX, 0)
    }

    func testShipCannotGoBelowGround() {
        let g = newGame()
        for _ in 0..<600 { g.step(InputState(move: Vec2(0, -1)), dt: 1.0 / 120) }
        XCTAssertGreaterThanOrEqual(g.ship.position.y, g.world.groundAt(g.ship.position.x) + 19.9)
    }

    func testLaserDestroysEnemyAhead() {
        let g = newGame()
        g.debugClearEnemies()
        g.debugPlaceShip(Vec2(1000, 400), facing: 1)
        g.debugSpawn(.minelayer, at: Vec2(1200, 399))
        var destroyed = false
        for _ in 0..<60 {
            g.step(InputState(fire: true), dt: 1.0 / 120)
            if g.drainEvents().contains(where: { if case .enemyDestroyed = $0 { return true }; return false }) { destroyed = true }
        }
        XCTAssertTrue(destroyed)
        XCTAssertGreaterThanOrEqual(g.score, EnemyKind.minelayer.points)
    }

    func testHiveBurstsIntoStingers() {
        let g = newGame()
        g.debugClearEnemies()
        g.debugPlaceShip(Vec2(1000, 400), facing: 1)
        g.debugSpawn(.hive, at: Vec2(1150, 400))
        for _ in 0..<30 { g.step(InputState(fire: true), dt: 1.0 / 120) }
        XCTAssertTrue(g.enemies.contains { $0.kind == .stinger })
    }

    func testSnatcherReachingTheTopBecomesHusk() {
        let g = newGame()
        g.debugClearEnemies()
        g.debugPlaceShip(Vec2(5000, 400))
        g.debugSetSnatcherCarrying(colonist: 0, at: Vec2(200, World.ceiling - 20))
        for _ in 0..<240 { g.step(InputState(), dt: 1.0 / 120) }
        XCTAssertTrue(g.enemies.contains { $0.kind == .husk })
        XCTAssertEqual(g.aliveColonists, Game.colonistCount - 1)
    }

    func testShootingCarrierDropsColonist() {
        let g = newGame()
        g.debugClearEnemies()
        g.debugPlaceShip(Vec2(1000, 400), facing: 1)
        g.debugSetSnatcherCarrying(colonist: 0, at: Vec2(1150, 401))
        var dropped = false
        for _ in 0..<30 {
            g.step(InputState(fire: true), dt: 1.0 / 120)
            if g.drainEvents().contains(where: { if case .colonistDropped = $0 { return true }; return false }) { dropped = true }
        }
        XCTAssertTrue(dropped)
        XCTAssertEqual(g.colonists[0].state, .falling)
    }

    func testSmartBombClearsTheScreen() {
        let g = newGame()
        g.debugClearEnemies()
        g.debugPlaceShip(Vec2(1000, 400), facing: 1)
        g.debugSpawn(.husk, at: Vec2(1300, 500))
        g.debugSpawn(.husk, at: Vec2(1100, 250))
        g.debugSpawn(.husk, at: Vec2(6000, 400))
        g.step(InputState(smartBomb: true), dt: 1.0 / 120)
        XCTAssertEqual(g.enemies.count, 1)
        XCTAssertEqual(g.smartBombs, 2)
    }

    func testClearingTheWaveAwardsColonistBonus() {
        let g = newGame()
        g.debugClearEnemies()
        let before = g.score
        g.step(InputState(), dt: 1.0 / 120)
        XCTAssertEqual(g.phase, .waveComplete)
        XCTAssertEqual(g.score - before, Game.colonistCount * 100)
    }
}
