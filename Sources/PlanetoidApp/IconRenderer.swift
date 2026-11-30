import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px app icon from the game's own art (`PlanetoidApp --icon <file.png>`).
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let S = CGFloat(size)
        let inset: CGFloat = 100
        let tile = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.5))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.05, 0.02, 0.05))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        // Dusk sky
        Art.linear(ctx, shape, [Art.rgb(0.03, 0.03, 0.12), Art.rgb(0.42, 0.18, 0.3), Art.rgb(0.95, 0.45, 0.2)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset + 220), locations: [0, 0.65, 1])
        var r = SplitMix(seed: 5)
        for _ in 0..<50 {
            let x = inset + CGFloat(r.unit()) * tile.width, y = 560 + CGFloat(r.unit()) * 360
            let rad = 1.5 + CGFloat(r.unit()) * 2.5
            ctx.setFillColor(Art.rgb(1, 1, 1, 0.4 + CGFloat(r.unit()) * 0.6))
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: rad, height: rad))
        }
        Art.radial(ctx, [Art.rgb(1, 0.95, 0.85), Art.rgb(0.8, 0.7, 0.6)], center: CGPoint(x: 700, y: 760), radius: 90,
                   clip: Art.circle(720, 750, 70))
        // Mountains with a glowing ridge line
        var pts: [(CGFloat, CGFloat)] = [(inset, inset)]
        let ridge: [(CGFloat, CGFloat)] = [(inset, 330), (220, 420), (330, 300), (430, 470), (560, 320), (660, 380), (760, 280),
                                           (860, 360), (S - inset, 300)]
        pts.append(contentsOf: ridge)
        pts.append((S - inset, inset))
        let land = Art.path(pts)
        Art.linear(ctx, land, [Art.rgb(0.42, 0.32, 0.22), Art.rgb(0.1, 0.07, 0.05)], CGPoint(x: 0, y: 470), CGPoint(x: 0, y: inset))
        let ridgeLine = Art.path(ridge, close: false)
        Art.stroke(ctx, ridgeLine, Art.rgb(0.3, 1, 0.5, 0.25), 30)
        Art.stroke(ctx, ridgeLine, Art.rgb(0.3, 1, 0.5, 0.7), 12)
        Art.stroke(ctx, ridgeLine, Art.rgb(0.85, 1, 0.85), 4)
        // A snatcher carrying a colonist, with the warden's laser lancing towards it
        Art.stroke(ctx, Art.path([(660, 470), (660, 380)], close: false), Art.rgb(0.4, 1, 0.3, 0.35), 30)
        ctx.saveGState()
        ctx.translateBy(x: 640, y: 340)
        ctx.scaleBy(x: 2.2, y: 2.2)
        Art.drawColonist(ctx, frame: 2)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.translateBy(x: 570, y: 450)
        ctx.scaleBy(x: 3.0, y: 3.0)
        Art.drawSnatcher(ctx)
        ctx.restoreGState()
        Art.stroke(ctx, Art.path([(420, 610), (880, 610)], close: false), Art.rgb(1, 0.4, 0.9, 0.35), 22)
        Art.stroke(ctx, Art.path([(470, 610), (880, 610)], close: false), Art.rgb(1, 1, 1), 6)
        Art.radial(ctx, [Art.rgb(0.7, 0.9, 1, 1), Art.rgb(0.6, 0.85, 1, 0)], center: CGPoint(x: 150, y: 600), radius: 90)
        ctx.saveGState()
        ctx.translateBy(x: 130, y: 540)
        ctx.scaleBy(x: 3.2, y: 3.2)
        Art.drawShip(ctx)
        ctx.restoreGState()
        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(1, 1, 1, 0.12), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
