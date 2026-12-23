import AppKit
import SwiftUI

// No desktop capture or network reads. The pointer, events and task counts
// are scripted. Motion, in-app badge and the last nine strips use shipping code.
extension MimiPreview {
    /// Simulated desktop, real approach, timing, poses and bubble.
    @MainActor static func renderStand() {
        let zoom = 1.24
        let notice = 39
        let size = DesktopMimiController.panelSize
        let screen = MimiFloor(id: 0, visible: CGRect(x: 0, y: 0, width: 600 / zoom, height: 324 / zoom), size: size)
        var route = MimiStroll(seed: 376, width: 220, left: true)
        route.place(at: 0, pause: 0.01)
        let approach = (0...notice).map { route.advance(at: Double($0) / 30) }
        let last = approach[notice]
        precondition(last.stage == .walking && last.gait.amount == 1)
        let start = screen.clamp(CGPoint(x: 13 + last.x, y: screen.visible.maxY - size.height - 12))
        let walk = MimiCenterWalk(from: start, to: screen.center, turning: true)
        let cue = MimiStandCue(level: .gentleCard, began: Date(timeIntervalSinceReferenceDate: Double(notice) / 30),
                               approach: last.gait, walk: walk)
        var movement = MimiMovement()
        var sight = MimiSight()
        for k in 0..<300 {
            autoreleasepool {
                let t = Double(k) / 30
                let clock = Date(timeIntervalSinceReferenceDate: t)
                let step = approach[min(k, notice)]
                let action = k < notice ? nil : cue.action(at: clock, reduced: false)
                let gait = k < notice ? step.gait : cue.gait(at: clock, reduced: false)
                let pose = action?.pose ?? step.pose
                let age = action?.age ?? step.elapsed
                let origin = k < notice
                    ? CGPoint(x: start.x + step.x - last.x, y: start.y)
                    : walk.point(at: clock.timeIntervalSince(cue.began))
                let x = zoom * (origin.x + size.width / 2 - 3)
                let y = 324 - zoom * (origin.y + 7)
                sight.follow(CGPoint(x: 322 - x, y: 137 - y + 50 * zoom), radius: 48, at: clock)
                let cat = MimiDrawing(
                    pose: pose, time: t, elapsed: age, gaze: sight.eyes, headDirection: sight.head,
                    slowBlink: sight.slowBlink, performance: movement.sample(pose, at: t, age: age),
                    shoulderDirection: sight.shoulders, gait: gait)
                let scene = ZStack(alignment: .topLeading) {
                    Canvas { context, _ in
                        let b = MSketch(g: context)
                        landscape(b, time: t)
                        dock(b)
                        cat.drawDesktop(b.joint(x, y, 0, MimiGait.scale * zoom))
                    }
                    if cue.showsBubble(at: clock, reduced: false) {
                        MimiWalkBubble().scaleEffect(zoom).position(x: x + zoom * 3, y: y - 95 * zoom)
                    }
                }.frame(width: 600, height: 324)
                printFrame(scene)
            }
        }
    }

    @MainActor static func renderAssistant() {
        let origin = CGPoint(x: 407, y: 70)
        let grip = CGPoint(x: 65, y: 70)
        let screen = MimiFloor(
            id: 0, visible: CGRect(x: 0, y: 0, width: 600, height: 324), size: DesktopMimiController.panelSize)
        let now = Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date())!
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DeskStore(folder: root, now: now)
        store.updateConfig { $0.watchOrca = true }
        store.sample(now: now, idle: 0)
        var carry = MimiCarry()
        var route = MimiStroll(seed: 376, width: screen.width, left: true)
        var floor = origin
        var sight = MimiSight()
        var movement = MimiMovement()
        func pointer(_ t: Double) -> CGPoint {
            let approach = mimiEase((t - 0.13) / 0.68)
            let move = mimiEase((t - 0.93) / 2.04)
            let away = mimiEase((t - 3.18) / 1.00)
            let x = origin.x + grip.x - 145 * (1 - approach) - 320 * move + 171 * away
            let y = origin.y + grip.y + 78 * (1 - approach) + 57 * move + 27 * sin(move * .pi) - 90 * away
            return CGPoint(x: x, y: y)
        }
        var walked = false
        for k in 0..<570 {
            autoreleasepool {
                let t = Double(k) / 30
                let clock = now.addingTimeInterval(t)
                let ptr = pointer(t)
                if k == 25 { carry.start(at: ptr, origin: origin, time: t) }
                if (26...94).contains(k) { floor = carry.move(to: ptr, at: t, over: screen) }
                if k == 94 {
                    let landing = carry.release(at: t, over: screen, reduced: false)!
                    route.place(at: landing.x - screen.start.x)
                }
                if k >= 94 && k <= 109 { floor = carry.position(at: t) }
                if k >= 109 && k < 485 {
                    let next = route.advance(at: t)
                    floor.x = next.x + screen.start.x
                    if next.gait.amount > 0.8 { walked = true }
                }
                precondition(k < 110 || floor.y == 127)
                if k == 111 {
                    store.board = MimiBoard(
                        orca: .init(online: true, groups: [MimiCounts(title: "Codex", busy: 1)]),
                        notice: MimiSignal(source: "Codex", phase: .working, time: clock))
                } else if k == 194 {
                    store.board = MimiBoard(
                        orca: .init(online: true, groups: [MimiCounts(title: "Codex", waiting: 1)]),
                        notice: MimiSignal(source: "Codex", phase: .waiting, time: clock))
                } else if k == 275 {
                    store.board = MimiBoard(orca: .init(online: true, groups: [MimiCounts(title: "Codex", busy: 2)]))
                } else if k == 418 {
                    store.board = MimiBoard(
                        orca: .init(online: true), notice: MimiSignal(source: "Codex", phase: .ended, time: clock))
                }
                let screenX = floor.x + 65
                let screenY = 324 - floor.y - 7
                let dream = k >= 485
                let status = store.mimiBadge(at: clock, asleep: dream)
                let gait = route.frame.gait
                let pose: MimiPose =
                    dream
                    ? .sleeping
                    : carry.dragging ? .watching : (gait.amount < 0.03 ? (status?.pose ?? .curious) : .curious)
                let local: Double =
                    dream ? t - 485 / 30.0 : (store.board.notice.map { clock.timeIntervalSince($0.time) } ?? t)
                let blend = movement.sample(pose, at: t, age: local)
                let eye = CGPoint(x: ptr.x - screenX, y: 324 - ptr.y - (screenY - 67))
                sight.follow(eye, radius: 44, at: clock)
                let action = carry.play(at: t, reduced: false)
                let cat = MimiDrawing(
                    pose: pose, time: t, elapsed: local, gaze: sight.eyes, headDirection: sight.head,
                    play: action, slowBlink: sight.slowBlink, performance: blend, shoulderDirection: sight.shoulders,
                    gait: gait)
                let title =
                    k < 108
                    ? "按住咪咪，想放哪里都行"
                    : k < 191
                        ? "它写代码，她也敲键盘" : k < 275 ? "需要你时，咪咪会举爪" : k < 418 ? "在新高度散步" : k < 485 ? "这一轮结束啦" : "右键让她在这里睡觉"
                let scene = ZStack(alignment: .topLeading) {
                    Canvas { c, _ in
                        let b = MSketch(g: c)
                        landscape(b, time: t)
                        dock(b)
                        c.draw(
                            Text(title).font(.system(size: 18, weight: .semibold)).foregroundColor(.white),
                            at: CGPoint(x: 25, y: 25), anchor: .leading)
                        c.draw(
                            Text("\(AppIdentity.versionLabel)    ·    桌面演示    ·    模拟任务").font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.82)),
                            at: CGPoint(x: 26, y: 46), anchor: .leading)
                        cat.drawDesktop(b.joint(screenX, screenY, 0, MimiGait.scale * 1.24))
                        if t < 4.24 {
                            let cursor = b.joint(ptr.x, 324 - ptr.y, 0, 1, alpha: 1 - mimiEase((t - 3.74) / 0.50))
                            let color = Color(ink: 0x125F50)
                            if carry.pressed {
                                cursor.dot(0, 0, 13, 13, color.opacity(0.25), .white.opacity(0.92), 1.5)
                                cursor.dot(0, 0, 10, 10, nil, color, 1.4)
                            }
                            cursor.shape(
                                0, 0, [[1, 18], [5, 14], [9, 22], [13, 20], [9, 12], [15, 12]],
                                carry.pressed ? color : Color(ink: 0x202631), .white, 1.4)
                        }
                    }
                    if let status {
                        MimiSignalBubble(badge: status).scaleEffect(1.24).position(x: screenX + 3, y: screenY - 119)
                    }
                }.frame(width: 600, height: 324)
                printFrame(scene)
            }
        }
        precondition(walked)
        renderPetSheet()
    }

    @MainActor private static func printFrame<V: View>(_ view: V) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
            let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fatalError("Could not render desktop assistant") }
        FileHandle.standardOutput.write(png)
    }

    @MainActor private static func renderPetSheet() {
        struct Layout: Decodable {
            struct Strip: Decodable {
                let row: Int
                let frameDurationsMs: [Int]
            }
            let animations: [String: Strip]
        }
        let source = URL(fileURLWithPath: "Assets/咪咪.codex-pet", isDirectory: true)
        let manifest = try! JSONDecoder().decode(
            Layout.self, from: Data(contentsOf: source.appendingPathComponent("pet.json")))
        let image = NSBitmapImageRep(data: try! Data(contentsOf: source.appendingPathComponent("spritesheet.webp")))!
            .cgImage!
        let clips = manifest.animations.values.sorted { $0.row < $1.row }
        let titles = ["待机", "向右走", "向左走", "招手", "跳起来", "出错", "在等你", "敲键盘", "检查中"]
        let frames: [[Image]] = clips.map { clip in
            clip.frameDurationsMs.indices.map { i in
                let tile = image.cropping(to: CGRect(x: i * 192, y: clip.row * 208, width: 192, height: 208))!
                return Image(decorative: tile, scale: 1)
            }
        }
        for frame in 0..<150 {
            autoreleasepool {
                let scene = Canvas { ctx, _ in
                    let b = MSketch(g: ctx)
                    let field = Path(CGRect(x: 0, y: 0, width: 600, height: 324))
                    b.blend(field, 0, 324, [Color(ink: 0x143B3C), Color(ink: 0x206259)])
                    ctx.draw(
                        Text("Orca 里的咪咪").font(.system(size: 19, weight: .bold)).foregroundColor(.white),
                        at: CGPoint(x: 24, y: 26), anchor: .leading)
                    ctx.draw(
                        Text("9 组动作  ·  57 帧").font(.system(size: 12, weight: .medium)).foregroundColor(
                            Color(ink: 0xB3E8D4)),
                        at: CGPoint(x: 576, y: 26), anchor: .trailing)
                    for r in clips.indices {
                        let x = 22.0 + Double(r % 3) * 188
                        let y = 49.0 + Double(r / 3) * 87
                        let times = clips[r].frameDurationsMs
                        var phase = (frame * 1000 / 30) % times.reduce(0, +)
                        var i = 0
                        while phase >= times[i] {
                            phase -= times[i]
                            i += 1
                        }
                        b.rect(x, y, 179, 79, 15, .white.opacity(0.09), .white.opacity(0.10), 1)
                        ctx.draw(frames[r][i], in: CGRect(x: x + 10, y: y + 1, width: 70, height: 76))
                        ctx.draw(
                            Text(titles[r]).font(.system(size: 15, weight: .semibold)).foregroundColor(.white),
                            at: CGPoint(x: x + 97, y: y + 40), anchor: .leading)
                    }
                }.frame(width: 600, height: 324)
                printFrame(scene)
            }
        }
    }
}
