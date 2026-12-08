import Foundation

/// The planet: a ground profile that wraps around horizontally, plus its distance field.
public final class World {
    public static let width: Double = 9600
    /// Highest point anything flies.
    public static let ceiling: Double = 540
    public static let sdfY0: Double = -40
    public static let sdfY1: Double = 680
    public static let sdfResolution: Double = 4
    public static let sdfRange: Double = 64
    public static let step: Double = 16

    /// Ground height every `step` units around the planet.
    public let heights: [Double]
    public let sdfWidth: Int
    public let sdfHeight: Int
    /// RGBA per texel: signed distance, depth below ground, 0, 0.
    public let sdf: [Float]

    public init(seed: UInt64 = 1983) {
        var rng = GameRNG(seed: seed)
        let n = Int(World.width / World.step)
        // Periodic value noise so the ground joins up all the way round.
        func periodicNoise(_ knots: Int) -> [Double] { (0..<knots).map { _ in rng.unit() } }
        let kEnv = periodicNoise(10), kPeak = periodicNoise(32), kCrag = periodicNoise(110), kTooth = periodicNoise(260)
        func sample(_ knots: [Double], _ x: Double) -> Double {
            let u = x / World.width * Double(knots.count)
            let i = Int(u.rounded(.down))
            let f = u - Double(i)
            return knots[i % knots.count] * (1 - f) + knots[(i + 1) % knots.count] * f
        }
        var h = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let x = Double(i) * World.step
            let rawEnv = sample(kEnv, x)
            let env = rawEnv < 0.35 ? 0.08 + rawEnv * 0.45 : 0.45 + (rawEnv - 0.35) * 0.85
            let spire = pow(1.0 - abs(2.0 * sample(kPeak, x) - 1.0), 1.35)
            let crag = (sample(kCrag, x) - 0.5) * (24.0 + 42.0 * env)
            let tooth = (sample(kTooth, x) - 0.5) * 14.0
            let height = 28.0 + 185.0 * env * spire + crag + tooth
            h[i] = max(26.0, min(245.0, height))
        }
        heights = h

        let res = World.sdfResolution
        let sw = Int(World.width / res)
        let sh = Int((World.sdfY1 - World.sdfY0) / res)
        sdfWidth = sw
        sdfHeight = sh
        var field = [Float](repeating: 0, count: sw * sh * 4)
        let reach = Int(World.sdfRange / World.step) + 1
        for tx in 0..<sw {
            let x = (Double(tx) + 0.5) * res
            let ci = Int(x / World.step)
            var segs: [(Vec2, Vec2)] = []
            for k in (ci - reach)...(ci + reach) {
                let a = Vec2(Double(k) * World.step, h[((k % n) + n) % n])
                let b = Vec2(Double(k + 1) * World.step, h[(((k + 1) % n) + n) % n])
                segs.append((a, b))
            }
            let gy = World.groundAt(x, h)
            for ty in 0..<sh {
                let y = World.sdfY0 + (Double(ty) + 0.5) * res
                let p = Vec2(x, y)
                var best = World.sdfRange
                for (a, b) in segs {
                    let d = distanceToSegment(p, a, b)
                    if d < best { best = d }
                }
                let idx = (ty * sw + tx) * 4
                field[idx] = Float(y < gy ? -best : best)
                field[idx + 1] = Float(gy - y)
            }
        }
        sdf = field
    }

    @inline(__always) public static func wrap(_ x: Double) -> Double {
        let r = x.truncatingRemainder(dividingBy: width)
        return r < 0 ? r + width : r
    }

    /// Shortest signed distance from a to b around the planet.
    @inline(__always) public static func delta(_ a: Double, _ b: Double) -> Double {
        var d = (b - a).truncatingRemainder(dividingBy: width)
        if d > width / 2 { d -= width }
        if d < -width / 2 { d += width }
        return d
    }

    static func groundAt(_ x: Double, _ h: [Double]) -> Double {
        let n = h.count
        let u = wrap(x) / step
        let i = Int(u)
        let f = u - Double(i)
        return h[i % n] * (1 - f) + h[(i + 1) % n] * f
    }

    public func groundAt(_ x: Double) -> Double { World.groundAt(x, heights) }

    public func isSolid(_ p: Vec2) -> Bool { p.y < groundAt(p.x) }

    public func normal(_ p: Vec2) -> Vec2 {
        let e = 6.0
        let dy = groundAt(p.x + e) - groundAt(p.x - e)
        return Vec2(-dy, 2 * e).normalized
    }
}
