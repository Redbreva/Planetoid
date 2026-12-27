import AppleShims
import PlanetoidCore

/// What the page and the tests ask of this game (see BBCGameKit/Web/Sources/Game/WebMain.swift).
extension WebGame {
    /// True while initials are being typed, when the number keys are letters of a name and not function keys.
    var isTyping: Bool { scene.screen == .initials }

    func testState(_ which: Int32) -> Double {
        let g = scene.currentGame
        switch which {
        case 0: return Double(g?.score ?? 0)
        case 1: return Double(g?.lives ?? 0)
        case 2: return Double(g?.wave ?? 0)
        case 3: return Double(g?.enemies.filter(\.alive).count ?? 0)
        case 4:
            switch scene.screen {
            case .title: return 0
            case .initials: return 2
            case .playing, .paused: return g?.phase == .gameOver ? 3 : 1
            }
        case 6: return scene.screen == .paused ? 1 : 0
        case 8: return g?.planetDestroyed == true ? 1 : 0
        default: return g.map { World.delta(400, $0.ship.position.x) } ?? 0      // from where the ship starts, as the planet is round
        }
    }

    /// 0 clears the wave, 1 puts a hive in front of the ship, 2 puts a snatcher on top of it, 3 has every colonist carried to the top.
    func testSet(_ which: Int32, _ value: Int) {
        guard let g = scene.currentGame else { return }
        let ship = g.ship.position
        switch which {
        case 0: g.debugClearEnemies()
        case 1: g.debugSpawn(.hive, at: Vec2(World.wrap(ship.x + 200 * g.ship.facing), ship.y))
        case 2: g.debugSpawn(.snatcher, at: ship)
        default:
            for (i, c) in g.colonists.enumerated() where c.state != .dead {
                g.debugSetSnatcherCarrying(colonist: i, at: Vec2(c.position.x, World.ceiling - 5))
            }
        }
    }
}

extension Renderer {
    /// The planet's surface, which the backdrop is drawn from.
    func setWorld(_ world: World) { setField(world.sdf, width: world.sdfWidth, height: world.sdfHeight) }
}
