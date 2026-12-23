import AppKit
import SwiftUI

extension MimiPreview {
    /// Native artwork against an illustrative desktop. Only shorten the two
    /// long stationary holds. No retiming of footsteps, breathing or turns.
    @MainActor static func renderStroll() {
        var route = MimiStroll(seed: 376, width: 220, left: false)
        var movement = MimiMovement()
        var sight = MimiSight()
        var frame = 0
        for index in 0..<1536 {
            let f = route.advance(at: Double(index) / 30)
            if 270..<384 ~= index || 810..<1332 ~= index {
                precondition(f.stage == .looking || f.stage == .napping)
                continue
            }
            autoreleasepool {
                let t = Double(frame) / 30
                let x = 113.0 + f.x * 1.70
                let eyes = CGPoint(x: 300 - x + 110 * sin(t * 0.91), y: -58 + 33 * cos(t * 1.64))
                if f.stage != .napping { sight.follow(eyes, radius: 54, at: Date(timeIntervalSinceReferenceDate: t)) }
                let pose = t < 1.7 ? MimiPose.peek : f.pose
                let blend = movement.sample(pose, at: t, age: f.elapsed)
                let cat = MimiDrawing(
                    pose: pose, time: t, elapsed: f.elapsed, gaze: sight.eyes,
                    headDirection: sight.head, slowBlink: sight.slowBlink, performance: blend,
                    shoulderDirection: sight.shoulders, gait: f.gait)
                let scene = Canvas { context, _ in
                    let b = MSketch(g: context)
                    landscape(b, time: t)
                    dock(b)
                    let floor = b.joint(x, 247, 0, MimiGait.scale * 1.7)
                    cat.drawDesktop(floor)
                    context.draw(
                        Text("咪咪散步").font(.system(size: 19, weight: .bold)).foregroundColor(.white),
                        at: CGPoint(x: 26, y: 30), anchor: .leading)
                    context.draw(
                        Text(AppIdentity.versionLabel).font(.system(size: 11.5, weight: .medium)).foregroundColor(.white.opacity(0.78)),
                        at: CGPoint(x: 27, y: 53), anchor: .leading)
                }.frame(width: 600, height: 324)
                let render = ImageRenderer(content: scene)
                render.scale = 2
                guard let image = render.cgImage,
                    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { fatalError("Missing stroll frame") }
                FileHandle.standardOutput.write(png)
            }
            frame += 1
        }
        precondition(frame == 900)
    }

    static func landscape(_ b: MSketch, time t: Double) {
        let sky = b.path(0, 0, [[600, 0], [600, 324], [0, 324]], close: true)
        b.blend(sky, 0, 181, [Color(ink: 0x253964), Color(ink: 0x657DA9), Color(ink: 0xEEAC9B), Color(ink: 0xFFDAA6)])
        let pale = Color(ink: 0xFFF4D6)
        for i in 0..<45 {
            let n = Double(i)
            let x = (110 + 137 * n).truncatingRemainder(dividingBy: 600)
            let y = (31 * n + 13).truncatingRemainder(dividingBy: 108)
            if x < 130 && y < 70 { continue }
            let glow = 0.53 + 0.31 * sin(2.2 * n + t * 0.88)
            if i % 10 == 0 { b.shine(x, y, 3, pale.opacity(glow)) } else { b.dot(x, y, 0.76, 0.76, pale.opacity(glow)) }
        }
        let moon = b.joint(444, 65)
        for d in [31.0, 39, 51] { moon.dot(0, 0, d, d, pale.opacity(0.045)) }
        moon.dot(0, 0, 23, 23, pale)
        moon.dot(-10, 5, 4.5, 4.5, Color(ink: 0xFADBAE, 0.6))
        moon.dot(-3, 12, 2.2, 2.2, Color(ink: 0xFADBAE, 0.6))
        for (x, y, r) in [(343.0, 82.0, 1.0), (462, 94, 0.6), (141, 108, 0.75)] {
            let w = b.joint(x + 2.5 * sin(0.16 * t + r), y, 0, r)
            w.shape(
                -46, 0, [[-16, -1, -3, -8, 7, -3], [31, -5, 30, 0, 53, 0], [22, 3, -12, 3, -46, 0]], pale.opacity(0.38))
        }
        b.shape(
            0, 156,
            [
                [86, 108, 96, 150, 159, 143], [225, 132, 241, 100, 290, 120], [349, 150, 357, 128, 396, 146],
                [414, 152, 444, 157, 479, 142], [525, 125, 580, 138, 600, 130], [600, 218], [0, 218],
            ], Color(ink: 0xA08091))
        b.shape(
            0, 118, [[65, 98, 71, 141, 155, 144], [258, 155, 294, 174, 389, 179], [404, 201], [0, 201]],
            Color(ink: 0x5D698D))
        b.shape(
            600, 111, [[532, 117, 543, 152, 482, 151], [448, 151, 424, 179, 328, 184], [600, 213]], Color(ink: 0x526083)
        )
        let lake = b.path(0, 173, [[600, 173], [600, 290], [0, 290]], close: true)
        b.blend(lake, 173, 240, [Color(ink: 0xE29D90), Color(ink: 0x827895), Color(ink: 0x395479)])
        for i in 0..<19 {
            let n = Double(i)
            let x = 444 + sin(1.8 * n + 0.8 * t) * (n + 3)
            b.dot(x, 174.5 + 2.7 * n, 5 + abs(13 * cos(n * 2.2 + t * 0.32)), 0.72, pale.opacity(0.6 - 0.023 * n))
        }
        b.shape(
            0, 141, [[58, 133, 103, 172, 220, 181], [289, 188, 338, 201, 356, 206], [0, 236]], Color(ink: 0x3A5177))
        b.shape(
            600, 140, [[521, 153, 554, 183, 466, 190], [418, 193, 378, 211, 302, 216], [600, 241]], Color(ink: 0x324869)
        )
        for i in 0..<32 {
            let n = Double(i)
            let side = i % 2 == 0 ? 1.0 : -1
            let offset = n * 5 + 7 * sin(n * 2)
            let tree = b.joint(
                side > 0 ? offset : 600 - offset, 215 + offset * 0.095, 0, 0.66 + sin(0.8 * n) * 0.16 - offset / 420)
            let dark = Color(ink: 0x213950)
            tree.shape(
                0, -98,
                [
                    [-14, -62], [-7, -64], [-23, -34], [-12, -38], [-31, 0], [31, 0], [12, -38], [23, -34], [7, -64],
                    [14, -62],
                ], dark)
        }
        let foreground = b.path(
            0, 183, [[111, 188, 188, 225, 311, 224], [396, 224, 552, 204, 600, 193], [600, 324], [0, 324]], close: true)
        b.blend(foreground, 181, 324, [Color(ink: 0x20384F), Color(ink: 0x243950), Color(ink: 0x101D33)])
        b.line(0, 249, [[600, 249]], .white.opacity(0.10), 0.8)
    }

    static func dock(_ b: MSketch) {
        let d = b.joint(300, 285)
        d.rect(-158, -24, 316, 48, 14, .white.opacity(0.18), .white.opacity(0.26), 0.8)
        let inks = [0x388EEB, 0x1EAF82, 0xEB7757, 0x5F69B9, 0xF7B042, 0x2288AE, 0xEB607C, 0x7F8FA2]
        for (i, hex) in inks.enumerated() {
            let icon = d.joint(-133 + 38 * Double(i), 0)
            let white = Color.white
            icon.rect(-15, -15, 30, 30, 7, Color(ink: hex), white.opacity(0.25), 0.7)
            switch i {
            case 0:
                icon.rect(-10, -6, 20, 14, 2, white)
                icon.rect(-9, -8, 9, 4, 1.5, white)
            case 1:
                icon.shape(-7, 7, [[-10, -2, -4, -9, 9, -10], [10, 3, 3, 10, -7, 7]], white)
                icon.line(-7, 7, [[3, -3]], Color(ink: hex), 1.2)
            case 2:
                icon.rect(-10, -7, 20, 14, 2, white)
                icon.line(-10, -6, [[0, 1], [10, -6]], Color(ink: hex), 1.4)
            case 3:
                icon.dot(0, 0, 10, 10, white)
                icon.line(0, -6, [[0, 1], [5, 4]], Color(ink: hex), 1.9)
            case 4:
                icon.rect(-9, -10, 18, 20, 2, white)
                for y in [-4.0, 0, 4] { icon.line(-5, y, [[5, y]], Color(ink: hex), 1.1) }
            case 5:
                icon.rect(-10, -6, 20, 12, 2, white)
                icon.shape(-6, 4, [[0, -3], [2, 1], [5, -2], [9, 4]], Color(ink: hex))
            case 6:
                icon.dot(-5, 5, 4, 3.4, white)
                icon.dot(5, 3, 4, 3.4, white)
                icon.line(-2, 5, [[-2, -6], [8, -8], [8, 3]], white, 2.4)
            default:
                icon.rect(-6, -5, 12, 13, 2, white)
                icon.line(-8, -8, [[8, -8]], white, 2)
                icon.line(-3, -10, [[3, -10]], white, 2)
            }
        }
    }
}
