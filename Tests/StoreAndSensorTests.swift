import AppKit
import Foundation

@main
struct StoreAndSensorTests {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("XiaoXieStoreTests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try testLegacyV1MigrationAndPermissions(root.appendingPathComponent("mig-v1"))
        try testV2SyntheticUpgrade(root.appendingPathComponent("mig-v2"))
        try testV3SyntheticUpgradeClampsStackedCredits(root.appendingPathComponent("mig-v3"))
        try testCorruptFileProtection(root.appendingPathComponent("corrupt"))
        try testPersistenceFocusAndCarry(root.appendingPathComponent("persist"))
        try testZeroClickRewardLoopAndEscalationCallbacks(root.appendingPathComponent("rewards"))
        try testStrictSingleTicketLifecycleAndArcadeRecords(root.appendingPathComponent("ticket-v31"))
        try testArcadeAudioAutoMuteAndWAVSynthesis(root.appendingPathComponent("audio-v31"))
        try testAgentFinishedDuringRestAndAwaitingStand(root.appendingPathComponent("agent-finish"))
        try testDesktopPreference()
        try testLivingRoom(root.appendingPathComponent("life"))
        testPetFeedback(root.appendingPathComponent("touch"))
        testDirectManipulation()
        testNaturalMovement()
        try testMotionContinuity(root.appendingPathComponent("flow"))
        try testPondBook(root.appendingPathComponent("pond"))
        try testContextPriority(root.appendingPathComponent("quiet"))
        try testVitalityScoreCalibration(root.appendingPathComponent("vitality"))
        try testAgentWatcherHumanCorrelation(root.appendingPathComponent("home"))
        testShieldAndMicSensors()
        try testOwnedFilesZeroForbiddenPunctuation()
        print("StoreAndSensorTests passed")
    }

    @MainActor static func testPondBook(_ folder: URL) throws {
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
        let s = DeskStore(folder: folder, now: noon)
        precondition(s.canFish && !s.hasTicket && !s.state.pond.welcomeUsed)
        s.setFocus(minutes: 30)
        precondition(!s.canFish && !s.beginPondRound())
        s.setFocus(minutes: 0)
        s.updateConfig { $0.arcadeEnabled = false }
        precondition(!s.canFish && !s.beginPondRound())
        s.updateConfig { $0.arcadeEnabled = true }
        s.grantDemoCreditForTest()
        s.panelVisible = true
        s.tab = .rewards
        precondition(s.beginPondRound() && !s.beginPondRound())
        precondition(s.hasTicket && s.state.pond.welcomeUsed && !s.canFish)
        let afterClaim = DeskStore(folder: folder, now: noon)
        precondition(afterClaim.state.pond.welcomeUsed && afterClaim.hasTicket)
        s.updatePond(score: 160, caught: 8, net: 4, chain: 3, moons: 1)
        s.panelVisible = false
        s.tab = .today
        s.endPondRound()
        precondition(s.todayStats.handsPlayed == 1 && s.state.pond.rounds == 1)
        precondition(s.state.pond.best == 160 && s.state.pond.biggestNet == 4 && s.state.pond.moons == 1)
        precondition(s.state.tableRecords.isEmpty && s.state.bestSingleSlap == 0 && s.state.totalGodHandsWon == 0)
        let afterWelcome = DeskStore(folder: folder, now: noon)
        precondition(afterWelcome.hasTicket && afterWelcome.canFish && afterWelcome.state.pond == s.state.pond)
        afterWelcome.panelVisible = true
        afterWelcome.tab = .rewards
        precondition(afterWelcome.beginPondRound() && !afterWelcome.hasTicket && !afterWelcome.canFish)
        afterWelcome.updatePond(score: 70, caught: 7, net: 2, chain: 7, moons: 0)
        afterWelcome.setFocus(minutes: 30)
        afterWelcome.endPondRound()
        let reopened = DeskStore(folder: folder, now: noon)
        reopened.setFocus(minutes: 0)
        precondition(!reopened.canFish && !reopened.beginPondRound())
        let book = reopened.state.pond
        precondition(book.best == 160 && book.bestChain == 7 && book.biggestNet == 4 && book.moons == 1)
        precondition(book.rounds == 2 && book.total == 15 && reopened.todayStats.handsPlayed == 2)
        precondition(reopened.todayStats.standCount == 0 && reopened.state.rewardCredits == 0)
        print("Welcome cast, preserved credit, exit, focus interruption, separate records, atomic debit & relaunch passed")
    }

    @MainActor
    static func testLegacyV1MigrationAndPermissions(_ folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let v1URL = folder.appendingPathComponent("rhythm.json")
        let v1JSON = """
            {"prefs":{"useToast":false,"bedtime":1350},"days":{"2025-04-01":{"breaks":2,"active":7200,"longest":2400}}}
            """
        let v1Data = Data(v1JSON.utf8)
        try v1Data.write(to: v1URL)

        let now = Calendar.current.date(from: DateComponents(year: 2025, month: 4, day: 2, hour: 9, minute: 0))!
        let store = DeskStore(folder: folder, now: now)
        precondition(store.fault.isEmpty)
        precondition(store.state.version == 4)
        precondition(store.config.bedtimeMinutes == 1350)
        precondition(store.state.days["2025-04-01"]?.activeSeconds == 7200)
        precondition(store.state.days["2025-04-01"]?.longestSitSeconds == 2400)
        let afterV1 = try Data(contentsOf: v1URL)
        precondition(afterV1 == v1Data)

        let v2Mode = try fm.attributesOfItem(atPath: store.storageURL.path)[.posixPermissions] as? Int
        precondition(v2Mode == 0o600, "Expected 0600, got \(String(describing: v2Mode))")
    }

    @MainActor
    static func testV2SyntheticUpgrade(_ folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let v2URL = folder.appendingPathComponent("rhythm_v2.json")
        let now = Calendar.current.date(from: DateComponents(year: 2025, month: 4, day: 2, hour: 21, minute: 30))!
        let todayKey = dayKey(now)
        let savedRef = now.addingTimeInterval(-60).timeIntervalSinceReferenceDate
        let v2JSON = """
            {
                "version":2, "tipIndex":2, "savedAt":\(savedRef), "currentSitSeconds":900,
                "config":{"bedtimeMinutes":1380, "sitTargetMinutes":30, "useAgentWindow":false},
                "days":{"\(todayKey)":{"standCount":3, "activeSeconds":10800, "longestSitSeconds":2700}}
            }
            """
        try Data(v2JSON.utf8).write(to: v2URL)

        let store = DeskStore(folder: folder, now: now)
        precondition(store.fault.isEmpty, "Unexpected fault on v2 upgrade: \(store.fault)")
        precondition(store.state.version == 4)
        precondition(store.config.mimiMode == true)
        precondition(store.config.maxEscalation == 3)
        precondition(store.config.enableHotKeys == true)
        precondition(store.config.gameSoundEnabled == true)
        precondition(store.config.bedtimeMinutes == 1380)
        precondition(store.sitSeconds == 900)
        precondition(store.todayStats.standCount == 3)
        precondition(store.todayStats.legacyBreaks == 3 && store.todayStats.inferredBreaks == 0)
        precondition(store.todayStats.activeSeconds == 10800)
        precondition(store.todayStats.longestSitSeconds == 2700)
        precondition(store.todayStats.handsPlayed == 0)
        precondition(store.todayStats.segments.isEmpty)
        precondition(store.state.rewardCredits == 0 && store.state.totalGodHandsWon == 0)
        precondition(store.state.tableRecords.isEmpty && store.state.bestSingleSlap == 0)
        precondition(PanelTab.allCases.map(\.rawValue) == ["今日", "洞察", "咪咪捞月", "设置"])
    }

    @MainActor
    static func testV3SyntheticUpgradeClampsStackedCredits(_ folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let v3URL = folder.appendingPathComponent("rhythm_v2.json")
        let now = Calendar.current.date(from: DateComponents(year: 2025, month: 4, day: 3, hour: 12, minute: 40))!
        let savedRef = now.addingTimeInterval(-45).timeIntervalSinceReferenceDate
        let v3JSON = """
            {
                "version":3, "config":{"maxEscalation":2}, "savedAt":\(savedRef),
                "unlockedTalismans":["supreme_rocket_twos","royal_spade_flush"],
                "rewardCredits":7, "totalGodHandsWon":2, "petCountToday":1,
                "days":{
                    "2025-04-02":{"standCount":6,"activeSeconds":16200,"longestSitSeconds":3000},
                    "2025-04-03":{"standCount":1,"activeSeconds":3600,"longestSitSeconds":2100}
                }
            }
            """
        try Data(v3JSON.utf8).write(to: v3URL)

        let store = DeskStore(folder: folder, now: now)
        precondition(store.fault.isEmpty, "Unexpected fault on v3 upgrade: \(store.fault)")
        precondition(
            store.state.rewardCredits == 1,
            "Stacked v3 rewardCredits must clamp to 1 on load, got \(store.state.rewardCredits)")
        precondition(store.hasTicket)
        precondition(store.config.gameSoundEnabled == true)
        precondition(store.state.tableRecords.isEmpty && store.state.bestSingleSlap == 0)
        precondition(store.state.unlockedTalismans == ["supreme_rocket_twos", "royal_spade_flush"])
        precondition(store.state.totalGodHandsWon == 2)
        precondition(store.state.days["2025-04-02"]?.standCount == 6)
        precondition(store.state.days["2025-04-03"]?.standCount == 1)

        let reloadedRaw = try Data(contentsOf: v3URL)
        let reloadedState = try JSONDecoder().decode(PersistedState.self, from: reloadedRaw)
        precondition(reloadedState.rewardCredits == 1, "Clamped 1-ticket cap should persist to disk")
    }

    @MainActor
    static func testCorruptFileProtection(_ folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let v2URL = folder.appendingPathComponent("rhythm_v2.json")
        let broken = Data("{\"version\":2,\"broken".utf8)
        try broken.write(to: v2URL)

        let store = DeskStore(folder: folder, now: Date())
        precondition(!store.fault.isEmpty)
        store.updateConfig { $0.sitTargetMinutes = 30 }
        store.save(force: true)
        let preserved = try Data(contentsOf: v2URL)
        precondition(preserved == broken)
    }

    @MainActor
    static func testPersistenceFocusAndCarry(_ folder: URL) throws {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 14, minute: 0))!
        let store = DeskStore(folder: folder, now: start)
        store.updateConfig {
            $0.sitTargetMinutes = 40
            $0.dailyStandGoal = 8
        }
        for step in 1...(20 * 12) {
            store.sample(now: start.addingTimeInterval(TimeInterval(step * 5)), idle: 0)
        }
        precondition(store.sitMinutes == 20)
        store.save(force: true)

        let quickReopen = DeskStore(folder: folder, now: store.now.addingTimeInterval(30))
        precondition(quickReopen.sitMinutes == 20)
        precondition(quickReopen.config.dailyStandGoal == 8)

        let laterReopen = DeskStore(folder: folder, now: store.now.addingTimeInterval(600))
        precondition(laterReopen.sitSeconds == 0)

        laterReopen.setFocus(minutes: 30)
        precondition(laterReopen.focusing)
        laterReopen.sample(now: laterReopen.now.addingTimeInterval(31 * 60), idle: 0)
        precondition(!laterReopen.focusing)
    }

    @MainActor
    static func testZeroClickRewardLoopAndEscalationCallbacks(_ folder: URL) throws {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9, minute: 0))!
        let store = DeskStore(folder: folder, now: start)
        store.updateConfig { $0.useAgentWindow = true }

        var escalations: [EscalationLevel] = []
        var rewardReadyCount = 0
        store.onEscalationChanged = { escalations.append($0) }
        store.onRewardReady = { rewardReadyCount += 1 }

        // 1. Sit 36m with Agent running, pause 15s -> nudge fires, escalation = .gentleCard
        var cursor = start
        for _ in 0..<36 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Antigravity"))
        }
        cursor = cursor.addingTimeInterval(15)
        store.sample(now: cursor, idle: 15, agent: AgentPulse(busy: true, name: "Antigravity"))
        precondition(store.activeNudge == .agentWindow)
        precondition(store.awaitingStand && store.autoStandProgressSeconds == 15)
        precondition(store.escalation == .gentleCard)
        precondition(escalations.last == .gentleCard)

        // 2. Leave hands off to 105s -> auto-completes break, grants credit, holds onRewardReady until return
        cursor = cursor.addingTimeInterval(45)
        store.sample(now: cursor, idle: 60, agent: AgentPulse(busy: true, name: "Antigravity"))
        precondition(store.autoStandProgressSeconds == 60)

        cursor = cursor.addingTimeInterval(45)
        store.sample(now: cursor, idle: 105, agent: AgentPulse(busy: true, name: "Antigravity"))
        precondition(store.todayStats.standCount == 1)
        precondition(store.todayStats.agentBreaks == 1)
        precondition(store.state.rewardCredits == 1)
        precondition(store.justEarnedReward)
        precondition(store.sitSeconds == 0 && store.escalation == .none)
        precondition(rewardReadyCount == 0, "Should wait for user input return before firing onRewardReady")

        // User touches trackpad -> onRewardReady fires immediately!
        cursor = cursor.addingTimeInterval(4)
        store.sample(now: cursor, idle: 0)
        precondition(rewardReadyCount == 1)

        // 3. Pet Mimi & consume God-hand credit
        store.petMimi()
        precondition(store.state.petCountToday == 1)
        precondition(store.consumeRewardCredit(talismanID: "talisman-rocket"))
        precondition(store.state.rewardCredits == 0)
        precondition(!store.justEarnedReward)
        precondition(store.state.totalGodHandsWon == 1)
        precondition(store.todayStats.handsPlayed == 1)
        precondition(store.state.unlockedTalismans == ["talisman-rocket"])
        precondition(!store.consumeRewardCredit(talismanID: "talisman-rocket"))

        // 4. Climb through L2 (55m) and L3 (65m) -> snooze suppresses -> unsnooze restores -> 90s cabin auto-unlocks
        escalations.removeAll()
        for _ in 0..<55 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 1)
        }
        precondition(store.escalation == .edgeAura && escalations.contains(.edgeAura))

        for _ in 0..<10 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 1)
        }
        precondition(store.escalation == .breathingCabin && escalations.last == .breathingCabin)

        store.snooze(minutes: 15)
        precondition(store.escalation == .none && escalations.last == EscalationLevel.none)

        for minIdx in 1...14 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2)
            precondition(store.escalation == .none, "Snooze should suppress escalation at minute \(minIdx)")
        }
        cursor = cursor.addingTimeInterval(65)
        store.sample(now: cursor, idle: 2)
        precondition(store.escalation == .breathingCabin)

        // 90s hands-off inside L3 cabin unlocks screen and grants reward credit #2
        cursor = cursor.addingTimeInterval(90)
        store.sample(now: cursor, idle: 90)
        precondition(store.escalation == .none)
        precondition(store.sitSeconds == 0)
        precondition(store.todayStats.standCount == 2)
        precondition(store.state.rewardCredits == 1 && store.justEarnedReward)
        cursor = cursor.addingTimeInterval(2)
        store.sample(now: cursor, idle: 0)
        precondition(rewardReadyCount == 2)

        // 5. Screen lock >= 90s after >= 10m sit keeps non-stacking 1-ticket cap
        for _ in 0..<12 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 1)
        }
        store.setSystemSleeping(true, at: cursor)
        cursor = cursor.addingTimeInterval(100)
        store.setSystemSleeping(false, at: cursor)
        precondition(store.todayStats.standCount == 3)
        precondition(store.state.rewardCredits == 1, "Tickets must never stack beyond 1")
        precondition(rewardReadyCount == 3)

        // 6. Demo credit helper sets 1-ticket cap without stacking
        store.grantDemoCreditForTest()
        precondition(store.state.rewardCredits == 1 && store.justEarnedReward)
    }

    @MainActor
    static func testStrictSingleTicketLifecycleAndArcadeRecords(_ folder: URL) throws {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 10, minute: 0))!
        let store = DeskStore(folder: folder, now: start)
        var cursor = start

        precondition(!store.hasTicket && !store.claimRoundTicket())

        // 1. Short 65s early manual rest counts standCount, does NOT grant a ticket
        store.startRest(customSeconds: 120)
        cursor = cursor.addingTimeInterval(65)
        store.sample(now: cursor, idle: 65)
        precondition(store.completeOrEndRest())
        precondition(store.todayStats.standCount == 1)
        precondition(store.state.rewardCredits == 0 && !store.hasTicket)

        // 2. Full 120s guided rest grants 1 ticket
        store.startRest(customSeconds: 120)
        cursor = cursor.addingTimeInterval(120)
        store.sample(now: cursor, idle: 120)
        cursor = cursor.addingTimeInterval(2)
        store.sample(now: cursor, idle: 0)
        precondition(store.todayStats.standCount == 2)
        precondition(store.state.rewardCredits == 1 && store.hasTicket)

        // 3. Another full 120s rest without playing keeps rewardCredits capped at 1
        store.startRest(customSeconds: 120)
        precondition(!store.hasTicket, "hasTicket must be false during active rest")
        precondition(!store.claimRoundTicket(), "claimRoundTicket must be blocked during active rest")
        cursor = cursor.addingTimeInterval(120)
        store.sample(now: cursor, idle: 120)
        cursor = cursor.addingTimeInterval(2)
        store.sample(now: cursor, idle: 0)
        precondition(store.todayStats.standCount == 3)
        precondition(store.state.rewardCredits == 1 && store.hasTicket)

        // 4. Going away blocks hasTicket & claimRoundTicket until user returns
        for _ in 0..<12 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 1)
        }
        cursor = cursor.addingTimeInterval(305)
        store.sample(now: cursor, idle: 305)
        precondition(store.away)
        precondition(store.state.rewardCredits == 1)
        precondition(!store.hasTicket && !store.claimRoundTicket(), "Away state must block ticket claim")

        cursor = cursor.addingTimeInterval(3)
        store.sample(now: cursor, idle: 0)
        precondition(!store.away && store.hasTicket)

        // 5. Atomic claimRoundTicket on first shot prevents double claim
        precondition(store.claimRoundTicket())
        precondition(store.state.rewardCredits == 0 && !store.hasTicket && !store.justEarnedReward)
        precondition(!store.claimRoundTicket(), "Second claimRoundTicket must return false")

        // 6. recordArcadeFinish updates tableRecords max, bestSingleSlap max, totalGodHandsWon, handsPlayed, medals
        store.recordArcadeFinish(
            tableID: "slope",
            score: 36,
            bestSlapInRun: 5,
            medalIDs: ["first_slap", "bell_hunter"]
        )
        precondition(store.state.tableRecords["slope"] == 36)
        precondition(store.state.bestSingleSlap == 5)
        precondition(store.state.totalGodHandsWon == 1)
        precondition(store.todayStats.handsPlayed == 1)
        precondition(store.state.unlockedTalismans == ["first_slap", "bell_hunter"])
        precondition(store.state.rewardCredits == 0 && !store.hasTicket)

        store.grantDemoCreditForTest()
        precondition(store.claimRoundTicket())
        store.recordArcadeFinish(
            tableID: "slope",
            score: 24,
            bestSlapInRun: 7,
            medalIDs: ["bell_hunter", "six_sweep"]
        )
        precondition(store.state.tableRecords["slope"] == 36, "Lower score must not overwrite personal best")
        precondition(store.state.bestSingleSlap == 7, "Higher bestSlapInRun must update bestSingleSlap")
        precondition(store.state.totalGodHandsWon == 2)
        precondition(store.todayStats.handsPlayed == 2)
        precondition(store.state.unlockedTalismans == ["first_slap", "bell_hunter", "six_sweep"])

        let reopened = DeskStore(folder: folder, now: cursor.addingTimeInterval(15))
        precondition(reopened.state.tableRecords["slope"] == 36)
        precondition(reopened.state.bestSingleSlap == 7)
        precondition(reopened.state.unlockedTalismans == ["first_slap", "bell_hunter", "six_sweep"])
        precondition(reopened.state.rewardCredits == 0)
    }

    @MainActor
    static func testArcadeAudioAutoMuteAndWAVSynthesis(_ folder: URL) throws {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 14, minute: 0))!
        let store = DeskStore(folder: folder, now: start)

        // 1. Default active desk state allows playback
        precondition(store.config.gameSoundEnabled)
        precondition(ArcadeAudio.shouldPlay(store: store))

        // 2. Settings toggle mutes and unmutes deterministically
        store.updateConfig { $0.gameSoundEnabled = false }
        precondition(!ArcadeAudio.shouldPlay(store: store))
        store.updateConfig { $0.gameSoundEnabled = true }
        precondition(ArcadeAudio.shouldPlay(store: store))

        // 3. Smart Shield reasons (microphone, meeting/recording, fullscreen) auto-mute
        var cursor = start.addingTimeInterval(5)
        store.sample(now: cursor, idle: 1, shield: .microphone)
        precondition(store.activeShield == .microphone && !ArcadeAudio.shouldPlay(store: store))

        cursor = cursor.addingTimeInterval(5)
        store.sample(now: cursor, idle: 1, shield: .meetingOrRecording)
        precondition(store.activeShield == .meetingOrRecording && !ArcadeAudio.shouldPlay(store: store))

        cursor = cursor.addingTimeInterval(5)
        store.sample(now: cursor, idle: 1, shield: .fullscreen)
        precondition(store.activeShield == .fullscreen && !ArcadeAudio.shouldPlay(store: store))

        cursor = cursor.addingTimeInterval(5)
        store.sample(now: cursor, idle: 1, shield: nil)
        precondition(store.activeShield == nil && ArcadeAudio.shouldPlay(store: store))

        // 4. Focus mode auto-mutes
        store.setFocus(minutes: 30)
        precondition(store.focusing && !ArcadeAudio.shouldPlay(store: store))
        store.setFocus(minutes: 0)
        precondition(!store.focusing && ArcadeAudio.shouldPlay(store: store))

        // 5. Rest and Away states auto-mute
        store.startRest(customSeconds: 120)
        precondition(store.isResting && !ArcadeAudio.shouldPlay(store: store))
        store.cancelRest()
        precondition(!store.isResting && ArcadeAudio.shouldPlay(store: store))

        cursor = cursor.addingTimeInterval(310)
        store.sample(now: cursor, idle: 310)
        precondition(store.away && !ArcadeAudio.shouldPlay(store: store))
        cursor = cursor.addingTimeInterval(2)
        store.sample(now: cursor, idle: 0)
        precondition(!store.away && ArcadeAudio.shouldPlay(store: store))

        // 6. Verify all synthesized in-memory PCM WAV buffers decode cleanly via NSSound and produce valid headers
        var keys: [ArcadeAudio.SoundKey] = [
            .foam, .pierce, .moon, .tide, .victoryFanfare
        ]
        for step in 0...10 {
            keys.append(.droplet(step))
        }
        var signatures = Set<Data>()
        for key in keys {
            let wav = ArcadeAudio.synthesizedWAVData(for: key)
            precondition(signatures.insert(wav).inserted, "Each cue needs its own sound")
            let pcm = [UInt8](wav.dropFirst(44))
            var peak = 0
            for i in stride(from: 0, to: pcm.count-1, by: 2) {
                peak = max(peak,abs(Int(Int16(bitPattern: UInt16(pcm[i]) + (UInt16(pcm[i+1]) << 8)))))
            }
            precondition((400...32200).contains(peak))
            precondition(wav.count > 44, "WAV too small for \(key)")
            precondition(String(decoding: wav.prefix(4), as: UTF8.self) == "RIFF")
            precondition(String(decoding: wav.subdata(in: 8..<12), as: UTF8.self) == "WAVE")
            precondition(NSSound(data: wav) != nil, "NSSound failed to decode synthesized WAV for \(key)")
        }

        // Calling public playback entrypoints under TESTING must never throw or block
        for key in keys { ArcadeAudio.play(key, store: store) }
        print("All 16 pond cues decode, are distinct, below clipping and honor mute conditions")
    }

    @MainActor
    static func testAgentFinishedDuringRestAndAwaitingStand(_ folder: URL) throws {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 11, minute: 0))!
        let store = DeskStore(folder: folder, now: start)
        store.updateConfig { $0.useAgentWindow = true }

        // Case A: Agent finishes during guided rest, stays visible for 30s after rest ends, then clears
        var cursor = start.addingTimeInterval(60)
        store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Claude"))
        store.startRest(customSeconds: 120)
        precondition(store.isResting && store.agentFinishedDuringRest == nil)

        cursor = cursor.addingTimeInterval(50)
        store.sample(now: cursor, idle: 50, agent: .idle)
        precondition(store.agentFinishedDuringRest == nil, "Silence must never look complete")
        store.sample(now: cursor.addingTimeInterval(1), idle: 51, agent: .finished("elsewhere"))
        precondition(store.agentFinishedDuringRest == nil, "Wrong session")
        store.sample(now: cursor.addingTimeInterval(2), idle: 52, agent: .finished("Claude"))
        precondition(store.agentFinishedDuringRest == "Claude")

        cursor = cursor.addingTimeInterval(70)
        store.sample(now: cursor, idle: 120, agent: .idle)
        precondition(!store.isResting)
        precondition(store.agentFinishedDuringRest == "Claude", "Should remain visible right when rest ends")

        cursor = cursor.addingTimeInterval(15)
        store.sample(now: cursor, idle: 1, agent: .idle)
        precondition(store.agentFinishedDuringRest == "Claude", "Should remain visible 15s after rest ends")

        cursor = cursor.addingTimeInterval(20)
        store.sample(now: cursor, idle: 1, agent: .idle)
        precondition(store.agentFinishedDuringRest == "Claude", "Return starts the display interval")
        cursor = cursor.addingTimeInterval(11)
        store.sample(now: cursor, idle: 1, agent: .idle)
        precondition(store.agentFinishedDuringRest == nil, "Should clear 30s after input resumes")

        // Case B: Agent finishes while awaitingStand
        for _ in 0..<36 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 2, agent: AgentPulse(busy: true, name: "Codex"))
        }
        cursor = cursor.addingTimeInterval(15)
        store.sample(now: cursor, idle: 15, agent: AgentPulse(busy: true, name: "Codex"))
        precondition(store.awaitingStand)

        cursor = cursor.addingTimeInterval(20)
        store.sample(now: cursor, idle: 35, agent: .finished("Codex"))
        precondition(store.agentFinishedDuringRest == "Codex")
        store.sample(now: cursor.addingTimeInterval(1), idle: 36, agent: AgentPulse(busy: true, name: "Codex"))
        precondition(store.agentFinishedDuringRest == nil)
    }

    @MainActor static func testMotionContinuity(_ folder: URL) throws {
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 12))!
        let store = DeskStore(folder: folder, now: noon)
        let epoch = Int(noon.timeIntervalSinceReferenceDate)
        func at(_ t: Double) -> Date { noon.addingTimeInterval(t) }
        var faults = [String]()
        func check(_ pass: Bool, _ event: String) {
            print(pass ? "OK" : "FAIL", event)
            if !pass { faults.append(event) }
        }
        for (phase, pose) in [(15, MimiPose.wash), (47, .yawn), (69, .stretch)] {
            let offset = Double((phase - epoch % 83 + 83) % 83)
            let a = store.expression(at: at(offset + 0.12))
            let b = store.expression(at: at(offset + 1.12))
            check(a.pose == pose && b.pose == pose && abs(b.began.timeIntervalSince(a.began)) < 0.001,
                "Same \(pose) start across panel refresh, drift \(b.began.timeIntervalSince(a.began))s")
        }
        let palm = CGPoint(x: 171, y: 104)
        for side in [-1.0, 1.0] {
            var hand = MimiInteraction()
            let high = CGPoint(x: 171 + 84 * side, y: 47)
            hand.move(.cat, from: palm, to: high, at: noon)
            _ = hand.end(at: high, time: at(0.5), play: true, quiet: false, reduced: false)
            let flight = (0...80).map { hand.frame(at: at(0.5 + Double($0)/120), game: true) }
            let grounded = flight.filter { $0.compression > 0.005 }
            let slide = grounded.map { abs($0.offset.x) }.max() ?? 100
            check(slide < 0.1, "No sliding after ground contact, drift \(slide)pt")
            check(flight[0].lift > 0.98 && flight[25].lift > 0 && flight.last?.active == false,
                "Carried cat drops over time")
            hand.move(.cat, from: palm, to: CGPoint(x: 171 + 18 * side, y: 104), at: at(2))
            hand.move(.cat, from: palm, to: CGPoint(x: 171 - 7 * side, y: 104), at: at(2.1))
            hand.recordStroke()
            let rub = hand.frame(at: at(2.25), game: true)
            check(!rub.holding && abs(rub.offset.x) < 0.1, "A short rub should not dangle the cat")
        }
        for stride in [CGPoint(x:0,y:-1),CGPoint(x:1,y:0),CGPoint(x:-1,y:-0.4)] {
            var hand = MimiInteraction()
            var largest = 0.0, previous = CGPoint.zero
            for step in 0...48 {
                let date = at(Double(step)/60)
                let here = CGPoint(x: palm.x+stride.x*Double(step),y:palm.y+stride.y*Double(step))
                hand.move(.cat,from:palm,to:here,at:date)
                let p = hand.frame(at:date,game:true).offset
                largest = max(largest,hypot(p.x-previous.x,p.y-previous.y))
                previous = p
            }
            check(largest < 4.4, "One-point drag, largest motion at lift-off \(largest)")
        }
        var gentle = MimiInteraction()
        gentle.move(.cat,from:CGPoint(x:138,y:75),to:CGPoint(x:148,y:76),at:noon)
        let contact = gentle.frame(at:at(0.2),game:true)
        check(!contact.holding && contact.rub.y < -0.3 && contact.rub.x < -0.20,
              "The ear responds before a short stroke is counted")
        var glance = MimiSight()
        glance.follow(.zero, radius:54, at:noon)
        glance.follow(CGPoint(x:400, y:0), radius:54, at:at(1.0/60))
        check(glance.eyes.x > 0.23 && glance.head.x > 0 && glance.head.x < 0.1,
            "Eyes lead a gently accelerating head, first step \(glance.head.x)")
        for i in 2...240 { glance.follow(CGPoint(x:400,y:0), radius:54, at:at(Double(i)/60)) }
        check(glance.head.x > 0.38 && glance.head.x < 0.84 && glance.eyes.x > glance.head.x,
            "Resting gaze releases neck tension but keeps the pointer in sight \(glance.head.x)")
        if !faults.isEmpty { throw NSError(domain: "MimiMotion",code:faults.count) }
    }

    static func testNaturalMovement() {
        func pose(_ t: Double) -> MimiMotion { MimiMotion(time:t) }
        var closing = false, events = [Double]()
        var leftOnly = false, rightOnly = false
        for i in 0...2000 {
            let t = Double(i)*0.01
            let a = pose(t)
            precondition((0...1).contains(a.lid) && abs(a.breath) <= 1.01)
            if a.lid < 0.15 && !closing { events.append(t) }
            closing = a.lid < 0.15
            if abs(a.ear(-1)) > 3 && abs(a.ear(1)) < 2 { leftOnly = true }
            if abs(a.ear(1)) > 3 && abs(a.ear(-1)) < 2 { rightOnly = true }
        }
        precondition(events.count >= 4 && leftOnly && rightOnly)
        precondition(zip(events,events.dropFirst()).contains { $1-$0 < 0.54 })
        let still = MimiMotion(time: 4, reduced:true)
        precondition(still.lid == 1 && still.ear(1) == 0 && still.breath == 0)
        var eyes = MimiSight()
        for n in 0...62 {
            let date = Date(timeIntervalSinceReferenceDate: Double(n)/30)
            eyes.follow(CGPoint(x:2,y:3), radius:54, at: date)
            if n == 9 || n == 56 { precondition(eyes.slowBlink < 0.02) }
            if n == 32 { precondition(eyes.slowBlink > 0.92) }
        }
        eyes.follow(CGPoint(x:230,y:22), radius:54, at:Date(timeIntervalSinceReferenceDate:2.12))
        precondition(eyes.slowBlink == 0)
        for n in 0...45 {
            eyes.follow(.zero,radius:54,at:Date(timeIntervalSinceReferenceDate:2.2+Double(n)/30),reduced:true)
            precondition(eyes.slowBlink == 0)
        }
        print("Gaze response uses a single slow blink, with reduced motion respected")
        var input = MimiInteraction()
        let origin = CGPoint(x:171,y:110)
        let start = Date(timeIntervalSinceReferenceDate:1200)
        func at(_ k: Double) -> Date { start.addingTimeInterval(k) }
        func read(_ k: Double) -> MimiPlayFrame { input.frame(at:at(k),game:true) }
        for side in [-1.0, 1.0] {
            let point = CGPoint(x:171+side*51,y:75)
            input.move(.cat,from:origin,to:point,at:start)
            precondition(read(0.02).swing * side > 0.25)
            precondition(abs(read(0.9).swing) < 0.03 && abs(read(0.9).tilt) < 0.35)
            _ = input.end(at:point,time:at(1),play:true,quiet:false,reduced:false)
            precondition(read(1.31).compression == 0 && read(1.45).compression > 0.6)
            precondition(!read(1.65).active && read(1.65).compression == 0)
            input.caress(at:CGPoint(x:171+side*42,y:65), time:at(2))
            precondition(read(2.13).rub.x*side>0.6 && read(2.13).rub.y<0)
            precondition(read(3.5).rub == .zero)
        }
        input.caress(at:CGPoint(x:171,y:147),time:at(4))
        precondition(read(4.13).rub.y>0.8)
        precondition(input.frame(at:at(4.13),game:true,reduced:true).rub == .zero)
        let toy = CGPoint(x:284,y:211), high = CGPoint(x:224,y:78)
        input.move(.yarn,from:toy,to:high,at:at(5))
        _ = input.end(at:high,time:at(5.5),play:true,quiet:false,reduced:false)
        let samples = (0..<120).map { read(5.5+Double($0)/120) }
        guard let hit = samples.firstIndex(where: { $0.bat > 0 }) else { preconditionFailure("Missing paw contact") }
        precondition(hit < 92 && samples[hit+9].ball!.y < samples[hit].ball!.y)
        precondition(samples[hit+10].ball!.x > samples[hit].ball!.x)
        print("Independent ears, uneven eyelids, stillness, local caresses, inertia, landing and physical ball contact passed")
    }

    static func testDirectManipulation() {
        let start = Date(timeIntervalSinceReferenceDate: 820000000)
        func time(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        var look = MimiSight()
        look.follow(.zero, radius: 54, at: start)
        look.follow(point(500, -150), radius: 54, at: time(0.033))
        precondition(look.eyes.x > look.head.x && look.head.x > 0 && look.eyes.y < 0)
        look.follow(point(-2000, 100), radius: 54, at: time(1))
        precondition(look.head.x < -0.94 && abs(look.head.y) < 0.1)
        look.follow(point(0, 200), radius: 54, at: time(1.2), reduced: true)
        precondition(look.head == .zero && look.eyes.y > 0.9)
        var touch = MimiInteraction()
        let cat = point(171, 110)
        touch.move(.cat, from: cat, to: point(173, 108), at: start)
        precondition(touch.end(at: cat, time: time(0.05), play: true, quiet: false, reduced: false) == .tap)
        for corner in [point(2, 2), point(357, 2), point(2, 235), point(357, 235)] {
            touch.move(.cat, from: cat, to: corner, at: start)
            let f = touch.frame(at: time(0.15), game: true)
            precondition(f.holding && f.lift == 1 && abs(f.offset.x) <= 87 && (-59...9).contains(f.offset.y))
            precondition(touch.end(at: corner, time: time(0.2), play: false, quiet: false, reduced: false) == .pet)
            precondition(touch.frame(at: time(0.4), game: true).holding)
            precondition(!touch.frame(at: time(0.88), game: true).active)
        }
        let ball = point(284, 211)
        for multiplier in [-1.0, 1.0] {
            touch.move(.yarn, from: ball, to: point(170, 122), at: start)
            touch.move(.yarn, from: ball, to: point(170 + multiplier * 42, 81), at: time(0.05))
            let drop = point(170 + multiplier * 48, 75)
            precondition(touch.end(at: drop, time: time(0.063), play: true, quiet: false, reduced: false) == .throwBall)
            let launched = touch.frame(at: time(0.1), game: false).ball!
            precondition((launched.x - drop.x) * multiplier > 5 && launched.y < drop.y)
            var hitFloor = false, bounced = false
            for i in 0...190 {
                let t = time(0.063 + Double(i) / 120)
                let p = touch.frame(at: t, game: false).ball!
                precondition((18...342).contains(p.x) && (18...211).contains(p.y))
                if p.y > 210.5 { hitFloor = true }
                if hitFloor && p.y < 204 { bounced = true }
                precondition(touch.frame(at: t, game: false).ball == p)
            }
            precondition(bounced && touch.frame(at: time(1.85), game: false).ball == nil)
        }
        let mouth = point(170, 132)
        for end in [point(-3, 127), point(78, 102), point(363, 155), mouth] {
            touch.move(.fish, from: MimiInteraction.dish, to: end, at: time(0.2))
            precondition(touch.frame(at: time(0.3), game: true).nearMouth == (end == mouth))
            let result = touch.end(at: end, time: time(0.4), play: true, quiet: false, reduced: false)
            precondition(result == (end == mouth ? .feed : .cancel))
            precondition(touch.frame(at: time(0.8), game: true).fish == nil)
        }
        touch.move(.fish, from: MimiInteraction.dish, to: mouth, at: start)
        precondition(touch.end(at: mouth, time: time(0.1), play: false, quiet: true, reduced: false) == .cancel)
        touch.move(.cat, from: cat, to: point(103, 103), at: start)
        touch.recordStroke()
        precondition(touch.end(at: cat, time: time(0.3), play: true, quiet: false, reduced: true) == .handled)
        precondition(!touch.frame(at: time(0.35), game: true).active)
        print("Gaze lag, drag threshold, boundaries, reduced motion, left and right throws, bounces and feeding passed")
    }

    @MainActor
    static func testPetFeedback(_ folder: URL) {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10))!
        var tracker = MimiStroke()
        func point(_ x: CGFloat?, _ time: TimeInterval, desktop: Bool = false) -> Bool {
            tracker.sample(x.map { CGPoint(x: $0, y: 22) }, at: start.addingTimeInterval(time), desktop: desktop)
        }
        precondition(!point(-30, 0) && !point(0, 0.05) && !point(30, 0.15) && !point(nil, 0.16))
        precondition(!point(-20, 0.2) && !point(15, 0.3) && point(-4, 0.4))
        precondition(!point(1, 0.45) && !point(-4, 0.58) && !point(-4, 0.99))
        precondition(!point(29, 1.1) && point(4, 1.25) && !point(nil, 1.26))
        precondition(!point(1, 2, desktop: true) && !point(-1, 2.25, desktop: true))
        precondition(point(0, 2.34, desktop: true) && !point(0, 3, desktop: true))
        precondition(!point(1, 5, desktop: true) && !point(nil, 5.1, desktop: true))
        precondition(!point(-21, 6, desktop: true) && !point(9, 6.1, desktop: true) && point(-9, 6.2, desktop: true))
        precondition(!point(0, 6.23, desktop: true) && !point(0, 7, desktop: true))

        let s = DeskStore(folder: folder, now: start)
        s.snooze()
        s.petInPanel(at: start)
        precondition(s.expression(at: start).pose == .blink && s.pausedUntil != nil)
        precondition(!s.expression(at: start.addingTimeInterval(3)).isPet && s.pausedUntil != nil)
        for i in 1...78 { s.sample(now: start.addingTimeInterval(Double(i * 60)), idle: 0) }
        let t = s.now
        let seconds = s.sitSeconds, count = s.state.petCountToday
        let stage = s.escalation, reminder = s.activeNudge
        precondition(s.isOverTarget && !s.canPlayWithMimi && s.canPetInPanel && !s.allowsArcade)
        s.petMimi(at: t)
        precondition(s.state.petCountToday == count)
        for i in 0..<8 {
            let at = t.addingTimeInterval(Double(i) * 0.15)
            s.petInPanel(at: at)
            precondition(s.expression(at: at).touchIndex == i + 1)
        }
        precondition(!s.expression(at: t.addingTimeInterval(6)).isPet)
        precondition(s.sitSeconds == seconds && s.activeNudge == reminder && s.escalation == stage)
        precondition(!s.feedMimi() && !s.claimRoundTicket() && s.todayStats.standCount == 0)
        for shield: ShieldReason in [.microphone, .meetingOrRecording, .fullscreen] {
            s.sample(now: s.now.addingTimeInterval(10), idle: 0, shield: shield)
            precondition(s.quietPet && !s.canPlayWithMimi && !s.allowsArcade && !ArcadeAudio.shouldPlay(store: s))
            s.petInPanel(at: s.now)
            precondition(s.expression(at: s.now).isPet && s.expression(at: s.now).pose == .sleeping)
        }
        s.sample(now: s.now.addingTimeInterval(10), idle: 0)
        s.startRest()
        let remaining = s.restRemaining
        s.petInPanel(at: s.now)
        precondition(s.isResting && s.restRemaining == remaining && s.expression(at: s.now).isPet)
        precondition(s.quietPet && !s.canPlayWithMimi && s.state.rewardCredits == 0)
        s.cancelRest()
        s.sample(now: start.addingTimeInterval(14 * 3600 - 300), idle: 0)
        s.petInPanel(at: s.now)
        precondition(s.atBedtime && s.expression(at: s.now).pose == .pillow && s.expression(at: s.now).isPet)
        let final = s.state.petCountToday
        s.setSystemSleeping(true)
        s.petInPanel(at: s.now)
        precondition(!s.canPetInPanel && s.state.petCountToday == final && s.moment == nil)
        s.setSystemSleeping(false)
        s.updateConfig { $0.mimiMode = false }
        s.petInPanel(at: s.now)
        precondition(!s.canPetInPanel && s.state.petCountToday == final && !s.expression(at: s.now).isPet)
        precondition(DeskStore(folder: folder, now: s.now).state.petCountToday == final)
        print("Pet gesture, quiet response, reminder priority, expiry, lock, opt-out and persistence passed")
    }

    static func testDesktopPreference() throws {
        let choices = DeskPetMode.allCases
        guard let walk = choices.first(where: { $0.rawValue == "自由散步" }) else {
            print("Missing independent free walk and nap choice. Modes:",choices.map(\.rawValue))
            exit(1)
        }
        let decoder = JSONDecoder()
        let old = Data(#"{"desktopMode":"偶尔探头","desktopLeft":true,"mimiMode":true}"#.utf8)
        var c = try decoder.decode(RhythmConfig.self, from:old)
        precondition(c.desktopMode == walk && c.desktopLeft)
        for compatible in [DeskPetMode.always,.off] {
            let json = Data("{\"desktopMode\":\"\(compatible.rawValue)\"}".utf8)
            let migrated = try decoder.decode(RhythmConfig.self,from:json)
            precondition(migrated.desktopMode==compatible)
        }
        let disabled = try decoder.decode(RhythmConfig.self,from:Data(#"{"mimiMode":false,"desktopMode":"偶尔探头"}"#.utf8))
        precondition(!disabled.mimiMode && disabled.desktopMode == .occasional)
        for choice in choices {
            c.desktopMode = choice
            let data = try JSONEncoder().encode(c)
            struct Previous: Decodable { var desktopMode: String }
            let previous = try decoder.decode(Previous.self,from:data)
            precondition(["偶尔探头","隐藏","常驻"].contains(previous.desktopMode))
            let reopened = try decoder.decode(RhythmConfig.self,from:data)
            precondition(reopened == c && reopened.desktopMode == choice)
        }
        for choice in [DeskPetMode.stroll,.always,.occasional] {
            c.desktopMode = choice
            c.toggleDesktop()
            precondition(c.desktopMode == .off)
            c = try decoder.decode(RhythmConfig.self,from:JSONEncoder().encode(c))
            c.toggleDesktop()
            precondition(c.desktopMode == choice,"Hide and return should restore the selected desktop behavior")
        }
        print("Four desktop choices, persisted side and 5.1 compatible mode encoding passed")
    }

    @MainActor
    static func testLivingRoom(_ folder: URL) throws {
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 10))!
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: start)! }
        var life = MimiLife()
        for offset in [0, 0, 2, 7, 10, 13, 14, 18] { life.markGoal(dayKey(day(offset))) }
        precondition(life.hasBox && life.hasTree && life.hasBed)
        precondition(life.goalDays.count == 7 && life.photoDays == [dayKey(day(18))])
        life.postpone(at: day(0))
        life.postpone(at: day(0))
        precondition(!life.quietHour(at: start))
        life.postpone(at: day(1))
        precondition(life.quietHour(at: day(6)))
        precondition(!life.quietHour(at: day(2).addingTimeInterval(3600)))
        precondition(!life.quietHour(at: day(7)))
        life.expire(before: day(10))
        precondition(life.postponed.isEmpty)
        let s = DeskStore(folder: folder, now: start)
        precondition(s.config.desktopMode.rawValue == "自由散步" && !s.config.desktopLeft && !s.feedMimi())
        let actions: [MimiPose] = [.blink, .purr, .flop, .flop, .bat, .bat, .annoyed]
        for (i, pose) in actions.enumerated() {
            let t = start.addingTimeInterval(Double(i) * 0.32)
            s.petMimi(at: t)
            precondition(s.expression(at: t).pose == pose)
        }
        s.petMimi(at: start.addingTimeInterval(6))
        precondition(s.moment?.pose == .blink && s.state.petCountToday == 8)
        s.updateConfig {
            $0.arcadeEnabled = false
            $0.desktopMode = .always
            $0.desktopLeft = true
            $0.dailyStandGoal = 3
        }
        var clock = start
        for n in 1...3 {
            s.startRest()
            clock = clock.addingTimeInterval(121)
            s.sample(now: clock, idle: 121)
            precondition(s.away && !s.feedMimi())
            clock = clock.addingTimeInterval(2)
            s.sample(now: clock, idle: 0)
            precondition(s.availableMeals == (n == 2 ? 0 : 1))
            precondition(s.feedMimi(at: clock) == (n != 2))
            precondition(!s.feedMimi(at: clock))
            precondition(!s.hasTicket && s.state.rewardCredits == 0 && s.canPlayWithMimi)
        }
        let reopened = DeskStore(folder: folder, now: clock)
        precondition(reopened.state.life.hasBox && reopened.availableMeals == 0)
        precondition(reopened.config.desktopLeft && reopened.config.desktopMode == .always && !reopened.config.arcadeEnabled)
        reopened.updateConfig {
            $0.dailyStandGoal = 6
            $0.arcadeEnabled = true
        }
        reopened.sample(now: day(1), idle: 0)
        precondition(reopened.state.life.hasBox && reopened.state.petCountToday == 0)
        reopened.grantDemoCreditForTest()
        precondition(reopened.claimRoundTicket())
        reopened.grantDemoCreditForTest()
        reopened.recordArcadeFinish(tableID: "a", score: 12, bestSlapInRun: 1, medalIDs: [])
        reopened.recordArcadeFinish(tableID: "a", score: 55, bestSlapInRun: 9, medalIDs: ["fake"])
        precondition(reopened.hasTicket && reopened.todayStats.handsPlayed == 1 && reopened.state.tableRecords["a"] == 12)
        reopened.setFocus(minutes: 20)
        reopened.petMimi()
        precondition(reopened.state.petCountToday == 0 && reopened.expression(at: day(1)).pose == .sleeping)
        reopened.setFocus(minutes: 0)
        reopened.sample(now: day(1).addingTimeInterval(13 * 3600 + 31 * 60), idle: 0)
        precondition(reopened.expression(at: reopened.now).pose == .pillow && !reopened.hasTicket)

        let learner = DeskStore(folder: folder.appendingPathComponent("prefs"), now: start)
        learner.updateConfig { $0.useAgentWindow = true }
        for n in 0...2 {
            for i in 0...36 {
                learner.sample(
                    now: day(n).addingTimeInterval(Double(i * 60)), idle: 0, agent: AgentPulse(busy: true, name: "Codex"))
            }
            learner.sample(now: day(n).addingTimeInterval(2175), idle: 15, agent: AgentPulse(busy: true, name: "Codex"))
            if n < 2 {
                precondition(learner.activeNudge == .agentWindow)
                learner.snooze()
            } else {
                precondition(learner.earlyQuiet && learner.activeNudge == nil)
                for i in 37...45 {
                    learner.sample(
                        now: day(n).addingTimeInterval(Double(i * 60)), idle: 15,
                        agent: AgentPulse(busy: true, name: "Codex"))
                }
                precondition(learner.activeNudge == .naturalPause, "Deferrals must never hide the normal reminder")
            }
        }
        learner.updateConfig { $0.adaptiveTiming = false }
        precondition(learner.state.life.postponed.isEmpty)
    }

    @MainActor
    static func testContextPriority(_ folder: URL) throws {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 14))!
        for (i, shield) in ([nil, .microphone, .meetingOrRecording, .fullscreen] as [ShieldReason?]).enumerated() {
            let s = DeskStore(folder: folder.appendingPathComponent(String(i)), now: start)
            if shield == nil { s.setFocus(minutes: 60) }
            var alerts = 0
            s.onRewardReady = { alerts += 1 }
            for j in stride(from: 5, through: 600, by: 5) {
                s.sample(now: start.addingTimeInterval(Double(j)), idle: 0, shield: shield)
            }
            s.sample(now: start.addingTimeInterval(905), idle: 305, shield: shield)
            s.sample(now: start.addingTimeInterval(910), idle: 0, shield: shield)
            precondition(alerts == 0 && !s.hasTicket && !s.claimRoundTicket() && !s.justEarnedReward)
            precondition(!s.allowsCompanion)
            s.setFocus(minutes: 0)
            s.sample(now: start.addingTimeInterval(915), idle: 0)
            precondition(alerts == 0 && s.hasTicket)
            s.tab = .rewards
            s.updateConfig { $0.mimiMode = false }
            precondition(!s.hasTicket && !s.claimRoundTicket() && s.tab == .today)
            s.updateConfig {
                $0.mimiMode = true
                $0.arcadeEnabled = false
            }
            precondition(s.allowsCompanion && !s.hasTicket)
            s.updateConfig { $0.arcadeEnabled = true }
            precondition(s.hasTicket)
            s.sample(now: start.addingTimeInterval(9 * 3600 + 31 * 60), idle: 1)
            precondition(s.atBedtime && !s.hasTicket)
            s.muteBedtimeTonight()
            precondition(s.atBedtime && !s.hasTicket)
        }
    }

    @MainActor
    static func testVitalityScoreCalibration(_ folder: URL) throws {
        let morning = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9, minute: 30))!
        let store = DeskStore(folder: folder, now: morning)
        precondition((0...100).contains(store.vitalityScore) && store.vitalityScore >= 80)

        var cursor = morning
        // Healthy pace: 2 breaks in 90m, longestSit 40m (< 60m) -> score >= 85
        for _ in 0..<2 {
            for _ in 0..<40 {
                cursor = cursor.addingTimeInterval(60)
                store.sample(now: cursor, idle: 1)
            }
            store.startRest(customSeconds: 120)
            cursor = cursor.addingTimeInterval(120)
            store.sample(now: cursor, idle: 120)
        }
        let healthyScore = store.vitalityScore
        precondition(healthyScore >= 85, "Expected >= 85 for healthy pace, got \(healthyScore)")

        // Over-sit 75 minutes unbroken (> 60m redline) -> drops below 80
        for _ in 0..<75 {
            cursor = cursor.addingTimeInterval(60)
            store.sample(now: cursor, idle: 1)
        }
        let overSitScore = store.vitalityScore
        precondition(overSitScore < 80, "Expected < 80 after 75m unbroken sit, got \(overSitScore)")

        // Past bedtime overdue -> lowers score compared to muted/compliant bedtime with identical stats
        let lateNight = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 23, minute: 45))!
        store.sample(now: lateNight, idle: 5)
        precondition(store.isBedtimeOverdue)
        let overdueScore = store.vitalityScore
        store.muteBedtimeTonight()
        precondition(!store.isBedtimeOverdue)
        precondition(overdueScore < store.vitalityScore && overdueScore >= 0)
    }

    static func testAgentWatcherHumanCorrelation(_ fakeHome: URL) throws {
        let fm = FileManager.default
        let now = Date()
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month, .day], from: now)

        let codexDir = fakeHome.appendingPathComponent(
            String(format: ".codex/sessions/%04d/%02d/%02d", c.year!, c.month!, c.day!),
            isDirectory: true
        )
        let claudeDir = fakeHome.appendingPathComponent(".claude/projects/demo-proj", isDirectory: true)
        try fm.createDirectory(at: codexDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: claudeDir, withIntermediateDirectories: true)

        let daemonFile = codexDir.appendingPathComponent("daemon.jsonl")
        try Data("{\"payload\":{\"type\":\"task_started\"}}\n".utf8).write(to: daemonFile)
        try fm.setAttributes(
            [
                .creationDate: now.addingTimeInterval(-10800),
                .modificationDate: now.addingTimeInterval(-2),
            ], ofItemAtPath: daemonFile.path)

        let claudeFile = claudeDir.appendingPathComponent("interactive.jsonl")
        try Data("{\"type\":\"assistant\"}\n{\"type\":\"cost-state\"}\n".utf8).write(to: claudeFile)
        try fm.setAttributes(
            [
                .creationDate: now.addingTimeInterval(-3600),
                .modificationDate: now.addingTimeInterval(-600),
            ], ofItemAtPath: claudeFile.path)

        var watcher = LocalAgentWatcher(home: fakeHome)
        let p1 = watcher.poll(now: now, idleSeconds: 120)
        precondition(p1 == .idle, "Background daemon falsely latched on baseline!")

        try Data("{\"payload\":{\"type\":\"task_started\"}}\n{\"type\":\"custom_tool_call\"}\n".utf8).write(to: daemonFile)
        let t2 = now.addingTimeInterval(12)
        try fm.setAttributes([.modificationDate: t2], ofItemAtPath: daemonFile.path)
        let p2 = watcher.poll(now: t2, idleSeconds: 1)
        precondition(p2 == .idle, "Pre-existing daemon falsely latched on mouse move!")

        try Data("{\"type\":\"user\"}\n{\"type\":\"api-request\"}\n".utf8).write(to: claudeFile)
        let t3 = now.addingTimeInterval(25)
        try fm.setAttributes([.modificationDate: t3], ofItemAtPath: claudeFile.path)
        let p3 = watcher.poll(now: t3.addingTimeInterval(12), idleSeconds: 12)
        precondition(
            p3.busy && p3.name == "Claude" && p3.key?.hasSuffix("/interactive.jsonl") == true,
            "Expected Claude busy, got \(p3)")

        try Data("{\"type\":\"user\"}\n{\"type\":\"api-request\"}\n{\"type\":\"cost-state\"}\n".utf8).write(to: claudeFile)
        let t4 = now.addingTimeInterval(55)
        try fm.setAttributes([.modificationDate: t4], ofItemAtPath: claudeFile.path)
        let p4 = watcher.poll(now: t4.addingTimeInterval(2), idleSeconds: 30)
        precondition(p4 == .idle, "Expected idle after cost-state, got \(p4)")
        let manual = codexDir.appendingPathComponent("active.jsonl")
        let t5 = now.addingTimeInterval(80)
        try Data(#"{"payload":{"type":"task_started"}}"#.utf8).write(to: manual)
        try fm.setAttributes([.modificationDate: t5], ofItemAtPath: manual.path)
        let started = watcher.poll(now: t5, idleSeconds: 1)
        precondition(started.key?.hasSuffix("/active.jsonl") == true && started.busy)
        let stale = watcher.poll(now: t5.addingTimeInterval(40), idleSeconds: 41)
        precondition(stale == .idle)
        let t6 = t5.addingTimeInterval(43)
        try Data(#"{"payload":{"type":"task_complete"}}"#.utf8).write(to: manual)
        try fm.setAttributes([.modificationDate: t6], ofItemAtPath: manual.path)
        let done = watcher.poll(now: t6, idleSeconds: 44)
        precondition(done.finishedIDs == [started.key!] && !done.busy)
        precondition(watcher.poll(now: t6, idleSeconds: 44).finishedIDs.isEmpty)
    }

    static func testShieldAndMicSensors() {
        precondition(
            ScreenShieldSensor.evaluate(options: [.fullScreen], frontmostBundleID: "com.apple.Safari", micActive: false)
                == .fullscreen)
        precondition(
            ScreenShieldSensor.evaluate(options: [], frontmostBundleID: "com.tencent.meeting", micActive: false)
                == .meetingOrRecording)
        precondition(
            ScreenShieldSensor.evaluate(options: [], frontmostBundleID: "com.apple.TextEdit", micActive: true) == .microphone
        )
        precondition(
            ScreenShieldSensor.evaluate(options: [], frontmostBundleID: "com.apple.TextEdit", micActive: false) == nil)
        let live = LiveEnvironmentSensor()
        _ = live.idleSeconds()
        _ = MicSensor.isPhysicalMicActive()
    }

    static func testOwnedFilesZeroForbiddenPunctuation() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let owned = [
            "Info.plist",
            "Sources/ArcadeAudio.swift",
            "Sources/RhythmEngine.swift",
            "Sources/DeskStore.swift",
            "Sources/PanelViews.swift",
            "Sources/XiaoXieApp.swift",
            "Tests/RhythmEngineTests.swift",
            "Tests/StoreAndSensorTests.swift",
        ]
        let forbidden = [
            "\u{2014}",
            "\u{2013}",
            String(repeating: "-", count: 2),
            "\u{300C}",
            "\u{300D}",
            "\u{300E}",
            "\u{300F}",
        ]
        for rel in owned {
            let url = root.appendingPathComponent(rel)
            let text = try String(contentsOf: url, encoding: .utf8)
            for token in forbidden {
                precondition(!text.contains(token), "Forbidden punctuation \(token) found in \(rel)")
            }
        }
    }
}
