import AppKit
import SwiftUI

/// Render the native vector components at 30 frames per second, without capturing the desktop.
/// Compile separately using preview.sh. Window layout and statistics are deliberately omitted.
@main struct MimiPreview {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        if CommandLine.arguments.contains("stand") {
            renderStand()
            return
        }
        if CommandLine.arguments.contains("desk") {
            renderAssistant()
            return
        }
        if CommandLine.arguments.contains("stroll") {
            renderStroll()
            return
        }
        if CommandLine.arguments.contains("pond") {
            renderPond()
            return
        }
        if CommandLine.arguments.contains("gestures") {
            renderGestures()
            return
        }
        let shots: [(MimiPose, Int, MimiLight)] = [
            (.curious, 54, .daylight), (.blink, 24, .daylight), (.purr, 30, .daylight), (.flop, 55, .daylight),
            (.bat, 35, .daylight), (.annoyed, 29, .daylight), (.welcome, 37, .daylight), (.typing, 42, .daylight),
            (.yarn, 45, .sunset), (.box, 37, .sunset), (.climb, 52, .sunset), (.eating, 46, .sunset),
            (.stretch, 40, .moon), (.sleeping, 52, .moon), (.pillow, 49, .moon),
        ]
        let touches: [MimiPose: Int] = [.blink: 1, .purr: 2, .flop: 3, .bat: 5, .annoyed: 7]
        var frame = 0
        var motion = MimiMovement()
        for (pose, length, light) in shots {
            let art = MimiRoomArt(
                light: light, minutes: [610, 1070, 1410][light.rawValue],
                box: true, bed: true, tree: true, meal: light != .moon && pose != .eating,
                game: light != .moon, ticket: light == .daylight)
            for n in 0..<length {
                autoreleasepool {
                    let t = Double(frame) / 30
                    let blend = motion.sample(pose, at: t, age: Double(n) / 30)
                    let cat = MimiDrawing(
                        pose: pose, time: t, elapsed: Double(n) / 30,
                        gaze: CGPoint(x: sin(t * 1.94) * 0.56, y: cos(t * 2.2) * 0.33), performance: blend)
                    let scene = Canvas { c, _ in
                        let b = MSketch(g: c)
                        art.room(b)
                        art.action(b, cat: cat, touchIndex: touches[pose] ?? 0)
                    }.frame(width: 360, height: 240)
                    let render = ImageRenderer(content: scene)
                    render.scale = 2
                    guard let image = render.cgImage,
                        let png = NSBitmapImageRep(cgImage: image)
                            .representation(using: .png, properties: [:])
                    else { fatalError("Missing frame") }
                    FileHandle.standardOutput.write(png)
                }
                frame += 1
            }
        }
    }
}

/// Local scripted demonstration. Its illustrated cursor is part of the canvas,
/// not an OS input event. The pose, eye lag and trajectories use the app engine.
extension MimiPreview {
    @MainActor static func renderGestures() {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var input = MimiInteraction()
        var sight = MimiSight()
        var motion = MimiMovement()
        let steps = ["对视一会儿，看她慢慢眨眼", "摸摸耳朵，再挠挠下巴", "抱起来，松手看她落地", "把球抛向爪子，看她拍回来", "喂条小鱼，等她舔舔嘴"]
        let marks: [(Int, CGFloat, CGFloat)] = [
            (0, 50, 60), (37, 315, 116), (54, 161, 107), (105, 161, 107),
            (116, 132, 71), (124, 132, 71), (144, 171, 138), (153, 171, 138),
            (175, 172, 106), (190, 172, 106), (214, 112, 64), (232, 245, 65),
            (246, 245, 65), (262, 290, 87), (288, 284, 211), (294, 284, 211),
            (316, 133, 156), (328, 94, 111), (352, 224, 78), (361, 224, 78),
            (373, 337, 48), (408, 42, 190), (418, 42, 190), (432, 92, 105),
            (453, 171, 132), (462, 171, 132), (483, 255, 180), (581, 255, 180),
        ]
        func cursor(_ frame: Int) -> CGPoint {
            let j = marks.firstIndex(where: { $0.0 > frame }) ?? marks.count - 1
            let a = marks[j - 1]
            let b = marks[j]
            let ratio = CGFloat(frame - a.0) / CGFloat(b.0 - a.0)
            let t = ratio * ratio * (3 - 2 * ratio)
            return CGPoint(x: a.1 + (b.1 - a.1) * t, y: a.2 + (b.2 - a.2) * t)
        }
        let holds: [(MimiItem, Int, Int)] = [
            (.cat, 118, 121), (.cat, 147, 150), (.cat, 186, 246), (.yarn, 292, 360), (.fish, 412, 462),
        ]
        var reactions = MimiReactions()
        var moment: MimiMoment?
        var hit = false
        for i in 0..<582 {
            autoreleasepool {
                let now = start.addingTimeInterval(Double(i) / 30)
                let pointer = cursor(i)
                for (item, first, last) in holds where (first...last).contains(i) {
                    if i == last {
                        let action = input.end(at: pointer, time: now, play: true, quiet: false, reduced: false)
                        switch action {
                        case .pet, .tap: moment = reactions.pet(at: now)
                        case .feed: moment = MimiMoment(pose: .eating, began: now, words: "")
                        case .throwBall: moment = MimiMoment(pose: .watching, began: now, words: "")
                        default: preconditionFailure("Unexpected gesture")
                        }
                    } else {
                        input.move(item, from: cursor(first), to: pointer, at: now)
                    }
                }
                let pressed = input.drag != nil
                let frame = input.frame(at: now, game: true)
                hit = hit || frame.bat > 0.1
                let target = frame.heldItem ?? pointer
                sight.follow(CGPoint(x: target.x - frame.focus.x, y: target.y - frame.focus.y), radius: 54, at: now)
                let step = i < 109 ? 0 : i < 180 ? 1 : i < 274 ? 2 : i < 396 ? 3 : 4
                let live = moment.flatMap { $0.active(at: now) ? $0 : nil }
                let pose = frame.active ? MimiPose.watching : (live?.pose ?? .curious)
                let age = live.map { now.timeIntervalSince($0.began) } ?? 1.2
                let blend = motion.sample(pose, at: Double(i) / 30, age: age)
                let cat = MimiDrawing(
                    pose: pose, time: Double(i) / 30, elapsed: age, gaze: sight.eyes,
                    headDirection: sight.head, play: frame, slowBlink: frame.active ? 0 : sight.slowBlink,
                    performance: blend, shoulderDirection: sight.shoulders)
                let art = MimiRoomArt(
                    light: .daylight, minutes: 620, box: false, bed: false, tree: false,
                    meal: i < 462, game: true, ticket: true)
                let touch = frame.heldItem == nil ? live?.touchIndex ?? 0 : 0
                let scene = Canvas { c, _ in
                    let b = MSketch(g: c)
                    b.rect(0, 0, 360, 286, 0, Color(ink: 0xFBF7EF))
                    art.room(b)
                    art.action(b, cat: cat, touchIndex: touch)
                    let teal = Color(ink: 0x126959)
                    let dark = Color(ink: 0x272C2A)
                    let icon = b.joint(pointer.x, pointer.y)
                    if pressed {
                        icon.dot(0, 0, 14, 14, teal.opacity(0.19), .white.opacity(0.92), 1.5)
                        icon.dot(0, 0, 10, 10, .clear, teal, 1.25)
                    }
                    icon.shape(
                        0, 0, [[1, 18], [5, 14], [9, 22], [13, 20], [9, 12], [15, 12]], pressed ? teal : dark, .white,
                        1.3)
                    b.rect(15, 251, 45, 24, 12, Color(ink: 0xDAEEE4))
                    c.draw(
                        Text("\(step + 1) / 5").font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(teal),
                        at: CGPoint(x: 37.5, y: 263))
                    c.draw(
                        Text(steps[step]).font(.system(size: 14.5, weight: .semibold)).foregroundColor(dark),
                        at: CGPoint(x: 72, y: 263), anchor: .leading)
                    for k in 0..<5 {
                        b.dot(296 + CGFloat(k) * 11, 263, 3.1, 3.1, k == step ? teal : teal.opacity(0.17))
                    }
                }.frame(width: 360, height: 286)
                let render = ImageRenderer(content: scene)
                render.scale = 2
                guard let image = render.cgImage,
                    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { fatalError("Missing gesture frame") }
                FileHandle.standardOutput.write(png)
            }
        }
        precondition(hit, "Gesture film must show the actual swat")
    }
}
