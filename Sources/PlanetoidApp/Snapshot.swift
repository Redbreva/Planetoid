import AppKit
import ImageIO
import Metal
import PlanetoidCore
import UniformTypeIdentifiers

/// Renders staged scenes to PNG files without opening a window (`PlanetoidApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        let points = CGSize(width: 1440, height: 900)
        let px = (w: 1920, h: 1200)
        scene.debugSetView(points, pixelHeight: CGFloat(px.h))
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4, space: cs,
                                      bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        scene.debugAdvanceTitle(2.5)
        shoot("00_title")
        scene.debugAdvanceTitle(9)
        shoot("01_title_legend")

        // Patrol: a carrier with a colonist, a hive and husks nearby, firing ahead
        scene.startGame()
        if let g = scene.currentGame {
            g.debugClearEnemies()
            let x = g.colonists[2].position.x
            g.debugPlaceShip(Vec2(x - 380, 330), facing: 1)
            g.debugSetSnatcherCarrying(colonist: 2, at: Vec2(x, 300))
            g.debugSpawn(.snatcher, at: Vec2(x + 200, 420))
            g.debugSpawn(.husk, at: Vec2(x + 320, 470))
            g.debugSpawn(.hive, at: Vec2(x + 120, 520))
            g.debugSpawn(.minelayer, at: Vec2(x - 120, 500))
            g.debugSpawn(.hunter, at: Vec2(x + 420, 260))
            scene.debugPump(input: InputState(move: Vec2(0.4, 0)), seconds: 0.5)
            scene.debugPump(input: InputState(move: Vec2(0.3, 0), fire: true), seconds: 0.12)
            shoot("02_patrol")
            scene.debugPump(input: InputState(move: Vec2(0.3, -0.2), fire: true), seconds: 0.6)
            shoot("03_combat")
            scene.debugPump(input: InputState(smartBomb: true), seconds: 0.25)
            shoot("04_smart_bomb")
        }
        scene.startGame()
        scene.debugPump(input: InputState(move: Vec2(-1, 0.2)), seconds: 1.2)
        shoot("05_reverse")
        scene.displayMode = .crt
        shoot("10_crt")
        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern
        scene.debugSetScreen(.paused)
        shoot("12_pause")
    }
}
