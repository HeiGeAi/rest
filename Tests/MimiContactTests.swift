import AppKit
import SwiftUI

/// Observe only the rendered cat. The origin is fixed to the floor in every frame.
@main struct MimiContactTests {
    static func fail(_ why: String) -> Never {
        print("Mimi rendering test failed:", why)
        exit(1)
    }

    struct Sample {
        let left, right: CGPoint
        let nose: CGFloat
    }

    @MainActor static func sample(_ time: Double, _ look: CGFloat, checkEyes: Bool) -> Sample {
        let target = CGPoint(x: look, y: 0)
        let cat = MimiDrawing(pose: .curious, time: time, elapsed: 1.2, gaze: target, headDirection: target)
        let scene = Canvas { context, _ in
            cat.draw(MSketch(g: context).joint(140, 204))
        }.frame(width: 280, height: 220)
        let render = ImageRenderer(content: scene)
        render.scale = 2
        guard let image = render.cgImage else { fail("No rendered cat") }
        let pixels = NSBitmapImageRep(cgImage: image)
        // Pixel coordinates relative to the floor, two samples per point.
        func color(_ x: Int, _ y: Int) -> NSColor? {
            pixels.colorAt(x: 280 + x, y: 408 + y)?.usingColorSpace(.sRGB)
        }
        func cream(_ x: Int, _ y: Int) -> Bool {
            guard let c = color(x, y), c.alphaComponent > 0.9 else { return false }
            return c.redComponent > 0.93 && c.greenComponent > 0.85 && c.blueComponent > 0.72
        }
        // Trace the uninterrupted cream band just above the toe seams; the
        // brown outline separates each front foot from the rear foot and belly.
        func paw(_ side: Int) -> CGPoint {
            let seed = side * 30
            var centers = [CGFloat]()
            for y in -23 ... -14 where cream(seed, y) {
                var l = seed
                var r = seed
                while l > -80 && cream(l - 1, y) { l -= 1 }
                while r < 80 && cream(r + 1, y) { r += 1 }
                if (26...54).contains(r - l) { centers.append(CGFloat(l + r + 1) / 4) }
            }
            guard centers.count >= 4 else { fail("Missing forepaw on side \(side), gaze \(look), t \(time)") }
            let mid = centers.sorted()[centers.count / 2]
            let x = Int(2 * mid)
            for y in stride(from: 8, through: -14, by: -1) {
                if (x - 10...x + 10).contains(where: { cream($0, y) }) {
                    return CGPoint(x: mid, y: CGFloat(y + 1) / 2)
                }
            }
            fail("No ground contact on side \(side)")
        }

        var nose = [Int]()
        var pupils = [Int]()
        for y in stride(from: -226, through: -126, by: 2) {
            for x in stride(from: -136, through: 136, by: 2) {
                guard let c = color(x, y), c.alphaComponent > 0.9 else { continue }
                let r = c.redComponent
                let g = c.greenComponent
                let b = c.blueComponent
                if checkEyes && r < 0.31 && g < 0.20 && b < 0.20 { pupils.append(x) }
                if abs(x) < 66 && r > 0.88 && r < 0.97 && g > 0.40 && g < 0.59 && b > 0.35 && b < 0.54 {
                    nose.append(x)
                }
            }
        }
        guard nose.count >= 7 else { fail("No visible nose") }
        let center = CGFloat(nose.reduce(0, +)) / (2 * CGFloat(nose.count))
        if checkEyes {
            for side in [-1.0, 1.0] {
                let eye = pupils.filter { (14...35).contains((CGFloat($0) / 2 - center) * side) }
                guard eye.count > 30 else { fail("Missing pupil next to the nose for gaze \(look)") }
            }
        }
        return Sample(left: paw(-1), right: paw(1), nose: center)
    }

    /// Draw a margin outside the nominal 360 by 240 play area so a clipped
    /// ear or a tail tip cannot disappear without failing the check.
    @MainActor static func margins() {
        var escaped = 0
        var occluded = 0
        for i in 0..<48 {
            var hand = MimiInteraction()
            let item = i < 36
            let pose: MimiPose = item ? .watching : (i < 42 ? .flop : .stretch)
            let x = i % 2 == 0 ? 1.0 : -1.0
            let direction = CGPoint(x: x * 0.6, y: i % 3 == 0 ? -0.71 : 0)
            if item {
                hand.move(.cat, from: CGPoint(x: 171, y: 109), to: CGPoint(x: 171 + x * 151, y: 12), at: .distantPast)
            }
            let play = hand.frame(at: Date.distantPast.addingTimeInterval(i % 4 == 0 ? 0.02 : 0.4), game: true)
            let cat = MimiDrawing(
                pose: pose, time: Double(i) * 0.35, elapsed: 1.4, gaze: direction, headDirection: direction, play: play)
            let art = MimiRoomArt(
                light: .daylight, minutes: 600, box: false, bed: false, tree: false, meal: false, game: true,
                ticket: false)
            let scene = Canvas { context, _ in
                art.action(MSketch(g: context).joint(52, 52), cat: cat)
            }.frame(width: 464, height: 344)
            let render = ImageRenderer(content: scene)
            render.scale = 1
            guard let image = render.cgImage else { fail("Missing margin frame") }
            let bitmap = NSBitmapImageRep(cgImage: image)
            func hasInk(_ x: Int, _ y: Int) -> Bool {
                (bitmap.colorAt(x: x + 52, y: y + 52)?.alphaComponent ?? 0) > 0.50
            }
            if (0..<194).contains(where: { hasInk(-1, $0) || hasInk(360, $0) })
                || (0..<360).contains(where: { hasInk($0, -1) })
            {
                escaped += 1
            }
            if !item {
                let rig = MimiBody(blend: cat.stance, time: cat.time, play: play, gaze: direction, shoulders: direction)
                let radians = rig.tilt * .pi / 180
                // A visible sclera is close to the paw color. Compare the
                // same eye against a separately rendered unobstructed face.
                let solo = Canvas { context, _ in
                    cat.face(
                        MSketch(g: context).joint(52 + 171 + rig.head.x, 52 + 205 + rig.head.y, rig.tilt, 0.93),
                        body: rig)
                }.frame(width: 464, height: 344)
                let reference = ImageRenderer(content: solo)
                reference.scale = 1
                guard let head = reference.cgImage else { fail("Missing face reference") }
                let clear = NSBitmapImageRep(cgImage: head)
                for side in [-1.0, 1] {
                    let eyeX = 24 * side + direction.x * 5.2
                    let eyeY = 6 + direction.y * 3.4
                    let cx = 171 + rig.head.x + 0.93 * (cos(radians) * eyeX - sin(radians) * eyeY)
                    let cy = 205 + rig.head.y + 0.93 * (sin(radians) * eyeX + cos(radians) * eyeY)
                    var changed = 0
                    for dx in -8...8 {
                        for dy in -7...6 {
                            let px = 52 + Int(cx) + dx
                            let py = 52 + Int(cy) + dy
                            guard let c = bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB),
                                let bare = clear.colorAt(x: px, y: py)?.usingColorSpace(.sRGB)
                            else { fail("Missing eye pixel") }
                            if abs(c.redComponent - bare.redComponent) + abs(c.greenComponent - bare.greenComponent)
                                + abs(c.blueComponent - bare.blueComponent) > 0.15
                            {
                                changed += 1
                            }
                        }
                    }
                    if changed > 8 { occluded += 1 }
                }
            }
        }
        print("Cropped carries", escaped, "eyes differing from isolated face", occluded)
        if escaped + occluded > 0 { fail("Keep ears, tail and face in view") }
    }

    // A tap uses the single yarn ball from the floor. During interrupted
    // play it stays solid, without an extra copy appearing at its origin.
    @MainActor static func yarnContinuity() {
        var movement = MimiMovement()
        let art = MimiRoomArt(
            light: .daylight, minutes: 620, box: false, bed: false, tree: false, meal: false, game: true, ticket: false)
        var last: CGPoint?
        var jump = 0.0
        var minCount = 10000
        var maxCount = 0
        let swatch = ImageRenderer(content: Color(ink: 0xFA8790).frame(width: 4, height: 4))
        guard let patch = swatch.cgImage,
            let pink = NSBitmapImageRep(cgImage: patch).colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB)
        else {
            fail("Missing yarn reference")
        }
        for i in 0...42 {
            let now = Double(i) / 30
            let pose: MimiPose = (2...27).contains(i) ? .yarn : .curious
            let blend = movement.sample(pose, at: now)
            let cat = MimiDrawing(pose: pose, time: now, elapsed: max(0, now - 2 / 30), performance: blend)
            let scene = Canvas { c, _ in
                let room = MSketch(g: c)
                art.room(room)
                art.action(room, cat: cat)
            }.frame(width: 360, height: 240)
            let render = ImageRenderer(content: scene)
            render.scale = 1
            guard let image = render.cgImage else { fail("Missing play frame") }
            let pixels = NSBitmapImageRep(cgImage: image)
            var sum = CGPoint.zero
            var count = 0
            for y in stride(from: 89, through: 229, by: 2) {
                for x in stride(from: 60, through: 303, by: 2) {
                    guard let c = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    let r = c.redComponent
                    let g = c.greenComponent
                    let b = c.blueComponent
                    if abs(r - pink.redComponent) + abs(g - pink.greenComponent) + abs(b - pink.blueComponent) < 0.095 {
                        sum.x += Double(x)
                        sum.y += Double(y)
                        count += 1
                    }
                }
            }
            minCount = min(minCount, count)
            maxCount = max(maxCount, count)
            if count > 0 {
                let p = CGPoint(x: sum.x / Double(count), y: sum.y / Double(count))
                if let last { jump = max(jump, hypot(p.x - last.x, p.y - last.y)) }
                last = p
            }
        }
        print("Yarn visible samples", minCount, "through", maxCount, "maximum 30 fps step", jump)
        if minCount < 48 || maxCount > 150 || jump > 39 {
            fail("A single solid ball should travel smoothly and return home")
        }
    }

    @MainActor static func nap() {
        let art = MimiRoomArt(
            light: .daylight, minutes: 620, box: false, bed: true, tree: true, meal: false, game: false, ticket: false)
        let cat = MimiDrawing(pose: .sleeping, time: 5.0, elapsed: 2.0)
        let scene = Canvas { c, _ in
            art.action(MSketch(g: c), cat: cat)
        }.frame(width: 360, height: 240)
        let render = ImageRenderer(content: scene)
        render.scale = 1
        guard let image = render.cgImage else { fail("Missing nap frame") }
        let pixels = NSBitmapImageRep(cgImage: image)
        var left = 360
        var right = 0
        var low = 0
        for y in 76...181 {
            for x in stride(from: 142, through: 330, by: 2) {
                guard let c = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.90 else {
                    continue
                }
                left = min(left, x)
                right = max(right, x)
                low = max(low, y)
            }
        }
        print("Sleeping silhouette x-span and base", left, right, low)
        if abs((left + right) / 2 - 260) > 10 || left < 190 || right > 321 || !(170...177).contains(low) {
            fail("Curled cat should rest on the cushion, including both paws")
        }
    }

    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let turns = [-1.0, -0.5, 0, 0.5, 1].map { sample(1.0, $0, checkEyes: true) }
        let breaths = (0...12).map { sample(Double($0) / 4, 0, checkEyes: false) }
        let travel = turns[4].nose - turns[0].nose
        print(String(format: "Seated head travel %.2f pt, both pupils visible at all five gaze angles", travel))
        guard travel >= 16 else { fail("Stationary head would hide sliding") }
        var worst = 0.0
        for (label, frames) in [("gaze", turns), ("breathing", breaths)] {
            for (name, foot) in [("left", \Sample.left), ("right", \Sample.right)] {
                let points = frames.map { $0[keyPath: foot] }
                var drift = 0.0
                for a in points {
                    for b in points { drift = max(drift, hypot(a.x - b.x, a.y - b.y)) }
                }
                print(label, name, String(format: "forepaw drift %.2f pt", drift))
                worst = max(worst, drift)
            }
        }
        guard !app.isActive && app.keyWindow == nil else { fail("Test became active") }
        guard worst <= 1 else { fail("Planted forepaws must stay within one point") }
        print("Seated forepaws stayed planted through gaze and breathing")
        margins()
        yarnContinuity()
        nap()
    }
}
