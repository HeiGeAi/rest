import AppKit
import SwiftUI

// Use the same @main, sampling callbacks and timer as the real app. Compile
// with -D INTEGRATION and no other test entry. No real data, input or audio.
struct MockEnvironmentSensor: EnvironmentSensing {
    func idleSeconds() -> TimeInterval { 0 }
    func shieldReason() -> ShieldReason? { nil }
    mutating func agentPulse(now: Date, idleSeconds: TimeInterval) -> AgentPulse { .idle }
}

@MainActor func runIntegrationSuite(_ app: AppController) {
    app.statusItem.isVisible = false
    DispatchQueue.main.async {
        let store = app.store
        let desk = app.desktop
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        precondition(store.folder.lastPathComponent.hasPrefix("XiaoXieV2Checks-"))
        defer {
            app.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            NSApp.delegate = nil
            try! FileManager.default.removeItem(at: store.folder)
            NSApp.terminate(nil)
        }
        let first = store.now
        let screen = NSScreen.main ?? NSScreen.screens.first!
        let index = NSScreen.screens.firstIndex(of: screen)!
        store.updateConfig {
            $0.watchOrca = true
            $0.quotaMode = .desktop
            $0.enableHotKeys = false
            $0.bedtimeEnabled = false
            $0.sitTargetMinutes = 15
            $0.useFloatingCard = true
            $0.desktopMode = .stroll
            // Deliberately place Mimi underneath the card's usual top-right corner.
            $0.desktopSpot = MimiSpot(display: index, x: 0.97, y: 0.97)
        }
        let preference = store.config
        for minute in 1...14 { store.sample(now: first.addingTimeInterval(Double(minute) * 60), idle: 0) }
        store.sample(now: first.addingTimeInterval(890), idle: 0)
        let pet = desk.panel!
        let place = pet.frame
        if CommandLine.arguments.contains("preview") {
            let floor = MimiFloor(id: index, visible: screen.visibleFrame, size: pet.frame.size)
            verifyPreview(app, floor: floor, first: first)
            return
        }
        let meter = MimiMeter(kind: .credits, value: 72)
        let row = MimiQuota(source: .codex, updated: store.now, meters: [meter])
        store.wallet = MimiWallet(status: .ready, rows: [row], checked: store.now)
        let tag = CGPoint(x: place.midX, y: place.maxY - 9)
        for (offset, point) in [(0.0, CGPoint.zero), (0.06, tag), (0.55, tag)] {
            desk.tick(mouse: point, at: Date(), uptime: offset, store: store, reduced: false)
        }
        precondition(desk.gaze.readingQuota && desk.quotaHover.panel?.isVisible == true)
        store.sample(now: first.addingTimeInterval(903), idle: 13)
        precondition(store.awaitingStand && store.activeNudge == .naturalPause)
        guard let card = app.hud.panel, let began = desk.gaze.cue?.began else {
            fatalError("Expected initial reminder")
        }
        precondition(!card.frame.intersects(place) && card.alphaValue == 0 && card.isVisible)
        precondition(!desk.gaze.readingQuota && desk.quotaHover.panel == nil)
        precondition(desk.contextMenu(store).items.contains { $0.title == "Orca 账户余额" })
        print("Natural pause: active balance hover closed, right-click balance retained, card and cat disjoint")
        // The same timer and frame pacing used outside the integration
        // harness, with an injected cursor instead of moving the user's.
        desk.startTracking(store: store) { tag }
        let start = ProcessInfo.processInfo.systemUptime
        let floor = MimiFloor(id: index, visible: screen.visibleFrame, size: pet.frame.size)
        let destination = floor.center
        precondition(pet.frame == place && desk.gaze.cue!.walk?.destination == destination)
        var last = 0
        var distance = hypot(place.minX - destination.x, place.minY - destination.y)
        let initial = distance
        var movingFrames = 0
        var arrived: Double?
        @MainActor func check() {
            precondition(desk.tracking && desk.panel === pet && pet.isVisible && pet.alphaValue == 0)
            precondition(!card.isVisible || !card.frame.intersects(pet.frame))
            let d = hypot(pet.frame.minX - destination.x, pet.frame.minY - destination.y)
            precondition(d <= distance && screen.visibleFrame.contains(pet.frame))
            if d < distance && d > 0 { movingFrames += 1 }
            if d == 0 && arrived == nil {
                arrived = Date().timeIntervalSince(began)
                precondition(movingFrames > 10 && arrived! <= 5.5)
            }
            distance = d
            precondition(desk.gaze.cue?.began == began && store.config == preference)
            precondition(!NSApp.isActive && !pet.isKeyWindow && !pet.isMainWindow)
            precondition(desk.quotaHover.panel == nil && store.state.petCountToday == 0)
        }
        check()
        while app.hud.panel != nil && ProcessInfo.processInfo.systemUptime - start < 26 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.025))
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            if Int(elapsed) > last {
                last = Int(elapsed)
                store.sample(now: first.addingTimeInterval(903 + Double(last)), idle: 0)
            }
            check()
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        precondition(elapsed > 17.5 && app.hud.panel == nil && !card.isVisible)
        precondition(distance == 0 && desk.gaze.walkClock == nil)
        print("Walked to center: \(Int(initial))pt in \(String(format:"%.2f",arrived!))s, \(movingFrames) moving frames, no overlap")
        store.sample(now: first.addingTimeInterval(964), idle: 0)
        check()
        print(
            "Automatic card expiry after \(String(format:"%.2f",elapsed)) seconds: same visible cat at 61s, no timer restart"
        )
        store.snooze(minutes: 1)
        precondition(desk.visible && desk.gaze.cue == nil && store.pausedUntil != nil)
        precondition(pet.frame == place && store.config == preference)
        store.sample(now: first.addingTimeInterval(1026), idle: 15)
        precondition(desk.gaze.cue != nil && store.awaitingStand && app.hud.panel != nil)
        store.sample(now: first.addingTimeInterval(1116), idle: 105)
        precondition(app.hud.panel == nil && desk.gaze.cue == nil && store.todayStats.standCount == 1)
        store.sample(now: first.addingTimeInterval(1121), idle: 0)
        precondition(desk.visible && store.state.petCountToday == 0 && store.todayStats.standCount == 1)
        precondition(!NSApp.isActive && NSApp.keyWindow == nil)
        print(
            "Snooze, re-invite, 105s one break and return verified. Activation events 0, frontmost unchanged",
            front == NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
}

/// Run with the "preview" argument to exercise settings, painting and
/// reopening a popover in mid-walk without taking over the desktop.
@MainActor private func verifyPreview(_ app: AppController, floor: MimiFloor, first: Date) {
    let store = app.store
    let desk = app.desktop
    let preference = store.config
    let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    let pet = desk.panel!
    let place = pet.frame
    let before = store.sitSeconds
    let events = store.todayStats.standCount
    let tokens = store.state.rewardCredits
    let destination = floor.center
    precondition(!store.awaitingStand && before < 900 && pet.alphaValue == 0)
    let began = Date()
    app.triggerPreview()
    precondition(app.hud.isPreviewing && desk.gaze.walkClock != nil && desk.gaze.cue!.level == .gentleCard)
    desk.startTracking(store: store) { CGPoint(x: -5000, y: -5000) }
    var reached = false
    // Inspect the transparent test view only. Sample silhouettes in
    // panel-local coordinates, so a static cutout would fail this test.
    var footprints = Set<[Bool]>()
    let walk = desk.gaze.cue!.walk!
    let movingTimes = (0..<10).map {
        walk.departure + (walk.duration - walk.departure) * (0.14 + 0.067 * Double($0))
    }
    let drawTimes = movingTimes + [walk.duration + 1.15, walk.duration + 3.05, 9.6]
    var pictureIndex = 0
    @MainActor func inspectFrame() {
        let art = pet.contentView!
        art.layoutSubtreeIfNeeded()
        art.displayIfNeeded()
        let pixels = art.bitmapImageRepForCachingDisplay(in: art.bounds)!
        art.cacheDisplay(in: art.bounds, to: pixels)
        let scale = pixels.pixelsWide / Int(pet.frame.width)
        var gold = 0
        for y in (2 * scale)..<(18 * scale) {
            for x in ((68-42) * scale)..<((68+42) * scale) {
                guard let color = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if color.alphaComponent > 0.85 && color.redComponent > 0.9
                    && color.greenComponent > 0.78 && color.blueComponent < 0.76 { gold += 1 }
            }
        }
        var footprint: [Bool] = []
        for y in (78 * scale)..<(106 * scale) {
            for x in (15 * scale)..<(120 * scale) {
                footprint.append((pixels.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.85)
            }
        }
        if !reached { footprints.insert(footprint) }
        let area = gold / (scale * scale)
        precondition(reached ? area > 540 : area < 125)
        pictureIndex += 1
    }
    var steps = 0
    var lastPoint = place.origin
    while app.hud.isPreviewing && Date().timeIntervalSince(began) < 14 {
        RunLoop.current.run(until: Date().addingTimeInterval(0.027))
        guard let card = app.hud.panel else { break }
        precondition(pet.alphaValue == 0 && card.alphaValue == 0 && pet.isVisible)
        precondition(!card.frame.intersects(pet.frame) && !store.awaitingStand)
        precondition(!NSApp.isActive && NSApp.keyWindow == nil)
        let p = pet.frame.origin
        if lastPoint != p { steps += 1 }
        if reached { precondition(p == destination) }
        if p == destination && desk.gaze.walkClock == nil { reached = true }
        lastPoint = p
        if pictureIndex < drawTimes.count && Date().timeIntervalSince(began) >= drawTimes[pictureIndex] { inspectFrame() }
    }
    let elapsed = Date().timeIntervalSince(began)
    precondition(pictureIndex == drawTimes.count && footprints.count >= 7)
    print("Native moving panel: distinct paw silhouettes", footprints.count, "out of 10, no bubble before arrival, bubble after arrival")
    precondition(reached && steps > 15 && elapsed > 9.5 && elapsed < 11.5 && !app.hud.isPreviewing)
    precondition(pet.frame == place && store.config == preference && desk.gaze.cue == nil)
    precondition(store.sitSeconds == before && store.todayStats.standCount == events && store.state.rewardCredits == tokens)
    print("10 second real preview: elapsed \(String(format:"%.2f",elapsed))s, \(steps) visible steps, centered, auto-closed, original spot and counters restored, no key window.")
    store.sample(now: first.addingTimeInterval(903), idle: 13)
    precondition(store.awaitingStand && store.activeNudge == .naturalPause)
    let cue = desk.gaze.cue!
    let midway = cue.began.addingTimeInterval(cue.walk!.duration * 0.58)
    desk.tick(mouse: .zero, at: midway, uptime: 100, store: store, reduced: false)
    let mid = pet.frame
    precondition(mid != place && mid.origin != destination)
    store.panelVisible = true
    desk.sync(store, covered: false)
    precondition(desk.panel == nil && !desk.tracking)
    store.panelVisible = false
    desk.sync(store, covered: false)
    precondition(desk.gaze.cue?.began == cue.began && desk.panel?.frame == mid)
    desk.tick(mouse: .zero, at: cue.arrival, uptime: 105, store: store, reduced: false)
    precondition(desk.panel?.frame.origin == destination)
    store.panelVisible = true
    desk.sync(store, covered: false)
    precondition(!desk.visible && !desk.tracking)
    store.snooze(minutes: 1)
    store.panelVisible = false
    desk.sync(store, covered: false)
    precondition(desk.gaze.cue == nil && desk.panel?.frame == place)
    store.sample(now: first.addingTimeInterval(966), idle: 15)
    precondition(store.awaitingStand && desk.gaze.cue?.began != cue.began && desk.gaze.walkClock != nil)
    precondition(!NSApp.isActive && NSApp.keyWindow == nil && store.state.rewardCredits == tokens)
    print("In-flight popover close, snooze in panel and next reminder all passed. Frontmost unchanged", front == NSWorkspace.shared.frontmostApplication?.processIdentifier)
}
