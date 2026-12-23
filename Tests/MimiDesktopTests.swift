import AppKit
import SwiftUI

/// These windows never take focus, never display live user content, and only
/// see coordinates injected here. Nothing gets posted to the desktop.
@main @MainActor struct MimiDesktopTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let store = DeskStore(folder: temp, now: noon)
        let desk = DesktopMimiController()
        var now = noon
        func reset(_ left: Bool) {
            desk.hide()
            store.updateConfig {
                $0.desktopMode = .stroll
                $0.desktopLeft = left
            }
            store.sample(now: now, idle: 0, agent: .idle)
            desk.sync(store, covered: false)
            precondition(desk.visible && store.canPlayWithMimi)
        }
        func step(_ point: CGPoint, reduced: Bool = false) {
            now = now.addingTimeInterval(1 / 30)
            desk.tick(mouse: point, at: now, uptime: now.timeIntervalSince(noon), store: store, reduced: reduced)
        }
        for left in [true, false] {
            reset(left)
            let panel = desk.panel!
            let visible = (NSScreen.main ?? NSScreen.screens.first!).visibleFrame
            let start = panel.frame.minX
            let mouse = CGPoint(x: panel.frame.midX + (left ? 100 : -100), y: panel.frame.minY + 48)
            var last = start
            var passed = false
            var nap: Double?
            var asleep = 0
            let count = store.state.petCountToday
            for i in 0..<2100 {
                step(mouse)
                if i % 30 == 0 {
                    store.sample(now: now, idle: 0, agent: .idle)
                    desk.sync(store, covered: false)
                }
                precondition(
                    panel === desk.panel && !panel.canBecomeMain && !panel.canBecomeKey
                        && panel.alphaValue == 0)
                precondition(!panel.isKeyWindow && !app.isActive && visible.contains(panel.frame))
                precondition(abs(panel.frame.minX - last) < 4, "Jump on sync")
                last = panel.frame.minX
                if abs(last - start) > 120 { passed = true }
                if desk.gaze.stroll?.stage == .napping {
                    if let nap { precondition(nap == last) }
                    nap = last
                    asleep += 1
                    if asleep > 40 { break }
                }
            }
            precondition(passed && asleep > 40 && count == store.state.petCountToday)
            if left {
                precondition(desk.callTitle == "叫醒咪咪")
                desk.sync(store, covered: false, summon: true)
                step(mouse)
                precondition(desk.gaze.stroll?.stage == .stretching)
            } else {
                let head = CGPoint(x: panel.frame.midX - 17, y: panel.frame.minY + 34)
                for _ in 0..<65 { step(head) }
                precondition(store.state.petCountToday == count + 1 && desk.gaze.stroll?.stage == .looking)
            }
            for _ in 0..<500 { step(mouse, reduced: true) }
            precondition(panel.frame.minX == last && desk.gaze.stroll?.gait.amount == 0)
            desk.sync(store, covered: true)
            precondition(!desk.visible && desk.gaze.stroll == nil)
        }
        print(
            "Desktop: left and right, once-per-second sync, parked mouse, nap, summon, pet, reduced motion and cover passed"
        )
        reset(false)
        for reason in [ShieldReason.microphone, .fullscreen, .meetingOrRecording] {
            store.sample(now: now, idle: 0, shield: reason)
            desk.sync(store, covered: false)
            precondition(!desk.visible)
            reset(false)
        }
        store.setFocus(minutes: 30)
        desk.sync(store, covered: false)
        precondition(!desk.visible)
        store.setFocus(minutes: 0)
        reset(false)
        store.panelVisible = true
        step(.zero)
        precondition(!desk.visible)
        store.panelVisible = false
        reset(true)
        let panel = desk.panel!
        let start = panel.frame.minX
        func picture(_ name: String) throws -> Int {
            let view = panel.contentView!
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let png = bitmap.representation(using: .png, properties: [:])!
            try png.write(to: URL(fileURLWithPath: "Checks/" + name + ".png"))
            var pixels = 0
            for i in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                for j in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
                    if let c = bitmap.colorAt(x: i, y: j)?.usingColorSpace(.sRGB),
                        c.alphaComponent > 0.8 && c.redComponent > 0.74
                    {
                        pixels += 1
                    }
                }
            }
            return pixels
        }
        desk.startTracking(store: store) { CGPoint(x: -10000, y: -10000) }
        RunLoop.current.run(until: Date().addingTimeInterval(1.40))
        let seated = try picture("desktop-peek")
        precondition(seated > 250, "No resting cat in the real panel")
        let stop = Date().addingTimeInterval(7)
        while Date() < stop && panel.frame.minX < start + 52 && !desk.gaze.reducedMotion {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            precondition(!app.isActive && !panel.isKeyWindow)
        }
        print("Native timer: displacement", panel.frame.minX - start, "reduced motion", desk.gaze.reducedMotion)
        precondition(desk.gaze.reducedMotion || panel.frame.minX > start + 45)
        let walking = try picture("desktop-stride")
        print("Native panel samples", seated, walking, "pixels")
        precondition(walking > 250)
        if !desk.gaze.reducedMotion { precondition(seated != walking) }
        desk.hide()
        precondition(!desk.tracking && !desk.visible)
        reset(true)
        let frozen = CGPoint(x: desk.panel!.frame.midX, y: desk.panel!.frame.minY + 60)
        step(.zero)
        let initialPets = store.state.petCountToday
        for _ in 0..<450 { step(frozen) }
        precondition(store.state.petCountToday == initialPets + 1)
        precondition(desk.panel!.frame.minX > start + 50, "A resting mouse should not pin Mimi forever")
        desk.hide()
        reset(true)
        let beforePass = store.state.petCountToday
        for _ in 0..<113 { step(.zero) }
        let crossing = desk.panel!.frame
        precondition(desk.gaze.stroll?.stage == .walking)
        step(CGPoint(x: crossing.midX + 17, y: crossing.minY + 49))
        for _ in 0..<18 { step(.zero) }
        precondition(
            desk.panel!.frame.minX > crossing.minX + 18 && desk.gaze.stroll?.stage == .walking,
            "Sweeping across the desktop interrupted a walk")
        precondition(store.state.petCountToday == beforePass)
        let goal = desk.panel!.frame
        let hold = CGPoint(x: goal.midX + 25, y: goal.minY + 46)
        for _ in 0..<25 { step(hold) }
        precondition(store.state.petCountToday == beforePass + 1 && desk.gaze.stroll?.stage == .looking)
        print("Parked after pet, quick pass without interruption, deliberate stop and affection passed")
        desk.hide()
        try artwork()
        print(
            "Desktop: protected states, timer stopped on hide, frontmost unchanged",
            front == NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }

    static func artwork() throws {
        var frames = [MimiDrawing]()
        let size = DesktopMimiController.panelSize
        let anticipation = MimiDrawing(
            pose: .curious, time: 2, gaze: CGPoint(x: -1, y: 0), gait: MimiGait(amount: 0.5, direction: 1))
        precondition(anticipation.turn.x > 0, "The head should lead the torso into the turn")
        for sign in [-1.0, 1] {
            var silhouette = Set<Int>()
            var visibleEyes = 0
            for i in 0..<16 {
                let phase = Double(i) / 16
                let gait = MimiGait(
                    amount: 1, direction: sign, travel: phase * MimiGait.stride * MimiGait.scale, motion: 1)
                let cat = MimiDrawing(pose: .curious, time: 2.1 + phase * 0.6, gait: gait)
                if i % 3 == 0 { frames.append(cat) }
                let scene = Canvas { context, _ in
                    cat.draw(MSketch(g: context).joint(size.width / 2 + 7, size.height + 3, 0, MimiGait.scale))
                }.frame(width: size.width + 20, height: size.height + 20)
                let render = ImageRenderer(content: scene)
                render.scale = 2
                let bitmap = NSBitmapImageRep(cgImage: render.cgImage!)
                var eyes = [Double]()
                var face = [Double]()
                var toes = 0
                var floor = 0
                for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
                    for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                        guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.5 else {
                            continue
                        }
                        precondition(
                            x > 20 && x < bitmap.pixelsWide - 20 && y > 20 && y < bitmap.pixelsHigh - 20,
                            "Cropped at \(x), \(y)")
                        let fromGround = Int(size.height) + 3 - y / 2
                        // The cheeks and nose remain pink while the eyes blink.
                        // The orange tail can reach the same height as the ears.
                        if (30...44).contains(fromGround) && c.redComponent > 0.86 && c.greenComponent < 0.63
                            && c.blueComponent > 0.36 && c.blueComponent < 0.61
                        {
                            face.append(Double(x) / 2 - size.width / 2 - 7)
                        }
                        if (31...58).contains(fromGround) && c.redComponent < 0.37 && c.greenComponent < 0.24 {
                            eyes.append(Double(x) / 2 - size.width / 2 - 7)
                        }
                        if fromGround < 13 && c.blueComponent > 0.7 { toes += x }
                        // The far pair touches the floor 2.2 pt above the near pair.
                        if (-1...3).contains(fromGround) { floor += 1 }
                    }
                }
                precondition(floor > 3, "No planted paw")
                precondition(
                    !face.isEmpty && sign * face.reduce(0, +) / Double(face.count) > 13,
                    "Check nose and cheeks \(i) \(sign) \(face.count) \(face.reduce(0,+))")
                if eyes.count > 8 {
                    precondition(sign * eyes.reduce(0, +) / Double(eyes.count) > 17, "Wrong eye direction")
                    visibleEyes += 1
                }
                silhouette.insert(toes)
            }
            precondition(visibleEyes >= 13, "Pupils absent beyond the blink")
            precondition(silhouette.count > 10, "Paws not moving")
        }
        let cats = frames
        let strip = Canvas { context, _ in
            for (i, cat) in cats.enumerated() {
                cat.draw(MSketch(g: context).joint(100 + Double(i % 6) * 200, 147 + Double(i / 6) * 158, 0, 0.85))
            }
        }.frame(width: 1200, height: 316).background(Color(ink: 0xFFF5E3))
        let render = ImageRenderer(content: strip)
        render.scale = 1
        let png = NSBitmapImageRep(cgImage: render.cgImage!).representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: "Checks/desktop-steps.png"))
        print("Walking: 32 native frames, face direction, moving toes, grounded stance and panel margins passed")
    }
}
