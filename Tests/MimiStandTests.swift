import AppKit
import SwiftUI

/// Only in-process panels with zero opacity and synthetic coordinates.
@main @MainActor struct MimiStandTests {
    static let size = DesktopMimiController.panelSize

    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        try geometry()
        testRoutes()
        try checkSilhouettes()
        for mode in DeskPetMode.allCases {
            let folder = dir.appendingPathComponent(mode.rawValue)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let store = DeskStore(folder: folder, now: noon)
            store.updateConfig {
                $0.watchOrca = true
                $0.quotaMode = .desktop
                $0.desktopMode = mode
                $0.sitTargetMinutes = 20
                $0.maxEscalation = 1
                $0.useFloatingCard = false
                $0.enableHotKeys = false
                $0.restSeconds = 180
                $0.desktopSpot = MimiSpot(display: 0, x: 0.30, y: 0.55)
            }
            let original = store.config
            let desk = DesktopMimiController()
            defer { desk.hide() }
            store.onUpdateUI = { [weak store, weak desk] in
                if let store { desk?.sync(store, covered: false) }
            }
            store.sample(now: noon, idle: 0)
            let beginner = desk.panel
            let oldTrick = desk.contextMenu(store).items.first { $0.title == "陪咪咪玩" }?.submenu?.items.first
            var moved = false
            if mode == .stroll {
                let start = desk.panel!.frame
                for i in 0...480 {
                    desk.tick(mouse: .zero, at: Date(), uptime: Double(i) / 30, store: store, reduced: false)
                    if abs(desk.panel!.frame.minX - start.minX) > 30 {
                        moved = true
                        break
                    }
                }
                precondition(moved && desk.gaze.stroll?.stage == .walking)
            }
            if mode == .always { desk.setSleeping(true, store: store) }
            let restingSpot = store.config.desktopSpot
            for minute in 1...20 { store.sample(now: noon.addingTimeInterval(Double(minute) * 60), idle: 0) }
            precondition(store.isOverTarget && !store.awaitingStand && desk.gaze.cue == nil)
            let position = desk.panel?.frame
            let leadingEar = CGPoint(
                x: (position?.midX ?? 0) - 3 + 44 * (desk.gaze.stroll?.gait.turn ?? 0),
                y: (position?.minY ?? 0) + 68)
            if moved { precondition(desk.hitsCat(leadingEar, at: Date(), store: store)) }
            if mode == .occasional { precondition(!desk.visible) }
            if mode == .always || mode == .stroll { precondition(desk.visible) }
            store.sample(now: store.now.addingTimeInterval(13), idle: 13)
            precondition(store.activeNudge == .naturalPause && store.awaitingStand && !store.canPlayWithMimi)
            if mode == .off {
                precondition(!desk.visible && desk.gaze.cue == nil)
                desk.sync(store, covered: false, summon: true)
                precondition(!desk.visible)
                continue
            }
            guard let window = desk.panel, let cue = desk.gaze.cue else { fatalError("Missing walk cue") }
            if moved {
                var previous = 1.0
                for frame in 0...15 {
                    let time = cue.began.addingTimeInterval(Double(frame) / 30)
                    let gait = cue.gait(at: time, reduced: false)
                    precondition(gait.amount <= previous && previous - gait.amount < 0.11)
                    precondition(cue.gait(at: time, reduced: true).amount == 0)
                    previous = gait.amount
                }
                precondition(previous == 0)
                precondition(
                    desk.hitsCat(leadingEar, at: cue.began, store: store),
                    "The leading ear jumped away from the pointer on the first reminder frame")
                precondition(!desk.hitsCat(leadingEar, at: cue.began.addingTimeInterval(0.55), store: store))
            }
            if let position {
                precondition(window === beginner && window.frame == position, "Walk or sleep jumped on reminder")
            }
            precondition(!desk.gaze.asleep && desk.gaze.stroll == nil && !window.canBecomeKey)
            precondition(window.alphaValue == 0 && window.isVisible && !window.isMainWindow && !window.isKeyWindow)
            precondition(cue.level == .gentleCard && !desk.gaze.readingQuota)
            let home = window.frame
            let screen = (window.screen ?? NSScreen.screens.first!).visibleFrame
            let destination = CGPoint(x: (screen.midX - size.width / 2).rounded(),
                                      y: (screen.midY - size.height / 2).rounded())
            for index in 1...300 {
                let seconds = Double(index) / 30
                if index.isMultiple(of: 30) {
                    let last = window.frame
                    desk.sync(store, covered: false)
                    precondition(window.frame == last && desk.gaze.cue?.began == cue.began)
                    precondition(store.config.desktopSpot == restingSpot)
                }
                desk.tick(mouse: .zero, at: cue.began.addingTimeInterval(seconds),
                          uptime: 20 + seconds, store: store, reduced: false)
                if index == 30 {
                    precondition(window.frame != home && window.frame.origin != destination,
                                 "Mimi must walk out of her spot, not stay or teleport to the center")
                }
            }
            precondition(window.frame.origin == destination, "Stand reminder is not centered on the working display")
            precondition(cue.showsBubble(at: cue.arrival, reduced: false))
            precondition(!cue.showsBubble(at: cue.arrival.addingTimeInterval(-0.1), reduced: false))
            precondition(desk.gaze.walkClock == nil)
            let frozen = window.frame
            let mouse = CGPoint(x: frozen.midX, y: frozen.midY)
            let point = CGPoint(x: frozen.minX + 2, y: frozen.maxY - 2)
            desk.tick(mouse: point, at: cue.began.addingTimeInterval(10), uptime: 30, store: store, reduced: false)
            precondition(window.ignoresMouseEvents, "Bubble and window corners must stay click-through")
            for second in 1...65 {
                store.sample(now: store.now.addingTimeInterval(1), idle: 0)
                desk.tick(
                    mouse: mouse, at: cue.began.addingTimeInterval(10 + Double(second)),
                    uptime: 22 + Double(second), store: store, reduced: false)
                precondition(window === desk.panel && window.frame == frozen && window.isVisible)
                precondition(desk.gaze.cue?.began == cue.began && !desk.gaze.readingQuota)
            }
            precondition(store.config.desktopSpot == restingSpot && store.config.desktopMode == original.desktopMode)
            precondition(store.awaitingStand && !store.allowsArcade && !store.beginPondRound())
            precondition(!desk.contextMenu(store).items.contains { $0.title == "陪咪咪玩" })
            if let oldTrick { desk.choose(oldTrick) }
            precondition(store.moment == nil && store.state.rewardCredits == 0 && store.state.petCountToday == 0)
            precondition(store.todayStats.standCount == 0 && store.sitSeconds == 20 * 60 + 13 + 65)
            let rest = desk.contextMenu(store).items.first { $0.title == "开始休息" }!
            store.updateConfig { $0.passThrough = true }
            desk.tick(mouse: mouse, at: Date(), uptime: 89, store: store, reduced: true)
            precondition(desk.visible && desk.gaze.cue != nil && window.ignoresMouseEvents)
            desk.choose(rest)
            precondition(!store.isResting)
            store.updateConfig { $0.passThrough = false }
            if mode == .stroll {
                try render(store: store, gaze: desk.gaze, cue: cue)
                desk.choose(rest)
                precondition(store.isResting && store.restRemaining == 180 && !desk.visible && desk.gaze.cue == nil)
                precondition(store.todayStats.standCount == 0 && store.state.rewardCredits == 0)
            } else if mode == .always {
                store.snooze(minutes: 1)
                precondition(desk.visible && desk.gaze.asleep && desk.gaze.cue == nil && window.frame == home)
                desk.gaze.reducedMotion = true
                desk.choose(rest)
                precondition(!store.isResting && !store.awaitingStand)
                store.sample(now: store.now.addingTimeInterval(59), idle: 2)
                precondition(desk.gaze.cue == nil)
                store.sample(now: store.now.addingTimeInterval(15), idle: 15)
                precondition(desk.gaze.cue != nil && !desk.gaze.asleep)
                precondition(window.frame == frozen && desk.gaze.walkClock == nil)
                precondition(desk.gaze.cue!.showsBubble(at: Date(), reduced: true))
                store.dismissNudge()
                precondition(window.frame == home)
                precondition(desk.gaze.cue == nil && !store.awaitingStand)
            } else {
                store.panelVisible = true
                desk.sync(store, covered: false)
                precondition(!desk.visible && !desk.tracking && desk.panel == nil)
                store.panelVisible = false
                desk.sync(store, covered: false)
                precondition(desk.panel?.frame == frozen && desk.gaze.cue?.began == cue.began)
                precondition(desk.gaze.walkClock == nil)
                store.updateConfig { $0.mimiMode = false }
                precondition(!desk.visible)
                store.updateConfig { $0.mimiMode = true }
                precondition(desk.visible && desk.gaze.cue != nil)
                let switchTime = desk.gaze.cue!.began.addingTimeInterval(0.9)
                desk.tick(mouse: .zero, at: switchTime, uptime: 95, store: store, reduced: true)
                precondition(desk.panel?.frame == frozen && desk.gaze.walkClock == nil)
                desk.tick(mouse: .zero, at: switchTime.addingTimeInterval(0.1), uptime: 95.1, store: store, reduced: false)
                precondition(desk.gaze.cue!.gait(at: switchTime, reduced: false).amount == 0)
                precondition(desk.gaze.cue!.showsBubble(at: switchTime, reduced: false))
                store.setSystemSleeping(true, at: store.now.addingTimeInterval(1))
                precondition(!desk.visible && desk.gaze.cue == nil)
            }
        }
        print(
            "Stand cue: walking, sleeping, visiting, off, 65s continuity, snooze, dismiss, click-through, rest and lock passed"
        )
        precondition(!app.isActive && app.keyWindow == nil)
        print(
            "Stand cue: no activation, frontmost unchanged",
            front == NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }

    static func geometry() throws {
        var checks = 0
        for screen in [
            CGRect(x: 0, y: 30, width: 1440, height: 870),
            CGRect(x: -1080, y: -240, width: 1080, height: 1890),
            CGRect(x: -800, y: 19, width: 800, height: 520),
        ] {
            let floor = MimiFloor(id: 0, visible: screen, size: size)
            let cabin = CGRect(x: screen.midX - 220, y: screen.midY - 155, width: 440, height: 310)
            let cardSize = FloatingCardMode.nudge().preferredSize
            let cardFloor = MimiFloor(id: 0, visible: screen, size: cardSize)
            let card = CGRect(
                origin: CGPoint(x: screen.maxX - cardSize.width - 16, y: screen.maxY - cardSize.height - 12),
                size: cardSize)
            for x in 0...8 {
                for y in 0...8 {
                    let spot = MimiSpot(display: 0, x: Double(x) / 8, y: Double(y) / 8)
                    let pet = CGRect(origin: floor.resolve(spot), size: size)
                    let clear = floor.avoiding(cabin, frame: pet)
                    let hud = cardFloor.avoiding(pet, frame: card, cursor: CGPoint(x: card.midX, y: card.minY - 82))
                    precondition(screen.contains(clear) && !clear.intersects(cabin))
                    precondition(screen.contains(hud) && !hud.intersects(pet))
                    if !pet.intersects(cabin.insetBy(dx: -10, dy: -10)) { precondition(clear == pet) }
                    let end = floor.invitationSpot(from: pet.origin, avoiding: cabin)
                    let endRect = CGRect(origin: end, size: size)
                    precondition(screen.contains(endRect) && !cabin.intersects(endRect))
                    if !cabin.intersects(pet) { precondition(!pet.union(endRect).intersects(cabin)) }
                    let path = pet.union(CGRect(origin: floor.center, size: size))
                    let clearHUD = cardFloor.avoiding(path, frame: card)
                    precondition(!clearHUD.intersects(path) && screen.contains(clearHUD))
                    checks += 1
                }
            }
        }
        print("Stand cue: \(checks) positions clear the floating card and cabin across three display layouts")
    }

    static func testRoutes() {
        let displays = [
            MimiFloor(id: 0, visible: CGRect(x: 0, y: 33, width: 1512, height: 895), size: size),
            MimiFloor(id: 1, visible: CGRect(x: -1200, y: -200, width: 1200, height: 1920), size: size),
            MimiFloor(id: 2, visible: CGRect(x: 1512, y: 34, width: 3840, height: 2126), size: size),
        ]
        let pointer = CGPoint(x: -825, y: 930)
        precondition(MimiFloor.invitationFloor(among: displays, previous: nil, pointer: pointer, cabin: nil)?.id == 1)
        precondition(MimiFloor.invitationFloor(among: displays, previous: 2, pointer: pointer, cabin: nil)?.id == 2)
        let cabin = CGRect(x: 460, y: 200, width: 440, height: 310)
        precondition(MimiFloor.invitationFloor(among: displays, previous: 2, pointer: pointer, cabin: cabin)?.id == 0)
        precondition(MimiFloor.invitationFloor(among: displays, previous: 8, pointer: pointer, cabin: nil)?.id == 1)
        var contactCount = 0
        var trips = 0
        for floor in displays {
            let end = floor.center
            let still = MimiCenterWalk(from: end, to: end, turning: false)
            precondition(still.duration == 0 && still.gait(at: 0).amount == 0 && still.point(at: 42) == end)
            for dx in 0...2 {
                for dy in 0...2 where dx != 1 || dy != 1 {
                    let start = floor.resolve(MimiSpot(display: floor.id, x: Double(dx)/2, y: Double(dy)/2))
                    let walk = MimiCenterWalk(from: start, to: end, turning: true)
                    precondition(walk.point(at: 0) == start && walk.point(at: walk.duration) == end)
                    precondition(walk.duration < 5.1 && walk.gait(at: walk.duration + 0.7).amount == 0)
                    for rate in [24, 30, 60] {
                        var previous = start
                        var prior = MimiGait()
                        for idx in 1...Int(ceil(walk.duration * Double(rate))) {
                            let t = Double(idx) / Double(rate)
                            let now = walk.point(at: t)
                            let gait = walk.gait(at: t)
                            precondition(hypot(end.x-now.x, end.y-now.y) <= hypot(end.x-previous.x, end.y-previous.y) + 1e-7)
                            precondition(floor.visible.contains(CGRect(origin: now, size: size)))
                            if prior.amount == 1 && gait.amount == 1 {
                                for fore in [false, true] {
                                    for near in [false, true] {
                                        let a = prior.foot(fore: fore, near: near)
                                        let b = gait.foot(fore: fore, near: near)
                                        if a.lift != 0 || b.lift != 0 { continue }
                                        let slipX = now.x - previous.x + (b.x - a.x) * MimiGait.scale
                                        let slipY = now.y - previous.y - (b.depth - a.depth) * MimiGait.scale
                                        precondition(hypot(slipX, slipY) < 0.00001, "Planted paw slid on the desktop")
                                        contactCount += 1
                                    }
                                }
                            }
                            previous = now
                            prior = gait
                        }
                        precondition(previous == end)
                        trips += 1
                    }
                }
            }
        }
        precondition(contactCount > 5000 && trips == 72)
        print("Center walk: \(trips) trips at 24/30/60 Hz, \(contactCount) planted paws, work display lock and fallback passed")
    }

    /// Draw past the actual window bounds. Any opaque ear, tail or paw
    /// outside the inset tile would be cropped by the desktop panel.
    static func checkSilhouettes() throws {
        let pad = 8.0
        let w = size.width + pad * 2
        let h = size.height + pad * 2
        let frame = Canvas { context, _ in
            for column in 0..<8 {
                let angle = Double(column) * .pi / 4
                let offset = CGPoint(x: 1020 * cos(angle), y: 1020 * sin(angle))
                let walk = MimiCenterWalk(from: .zero, to: offset, turning: false)
                for row in 0..<5 {
                    let t = 1.2 + Double(row) / 20
                    let gait = walk.gait(at: t)
                    let cat = MimiDrawing(pose: .watching, time: t, elapsed: 0,
                                          gaze: CGPoint(x: cos(angle), y: -sin(angle)), gait: gait)
                    cat.drawDesktop(MSketch(g: context).joint(
                        w * Double(column) + pad + size.width / 2 - 3,
                        h * Double(row) + pad + size.height - 7, 0, MimiGait.scale))
                }
            }
        }.frame(width: w * 8, height: h * 5)
        let renderer = ImageRenderer(content: frame)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
        var outside = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let localX = x % Int(w) - Int(pad)
                let localY = y % Int(h) - Int(pad)
                if localX >= 0 && localX < Int(size.width) && localY >= 0 && localY < Int(size.height) { continue }
                if (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 { outside += 1 }
            }
        }
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "Checks/desktop-approach.png"))
        print("Center walk: eight directions, 40 silhouettes, opaque pixels outside window", outside)
        precondition(outside == 0)
    }

    static func render(store: DeskStore, gaze: MimiGaze, cue: MimiStandCue) throws {
        let poseTimes: [(Double, MimiPose)] = [(0.15, .watching), (1.65, .bat), (3.5, .stretch), (6, .waiting)]
        for (offset, pose) in poseTimes {
            let stamp = cue.arrival.addingTimeInterval(offset)
            precondition(cue.action(at: stamp, reduced: false).pose == pose)
            precondition(cue.action(at: stamp, reduced: true).pose == .waiting)
        }
        let quota = MimiQuota(source: .codex, updated: store.now, meters: [MimiMeter(kind: .credits, value: 120)])
        store.wallet = MimiWallet(status: .ready, rows: [quota], checked: store.now)
        precondition(store.quotaTag(at: store.now) != nil)
        let bounds = CGRect(x: 0, y: 0, width: size.width * 3 + 24, height: size.height + 20)
        let view = NSHostingView(
            rootView:
                HStack(spacing: 0) {
                    ForEach([1.65, 3.5, 6.0], id: \.self) { second in
                        CornerMimi(
                            store: store, gaze: gaze, arrival: cue.began.addingTimeInterval(-5),
                            snapshot: cue.arrival.addingTimeInterval(second))
                    }
                }.frame(width: bounds.width, height: bounds.height)
                .background(
                    LinearGradient(
                        colors: [Color(ink: 0x425C7B), Color(ink: 0x243654)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)))
        let panel = NSPanel(
            contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.alphaValue = 0
        panel.contentView = view
        view.frame = bounds
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let image = view.bitmapImageRepForCachingDisplay(in: bounds)!
        view.cacheDisplay(in: bounds, to: image)
        let scale = image.pixelsWide / Int(bounds.width)
        for i in 0..<3 {
            let center = (12 + 68 + 136 * i) * scale
            var warm = 0
            for y in (12 * scale)..<(28 * scale) {
                for x in (center - 43 * scale)..<(center + 43 * scale) {
                    let tone = image.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                    if tone.redComponent > 0.9 && tone.greenComponent > 0.78 && tone.blueComponent < 0.76 { warm += 1 }
                }
            }
            precondition(warm > 570 * scale * scale, "Walk invitation must displace balance and task badges")
        }
        try image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "Checks/desktop-stand.png"))
        panel.contentView = nil
        print(
            "Stand cue: raised paw, stretch, wait, reduced motion and rendered bubble over a live-style balance passed")
    }
}
