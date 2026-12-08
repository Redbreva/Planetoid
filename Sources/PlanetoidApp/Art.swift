import AppKit
import CoreGraphics
import CoreText

/// Original sprite art for PLANETOID, drawn procedurally so it stays crisp at any resolution.
/// Every design is drawn in its own design space (y up) and scaled into the atlas cell.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    // MARK: helpers

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    static func path(_ pts: [(CGFloat, CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: CGPoint(x: f.0, y: f.1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        if close { p.closeSubpath() }
        return p
    }

    static func mirrored(_ pts: [(CGFloat, CGFloat)], about cx: CGFloat) -> [(CGFloat, CGFloat)] {
        pts.map { (2 * cx - $0.0, $0.1) }
    }

    static func linear(_ ctx: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, locations: [CGFloat]? = nil) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    static func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat, locations: [CGFloat]? = nil,
                       clip: CGPath? = nil) {
        ctx.saveGState()
        if let clip { ctx.addPath(clip); ctx.clip() }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    static func stroke(_ ctx: CGContext, _ p: CGPath, _ c: CGColor, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func fill(_ ctx: CGContext, _ p: CGPath, _ c: CGColor) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(c)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func line(_ ctx: CGContext, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: CGColor, _ w: CGFloat) {
        stroke(ctx, path([a, b], close: false), c, w)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    /// Diagonal hazard stripes clipped to a path.
    static func hazard(_ ctx: CGContext, _ clip: CGPath, from x0: CGFloat, to x1: CGFloat, y0: CGFloat, y1: CGFloat,
                       width: CGFloat, a: CGColor, b: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        ctx.setFillColor(a)
        ctx.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        ctx.setFillColor(b)
        var x = x0 - (y1 - y0)
        while x < x1 {
            ctx.addPath(path([(x, y0), (x + width, y0), (x + width + (y1 - y0), y1), (x + (y1 - y0), y1)]))
            ctx.fillPath()
            x += width * 2
        }
        ctx.restoreGState()
    }

    static func rivets(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], r: CGFloat) {
        for p in pts {
            radial(ctx, [rgb(0.85, 0.87, 0.9), rgb(0.3, 0.32, 0.36)], center: CGPoint(x: p.0 - r * 0.3, y: p.1 + r * 0.3), radius: r * 1.2,
                   clip: circle(p.0, p.1, r))
        }
    }

    static func text(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, color: CGColor, font: String = "AvenirNextCondensed-Heavy",
                     kern: CGFloat = 0) {
        let f = CTFontCreateWithName(font as CFString, size, nil)
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): kern
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: p.x - CGFloat(w) / 2, y: p.y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // Palette
    static let steelLight = rgb(0.80, 0.83, 0.88)
    static let steelMid = rgb(0.46, 0.49, 0.56)
    static let steelDark = rgb(0.17, 0.18, 0.22)
    static let ink = rgb(0.05, 0.05, 0.07)
    static let amber = rgb(1.0, 0.68, 0.12)
    static let hazardDark = rgb(0.1, 0.1, 0.1)

    // MARK: registry

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        add("ship", 360, 150, CGSize(width: 120, height: 50), drawShip)
        add("shipLights", 360, 150, CGSize(width: 120, height: 50), drawShipLights)
        add("snatcher", 210, 210, CGSize(width: 60, height: 60), drawSnatcher)
        add("snatcherGlow", 210, 210, CGSize(width: 60, height: 60), drawSnatcherGlow)
        add("husk", 210, 210, CGSize(width: 60, height: 60), drawHusk)
        add("huskGlow", 210, 210, CGSize(width: 60, height: 60), drawHuskGlow)
        add("minelayer", 270, 170, CGSize(width: 80, height: 50), drawMinelayer)
        add("mine", 90, 90, CGSize(width: 20, height: 20), drawMine)
        add("hive", 240, 240, CGSize(width: 70, height: 70), drawHive)
        add("hiveGlow", 240, 240, CGSize(width: 70, height: 70), drawHiveGlow)
        add("stinger", 150, 80, CGSize(width: 30, height: 16), drawStinger)
        add("hunter", 270, 120, CGSize(width: 80, height: 36), drawHunter)
        add("hunterGlow", 270, 120, CGSize(width: 80, height: 36), drawHunterGlow)
        add("colonist0", 80, 128, CGSize(width: 20, height: 32)) { ctx in drawColonist(ctx, frame: 0) }
        add("colonist1", 80, 128, CGSize(width: 20, height: 32)) { ctx in drawColonist(ctx, frame: 1) }
        add("colonistArms", 80, 128, CGSize(width: 20, height: 32)) { ctx in drawColonist(ctx, frame: 2) }
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        add("beam", 64, 64, CGSize(width: 1, height: 1), drawBeam)
        add("bolt", 128, 48, CGSize(width: 8, height: 3), drawBolt)
        add("reticle", 160, 160, CGSize(width: 100, height: 100), drawReticle)
        for i in 0..<4 {
            add("debris\(i)", 96, 96, CGSize(width: 20, height: 20)) { ctx in drawDebris(ctx, seed: i) }
        }
        add("logo", 2400, 520, CGSize(width: 1200, height: 260), drawLogo)
        add("vignetteBar", 256, 64, CGSize(width: 1, height: 1), drawBar)
        RetroArt.register(add)
    }

    // MARK: Effects

    static func drawDot(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.5), rgb(1, 1, 1, 0.12), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5),
               radius: 0.5, locations: [0, 0.2, 0.55, 1])
    }

    static func drawSpark(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 0.25)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0)], center: CGPoint(x: 2, y: 2), radius: 2, locations: [0, 0.3, 1])
        ctx.restoreGState()
    }

    static func drawSmoke(_ ctx: CGContext) {
        var r = SplitMix(seed: 7)
        for _ in 0..<26 {
            let x = 0.5 + (r.unit() - 0.5) * 0.4, y = 0.5 + (r.unit() - 0.5) * 0.4
            let rad = 0.12 + r.unit() * 0.22
            radial(ctx, [rgb(1, 1, 1, 0.22), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.3), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, locations: [0, 0.6, 0.82, 0.9, 1])
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.18)
        for a in [0.0, CGFloat.pi / 2] {
            ctx.saveGState()
            ctx.translateBy(x: 0.5, y: 0.5)
            ctx.rotate(by: a)
            ctx.scaleBy(x: 1, y: 0.04)
            radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: .zero, radius: 0.5)
            ctx.restoreGState()
        }
    }

    static func drawBeam(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.3, 0.5, 0.7, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 1), options: [])
    }

    static func drawBolt(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 3.0 / 8.0)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.6), rgb(1, 1, 1, 0)], center: CGPoint(x: 4, y: 4), radius: 4, locations: [0, 0.35, 1])
        ctx.restoreGState()
    }

    static func drawReticle(_ ctx: CGContext) {
        stroke(ctx, circle(50, 50, 30), rgb(1, 1, 1, 0.9), 3)
        for k in 0..<4 {
            let a = CGFloat(k) * .pi / 2
            line(ctx, (50 + cos(a) * 36, 50 + sin(a) * 36), (50 + cos(a) * 46, 50 + sin(a) * 46), rgb(1, 1, 1, 0.9), 4)
        }
        fill(ctx, circle(50, 50, 3), rgb(1, 1, 1))
    }

    static func drawDebris(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 11))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 5 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.5
            let rad = 4 + CGFloat(r.unit()) * 5.5
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad))
        }
        let p = path(pts)
        linear(ctx, p, [steelLight, steelMid, steelDark], CGPoint(x: 3, y: 17), CGPoint(x: 17, y: 3))
        stroke(ctx, p, ink, 0.8)
        if seed % 2 == 0 {
            hazard(ctx, p, from: 2, to: 18, y0: 9, y1: 12, width: 1.5, a: amber, b: hazardDark)
        }
    }

    static func drawBar(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.18, 0.82, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1, y: 0), options: [])
    }

    // MARK: Ship — "Warden" interceptor, side view, nose to the right

    static func drawShip(_ ctx: CGContext) {
        // Far-side canard and nacelle
        fill(ctx, path([(70, 26), (88, 26), (80, 34), (66, 34)]), rgb(0.2, 0.22, 0.27))
        let farNac = rect(14, 26, 40, 8, r: 4)
        fill(ctx, farNac, rgb(0.22, 0.24, 0.3))

        // Main hull: long and low, with a chiselled nose
        let hull = path([(118, 22), (106, 28), (90, 33), (64, 36), (36, 36), (18, 33), (8, 28), (8, 18), (20, 14), (48, 13),
                         (84, 15), (104, 18)])
        linear(ctx, hull, [rgb(0.93, 0.95, 0.98), rgb(0.66, 0.7, 0.78), rgb(0.3, 0.33, 0.4)],
               CGPoint(x: 0, y: 36), CGPoint(x: 0, y: 13), locations: [0, 0.5, 1])
        // Cyan livery flash along the flank
        fill(ctx, path([(104, 24), (60, 26), (30, 27), (30, 24), (60, 22.5), (100, 21)]), rgb(0.1, 0.75, 0.95))
        fill(ctx, path([(60, 22.5), (30, 24), (30, 22.5), (60, 21)]), rgb(0.95, 0.5, 0.12))
        // Nose sensor
        let nose = path([(118, 22), (106, 28), (102, 26), (102, 19), (104, 18)])
        linear(ctx, nose, [rgb(0.3, 0.32, 0.36), rgb(0.1, 0.1, 0.12)], CGPoint(x: 102, y: 28), CGPoint(x: 118, y: 20))
        // Canopy: long and faceted
        let canopy = path([(96, 30), (86, 39), (66, 41), (58, 37), (66, 34.5), (86, 33)])
        linear(ctx, canopy, [rgb(0.7, 0.95, 1.0), rgb(0.12, 0.42, 0.65), rgb(0.02, 0.07, 0.14)],
               CGPoint(x: 76, y: 41), CGPoint(x: 80, y: 33), locations: [0, 0.45, 1])
        stroke(ctx, canopy, rgb(0.08, 0.09, 0.12), 1)
        line(ctx, (76, 40.4), (77, 33.8), rgb(0.08, 0.09, 0.12), 0.9)
        fill(ctx, path([(84, 38), (90, 35.5), (72, 39.8), (68, 39.8)]), rgb(1, 1, 1, 0.7))
        // Dorsal fin
        let fin = path([(14, 33), (30, 36), (20, 47), (10, 47)])
        linear(ctx, fin, [rgb(0.82, 0.84, 0.9), rgb(0.35, 0.37, 0.44)], CGPoint(x: 10, y: 47), CGPoint(x: 30, y: 33))
        stroke(ctx, fin, ink, 1)
        fill(ctx, path([(12, 43), (19, 43.5), (17, 46.5), (11, 46.5)]), rgb(0.1, 0.75, 0.95))
        // Near-side engine nacelle with intake
        let nac = rect(10, 8, 46, 11, r: 5.5)
        linear(ctx, nac, [rgb(0.75, 0.78, 0.84), rgb(0.25, 0.27, 0.32)], CGPoint(x: 0, y: 19), CGPoint(x: 0, y: 8))
        stroke(ctx, nac, ink, 1.1)
        fill(ctx, rect(50, 10, 6, 7, r: 2), rgb(0.05, 0.05, 0.07))
        let noz = path([(10, 9), (10, 18), (4, 17), (3, 10)])
        linear(ctx, noz, [rgb(0.4, 0.38, 0.36), rgb(0.12, 0.11, 0.1)], CGPoint(x: 10, y: 18), CGPoint(x: 3, y: 9))
        stroke(ctx, noz, ink, 0.9)
        // Forward canard
        let can = path([(72, 20), (90, 20), (84, 12), (74, 11)])
        linear(ctx, can, [steelLight, steelDark], CGPoint(x: 0, y: 20), CGPoint(x: 0, y: 11))
        stroke(ctx, can, ink, 0.9)
        // Seams and highlights
        let seam = rgb(0.08, 0.09, 0.12, 0.5)
        line(ctx, (42, 35), (42, 14), seam, 0.6)
        line(ctx, (88, 32), (88, 16), seam, 0.6)
        rivets(ctx, [(26, 30), (52, 31), (96, 24)], r: 0.9)
        stroke(ctx, hull, rgb(0.06, 0.07, 0.09), 1.4)
        line(ctx, (106, 28), (90, 32.6), rgb(1, 1, 1, 0.6), 0.8)
    }

    static func drawShipLights(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 76, y: 37), radius: 7)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 3, y: 13.5), radius: 8)
    }

    // MARK: Snatcher — hexagonal-plated abductor with grapple arms

    static func drawSnatcher(_ ctx: CGContext) {
        // Grapple arms
        for (i, s) in ([-1, 0, 1] as [CGFloat]).enumerated() {
            let top = (30 + s * 10, CGFloat(26))
            let knee = (30 + s * 19, CGFloat(16))
            let foot = (30 + s * 13, CGFloat(4))
            line(ctx, top, knee, steelDark, 3)
            line(ctx, knee, foot, steelMid, 2.2)
            line(ctx, foot, (foot.0 + (i == 1 ? 0 : -s * 4), 1), steelLight, 1.4)
        }
        // Tractor emitter
        fill(ctx, rect(24, 18, 12, 6, r: 2), rgb(0.1, 0.12, 0.1))
        // Body: flattened hexagon with armour plates
        let body = path([(8, 34), (18, 50), (42, 50), (52, 34), (42, 24), (18, 24)])
        linear(ctx, body, [rgb(0.62, 0.86, 0.3), rgb(0.26, 0.5, 0.14), rgb(0.08, 0.2, 0.06)],
               CGPoint(x: 14, y: 50), CGPoint(x: 46, y: 24), locations: [0, 0.5, 1])
        stroke(ctx, body, ink, 1.4)
        let plate = path([(18, 34), (23, 44), (37, 44), (42, 34), (37, 29), (23, 29)])
        stroke(ctx, plate, rgb(0, 0, 0, 0.4), 1)
        for (a, b) in [((8.0, 34.0), (18.0, 34.0)), ((52.0, 34.0), (42.0, 34.0)), ((18.0, 50.0), (23.0, 44.0)), ((42.0, 50.0), (37.0, 44.0))] {
            line(ctx, (CGFloat(a.0), CGFloat(a.1)), (CGFloat(b.0), CGFloat(b.1)), rgb(0, 0, 0, 0.4), 0.9)
        }
        // Sensor band
        fill(ctx, rect(22, 35, 16, 4, r: 2), rgb(0.03, 0.06, 0.02))
        // Antennae
        line(ctx, (24, 50), (20, 58), steelMid, 1.2)
        line(ctx, (36, 50), (40, 58), steelMid, 1.2)
        rivets(ctx, [(14, 34), (46, 34), (30, 47)], r: 1.1)
    }

    static func drawSnatcherGlow(_ ctx: CGContext) {
        fill(ctx, rect(23, 35.5, 14, 3, r: 1.5), rgb(1, 1, 1, 1))
        radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: CGPoint(x: 30, y: 19), radius: 8)
        for x: CGFloat in [20, 40] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: 58), radius: 3) }
    }

    // MARK: Husk — a snatcher fused with what it took

    static func drawHusk(_ ctx: CGContext) {
        var r = SplitMix(seed: 23)
        var pts: [(CGFloat, CGFloat)] = []
        for k in 0..<14 {
            let a = CGFloat(k) / 14 * 2 * .pi
            let spike = k % 2 == 0 ? 26 + CGFloat(r.unit()) * 4 : 14 + CGFloat(r.unit()) * 5
            pts.append((30 + cos(a) * spike, 30 + sin(a) * spike * 0.85))
        }
        let body = path(pts)
        linear(ctx, body, [rgb(0.8, 0.35, 0.85), rgb(0.42, 0.1, 0.5), rgb(0.12, 0.02, 0.16)],
               CGPoint(x: 10, y: 54), CGPoint(x: 50, y: 6), locations: [0, 0.5, 1])
        stroke(ctx, body, ink, 1.4)
        // Inner plating left over from the machine it was
        let core = path([(20, 30), (25, 38), (35, 38), (40, 30), (35, 23), (25, 23)])
        linear(ctx, core, [rgb(0.35, 0.5, 0.25), rgb(0.1, 0.18, 0.08)], CGPoint(x: 0, y: 38), CGPoint(x: 0, y: 23))
        stroke(ctx, core, ink, 1)
        // Veins
        for _ in 0..<6 {
            let a = CGFloat(r.unit()) * 2 * .pi
            line(ctx, (30 + cos(a) * 9, 30 + sin(a) * 8), (30 + cos(a) * 22, 30 + sin(a) * 18), rgb(0.95, 0.4, 0.9, 0.6), 1.1)
        }
    }

    static func drawHuskGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0)], center: CGPoint(x: 30, y: 30), radius: 12,
               locations: [0, 0.5, 1])
        for x: CGFloat in [25, 35] { fill(ctx, circle(x, 31, 2), rgb(1, 1, 1, 1)) }
    }

    // MARK: Minelayer

    static func drawMinelayer(_ ctx: CGContext) {
        // Mine rack below
        fill(ctx, rect(14, 6, 52, 8, r: 2), rgb(0.12, 0.12, 0.14))
        for x in stride(from: CGFloat(20), through: 60, by: 10) {
            fill(ctx, circle(x, 8, 3.2), rgb(0.85, 0.3, 0.1))
            stroke(ctx, circle(x, 8, 3.2), ink, 0.7)
        }
        // Boxy hull
        let hull = path([(4, 24), (12, 40), (66, 40), (76, 28), (76, 16), (8, 14)])
        linear(ctx, hull, [rgb(0.85, 0.6, 0.25), rgb(0.5, 0.32, 0.12), rgb(0.2, 0.12, 0.05)],
               CGPoint(x: 10, y: 40), CGPoint(x: 70, y: 14), locations: [0, 0.5, 1])
        stroke(ctx, hull, ink, 1.4)
        hazard(ctx, rect(10, 18, 62, 5), from: 10, to: 72, y0: 18, y1: 23, width: 3, a: amber, b: hazardDark)
        // Cockpit slot and vents
        fill(ctx, rect(54, 29, 16, 5, r: 2), rgb(0.05, 0.04, 0.03))
        for x in stride(from: CGFloat(16), through: 40, by: 6) { fill(ctx, rect(x, 28, 3, 8, r: 1), rgb(0.15, 0.1, 0.05)) }
        // Thruster pods
        for x: CGFloat in [14, 62] {
            let pod = rect(x - 5, 40, 10, 6, r: 2)
            linear(ctx, pod, [steelLight, steelDark], CGPoint(x: 0, y: 46), CGPoint(x: 0, y: 40))
            stroke(ctx, pod, ink, 0.8)
        }
        rivets(ctx, [(10, 30), (48, 36), (72, 22)], r: 1.1)
    }

    static func drawMine(_ ctx: CGContext) {
        for k in 0..<8 {
            let a = CGFloat(k) * .pi / 4
            line(ctx, (10, 10), (10 + cos(a) * 9, 10 + sin(a) * 9), steelMid, 1.4)
        }
        radial(ctx, [rgb(1, 0.6, 0.3), rgb(0.6, 0.15, 0.05)], center: CGPoint(x: 9, y: 11), radius: 6, clip: circle(10, 10, 5))
        stroke(ctx, circle(10, 10, 5), ink, 1)
    }

    // MARK: Hive — a cluster of crystalline brood cells

    static func hexPrism(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ shade: CGFloat) {
        var pts: [(CGFloat, CGFloat)] = []
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3 + .pi / 6
            pts.append((cx + cos(a) * r, cy + sin(a) * r))
        }
        let hex = path(pts)
        linear(ctx, hex, [rgb(0.95 * shade, 0.4 * shade, 0.45 * shade), rgb(0.45 * shade, 0.08 * shade, 0.18 * shade)],
               CGPoint(x: cx - r, y: cy + r), CGPoint(x: cx + r, y: cy - r))
        stroke(ctx, hex, ink, 1.2)
        let inner = path(pts.map { (cx + ($0.0 - cx) * 0.55, cy + ($0.1 - cy) * 0.55) })
        fill(ctx, inner, rgb(0.15, 0.02, 0.06, 0.8))
        stroke(ctx, inner, rgb(1, 0.6, 0.7, 0.5), 0.8)
    }

    static func drawHive(_ ctx: CGContext) {
        let cells: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (35, 35, 13, 1.0), (35, 57, 10, 0.85), (35, 13, 10, 0.8), (16, 46, 10, 0.9), (54, 46, 10, 0.75),
            (16, 24, 10, 0.85), (54, 24, 10, 0.7)
        ]
        for c in cells.dropFirst() { hexPrism(ctx, c.0, c.1, c.2, c.3) }
        hexPrism(ctx, cells[0].0, cells[0].1, cells[0].2, cells[0].3)
    }

    static func drawHiveGlow(_ ctx: CGContext) {
        for (x, y) in [(35.0, 35.0), (35.0, 57.0), (35.0, 13.0), (16.0, 46.0), (54.0, 46.0), (16.0, 24.0), (54.0, 24.0)] {
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: 6)
        }
    }

    // MARK: Stinger

    static func drawStinger(_ ctx: CGContext) {
        let body = path([(29, 8), (18, 13), (6, 12), (2, 8), (6, 4), (18, 3)])
        linear(ctx, body, [rgb(1, 0.85, 0.2), rgb(0.55, 0.35, 0.05)], CGPoint(x: 0, y: 13), CGPoint(x: 0, y: 3))
        hazard(ctx, body, from: 4, to: 20, y0: 2, y1: 14, width: 3, a: rgb(1, 0.82, 0.2), b: hazardDark)
        stroke(ctx, body, ink, 1)
        fill(ctx, path([(10, 12), (4, 16), (14, 13)]), rgb(0.7, 0.85, 1, 0.7))
        fill(ctx, path([(10, 4), (4, 0), (14, 3)]), rgb(0.7, 0.85, 1, 0.7))
    }

    // MARK: Hunter — fast chevron interceptor

    static func drawHunter(_ ctx: CGContext) {
        let body = path([(78, 18), (52, 32), (8, 34), (22, 18), (8, 2), (52, 4)])
        linear(ctx, body, [rgb(0.4, 0.42, 0.48), rgb(0.15, 0.16, 0.2), rgb(0.05, 0.05, 0.07)],
               CGPoint(x: 20, y: 34), CGPoint(x: 60, y: 2), locations: [0, 0.5, 1])
        stroke(ctx, body, ink, 1.4)
        fill(ctx, path([(70, 18), (50, 22), (30, 21), (30, 15), (50, 14)]), rgb(0.06, 0.02, 0.02))
        hazard(ctx, path([(12, 32), (40, 33), (36, 29), (16, 28)]), from: 10, to: 42, y0: 27, y1: 34, width: 3, a: rgb(0.85, 0.15, 0.1),
               b: hazardDark)
        line(ctx, (52, 32), (78, 18), rgb(1, 1, 1, 0.4), 0.8)
        rivets(ctx, [(20, 24), (20, 12), (44, 26), (44, 10)], r: 1)
    }

    static func drawHunterGlow(_ ctx: CGContext) {
        fill(ctx, path([(68, 18), (50, 21), (32, 20), (32, 16), (50, 15)]), rgb(1, 1, 1, 1))
        radial(ctx, [rgb(1, 1, 1, 0.8), rgb(1, 1, 1, 0)], center: CGPoint(x: 10, y: 18), radius: 8)
    }

    // MARK: Colonist — a small figure in a work suit

    static func drawColonist(_ ctx: CGContext, frame: Int) {
        let suit = rgb(0.92, 0.94, 0.98), shade = rgb(0.5, 0.55, 0.62)
        // Legs
        let stride: CGFloat = frame == 0 ? 3 : (frame == 1 ? -3 : 0)
        line(ctx, (9, 13), (9 - stride, 1.5), shade, 3.4)
        line(ctx, (11, 13), (11 + stride, 1.5), suit, 3.4)
        // Torso with backpack
        fill(ctx, rect(3.5, 13, 5, 10, r: 1.5), rgb(0.95, 0.55, 0.15))
        let torso = rect(6, 12, 9, 12, r: 3)
        linear(ctx, torso, [suit, shade], CGPoint(x: 6, y: 24), CGPoint(x: 15, y: 12))
        stroke(ctx, torso, ink, 0.8)
        // Arms (raised when being carried)
        if frame == 2 {
            line(ctx, (8, 22), (5, 30), suit, 2.4)
            line(ctx, (13, 22), (16, 30), suit, 2.4)
        } else {
            line(ctx, (13, 21), (15, 15), suit, 2.4)
        }
        // Helmet with visor
        fill(ctx, circle(10.5, 27, 4.6), suit)
        stroke(ctx, circle(10.5, 27, 4.6), ink, 0.8)
        fill(ctx, path([(11, 29), (15, 28.5), (15, 25.5), (11, 25)]), rgb(0.95, 0.7, 0.2))
    }

    // MARK: Logo

    static func drawLogo(_ ctx: CGContext) {
        let font = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, 210, nil)
        let attr = NSAttributedString(string: "PLANETOID", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 18
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 9, y: 66)
        // Horizon arc behind the letters
        let arc = CGMutablePath()
        arc.addArc(center: CGPoint(x: 600, y: -900), radius: 1010, startAngle: .pi * 0.38, endAngle: .pi * 0.62, clockwise: false)
        stroke(ctx, arc, rgb(0.3, 1, 0.5, 0.35), 16)
        stroke(ctx, arc, rgb(0.6, 1, 0.75, 0.9), 3)

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(18)
        ctx.setStrokeColor(rgb(0.2, 0.9, 0.5, 0.3))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.setLineWidth(8)
        ctx.setStrokeColor(rgb(0.02, 0.06, 0.05, 1))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1), rgb(0.7, 1, 0.85), rgb(0.15, 0.75, 0.55), rgb(0.95, 0.85, 0.3), rgb(1, 1, 0.85)] as CFArray,
                           locations: [0, 0.38, 0.52, 0.66, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 220), end: CGPoint(x: 0, y: 66), options: [])
        ctx.setFillColor(rgb(0.02, 0.08, 0.06, 0.5))
        for k in 0..<5 { ctx.fill(CGRect(x: 0, y: 94 + CGFloat(k) * 9, width: 1200, height: 2.2)) }
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.6)
        ctx.setStrokeColor(rgb(1, 1, 1, 0.7))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}

/// Tiny deterministic generator for art.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
