import SwiftUI

enum MimiLight: Int, CaseIterable {
    case daylight, sunset, moon

    static func at(_ date: Date) -> MimiLight {
        switch Calendar.current.component(.hour, from: date) {
        case 6..<17: return .daylight
        case 17..<19: return .sunset
        default: return .moon
        }
    }
}

struct MimiRoomArt: Equatable {
    var light: MimiLight
    var minutes: Int
    var box: Bool
    var bed: Bool
    var tree: Bool
    var meal: Bool
    var game: Bool
    var ticket: Bool
    var keepsake = false
    var night: Bool { light == .moon }
    var dusk: Bool { light == .sunset }
    let wood = Color(ink: 0xA5694C)
    let ink = Color(ink: 0x895438)
    let trim = Color(ink: 0xFFFBDB)
    let shade = Color(ink: 0x652D30, 0.16)

    func room(_ b: MSketch) {
        let wall =
            night
            ? [Color(ink: 0x41486A), Color(ink: 0x987169)]
            : (dusk ? [Color(ink: 0xF7A584), Color(ink: 0xFFD698)] : [Color(ink: 0xFFDFB5), Color(ink: 0xFFEDC9)])
        b.blend(Path(CGRect(x: 0, y: 0, width: 360, height: 240)), 0, 160, wall)
        for i in 0..<16 {
            b.line(12 + CGFloat(i) * 24, 0, [[12 + CGFloat(i) * 24, 157]], trim.opacity(night ? 0.025 : 0.18), 5)
        }
        b.rect(0, 144, 360, 15, 0, night ? Color(ink: 0x64444B) : Color(ink: 0xD9905F))
        b.rect(0, 144, 360, 4, 0, night ? Color(ink: 0xA26A5E) : Color(ink: 0xF7BF87))
        let floor =
            night ? [Color(ink: 0x805350), Color(ink: 0xBA8066)] : [Color(ink: 0xF0A76D), Color(ink: 0xFFE4A6)]
        b.blend(Path(CGRect(x: 0, y: 157, width: 360, height: 83)), 157, 240, floor)
        for i in -5...5 {
            let x = CGFloat(i) * 39
            b.line(180 + x, 158, [[180 + x * 1.8, 241]], wood.opacity(0.42), 1.2)
        }
        for y in [167.0, 187.0, 223.0] {
            b.line(0, y, [[360, y]], wood.opacity(0.34), 1.1)
            b.line(0, y + 1.2, [[360, y + 1.2]], trim.opacity(0.19), 0.8)
        }
        if !night {
            b.shape(42, 108, [[159, 108], [353, 240], [177, 240]], Color(ink: 0xFFF6B8, 0.46))
            b.shape(26, 117, [[42, 117], [160, 240], [137, 240]], trim.opacity(0.26))
            b.shape(170, 120, [[184, 120], [338, 210], [320, 210]], trim.opacity(0.29))
        }
        window(b.joint(20, 15))
        clock(b.joint(234, 39))
        lamp(b.joint(tree ? 277 : 304, 0))
        b.dot(177, 203, 120, 31, shade)
        b.dot(177, 200, 121, 31, Color(ink: 0xCF7556), Color(ink: 0x9D5038), 1.4)
        b.dot(177, 197, 121, 30, Color(ink: 0xF7956B), Color(ink: 0xAE6545))
        b.dot(177, 197, 113, 26, nil, Color(ink: 0xFFF0BA), 2.3)
        b.dot(177, 197, 104, 22, Color(ink: 0xFFC690))
        for i in -5...5 {
            b.line(
                177 + CGFloat(i) * 12, 222 - abs(CGFloat(i)) * 0.5,
                [[177 + CGFloat(i) * 12.5, 226 - abs(CGFloat(i)) * 0.5]], trim.opacity(0.65), 1.7)
        }
        if tree { tower(b.joint(311, 172, 0, 0.89, yScale: 0.79)) } else { shelves(b.joint(319, 167)) }
        plant(b.joint(13, 164, -3, 0.94))
        if bed { cushion(b.joint(260, 182, 0, 0.8)) }
    }

    private func window(_ b: MSketch) {
        b.rect(-6, -5, 179, 122, 15, shade)
        b.rect(-5, -5, 175, 118, 13, wood, ink, 2)
        b.rect(-5, -5, 175, 113, 12, Color(ink: 0xFFE9BD), ink, 1.6)
        let frame = Path(roundedRect: CGRect(x: 2, y: 2, width: 161, height: 101), cornerRadius: 8)
        var w = b
        w.g.clip(to: frame)
        let sky: [Color]
        if night {
            sky = [Color(ink: 0x26335D), Color(ink: 0x736DA0), Color(ink: 0xEA9091)]
        } else if dusk {
            sky = [Color(ink: 0xBF8EB3), Color(ink: 0xFFA680), Color(ink: 0xFFDD8A)]
        } else {
            sky = [Color(ink: 0x7ED1E5), Color(ink: 0xB9EAE8), Color(ink: 0xFFF4BA)]
        }
        w.blend(frame, 0, 110, sky)
        let sunY: CGFloat = dusk ? 62 : 28
        w.dot(52, sunY, 23, 23, trim.opacity(0.22))
        w.dot(52, sunY, 15, 15, Color(ink: 0xFFDF74))
        w.dot(52, sunY, 12.9, 12.9, Color(ink: 0xFFF0A2))
        if night {
            w.dot(58, sunY - 5, 13.5, 13.5, Color(ink: 0x41477B))
            for p in [(28.0, 8.0), (26, 40), (78, 35), (107, 17), (132, 47), (62, 54), (147, 13)] {
                w.shine(p.0, p.1, 2.7, trim)
            }
        } else {
            for (x, y, k) in [(18.0, 38.0, 0.85), (123, 26, 1.12), (75, 58, 0.6)] {
                let cloud = w.joint(x, y, 0, k, alpha: 0.88)
                cloud.shape(
                    -28, 2,
                    [
                        [-28, -5, -20, -6, -15, -5], [-11, -16, 5, -17, 10, -8], [22, -12, 24, -3, 30, 1],
                        [35, 8, -32, 8, -28, 2],
                    ], Color(ink: 0xFFF9ED))
                cloud.line(-20, 11, [[7, 11]], trim, 1.6)
            }
        }
        w.shape(
            0, 68, [[33, 43, 55, 70, 70, 64], [105, 45, 154, 64, 165, 53], [165, 110], [0, 110]],
            Color(ink: night ? 0x5D648F : 0x8BC7BC))
        for i in 0..<9 {
            let x = CGFloat(i) * 19
            let y: CGFloat = CGFloat(67 + (i * 13) % 17)
            w.rect(
                x, y, 19, 46, 1, night ? Color(ink: 0x45476D) : Color(ink: i.isMultiple(of: 2) ? 0xFFE6BF : 0xFFF6DD))
            w.shape(x - 2, y + 1, [[x + 9, y - 10], [x + 20, y + 1]], Color(ink: night ? 0x343955 : 0xDF7659))
            for j in 0..<2 {
                w.rect(x + 3 + CGFloat(j) * 8, y + 5, 4.5, 7, 1.2, Color(ink: night ? 0xFFDE88 : 0x75B6CA))
            }
        }
        for i in 0..<12 {
            let y = CGFloat(94 + (i * 7) % 11)
            w.dot(CGFloat(i) * 15, y, 14, 12, Color(ink: night ? 0x304256 : (i % 2 == 0 ? 0x7AAE76 : 0x90BE7D)))
        }
        b.paint(frame, nil, wood, 1.5)
        b.rect(84, 2, 6, 101, 1, Color(ink: 0xFFF1CC), wood, 1.3)
        b.rect(3, 47, 159, 5, 1, Color(ink: 0xFFF1CC), wood, 1.1)
        b.rect(-11, 103, 188, 10, 4, Color(ink: 0xBA7853), ink, 1.6)
        b.rect(-12, 100, 189, 8, 4, Color(ink: 0xFFE2AA), wood, 1.4)
        let fabric = Color(ink: night ? 0x46787B : 0x5CBAA9)
        for s in [-1.0, 1.0] {
            let l = b.joint(s < 0 ? 166 : 0, 0, 0, s, yScale: 1)
            l.shape(
                -12, -15,
                [[37, -15], [36, 13, 24, 39, 7, 64], [12, 78, 14, 93, 11, 105], [2, 110, -3, 104, -16, 108]],
                fabric, Color(ink: 0x356C6D), 1.7)
            l.line(24, -4, [[23, 21, 10, 44, 0, 58]], trim.opacity(0.52), 3)
            l.line(10, -10, [[11, 9, 5, 27, -9, 51]], Color(ink: 0x285E6C, 0.3), 4)
            l.line(-4, 71, [[0, 84, 1, 99]], trim.opacity(0.33), 3)
            l.rect(-14, 59, 24, 7, 3, Color(ink: 0xFFD88E), wood, 1.2)
        }
        // Tiny herb pot on the sill.
        let pot = b.joint(121, 101)
        for side in [-1.0, 1.0] {
            let q = pot.joint(0, -12, 0, side, yScale: 1)
            q.shape(
                0, 0, [[0, -8, 4, -14, 12, -12], [12, -4, 6, 0, 0, 0]], Color(ink: 0x72A874), Color(ink: 0x427763))
        }
        pot.rect(-8, -13, 16, 13, 4, Color(ink: 0xFF945F), ink)
        pot.rect(-10, -14, 20, 5, 1, trim, ink)
    }

    private func clock(_ b: MSketch) {
        b.dot(1, 3, 22, 22, shade)
        b.dot(0, 0, 21, 21, Color(ink: 0xCA8254), ink, 1.6)
        b.dot(0, 0, 17.5, 17.5, trim, wood, 1)
        for i in 0..<12 {
            let tick = b.joint(0, 0, Double(i) * 30)
            tick.line(0, -15, [[0, i % 3 == 0 ? -12.0 : -14.0]], wood, 1.3)
        }
        b.joint(0, 0, Double(minutes % 720) * 0.5).line(0, 0, [[0, -9]], ink, 2.5)
        b.joint(0, 0, Double(minutes % 60) * 6).line(0, 2, [[0, -12]], ink, 1.7)
        b.dot(0, 0, 2.2, 2.2, Color(ink: 0xEB7B54))
    }
    private func lamp(_ b: MSketch) {
        if night || dusk {
            b.g.fill(
                Path(ellipseIn: CGRect(x: -84, y: -39, width: 168, height: 168)),
                with: .radialGradient(
                    Gradient(colors: [Color(ink: 0xFFDA6A, 0.72), .clear]), center: CGPoint(x: 0, y: 45),
                    startRadius: 0,
                    endRadius: 84))
        }
        b.line(0, 0, [[0, 31]], ink, 2.6)
        b.rect(-6, 22, 12, 13, 4, wood, ink)
        b.dot(0, 45, 8, 9, Color(ink: 0xFFF7BC), wood)
        b.shape(-24, 44, [[-16, 22, 16, 22, 24, 44]], Color(ink: 0xFCBA53), ink, 1.7)
        b.rect(-25, 41, 50, 5, 2.5, Color(ink: 0xFFE899), ink, 1.2)
        b.line(-13, 36, [[-10, 32, -6, 32]], trim, 2)
    }

    private func plant(_ b: MSketch) {
        b.dot(0, 0, 23, 5, shade)
        for i in 0..<5 {
            let stem = b.joint(0, -22, Double(i - 2) * 25, CGFloat(i % 2 == 0 ? 0.86 : 1))
            stem.line(0, 0, [[-5, -18, 4, -29]], Color(ink: 0x436C56), 2.2)
            stem.shape(
                -1, -13, [[-22, -30, 2, -48, 6, -48], [18, -39, 13, -22, -1, -13]],
                Color(ink: i % 2 == 0 ? 0x76B670 : 0x529C71), Color(ink: 0x3C755E), 1.7)
            stem.line(0, -14, [[2, -28, 5, -38]], Color(ink: 0x396C52), 1.2)
        }
        b.shape(-16, -27, [[17, -27], [12, -2], [7, 2, -8, 2, -13, -2]], Color(ink: 0xF39F6B), ink, 1.8)
        b.rect(-19, -31, 38, 8, 3, Color(ink: 0xFFD898), ink, 1.6)
        b.line(-14, -17, [[-8, -11, -4, -17], [0, -11, 6, -17], [11, -11, 15, -17]], trim, 2)
    }
    private func shelves(_ b: MSketch) {
        b.dot(0, 0, 42, 6, shade)
        b.rect(-34, -55, 68, 55, 6, Color(ink: 0xE2955B), ink, 1.5)
        b.rect(-28, -47, 56, 39, 2, Color(ink: 0x99553F), ink, 1.5)
        for i in 0..<5 {
            let book = b.joint(CGFloat(i) * 10 - 23, -9, i == 3 ? 12 : 0)
            let h = CGFloat(23 + i * 7 % 12)
            book.rect(-4, -h, 8, h, 1, Color(ink: [0x5CC8AE, 0xFFB461, 0xF4D194, 0xDB7860, 0x8BB5CE][i]), ink, 1)
            book.line(-3, -h + 7, [[3, -h + 7]], trim, 1.5)
        }
        b.rect(-38, -58, 76, 8, 3, Color(ink: 0xFFCC8F), ink, 1.5)
        let frame = b.joint(6, -74, 6)
        frame.rect(-19, -16, 38, 32, 3, Color(ink: 0xE09356), ink, 1.7)
        frame.rect(-15, -12, 30, 23, 1, trim)
        frame.dot(0, 3, 6.5, 5, wood)
        for i in -1...1 { frame.dot(CGFloat(i) * 6, i == 0 ? -6 : -4, 2.4, 3.1, wood) }
    }
    private func tower(_ b: MSketch) {
        b.dot(1, 0, 43, 6, shade)
        b.rect(-33, -10, 72, 11, 4, Color(ink: 0xF3B57B), ink)
        b.rect(-8, -90, 19, 81, 4, Color(ink: 0xFCD08A), ink)
        for i in 0..<13 { b.line(-7, CGFloat(-16 - i * 6), [[10, CGFloat(-13 - i * 6)]], wood, 1) }
        b.rect(-38, -46, 45, 9, 4, Color(ink: 0xFFC787), ink)
        b.rect(-24, -92, 61, 11, 5, Color(ink: 0xFFD38C), ink)
        b.rect(-27, -100, 67, 13, 6, Color(ink: 0x7CB7AB), Color(ink: 0x41675E), 2)
        b.line(29, -80, [[29, -56]], ink, 1.6)
        b.dot(29, -49, 8, 8, Color(ink: 0xF36B65), ink)
        b.dot(26, -52, 2, 2, trim)
    }
    func cushion(_ b: MSketch) {
        b.dot(0, 1, 60, 12, shade)
        b.dot(0, -13, 61, 20, Color(ink: 0x78BFB5), Color(ink: 0x386F6A), 2)
        b.dot(0, -17, 52, 11, Color(ink: 0x417C7D), Color(ink: 0x366965), 1.3)
        b.dot(0, -13, 45, 7, Color(ink: 0xFFE5BF))
        b.shape(
            -58, -15, [[-42, 0, 42, 0, 58, -15], [60, -6, 58, 7, 0, 7], [-39, 8, -61, -1, -58, -15]],
            Color(ink: 0x80C7BB),
            Color(ink: 0x386F6A), 1.8)
        for x in stride(from: -38.0, through: 38.0, by: 10) { b.line(x, -1, [[x + 4, -1]], trim, 1.6) }
    }
    func carton(_ b: MSketch, front: Bool) {
        if !front {
            b.dot(0, 0, 65, 8, shade)
            b.rect(-57, -56, 114, 53, 3, Color(ink: 0xAF693E), ink, 2)
            b.shape(-56, -53, [[-69, -75], [42, -75], [56, -53]], Color(ink: 0xEEAE62), ink, 2)
            return
        }
        b.rect(-57, -43, 114, 45, 4, Color(ink: 0xF4B867), ink, 2)
        b.rect(-10, -42, 20, 44, 1, Color(ink: 0xFFDB9F))
        b.shape(-58, -45, [[58, -45], [70, -28], [-67, -28]], Color(ink: 0xFFD48A), ink, 2)
        b.rect(20, -22, 25, 17, 2, trim, wood)
        b.heart(32, -14, 0.7, Color(ink: 0xE47D65))
    }
    func floorToys(_ b: MSketch, stance: MimiBlend, motion: MimiPlayFrame, time: Double) {
        let bowl = b.joint(42, 211)
        bowl.dot(0, 4, 29, 5, shade)
        bowl.shape(
            -25, -2, [[-23, -15], [-17, -19, 17, -19, 23, -15], [25, -2], [27, 7, -27, 7, -25, -2]],
            Color(ink: 0x63C2BC),
            Color(ink: 0x396E68), 1.9)
        bowl.dot(0, -16, 23, 5, trim, Color(ink: 0x396E68), 1.7)
        bowl.dot(0, -16, 19, 3, Color(ink: 0xA97955))
        bowl.heart(0, -5, 0.5, trim)
        if meal && motion.fish == nil {
            MimiDrawing.fish(bowl.joint(0, -20, -10, 1.09))
            bowl.shine(15, -33, 5, trim)
            bowl.shine(-6, -38, 3.5, trim)
        }
        let home = MimiInteraction.ballHome(game: game)
        if let point = motion.ball ?? stance.toy(game: game) {
            let rotation = motion.ball != nil ? motion.angle : (point.x - home.x) * 180 / (14 * Double.pi)
            let height = (211 - point.y) / 193
            let side: CGFloat = point.x < 60 ? 1 : -1
            let trail = b.joint(point.x, point.y, 0, side, yScale: 1)
            trail.line(3, 9, [[16, 12, 10, 19, 25, 10], [36, 4, 40, 16, 34, 13]], Color(ink: 0xB94A5B), 1.7)
            b.dot(point.x, 223, 18 - 9 * height, 4 - 1.7 * height, shade.opacity(1 - 0.62 * height))
            MimiDrawing.ball(b.joint(point.x, point.y, rotation))
        } else {
            let ball = b.joint(home.x, home.y)
            ball.line(-26, 10, [[-30, 16, -41, 13, -36, 10], [-20, 2, -24, 21, 4, 10]], Color(ink: 0xB94A5B), 1.6)
            ball.dot(0, 12, 18, 4, shade)
            MimiDrawing.ball(ball)
        }
        if game { pondBowl(b.joint(330, 203), time: time) }
        if let point = motion.fish {
            let fish = b.joint(point.x, point.y, motion.nearMouth ? 6 : -9, motion.nearMouth ? 1.18 : 1)
            if motion.nearMouth {
                fish.dot(0, 0, 20, 13, Color(ink: 0xFFF4AE, 0.55))
                fish.shine(-23, -4, 5.4, trim)
                fish.shine(16, -13, 4.3, trim)
            }
            MimiDrawing.fish(fish)
        }
    }

    func action(_ b: MSketch, cat: MimiDrawing, touchIndex: Int = 0) {
        let t = cat.reduced ? 0.35 : cat.time
        let play = cat.pose
        let a = cat.stance
        let treeHeight = tree ? a[.climb] : 0.0
        let boxDepth = box ? a[.box] : 0.0
        let sleeping = bed ? a[.sleeping] : 0.0
        let napping = sleeping > 0.5
        // Ease into the furniture instead of teleporting the painted figure.
        let slide = mimiEase(boxDepth / 0.86)
        let boxMove = b.joint(62 + 109 * slide, 178 + 24 * slide, -3 + 3 * slide, 0.61 + 0.39 * slide)
        if box { carton(boxMove, front: false) }
        // Align the resting silhouette with the center of the cushion.
        // The toe line settles 10 pt below its rim. A shallow arc clears it.
        let moveX = 141 * treeHeight + 90 * sleeping
        let moveY = -113 * treeHeight - 21 * sin(treeHeight * .pi) - 32 * sleeping - 10 * sin(sleeping * .pi)
        let motion = cat.play
        let scale = (1 - 0.60 * treeHeight - 0.32 * sleeping) * (1 - 0.074 * motion.lift)
        let x = 171 + moveX + motion.offset.x
        let y = 205 + moveY
        let m = b.joint(x, y + motion.offset.y, motion.tilt, scale)
        let depth = motion.lift
        let low = a[.flop] + a[.stretch] + a[.sleeping]
        let weight = (1 - depth) * (1 - sin(treeHeight * .pi))
        b.dot(
            x, y, scale * (67 + depth * 12 + 13 * low), scale * (9 + depth * 6),
            Color(ink: 0x70322A, 0.055 + 0.085 * weight))
        b.dot(x, y - 1, scale * (49 - depth * 13 + 13 * low), scale * 6, Color(ink: 0x5E2317, 0.14 * weight))
        if motion.bat > 0.02, let ball = motion.ball {
            let k = motion.bat
            b.shine(ball.x - 16, ball.y + 8, 7 * k, trim)
            b.shine(ball.x + 11, ball.y + 16, 4 * k, trim)
        }
        let hop = cat.reduced ? 0 : sin(.pi * boxDepth)
        cat.draw(m.joint(0, -12 * boxDepth - 20 * hop, -6 * hop, 1 - 0.09 * boxDepth), inRoom: true)
        if box { carton(boxMove, front: true) }
        floorToys(b, stance: a, motion: motion, time: t)
        if night { b.rect(0, 0, 360, 240, 0, Color(ink: 0x452E58, 0.08)) }
        if dusk { b.rect(0, 0, 360, 240, 0, Color(ink: 0xFF733C, 0.07)) }
        for i in 0..<7 {
            let u = (t * 0.077 + Double(i) * 0.394).truncatingRemainder(dividingBy: 1)
            let x = 64 + Double(i) * 32 + 7 * sin(u * 8)
            let y = 152 - 132 * u
            b.dot(x, y, 1.1, 1.1, trim.opacity(abs(sin(u * Double.pi)) * 0.84))
        }
        if touchIndex > 0 {
            let low = play == .sleeping || play == .flop
            let anchorX = max(104, min(256, napping ? 248 : x))
            let anchor = b.joint(anchorX, low ? (napping ? 204 : 228) : max(180, 205 + motion.offset.y))
            anchor.petMark(ordinal: touchIndex, age: cat.elapsed, reduced: cat.reduced)
        }
    }
}
