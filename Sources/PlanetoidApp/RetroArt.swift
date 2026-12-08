import CoreGraphics

/// Authentic 1982 Acornsoft Planetoid / arcade Defender 8-bit pixel-art sprites.
enum RetroArt {
    private static let palette: [Character: (UInt8, UInt8, UInt8, UInt8)] = [
        ".": (0, 0, 0, 0),
        "K": (12, 12, 16, 255),
        "W": (255, 255, 255, 255),
        "R": (255, 40, 40, 255),
        "r": (180, 24, 24, 255),
        "G": (40, 255, 76, 255),
        "g": (20, 168, 44, 255),
        "Y": (255, 232, 44, 255),
        "y": (210, 138, 22, 255),
        "B": (42, 132, 255, 255),
        "b": (24, 72, 196, 255),
        "C": (44, 246, 255, 255),
        "c": (20, 164, 200, 255),
        "M": (255, 64, 242, 255),
        "O": (255, 146, 36, 255),
    ]

    private static func drawPixels(_ ctx: CGContext, rows: [String], canvasW: Int, canvasH: Int) {
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        let h = rows.count
        let w = rows.first?.count ?? 0
        guard w > 0, h > 0 else { return }
        let cw = CGFloat(canvasW) / CGFloat(w)
        let ch = CGFloat(canvasH) / CGFloat(h)
        for (ry, row) in rows.enumerated() {
            let y = CGFloat(h - 1 - ry) * ch
            for (rx, chCode) in row.enumerated() {
                guard let px = palette[chCode], px.3 > 0 else { continue }
                ctx.setFillColor(CGColor(
                    srgbRed: CGFloat(px.0) / 255.0,
                    green: CGFloat(px.1) / 255.0,
                    blue: CGFloat(px.2) / 255.0,
                    alpha: CGFloat(px.3) / 255.0
                ))
                ctx.fill(CGRect(x: CGFloat(rx) * cw, y: y, width: cw + 0.02, height: ch + 0.02))
            }
        }
    }

    static func register(_ add: Art.Add) {
        // Player Starfighter facing RIGHT (24x10 -> 144x60px)
        let ship = [
            "...WW...................",
            "...WWWR.................",
            "..WWWWWWW...............",
            "R.WWWWCCCCWWWW..........",
            "WWWWWWWWCCCCCCWWWWWW....",
            "WWWWWWWWWWWWWWWWWWWWWWWW",
            "R.WWWWWWWWWWWWWWWWWW....",
            "..WWWRR.................",
            "........................",
            "........................",
        ]
        add("retroShip", 144, 60, nil) { ctx in drawPixels(ctx, rows: ship, canvasW: 144, canvasH: 60) }

        // Snatcher / Lander (14x14 -> 84x84px)
        let snatcher = [
            ".....GGGG.....",
            "...GGGGGGGG...",
            "..GYYGGGGYYG..",
            "..GGGYGGYGGG..",
            ".GGGGGGGGGGGG.",
            ".GYYYYYYYYYYG.",
            "..GGG.GG.GGG..",
            "..GG..GG..GG..",
            ".GG..GGGG..GG.",
            ".G..GG..GG..G.",
            "G...G....G...G",
            "G............G",
            "..............",
            "..............",
        ]
        add("retroSnatcher", 84, 84, nil) { ctx in drawPixels(ctx, rows: snatcher, canvasW: 84, canvasH: 84) }

        // Husk / Mutant (14x14 -> 84x84px)
        let husk = [
            "..M...GG...M..",
            "...M.GGGG.M...",
            "..GGGGMMGGGG..",
            ".GGWRGGGGWRGG.",
            ".GGMMGGGGMMGG.",
            "MMMMMMMMMMMMMM",
            ".G.GGGGGGGG.G.",
            "G..GMGGGGMG..G",
            "...GG....GG...",
            "..MG......GM..",
            ".M..........M.",
            "..............",
            "..............",
            "..............",
        ]
        add("retroHusk", 84, 84, nil) { ctx in drawPixels(ctx, rows: husk, canvasW: 84, canvasH: 84) }

        // Minelayer / Bomber (16x10 -> 96x60px)
        let minelayer = [
            ".....CCCCCC.....",
            "...CCYYYYYYCC...",
            "..CYYMMMMMMYYC..",
            ".CYMMWWWWWWMMYC.",
            "CYMMWWWWWWWWMMYC",
            "CYMMWWWWWWWWMMYC",
            ".CYMMMMMMMMMYC..",
            "..CYYYYYYYYYYC..",
            "...CCCCCCCCCC...",
            "................",
        ]
        add("retroMinelayer", 96, 60, nil) { ctx in drawPixels(ctx, rows: minelayer, canvasW: 96, canvasH: 60) }

        // Mine (8x8 -> 48x48px)
        let mine = [
            "...RR...",
            ".R.YY.R.",
            "..YWWY..",
            "RYWWWWYR",
            "RYWWWWYR",
            "..YWWY..",
            ".R.YY.R.",
            "...RR...",
        ]
        add("retroMine", 48, 48, nil) { ctx in drawPixels(ctx, rows: mine, canvasW: 48, canvasH: 48) }

        // Hive / Pod (14x14 -> 84x84px)
        let hive = [
            "......MM......",
            "....MMYYMM....",
            "..MMYYYYYYMM..",
            ".MYMMMMMMMMYM.",
            ".MYMMRRRRMMYM.",
            "MMYMRWWWWMRYMM",
            "MMYMRWWWWMRYMM",
            ".MYMMRRRRMMYM.",
            ".MYMMMMMMMMYM.",
            "..MMYYYYYYMM..",
            "....MMYYMM....",
            "......MM......",
            "..............",
            "..............",
        ]
        add("retroHive", 84, 84, nil) { ctx in drawPixels(ctx, rows: hive, canvasW: 84, canvasH: 84) }

        // Stinger / Swarmer (10x6 -> 60x36px)
        let stinger = [
            "....RR....",
            "..RRYYRR..",
            "RRYYWWYYRR",
            "..RRYYRR..",
            "....RR....",
            "..........",
        ]
        add("retroStinger", 60, 36, nil) { ctx in drawPixels(ctx, rows: stinger, canvasW: 60, canvasH: 36) }

        // Hunter / Baiter (18x8 -> 108x48px)
        let hunter = [
            "......GGGGGG......",
            "...GGGGGYYGGGGG...",
            ".GGYYYYYYYYYYYYGG.",
            "RRYYWWWWWWWWWWYYRR",
            "RRRRGGGGGGGGGGGRRR",
            ".GGGYYYYYYYYYYGGG.",
            "...GGGGGGGGGGGG...",
            "..................",
        ]
        add("retroHunter", 108, 48, nil) { ctx in drawPixels(ctx, rows: hunter, canvasW: 108, canvasH: 48) }

        // Colonists (8x14 -> 40x70px)
        let col0 = [
            "...MM...",
            "..MMMM..",
            "..MYYM..",
            "...YY...",
            ".CCCCCC.",
            "C.CCCC.C",
            "C.CCCC.C",
            "..CCCC..",
            "..R..R..",
            ".RR..RR.",
            ".R....R.",
            "YY....YY",
            "........",
            "........",
        ]
        let col1 = [
            "...MM...",
            "..MMMM..",
            "..MYYM..",
            "...YY...",
            ".CCCCCC.",
            "..CCCC..",
            "..CCCC..",
            "..CCCC..",
            "..RRRR..",
            "..R..R..",
            "..R..R..",
            "..YY.YY.",
            "........",
            "........",
        ]
        let colArms = [
            "Y..MM..Y",
            "Y.MMMM.Y",
            ".YMYYMY.",
            "..CCCC..",
            "..CCCC..",
            "..CCCC..",
            "..CCCC..",
            "..RRRR..",
            "..R..R..",
            ".RR..RR.",
            ".YY..YY.",
            "........",
            "........",
            "........",
        ]
        add("retroColonist0", 40, 70, nil) { ctx in drawPixels(ctx, rows: col0, canvasW: 40, canvasH: 70) }
        add("retroColonist1", 40, 70, nil) { ctx in drawPixels(ctx, rows: col1, canvasW: 40, canvasH: 70) }
        add("retroColonistArms", 40, 70, nil) { ctx in drawPixels(ctx, rows: colArms, canvasW: 40, canvasH: 70) }
    }
}
