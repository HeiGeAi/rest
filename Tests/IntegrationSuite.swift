import AppKit
import SwiftUI

struct MockEnvironmentSensor: EnvironmentSensing {
    var idle: TimeInterval = 0
    var shield: ShieldReason? = nil
    var pulse: AgentPulse = .idle

    func idleSeconds() -> TimeInterval { idle }
    func shieldReason() -> ShieldReason? { shield }
    mutating func agentPulse(now: Date, idleSeconds: TimeInterval) -> AgentPulse { pulse }
}

@MainActor
private func verifyBackwardCompatibleMigrations() {
    let fm = FileManager.default

    // 1. Seamless v2 to current migration
    let migV2Dir = fm.temporaryDirectory.appendingPathComponent(
        "XiaoXieV2MigrateCheck-\(UUID().uuidString)", isDirectory: true)
    try! fm.createDirectory(at: migV2Dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: migV2Dir) }

    let v2Payload = """
        {
            "version":2, "config":{"sitTargetMinutes":30}, "currentSitSeconds":900,
            "days":{"2025-04-02":{"standCount":3,"activeSeconds":10800,"longestSitSeconds":2700}}
        }
        """
    try! v2Payload.data(using: .utf8)!.write(to: migV2Dir.appendingPathComponent("rhythm_v2.json"))

    let checkTime = Calendar.current.date(from: DateComponents(year: 2025, month: 4, day: 2, hour: 23, minute: 0))!
    let migratedV2 = DeskStore(folder: migV2Dir, now: checkTime)

    precondition(migratedV2.state.version == 4, "Expected seamless upgrade from v2 to v4 schema")
    precondition(migratedV2.config.mimiMode == true, "Expected default mimiMode == true after v2 upgrade")
    precondition(migratedV2.config.maxEscalation == 3, "Expected default maxEscalation == 3 after v2 upgrade")
    precondition(migratedV2.config.enableHotKeys == true, "Expected default enableHotKeys == true after v2 upgrade")
    precondition(migratedV2.config.gameSoundEnabled == true, "Expected default gameSoundEnabled == true after upgrade")
    let sampleDay = migratedV2.state.days["2025-04-02"]
    precondition(
        sampleDay?.standCount == 3 && sampleDay?.activeSeconds == 10800 && sampleDay?.longestSitSeconds == 2700,
        "Expected 2025-04-02 synthetic v2 data preserved verbatim")
    precondition(migratedV2.state.rewardCredits == 0 && migratedV2.state.totalGodHandsWon == 0)

    // 2. Seamless v3 to current migration (clamping stacked credits > 1 down to 1 and preserving talismans & history)
    let migV3Dir = fm.temporaryDirectory.appendingPathComponent(
        "XiaoXieV3MigrateCheck-\(UUID().uuidString)", isDirectory: true)
    try! fm.createDirectory(at: migV3Dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: migV3Dir) }

    let v3Payload = """
        {
            "version":3, "rewardCredits":7, "unlockedTalismans":["royal_spade_flush"],
            "days":{
                "2025-04-02":{"standCount":6,"activeSeconds":16200,"longestSitSeconds":3000},
                "2025-04-03":{"standCount":1,"activeSeconds":3600,"longestSitSeconds":2100}
            }
        }
        """
    try! v3Payload.data(using: .utf8)!.write(to: migV3Dir.appendingPathComponent("rhythm_v2.json"))

    let checkTime20 = Calendar.current.date(from: DateComponents(year: 2025, month: 4, day: 3, hour: 12, minute: 30))!
    let migratedV3 = DeskStore(folder: migV3Dir, now: checkTime20)
    precondition(
        migratedV3.state.rewardCredits == 1, "Expected v3 stacked credits clamped strictly to 1 non-stacking ticket")
    precondition(migratedV3.config.gameSoundEnabled == true, "Expected v3 missing gameSoundEnabled decoded as true")
    precondition(migratedV3.state.tableRecords.isEmpty && migratedV3.state.bestSingleSlap == 0)
    precondition(migratedV3.state.unlockedTalismans.contains("royal_spade_flush"))
    precondition(
        migratedV3.state.days["2025-04-02"]?.standCount == 6 && migratedV3.state.days["2025-04-03"]?.standCount == 1,
        "Expected 2025-04-02 and 2025-04-03 history preserved verbatim")
}

@MainActor
private func verifyArcadeAudioAutoMuteGate(_ store: DeskStore, at baseTime: Date) {
    // Verify in-memory WAV synthesizer header integrity
    let wav = ArcadeAudio.synthesizedWAVData(for: .moon)
    precondition(wav.count > 44, "Expected synthesized PCM WAV payload")
    let riff = String(data: wav.subdata(in: 0..<4), encoding: .ascii)
    let wave = String(data: wav.subdata(in: 8..<12), encoding: .ascii)
    precondition(riff == "RIFF" && wave == "WAVE", "Expected valid RIFF/WAVE PCM header")

    var t = baseTime
    store.sample(now: t, idle: 1, shield: nil)
    precondition(store.config.gameSoundEnabled && !store.focusing && !store.isResting && !store.away)
    precondition(ArcadeAudio.shouldPlay(store: store) == true, "Expected sound allowed on active unshielded desk")

    // 1. Auto-mute on microphone active
    t = t.addingTimeInterval(5)
    store.sample(now: t, idle: 1, shield: .microphone)
    precondition(ArcadeAudio.shouldPlay(store: store) == false, "Must auto-mute during physical microphone use")

    // 2. Auto-mute on meeting/recording
    t = t.addingTimeInterval(5)
    store.sample(now: t, idle: 1, shield: .meetingOrRecording)
    precondition(ArcadeAudio.shouldPlay(store: store) == false, "Must auto-mute during meeting or recording")

    // 3. Auto-mute on fullscreen
    t = t.addingTimeInterval(5)
    store.sample(now: t, idle: 1, shield: .fullscreen)
    precondition(ArcadeAudio.shouldPlay(store: store) == false, "Must auto-mute during fullscreen presentation")

    // Clear shield -> back to playable
    t = t.addingTimeInterval(5)
    store.sample(now: t, idle: 1, shield: nil)
    precondition(ArcadeAudio.shouldPlay(store: store) == true)

    // 4. Auto-mute on Focus mode
    store.setFocus(minutes: 30)
    precondition(store.focusing && ArcadeAudio.shouldPlay(store: store) == false, "Must auto-mute during Focus mode")
    store.setFocus(minutes: 0)
    precondition(!store.focusing && ArcadeAudio.shouldPlay(store: store) == true)

    // 5. Auto-mute on Settings switch toggle
    store.updateConfig { $0.gameSoundEnabled = false }
    precondition(ArcadeAudio.shouldPlay(store: store) == false, "Must auto-mute when gameSoundEnabled is off")
    store.updateConfig { $0.gameSoundEnabled = true }
    precondition(ArcadeAudio.shouldPlay(store: store) == true)

    // 6. Auto-mute during guided rest
    store.startRest(customSeconds: 120)
    precondition(store.isResting && ArcadeAudio.shouldPlay(store: store) == false, "Must auto-mute during rest")
    store.cancelRest()
    precondition(!store.isResting && ArcadeAudio.shouldPlay(store: store) == true)
}

@MainActor
func runIntegrationSuite(_ app: AppController) {
    let store = app.store
    store.updateConfig {
        $0.useAgentWindow = true
        $0.watchOrca = true
        $0.quotaMode = .desktop
    }
    let originalFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier

    // AppKit can remember the visibility of the last unsigned test process.
    // Show this isolated test item only for the assertion, then hide it while simulating days.
    app.statusItem.isVisible = true
    precondition(app.statusItem.button?.image != nil, "Missing rendered menu item image")
    precondition(app.statusItem.isVisible, "The isolated status item must be displayable")
    app.statusItem.isVisible = false
    precondition(AppIdentity.name == "休息休息" && !AppIdentity.version.isEmpty)
    precondition(app.statusItem.button?.accessibilityLabel() == AppIdentity.name)
    precondition(app.statusItem.button?.toolTip?.hasPrefix(AppIdentity.name + " · ") == true)
    let productMenu = app.buildContextMenu()
    precondition(productMenu.item(withTag: 1)?.title == "打开休息休息")
    precondition(productMenu.item(withTag: 3)?.title == "退出休息休息")
    print("Product name, accessibility label, status tooltip and menu items passed")
    precondition(!app.popover.isShown && app.hud.panel == nil && !app.edgeAura.isVisible && !app.cabin.isVisible)
    precondition(NSApp.activationPolicy() == .accessory && !NSApp.isActive)

    if ProcessInfo.processInfo.environment["XIAOXIE_TEST_CONTROLS_ONLY"] == "1" {
        DispatchQueue.main.async {
            let date = Calendar.current.date(bySettingHour: 10, minute: 30, second: 0, of: Date())!
            exerciseControls(folder: store.folder.appendingPathComponent("motion-fixture"), now: date, motion: true)
            exerciseControls(folder: store.folder.appendingPathComponent("control-fixture"), now: date)
            if store.folder.lastPathComponent.hasPrefix("XiaoXieV2Checks-") {
                try? FileManager.default.removeItem(at: store.folder)
            }
            NSApp.terminate(nil)
        }
        return
    }
    verifyBackwardCompatibleMigrations()

    let fm = FileManager.default
    let checksDir = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Checks", isDirectory: true)
    try! fm.createDirectory(at: checksDir, withIntermediateDirectories: true)

    // 1. Seed 6 prior days of realistic workday history in the isolated temp folder
    let base = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15, minute: 36))!
    let mockHistory: [(Int, Int, Int, Int)] = [
        (-6, 5 * 3600 + 1200, 52 * 60, 5),
        (-5, 6 * 3600 + 600, 44 * 60, 6),
        (-4, 7 * 3600 + 1800, 68 * 60, 4),
        (-3, 6 * 3600, 42 * 60, 7),
        (-2, 5 * 3600 + 2400, 45 * 60, 6),
        (-1, 6 * 3600 + 2100, 41 * 60, 6),
    ]
    for (offset, activeSec, longestSec, stands) in mockHistory {
        let dayStart = Calendar.current.date(byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: base))!
            .addingTimeInterval(9 * 3600 + 30 * 60)
        var t: TimeInterval = 0
        store.sample(now: dayStart, idle: 0)
        for s in 0..<stands {
            let chunk = s == 0 ? longestSec : max(600, (activeSec - longestSec) / max(1, stands - 1))
            for _ in 0..<(chunk / 60) {
                t += 60
                store.sample(now: dayStart.addingTimeInterval(t), idle: 0)
            }
            store.startRest(customSeconds: 120)
            t += 120
            store.sample(now: dayStart.addingTimeInterval(t), idle: 120)
        }
    }

    // Notice: even after 34 historical guided breaks without playing, non-stacking cap holds rewardCredits <= 1!
    precondition(store.state.rewardCredits <= 1, "Non-stacking ticket cap must prevent credit accumulation across breaks")
    store.sample(now: store.now.addingTimeInterval(2), idle: 0)
    if store.claimRoundTicket() {
        store.recordArcadeFinish(tableID: "", score: 0, bestSlapInRun: 0, medalIDs: [])
    }
    precondition(store.state.rewardCredits == 0 && !store.hasTicket)

    // 2. Simulate today's morning blocks on 2026-12-20
    let dayStart = Calendar.current.startOfDay(for: base)
    var cursor = dayStart.addingTimeInterval(8 * 3600 + 55 * 60)  // 08:55
    store.sample(now: cursor, idle: 0)
    verifyArcadeAudioAutoMuteGate(store, at: cursor)

    // Verify early 65s manual rest end counts standCount (>= 60s) WITHOUT farming an arcade ticket (< 120s)!
    cursor = dayStart.addingTimeInterval(9 * 3600 + 05 * 60)
    store.sample(now: cursor, idle: 0)
    store.startRest(customSeconds: 120)
    cursor = cursor.addingTimeInterval(65)
    store.sample(now: cursor, idle: 65)
    precondition(store.completeOrEndRest() == true, "65s rest should still count as a quick stand")
    precondition(store.todayStats.standCount == 1)
    precondition(
        store.state.rewardCredits == 0 && !store.hasTicket,
        "Short 65s manual end must NOT grant a 2-minute arcade ticket")

    // Block A (09:15 to 09:53): 36m Agent focus + full 120s break #1 -> earns 1 ticket
    cursor = dayStart.addingTimeInterval(9 * 3600 + 15 * 60)
    store.sample(now: cursor, idle: 0)
    for _ in 0..<36 {
        cursor = cursor.addingTimeInterval(60)
        store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Claude"))
    }
    cursor = cursor.addingTimeInterval(15)
    store.sample(now: cursor, idle: 15, agent: AgentPulse(busy: true, name: "Claude"))
    store.startRest(customSeconds: 120)
    cursor = cursor.addingTimeInterval(120)
    store.sample(now: cursor, idle: 120)
    cursor = cursor.addingTimeInterval(5)
    store.sample(now: cursor, idle: 1)
    precondition(store.todayStats.standCount == 2 && store.todayStats.agentBreaks == 1)
    precondition(store.state.rewardCredits == 1 && store.hasTicket)

    // Block B (10:00 to 10:54): 52m stretch WITHOUT claiming the previous ticket + full 120s break -> STILL capped at 1 ticket!
    cursor = dayStart.addingTimeInterval(10 * 3600)
    store.sample(now: cursor, idle: 0)
    for _ in 0..<52 {
        cursor = cursor.addingTimeInterval(60)
        store.sample(now: cursor, idle: 2)
    }
    // Verify ticket is hidden & unclaimable while actively resting!
    store.startRest(customSeconds: 120)
    precondition(
        !store.hasTicket && store.claimRoundTicket() == false,
        "Must block ticket access and claiming during active rest")
    cursor = cursor.addingTimeInterval(120)
    store.sample(now: cursor, idle: 120)
    cursor = cursor.addingTimeInterval(5)
    store.sample(now: cursor, idle: 1)
    precondition(store.todayStats.standCount == 3)
    precondition(
        store.state.rewardCredits == 1 && store.hasTicket,
        "Two unclaimed breaks in a row must strictly cap rewardCredits at 1")

    // Welcome and ticket are separate. Close and reopen to consume the second pass.
    let legacyTotal = store.state.totalGodHandsWon
    store.panelVisible = true
    store.tab = .rewards
    precondition(store.beginPondRound() && store.hasTicket && !store.beginPondRound())
    store.updatePond(score: 60, caught: 3, net: 3, chain: 1, moons: 0)
    store.tab = .today
    store.tab = .rewards
    precondition(store.beginPondRound() && !store.hasTicket)
    store.updatePond(score: 250, caught: 8, net: 4, chain: 5, moons: 1)
    store.panelVisible = false
    store.tab = .today
    precondition(store.state.pond.rounds == 2 && store.state.pond.best == 250 && store.todayStats.handsPlayed == 2)
    precondition(store.state.totalGodHandsWon == legacyTotal && store.state.rewardCredits == 0)

    // Offscreen render helpers (never ordered front, zero screen flash, zero focus change)
    let hostView = NSHostingView(rootView: RootPanelView(store: store))
    let panelRect = NSRect(origin: .zero, size: AppController.panelSize)
    let offscreenWin = NSPanel(
        contentRect: panelRect,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    offscreenWin.alphaValue = 0
    offscreenWin.contentView = hostView
    offscreenWin.setContentSize(panelRect.size)
    hostView.frame = panelRect

    func captureView<V: View>(_ root: V, size: NSSize, dark: Bool, to filename: String) {
        let wrapped = root.environment(\.colorScheme, dark ? .dark : .light)
        let view = NSHostingView(rootView: wrapped)
        let win = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        win.alphaValue = 0
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.appearance = appearance
        view.appearance = appearance
        win.contentView = view
        view.frame = NSRect(origin: .zero, size: size)
        RunLoop.current.run(until: Date().addingTimeInterval(0.16))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        if filename == "desktop-progress.png" || filename == "desktop-waiting.png" {
            let tone = rep.colorAt(x: rep.pixelsWide/2, y: rep.pixelsHigh*4/112)!.usingColorSpace(.sRGB)!
            precondition(tone.blueComponent < 0.38 && tone.greenComponent > tone.redComponent,
                         "Missing task capsule")
        }
        let png = rep.representation(using: .png, properties: [:])!
        try! png.write(to: checksDir.appendingPathComponent(filename))
    }

    func capturePanel(_ name: String, tab: PanelTab, dark: Bool = false) {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        offscreenWin.appearance = appearance
        hostView.appearance = appearance
        store.tab = tab
        RunLoop.current.run(until: Date().addingTimeInterval(0.16))
        hostView.layoutSubtreeIfNeeded()
        hostView.displayIfNeeded()
        let rep = hostView.bitmapImageRepForCachingDisplay(in: panelRect)!
        hostView.cacheDisplay(in: panelRect, to: rep)
        try! rep.representation(using: .png, properties: [:])!
            .write(to: checksDir.appendingPathComponent("\(name).png"))
    }

    DispatchQueue.main.async {
        // 3. Block C (11:15 to 11:53): Verify 105s ZERO-CLICK HANDS-OFF AUTO-STAND + AgentFinishedDuringRest + Reward Toast
        cursor = dayStart.addingTimeInterval(11 * 3600 + 15 * 60)
        store.sample(now: cursor, idle: 0)
        for _ in 0..<36 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Codex"))
        }
        cursor = cursor.addingTimeInterval(15)
        store.sample(now: cursor, idle: 15, agent: AgentPulse(busy: true, name: "Codex"))
        precondition(store.activeNudge == .agentWindow && store.awaitingStand)
        precondition(store.escalation == .gentleCard)
        guard let nudge = app.hud.panel, let waiting = app.desktop.panel else {
            fatalError("An Agent break must show both the floating card and desktop Mimi")
        }
        precondition(waiting.isVisible && !nudge.frame.intersects(waiting.frame))
        precondition(!waiting.canBecomeKey && !NSApp.isActive)
        app.hud.hide()

        cursor = cursor.addingTimeInterval(30)
        store.sample(now: cursor, idle: 45, agent: .finished("Codex"))
        precondition(store.autoStandProgressSeconds == 45, "Expected live hands-off counter at 45s")
        precondition(app.desktop.panel === waiting && waiting.isVisible && app.desktop.gaze.cue != nil,
                     "The card expired but Mimi must stay")
        precondition(store.agentFinishedDuringRest == "Codex", "Expected Agent finished watch to latch Codex")

        cursor = cursor.addingTimeInterval(60)
        store.sample(now: cursor, idle: 105, agent: .idle)
        precondition(
            store.todayStats.standCount == 4 && store.todayStats.agentBreaks == 2,
            "105s hands-off should record a qualified Agent break")
        precondition(store.sitSeconds == 0 && store.escalation == .none)
        precondition(store.state.rewardCredits == 1 && store.justEarnedReward)

        // Returning is acknowledged quietly, without a promotional overlay.
        cursor = cursor.addingTimeInterval(10)
        store.sample(now: cursor, idle: 1, agent: .idle)
        precondition(app.hud.panel == nil && !NSApp.isActive)
        precondition(store.moment?.pose == .welcome, "Expected a quiet greeting")
        precondition(app.desktop.visible)
        guard let corner = app.desktop.panel else { fatalError("Missing desktop pet") }
        precondition(!corner.canBecomeMain && !corner.canBecomeKey && corner.ignoresMouseEvents)
        precondition(corner.styleMask.contains(.nonactivatingPanel) && !corner.isKeyWindow)
        captureView(
            CornerMimi(store: store, gaze: MimiGaze(), arrival: Date(), still: .welcome)
                .background(Color(ink: 0x334C5A)), size: DesktopMimiController.panelSize, dark: true, to: "corner-mimi.png")
        capturePanel("home-return", tab: .today)
        let distant = Date().addingTimeInterval(-2)
        for (i, side) in [-1.0, 1.0].enumerated() {
            app.desktop.hover(dx: side * 1620, dy: -390, at: distant.addingTimeInterval(0.65 * Double(i)), store: store)
            let look = app.desktop.gaze.sight
            precondition(look.eyes.x * side > 0.9 && look.head.y < -0.15)
            precondition(store.state.petCountToday == 0 && corner.ignoresMouseEvents && !corner.canBecomeKey)
            captureView(
                CornerMimi(store: store, gaze: app.desktop.gaze, arrival: Date(), still: .curious)
                    .background(Color(ink: 0x334C5A)), size: DesktopMimiController.panelSize, dark: true,
                to: side < 0 ? "corner-look-left.png" : "corner-look-right.png")
        }
        print("Distant desktop gaze, click-through and unchanged count passed")
        let enable = app.buildContextMenu().item(withTag:8)!
        app.handleMenuAction(enable)
        let restore = app.buildContextMenu().item(withTag:8)!
        precondition(store.config.passThrough && restore.title == "恢复桌面拖动")
        app.handleMenuAction(restore)
        precondition(!store.config.passThrough)
        print("Status bar can restore desktop drag without clicking the pet")
        let pointerTime = Date().addingTimeInterval(-0.41)
        for offset in [0.0, 0.2, 0.35, 0.9, 1.4, 2.8] {
            app.desktop.hover(dx: 1, dy: 2, at: pointerTime.addingTimeInterval(offset), store: store)
            precondition(store.state.petCountToday == (offset < 0.32 ? 0 : 1))
        }
        precondition(store.state.petCountToday == 1)
        captureView(
            CornerMimi(store: store, gaze: MimiGaze(), arrival: Date().addingTimeInterval(-1.5))
                .background(Color(ink: 0x334C5A)), size: DesktopMimiController.panelSize, dark: true, to: "pet-corner.png")
        app.desktop.hover(dx: 99, dy: 20, at: pointerTime.addingTimeInterval(3), store: store)
        for offset in [3.1, 4.0] {
            app.desktop.hover(dx: 0, dy: 0, at: pointerTime.addingTimeInterval(offset), store: store)
        }
        precondition(store.state.petCountToday == 2)
        for (i, x) in [-20.0, 2, 26, 0, -20].enumerated() {
            app.desktop.hover(dx: x, dy: 0, at: pointerTime.addingTimeInterval(4.4 + Double(i) * 0.12), store: store)
        }
        precondition(store.state.petCountToday == 3, "Rub again without first moving off the desktop cat")
        precondition(!corner.canBecomeKey && corner.ignoresMouseEvents)
        let originalX = corner.frame.minX
        store.updateConfig {
            $0.desktopLeft = true
            $0.desktopMode = .always
        }
        precondition(corner.frame.minX < originalX)
        store.updateConfig { $0.desktopMode = .off }
        precondition(!app.desktop.visible && store.canPlayWithMimi)
        store.updateConfig {
            $0.desktopMode = .always
            $0.desktopLeft = false
        }
        for shield in [ShieldReason.fullscreen, .meetingOrRecording, .microphone] {
            precondition(app.desktop.visible)
            cursor = cursor.addingTimeInterval(1)
            store.sample(now: cursor, idle: 1, shield: shield)
            precondition(!app.desktop.visible && !store.hasTicket)
            cursor = cursor.addingTimeInterval(1)
            store.sample(now: cursor, idle: 1)
        }
        store.setFocus(minutes: 30)
        precondition(!app.desktop.visible)
        store.setFocus(minutes: 0)
        precondition(app.desktop.visible && !NSApp.isActive)
        store.updateConfig { $0.desktopMode = .occasional }
        cursor = cursor.addingTimeInterval(14)
        store.sample(now: cursor, idle: 2)
        precondition(!app.desktop.visible)

        let savedMinutes = store.sitSeconds
        app.triggerPreview()
        precondition(app.hud.isPreviewing && app.desktop.gaze.cue?.level == .gentleCard)
        precondition(app.desktop.visible && !app.hud.panel!.frame.intersects(app.desktop.panel!.frame))
        precondition(!store.awaitingStand && store.sitSeconds == savedMinutes)
        app.hud.hide()
        store.onUpdateUI?()
        precondition(app.desktop.gaze.cue == nil)
        app.previewCabin()
        precondition(app.cabin.isPreviewing && app.desktop.gaze.cue?.level == .breathingCabin)
        app.cabin.hide()
        app.cabin.onDismissPreview?()
        precondition(app.desktop.gaze.cue == nil && !store.awaitingStand && store.sitSeconds == savedMinutes)
        print("Preview: both reminder previews exercise desktop Mimi without changing the timer")
        store.petMimi()
        store.petMimi()
        precondition(store.state.petCountToday == 5)
        precondition(store.state.pond.moons == 1 && store.canFish)
        capturePanel("pond-keepsake", tab: .today)
        let bowl = NSBitmapImageRep(data: try! Data(contentsOf: checksDir.appendingPathComponent("pond-keepsake.png")))!
        let gems = countGoldInBowl(bowl)
        print("Visible gold in the room bowl", gems)
        precondition(gems > 25)
        capturePanel("pond-ready", tab: .rewards)
        capturePanel("pond-dark", tab: .rewards, dark: true)
        let book = store.state.pond
        var sample = MoonPond(seed: 9)
        @MainActor func capturePond(_ name: String, dark: Bool = false) {
            captureView(RootPanelView(store: store, gamePreview: sample),
                        size: AppController.panelSize, dark: dark, to: "pond-" + name + ".png")
        }
        func aim(_ x: Double,_ y: Double,_ radius: Double) {
            for i in 0...35 {
                let angle = Double(i)/39 * Double.pi*2
                let pt = CGPoint(x: x + radius*cos(angle),y: y + radius*sin(angle))
                if i == 0 { sample.press(pt) } else { sample.drag(pt) }
            }
        }
        aim(111,135,63)
        capturePond("net")
        sample.release(at:sample.net!.tip) { true }
        sample.advance(0.21)
        capturePond("splash")
        let thorn = sample.fish.first { $0.kind == .thorn }!.point
        aim(thorn.x,thorn.y,34)
        capturePond("warning",dark:true)
        sample.release(at:sample.net!.tip) { false }
        sample.advance(0.21)
        capturePond("burst")
        for _ in 0..<4 {
            let fish = sample.fish.first { $0.visible && $0.kind != .thorn }!
            sample.press(fish.point)
            sample.release(at:fish.point) { false }
            sample.advance(0.46)
        }
        precondition(sample.tide>0)
        capturePond("tide", dark: true)
        let moon = sample.fish.first { $0.kind == .moon }!
        sample.press(moon.point)
        sample.release(at:moon.point) { false }
        sample.advance(0.26)
        capturePond("moon")
        sample.advance(sample.remaining - 2.4)
        capturePond("last")
        sample.advance(2.5)
        capturePond("finish")
        capturePond("finish-dark",dark:true)
        precondition(store.state.pond == book && store.hasTicket)
        store.panelVisible = true
        precondition(store.beginPondRound())
        store.updatePond(score: 10, caught: 1, net: 1, chain: 1, moons: 0)
        store.endPondRound()
        store.panelVisible = false
        precondition(!store.hasTicket && !store.canFish)
        capturePanel("pond-book",tab:.rewards)

        // Clear agentFinishedDuringRest after 35s sitting
        cursor = cursor.addingTimeInterval(35)
        store.sample(now: cursor, idle: 2, agent: .idle)
        precondition(store.agentFinishedDuringRest == nil, "Expected agentFinishedDuringRest to auto-clear after 30s")

        // 4. Block D (13:10 to 14:17): Verify 3-TIER ESCALATION (L1 -> L2 55m Edge Aura -> L3 65m Cabin + 90s Auto-Unlock)
        cursor = dayStart.addingTimeInterval(13 * 3600 + 10 * 60)
        store.sample(now: cursor, idle: 0)
        for _ in 0..<55 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2)
        }
        precondition(store.sitMinutes == 55 && store.escalation == .edgeAura, "Expected L2 .edgeAura at 55m")
        precondition(
            app.edgeAura.isVisible && app.edgeAura.panel?.ignoresMouseEvents == true,
            "L2 Edge Aura must be visible and 100% click-through")
        precondition(!app.cabin.isVisible && !NSApp.isActive)
        precondition(app.desktop.visible && store.config.desktopMode == .occasional, "L2 must summon even a visiting cat")

        captureView(
            EdgeAuraPreviewView(store: store),
            size: NSSize(width: 460, height: 84),
            dark: true,
            to: "edge-aura.png"
        )

        // Verify Smart Shield immediately suppresses L2 escalation during microphone recording
        cursor = cursor.addingTimeInterval(30)
        store.sample(now: cursor, idle: 2, shield: .microphone)
        precondition(
            store.escalation == .none && !app.edgeAura.isVisible && !app.desktop.visible,
            "Smart Shield must suppress escalation during microphone use")
        cursor = cursor.addingTimeInterval(30)
        store.sample(now: cursor, idle: 2, shield: nil)
        precondition(store.escalation == .edgeAura && app.edgeAura.isVisible)

        let originalSpot = store.config.desktopSpot
        let screen = NSScreen.main ?? NSScreen.screens.first!
        let screenIndex = NSScreen.screens.firstIndex(of: screen)!
        let center = MimiSpot(display: screenIndex, x: 0.5, y: 0.5)
        store.updateConfig { $0.desktopSpot = center }
        let arrived = app.desktop.gaze.cue!.arrival.addingTimeInterval(1)
        app.desktop.tick(mouse: .zero, at: arrived, uptime: 300, store: store, reduced: false)
        let beforeCabin = app.desktop.panel!.frame
        // Advance to 65m -> triggers L3 Breathing Cabin
        for _ in 0..<9 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Codex"))
        }
        precondition(store.sitMinutes == 65 && store.escalation == .breathingCabin, "Expected L3 .breathingCabin at 65m")
        precondition(app.cabin.isVisible && !app.edgeAura.isVisible, "L3 Cabin should replace L2 Edge Aura")
        precondition(app.cabin.panel!.styleMask.contains(.nonactivatingPanel) && !NSApp.isActive)
        precondition(app.desktop.visible && !app.desktop.panel!.canBecomeKey, "L3 must keep the invitation on screen")
        let controls = app.cabin.cardFrame!
        precondition(beforeCabin.intersects(controls) && !app.desktop.panel!.frame.intersects(controls))
        precondition(store.config.desktopSpot == center, "Cabin avoidance must not rewrite the user's position")
        precondition(app.desktop.gaze.cue?.level == .breathingCabin)
        print("Desktop invitation: floating card, timeout, edge aura, microphone suppression and cabin passed")

        captureView(
            BreathingCabinView(store: store, isPreview: false),
            size: NSSize(width: 500, height: 358),
            dark: true,
            to: "breathing-cabin.png"
        )

        // Hold hands off for 90s inside L3 cabin -> auto-completes break & unlocks cabin!
        cursor = cursor.addingTimeInterval(90)
        store.sample(now: cursor, idle: 90, agent: AgentPulse(busy: true, name: "Codex"))
        precondition(store.todayStats.standCount == 5, "90s hands-off inside L3 cabin must auto-complete break")
        precondition(store.sitSeconds == 0 && store.escalation == .none && !app.cabin.isVisible)
        precondition(store.state.rewardCredits == 1)

        precondition(app.desktop.gaze.cue == nil && store.config.desktopSpot == center)
        store.updateConfig { $0.desktopSpot = originalSpot }
        // Return hands to input & keep ticket ready so Today panel shows live "咪咪捞月" companion pill!
        cursor = cursor.addingTimeInterval(10)
        store.sample(now: cursor, idle: 1)
        app.hud.hide()

        // 5. Block E (14:55 to 15:31): Sit 36m into Agent opportunistic window for flagship Today/Insights/Settings renders
        cursor = dayStart.addingTimeInterval(14 * 3600 + 55 * 60)
        store.sample(now: cursor, idle: 0)
        for _ in 0..<36 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Claude"))
        }
        cursor = cursor.addingTimeInterval(15)
        store.sample(now: cursor, idle: 15, agent: AgentPulse(busy: true, name: "Claude"))
        precondition(store.sitMinutes == 36 && store.activeNudge == .agentWindow)
        precondition(app.hud.panel != nil && !NSApp.isActive)

        // Render Today (Light & Dark), Insights (Light & Dark), Settings (Light & Dark)
        capturePanel("today", tab: .today, dark: false)
        capturePanel("today-dark", tab: .today, dark: true)
        capturePanel("insights", tab: .insights, dark: false)
        capturePanel("insights-dark", tab: .insights, dark: true)
        capturePanel("settings", tab: .settings, dark: false)
        capturePanel("settings-dark", tab: .settings, dark: true)

        store.updateConfig { $0.desktopMode = .stroll }
        captureView(
            RootPanelView(store: store, settingsPage: 1), size: AppController.panelSize, dark: false, to: "settings-mimi.png"
        )
        captureView(
            RootPanelView(store: store, settingsPage: 1), size: AppController.panelSize, dark: true, to: "settings-stroll-dark.png"
        )
        captureView(
            RootPanelView(store: store, settingsPage: 2), size: AppController.panelSize, dark: true,
            to: "settings-general.png")
        // Render only synthetic counts. This fixture never runs a local adapter.
        let aiFolder = store.folder.appendingPathComponent("desk-fixture", isDirectory:true)
        try! fm.createDirectory(at:aiFolder,withIntermediateDirectories:true)
        let afternoon=Calendar.current.date(bySettingHour:16,minute:14,second:0,of:base)!
        let ai=DeskStore(folder:aiFolder,now:afternoon)
        ai.sample(now:afternoon,idle:0)
        ai.updateConfig {
            $0.watchDSH=true
            $0.desktopSpot=MimiSpot(display:0,x:0.42,y:0.6)
        }
        ai.tab = .settings
        ai.lastBoardRefresh=afternoon
        ai.board=MimiBoard(orca:.init(online:true,groups:[
            MimiCounts(title:"Codex",busy:2,waiting:1),
            MimiCounts(title:"Claude",busy:2)
        ]),dsh:.init(online:true,phase:.thinking),notice:MimiSignal(source:"Codex",phase:.waiting,time:Date()))
        for dark in [false,true] {
            captureView(RootPanelView(store:ai,settingsPage:3),size:AppController.panelSize,dark:dark,
                        to:dark ? "settings-ai-dark.png" : "settings-ai.png")
        }
        captureView(RootPanelView(store:ai,settingsPage:1),size:AppController.panelSize,dark:false,to:"settings-spot.png")
        let demoGaze=MimiGaze()
        // Set the real stopped-walk pose so a wall-clock stretch or yawn
        // cannot hide the intentionally demonstrated signal.
        demoGaze.display(MimiStroll.Frame(x:0))
        @MainActor func aide(_ file:String) {
            captureView(CornerMimi(store:ai,gaze:demoGaze,arrival:Date().addingTimeInterval(-4)).background(Color(ink:0x395479)),
                size:DesktopMimiController.panelSize,dark:true,to:file+".png")
        }
        aide("desktop-waiting")
        ai.board.notice=nil
        ai.board.orca.groups[0].waiting=0
        aide("desktop-progress")
        demoGaze.play=MimiPlayFrame(offset:CGPoint(x:0,y:-10),lift:1,tilt:-6,holding:true,swing:-0.65)
        aide("desktop-pickup")
        ai.updateConfig {$0.watchDSH=false}
        ai.board=MimiBoard()
        captureView(RootPanelView(store:ai,settingsPage:3),size:AppController.panelSize,dark:false,to:"settings-ai-offline.png")

        // A separate synthetic household, never the active account.
        let sampleFolder = store.folder.appendingPathComponent("room-fixture", isDirectory: true)
        try! fm.createDirectory(at: sampleFolder, withIntermediateDirectories: true)
        let roomDate = Calendar.current.date(bySettingHour: 17, minute: 32, second: 0, of: base)!
        var fixture = PersistedState(version: 3)
        for i in 1...14 {
            let day = Calendar.current.date(byAdding: .day, value: -i, to: roomDate)!
            fixture.days[dayKey(day)] = DailyStats(activeSeconds: 10800, longestSitSeconds: 2110, standCount: 6)
        }
        fixture.days[dayKey(roomDate)] = DailyStats(activeSeconds: 9400, longestSitSeconds: 2070, standCount: 3)
        try! JSONEncoder().encode(fixture).write(to: sampleFolder.appendingPathComponent("rhythm_v2.json"))
        let home = DeskStore(folder: sampleFolder, now: roomDate)
        precondition(home.state.life.photoDays.count == 2 && home.state.life.hasTree)
        home.updateConfig { $0.arcadeEnabled = false }
        let scenes: [(MimiPose, String)] = [
            (.flop, "肚皮借你摸一下。"), (.climb, "原来你头顶长这样呀。"),
            (.box, "快递到了，拆开是我。"), (.eating, "这条鱼，头也归我。"),
        ]
        for (pose, words) in scenes {
            let m = MimiMoment(pose: pose, began: roomDate, words: words)
            captureView(
                RootPanelView(store: home, previewPose: m), size: AppController.panelSize, dark: false,
                to: "room-" + pose.rawValue + ".png")
        }
        captureView(
            MimiAlbum(store: home, close: {}).frame(width: 360, height: 448).background(BrandPalette.canvas(.light)),
            size: NSSize(width: 360, height: 448), dark: false, to: "album.png")
        home.updateConfig { $0.arcadeEnabled = true }
        home.sample(now: Calendar.current.date(bySettingHour: 23, minute: 35, second: 0, of: base)!, idle: 3)
        precondition(home.atBedtime && !home.allowsArcade && home.expression(at: home.now).pose == .pillow)
        captureView(RootPanelView(store: home), size: AppController.panelSize, dark: true, to: "room-bedtime.png")
        home.updateConfig { $0.mimiMode = false }
        captureView(RootPanelView(store: home), size: AppController.panelSize, dark: false, to: "quiet-dashboard.png")
        capturePoses()
        exerciseControls(folder: store.folder.appendingPathComponent("motion-fixture"), now: roomDate, motion: true)
        exerciseControls(folder: store.folder.appendingPathComponent("control-fixture"), now: roomDate)
        // Render Mimi Floating Nudge HUD visual check
        captureView(
            ZStack {
                Color(red: 0.14, green: 0.17, blue: 0.21)
                FloatingCardView(store: store, mode: .nudge(previewReason: nil))
            },
            size: NSSize(width: 396, height: 152),
            dark: true,
            to: "floating-mimi-nudge.png"
        )

        // Render Menu Bar Badges sheet (quiet and active modes)
        renderBadgeSheetV4(to: checksDir.appendingPathComponent("menubar-badges-v4.png"))

        // 6. Verify HotKeyManager toggle actions, context menu focus toggle, and sleep/wake observers
        app.hotKeys.triggerAction(id: HotKeyManager.restToggleID)
        precondition(store.isResting, "Ctrl+Opt+R hotkey action should start rest")
        precondition(!store.hasTicket, "hasTicket must drop to false while resting even with a saved credit")
        captureView(
            ZStack {
                Color(red: 0.14, green: 0.17, blue: 0.21)
                FloatingCardView(store: store, mode: .rest)
            },
            size: NSSize(width: 396, height: 110),
            dark: true,
            to: "floating-rest.png"
        )
        store.cancelRest()
        precondition(!store.isResting)

        app.hotKeys.triggerAction(id: HotKeyManager.focusToggleID)
        precondition(store.focusing && app.hud.panel == nil, "Ctrl+Opt+F hotkey action should enable 60m focus")
        app.hotKeys.triggerAction(id: HotKeyManager.focusToggleID)
        precondition(!store.focusing, "Second Ctrl+Opt+F hotkey action should disable focus")

        app.handleSleepEvent(Notification(name: NSWorkspace.screensDidSleepNotification))
        app.handleWakeEvent(Notification(name: NSWorkspace.screensDidWakeNotification))

        let unchanged = NSWorkspace.shared.frontmostApplication?.processIdentifier == originalFrontmost
        // The delegate fails on any activation, including a transient one.
        // The user can switch *other* apps during the 24-second live game.
        precondition(!NSApp.isActive && NSApp.keyWindow == nil)
        precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
        print("Foreground activation events received by test process: 0. No key window.")
        print("IntegrationSuite v\(AppIdentity.version) passed. Frontmost application unchanged: \(unchanged)")

        store.save(force: true)
        if store.folder.lastPathComponent.hasPrefix("XiaoXieV2Checks-") {
            try? fm.removeItem(at: store.folder)
        }
        NSApp.terminate(nil)
    }
}

@MainActor
private func renderBadgeSheetV4(to url: URL) {
    let samples: [(String, BadgeSpec)] = [
        ("日常专注 18m", BadgeSpec(style: .quietTemplate, progress: 40, text: "18m", symbol: nil)),
        ("收音免打扰", BadgeSpec(style: .quietTemplate, progress: 58, text: "26m", symbol: "mic.fill")),
        ("Agent 顺风窗", BadgeSpec(style: .emeraldPill, progress: 80, text: "趁空 36m", symbol: "bolt.fill")),
        ("休息倒计时", BadgeSpec(style: .emeraldPill, progress: 100, text: "1:42", symbol: "figure.walk")),
        ("超限待起身", BadgeSpec(style: .amberPill, progress: 100, text: "起身 55m", symbol: "figure.walk")),
        ("夜间收工线", BadgeSpec(style: .amberPill, progress: 100, text: "收工", symbol: "moon.stars.fill")),
    ]

    let view = HStack(spacing: 12) {
        ForEach(0..<samples.count, id: \.self) { idx in
            let item = samples[idx]
            VStack(spacing: 6) {
                Image(nsImage: MenuBarBadgeRenderer.render(item.1))
                Text(item.0)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color(red: 0.25, green: 0.29, blue: 0.34))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }
    .padding(14)
    .background(Color(red: 0.93, green: 0.94, blue: 0.95))

    let host = NSHostingView(rootView: view)
    let size = NSSize(width: 650, height: 86)
    let win = NSPanel(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    win.alphaValue = 0
    win.appearance = NSAppearance(named: .aqua)
    win.contentView = host
    host.frame = NSRect(origin: .zero, size: size)
    RunLoop.current.run(until: Date().addingTimeInterval(0.12))
    host.layoutSubtreeIfNeeded()
    host.displayIfNeeded()
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

@MainActor func capturePoses() {
    let atlas = Canvas { c, _ in
        for (i, pose) in MimiPose.allCases.enumerated() {
            let b = MSketch(g: c).joint(CGFloat(i % 5) * 230 + 115, CGFloat(i / 5) * 214 + 179)
            let cat = MimiDrawing(pose: pose, time: Double(i) * 0.81 + 0.62, elapsed: 0.9, gaze: .init(x: -0.26, y: 0))
            b.dot(0, 0, 65, 7, Color(ink: 0x831C08, 0.13))
            cat.draw(b)
            b.g.draw(Text(pose.rawValue).font(.system(size: 12)).foregroundColor(.brown), at: CGPoint(x: 0, y: 21))
        }
    }.frame(width: 1150, height: 856).background(Color(ink: 0xFFF6E3))
    let render = ImageRenderer(content: atlas)
    guard let frame = render.cgImage,
        let png = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])
    else { fatalError("no atlas") }
    try! png.write(to: URL(fileURLWithPath: "Checks/mimi-poses.png"))
}

// Private in-process UI fixture. Dispatch straight to this offscreen NSWindow only,
// with no event posted to the OS, no global monitors, no physical pointer change.
private final class HiddenControlPanel: NSPanel {
    var simulated = NSPoint(x: 187, y: 350)
    private(set) var reads = 0
    override var mouseLocationOutsideOfEventStream: NSPoint {
        reads += 1
        return simulated
    }
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }
}
private func countGoldInBowl(_ bowl: NSBitmapImageRep) -> Int {
    let scale = bowl.pixelsWide / 392
    var gems = 0
    for x in 338..<355 {
        for y in 262..<270 {
            if let c = bowl.colorAt(x: x * scale, y: y * scale)?.usingColorSpace(.sRGB),
               c.redComponent > 0.85 && c.greenComponent > 0.62 && c.blueComponent < 0.57 { gems += 1 }
        }
    }
    return gems
}
@MainActor private func exerciseControls(folder: URL, now: Date, motion: Bool = false) {
    let before = NSWorkspace.shared.frontmostApplication?.processIdentifier
    let size = AppController.panelSize
    let win = HiddenControlPanel(
        contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    win.alphaValue = 0
    win.isReleasedWhenClosed = false
    let store = DeskStore(folder: folder, now: now)
    store.startRest()
    store.sample(now: now.addingTimeInterval(121), idle: 121)
    store.sample(now: now.addingTimeInterval(122), idle: 0)
    store.panelVisible = true
    precondition(store.hasTicket && store.availableMeals == 1)
    let host = NSHostingView(rootView: PanelHost(store: store, panel: RootPanelView(store: store)))
    win.contentView = host
    win.orderFrontRegardless()
    defer {
        win.orderOut(nil)
        win.contentView = nil
    }
    host.layoutSubtreeIfNeeded()
    func settle(_ seconds: TimeInterval = 0.08) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
    func send(_ kind: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
        let location = CGPoint(x: x, y: size.height - y)
        win.simulated = location
        let event = NSEvent.mouseEvent(
            with: kind, location: location, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: win.windowNumber, context: nil, eventNumber: 1,
            clickCount: 1, pressure: 1)!
        win.sendEvent(event)
        settle(0.035)
        precondition(!NSApp.isActive && !win.isKeyWindow && !win.isMainWindow)
    }
    func click(_ x: CGFloat, _ y: CGFloat) {
        send(.leftMouseDown, x, y)
        send(.leftMouseUp, x, y)
        settle()
    }
    if motion {
        store.react(.curious, words: "你往哪儿移，我就往哪儿看。")
        func point(_ x: CGFloat, _ y: CGFloat) {
            win.simulated = NSPoint(x: x, y: size.height - y)
            settle(0.32)
        }
        @discardableResult func capture(_ name: String) -> NSBitmapImageRep {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let pixels = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: pixels)
            try! pixels.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Checks/\(name).png"))
            return pixels
        }
        func centre(_ rep: NSBitmapImageRep, x: Range<Int>, y: Range<Int>, matching: (CGFloat, CGFloat, CGFloat) -> Bool) -> CGPoint {
            let scale = rep.pixelsWide / Int(size.width)
            var n = 0, sumX = 0, sumY = 0
            for i in x {
                for j in y {
                    guard let c = rep.colorAt(x: i * scale, y: j * scale)?.usingColorSpace(.sRGB),
                        matching(c.redComponent, c.greenComponent, c.blueComponent) else { continue }
                    sumX += i
                    sumY += j
                    n += 1
                }
            }
            precondition(n > 16, "Missing coloured region")
            return CGPoint(x: Double(sumX) / Double(n), y: Double(sumY) / Double(n))
        }
        func face(_ name: String) -> CGPoint {
            centre(capture(name), x: 90..<327, y: 72..<210) { $0 < 0.46 && $1 < 0.29 && $2 < 0.27 }
        }
        func yarn(_ name: String) -> CGPoint {
            centre(capture(name), x: 62..<110, y: 96..<240) { r, g, b in
                r > 0.62 && r - g > 0.22 && abs(b - g) < 0.06 && b > 0.34
            }
        }
        settle(0.25)
        // Change only the position reported by this NSWindow. No clicks or hover events.
        point(-360, 107)
        let left = face("follow-left")
        point(732, 182)
        let right = face("follow-right")
        point(187, -460)
        let up = face("follow-up")
        point(187, 804)
        let down = face("follow-down")
        print("Visible gaze travel", Int(right.x - left.x), Int(down.y - up.y))
        precondition(right.x - left.x > 20 && down.y - up.y > 10)
        precondition(store.state.petCountToday == 0 && win.reads > 8)
        func pupils(_ rep: NSBitmapImageRep) -> Int {
            let scale = rep.pixelsWide / Int(size.width)
            var count = 0
            for x in 144..<230 where x < 178 || x > 196 {
                for y in 144..<184 {
                    guard let c = rep.colorAt(x: x * scale, y: y * scale)?.usingColorSpace(.sRGB) else { continue }
                    if c.redComponent < 0.31 && c.greenComponent < 0.20 && c.blueComponent < 0.20 { count += 1 }
                }
            }
            return count
        }
        let contactAt = ProcessInfo.processInfo.systemUptime
        point(187, 166)
        let open = capture("gaze-open")
        let control = countGoldInBowl(open)
        print("Before first moon fish, bowl reference", control)
        precondition(store.state.pond.moons == 0 && control < 15)
        let first = pupils(open)
        settle(0.20)
        let next = pupils(capture("gaze-near"))
        settle(max(0.02, 1.08 - (ProcessInfo.processInfo.systemUptime - contactAt)))
        let closedEyes = pupils(capture("gaze-blink"))
        print("Visible pupil samples, two baselines and slow blink", first, next, closedEyes)
        precondition(max(first, next) > 40 && closedEyes * 2 < max(first, next) && store.state.petCountToday == 0)
        send(.leftMouseDown, 188, 157)
        for x: CGFloat in [202, 231, 270, 312] { send(.leftMouseDragged, x, 143) }
        settle(0.14)
        let carried = face("carry-mimi")
        precondition(carried.x > 239 && store.state.petCountToday == 0)
        send(.leftMouseUp, 312, 143)
        settle(0.12)
        let landing = face("carry-landing")
        precondition(landing.x > 209 && store.state.petCountToday == 1)
        settle(0.62)
        point(187, 157)
        let returned = face("carry-return")
        precondition(returned.x < 211 && store.state.petCountToday == 1)
        send(.leftMouseDown, 300, 265)
        for x: CGFloat in [275, 231, 170, 124, 85] { send(.leftMouseDragged, x, 88 + x * 0.4) }
        settle(0.15)
        let held = yarn("toy-held")
        precondition(abs(held.x - 85) < 14 && abs(held.y - 122) < 15)
        send(.leftMouseUp, 85, 122)
        settle(0.21)
        let falling = yarn("toy-released")
        print("Ball held and released", Int(held.y), Int(falling.y))
        precondition(falling.y > held.y + 12 && store.moment?.pose == .watching)
        precondition(store.hasTicket && store.tab == .today)
        settle(1.5)
        // Wrong destination, off-stage release and a focus transition must not consume food.
        for miss: CGFloat in [286, 445] {
            send(.leftMouseDown, 58, 247)
            send(.leftMouseDragged, 115, 180)
            send(.leftMouseDragged, miss, 156)
            send(.leftMouseUp, miss, 156)
            settle(0.38)
            precondition(store.availableMeals == 1 && store.tab == .today)
        }
        send(.leftMouseDown, 58, 247)
        send(.leftMouseDragged, 188, 184)
        store.setFocus(minutes: 20)
        settle(0.2)
        send(.leftMouseUp, 188, 184)
        precondition(store.availableMeals == 1 && store.focusing && !store.canPlayWithMimi)
        settle(0.14)
        let quietReads = win.reads
        point(490, 520)
        precondition(win.reads == quietReads, "Focus mode must stop sampling the pointer")
        store.setFocus(minutes: 0)
        settle(0.14)
        send(.leftMouseDown, 58, 247)
        for x: CGFloat in [88, 142, 187] { send(.leftMouseDragged, x, 277 - x * 0.5) }
        settle(0.12)
        let fish = centre(capture("fish-ready"), x: 163..<212, y: 164..<199) { r, g, b in
            g - r > 0.1 && b - r > 0.08 && g > 0.5
        }
        precondition(abs(fish.x - 187) < 12 && store.availableMeals == 1)
        send(.leftMouseUp, 187, 184)
        settle(0.31)
        capture("fish-served")
        precondition(store.availableMeals == 0 && store.moment?.pose == .eating)
        precondition(store.todayStats.standCount == 1 && store.hasTicket && store.state.petCountToday == 1)
        store.panelVisible = false
        settle(0.16)
        let closed = win.reads
        point(325, 173)
        precondition(win.reads == closed, "Pointer reads must stop when hidden")
        precondition(!NSApp.isActive && NSApp.keyWindow == nil && !win.isKeyWindow && !win.isMainWindow)
        let same = NSWorkspace.shared.frontmostApplication?.processIdentifier == before
        print("Foreground pid unchanged across control exercise:", same)
        print("Pointer-only gaze, carry, release, toss, fish, cancellations and tracking lifetime passed")
        return
    }
    // Read the actual hosted panel after an input. A counter alone missed the v4.0.0 regression.
    func checkHeart(_ name: String, ordinal: Int) {
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        let pixels = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: pixels)
        let path = URL(fileURLWithPath: "Checks/\(name).png")
        try! pixels.representation(using: .png, properties: [:])!.write(to: path)
        let x = ordinal.isMultiple(of: 2) ? 110 : 264
        let scale = pixels.pixelsWide / Int(size.width)
        var pink = 0
        for px in (x - 20) * scale..<(x + 20) * scale {
            for py in 94 * scale..<180 * scale {
                guard let c = pixels.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else { continue }
                if c.redComponent > 0.74 && c.redComponent - c.greenComponent > 0.35
                    && c.blueComponent - c.greenComponent > 0.045 { pink += 1 }
            }
        }
        print("\(name) heart pixels \(pink)")
        precondition(pink > 100 * scale * scale, "Touch mark must appear in the live panel before the next one-second tick")
    }
    settle(0.23)
    click(188, 157)
    precondition(store.state.petCountToday == 1, "Room pet target must accept a click")
    checkHeart("pet-first", ordinal: 1)
    click(58, 255)
    precondition(store.availableMeals == 0 && store.moment?.pose == .eating, "Bowl target")
    click(300, 265)
    precondition(store.moment?.pose == .yarn, "Yarn target")
    click(347, 255)
    precondition(store.tab == .rewards && store.hasTicket, "Toy must open game without spending credit")
    // The water begins below the rail, 123 points below the panel edge.
    func netGesture(outside: Bool) {
        for i in 0...16 {
            let angle = Double(i) * .pi / 8
            send(i == 0 ? .leftMouseDown : .leftMouseDragged, 127+cos(angle)*60,258+sin(angle)*60)
        }
        send(.leftMouseUp, outside ? 4 : 187,258)
        settle()
    }
    click(20,131)
    netGesture(outside:true)
    precondition(!store.state.pond.welcomeUsed && store.hasTicket)
    netGesture(outside:false)
    precondition(store.state.pond.welcomeUsed && store.hasTicket && !store.canFish)
    let beganRound = ProcessInfo.processInfo.systemUptime
    settle(1.1)
    precondition(store.state.pond.rounds == 0)
    let end = beganRound + 24.35
    while ProcessInfo.processInfo.systemUptime < end && store.state.pond.rounds == 0 { settle(0.08) }
    let duration = ProcessInfo.processInfo.systemUptime-beganRound
    print("Native pond round",duration,"seconds. Net",store.state.pond.biggestNet,"score",store.state.pond.best)
    precondition((23...25).contains(duration) && store.state.pond.biggestNet == 3)
    precondition(store.todayStats.handsPlayed == 1 && store.state.pond.rounds == 1)
    click(196,471)
    precondition(store.tab == .today && store.todayStats.handsPlayed == 1)
    click(236,467)
    precondition(store.tab == .rewards && store.hasTicket)
    click(96,247)
    precondition(!store.hasTicket && !store.canFish && store.state.rewardCredits == 0)
    click(302,27)
    precondition(store.tab == .today && store.state.pond.rounds == 2 && store.state.pond.total == 4)
    click(236,467)
    precondition(store.tab == .rewards && !store.canFish)
    click(96,247)
    precondition(store.todayStats.handsPlayed == 2)
    click(302,27)
    precondition(store.tab == .today)
    click(314, 342)
    precondition(store.isResting, "Start rest from room")
    click(314, 342)
    precondition(!store.isResting && store.todayStats.standCount == 1)
    store.snooze()
    settle()
    click(188, 157)
    precondition(store.pausedUntil != nil && store.expression(at: Date()).pose == .blink)
    checkHeart("pet-snooze", ordinal: 1)

    let began = store.now
    for i in 1...78 { store.sample(now: began.addingTimeInterval(Double(i * 60)), idle: 0) }
    precondition(store.isOverTarget && !store.canPlayWithMimi && store.canPetInPanel)
    let sit = store.sitSeconds, breaks = store.todayStats.standCount, reminder = store.activeNudge
    let count = store.state.petCountToday
    settle()
    click(188, 157)
    precondition(store.state.petCountToday == count + 1 && store.expression(at: Date()).pose == .purr)
    checkHeart("pet-overdue", ordinal: 2)
    click(157, 205)
    precondition(store.state.petCountToday == count + 2 && store.expression(at: Date()).pose == .flop)
    checkHeart("pet-roll", ordinal: 3)
    click(104, 204)
    precondition(store.state.petCountToday == count + 3, "Tap the rolled-over cheek outside the old target")
    checkHeart("pet-repeat", ordinal: 4)
    for hold in [0.0, 0.4] {
        let beforeRub = store.state.petCountToday
        send(.leftMouseDown, 153, 183)
        for x: CGFloat in [158, 176, 210, 187, 165] { send(.leftMouseDragged, x, 183) }
        let duringRub = store.state.petCountToday
        settle(hold)
        send(.leftMouseUp, 165, 183)
        settle()
        print("Held stroke", hold, "pets during and after drag", duringRub - beforeRub, store.state.petCountToday - beforeRub)
        precondition(duringRub == beforeRub + 1 && store.state.petCountToday == duringRub, "Exactly one response during the stroke")
    }
    precondition(store.sitSeconds == sit && store.todayStats.standCount == breaks && store.activeNudge == reminder)
    precondition(!store.allowsArcade && !store.hasTicket && !store.feedMimi())
    store.setFocus(minutes: 10)
    settle(0.2)
    click(173, 203)
    precondition(store.focusing && store.expression(at: Date()).pose == .sleeping && store.state.petCountToday == count + 6)
    checkHeart("pet-quiet", ordinal: 7)
    store.setFocus(minutes: 0)
    click(310, 27)
    precondition(store.tab == .settings, "Settings navigation")
    click(194, 27)
    precondition(store.tab == .today)
    let initial = store.state.petCountToday
    func checkCard(_ mode: FloatingCardMode, name: String, expected: Int) {
        let card = NSHostingView(rootView: FloatingCardView(store: store, mode: mode).frame(width: size.width, height: size.height))
        win.contentView = card
        settle(0.10)
        click(45, 255)
        let r = NSRect(
            x: (size.width - mode.preferredSize.width) / 2, y: (size.height - mode.preferredSize.height) / 2,
            width: mode.preferredSize.width, height: mode.preferredSize.height)
        let pixels = card.bitmapImageRepForCachingDisplay(in: r)!
        card.cacheDisplay(in: r, to: pixels)
        try! pixels.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Checks/\(name).png"))
        precondition(store.state.petCountToday == expected, "Card avatar response")
    }
    checkCard(.nudge(previewReason: .agentWindow), name: "pet-card-preview", expected: initial)
    checkCard(.nudge(), name: "pet-card", expected: initial + 1)
    precondition(!store.isResting && store.sitSeconds == sit)
    store.startRest()
    let remaining = store.restRemaining
    checkCard(.rest, name: "pet-rest-card", expected: initial + 2)
    precondition(store.isResting && store.restRemaining == remaining && store.todayStats.standCount == breaks)
    print("Nudge and rest avatar clicks, preview isolation and unchanged timers passed")
    precondition(!NSApp.isActive && NSApp.keyWindow == nil && !win.isKeyWindow && !win.isMainWindow)
    let same = NSWorkspace.shared.frontmostApplication?.processIdentifier == before
    print("Foreground pid unchanged across control exercise:", same)
    print("Offscreen native buttons, toy, first launch, net, tap, records, exit and navigation passed")
}
