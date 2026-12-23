import Foundation

@main
struct RhythmEngineTests {
    static func main() {
        let cal = Calendar.current
        let base = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10, minute: 0, second: 0))!

        testShortIdleDoesNotResetSitting(base: base)
        testAgentWaitWindowEarlyNudge(base: base)
        testTypingHoldOffAndHardRedline(base: base)
        testAwayRollbackAndScreenLock(base: base)
        testShieldsHonestRestAndBedtime(base: base, cal: cal)
        testZeroClickAutoStand105Seconds(base: base)
        testThreeTierEscalationAndCabin90sUnlock(base: base)
        testTimelineSegmentCoalescingAndBounds(base: base)
        testGuidedRestStandVsTicketThresholdAndConfig(base: base)
        testRestNeedsHandsOff(base)
        testNoPhantomBreakOrLateInterruption(base)
        print("RhythmEngineTests passed")
    }

    /// Regression for v1 bug: 2 to 4 minute pauses while watching an Agent or video must not reset sit time.
    static func testShortIdleDoesNotResetSitting(base: Date) {
        var engine = RhythmEngine()
        var cfg = RhythmConfig()
        cfg.sitTargetMinutes = 45
        cfg.useAgentWindow = false

        var t: TimeInterval = 0
        func step(_ dt: TimeInterval, idle: TimeInterval) -> NudgeReason? {
            t += dt
            return engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: idle), config: cfg)
        }

        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)
        for _ in 0..<(15 * 12) { precondition(step(5, idle: 0) == nil) }
        for i in 1...42 { precondition(step(5, idle: TimeInterval(i * 5)) == nil) }
        precondition(!engine.away && engine.stats.standCount == 0)
        for _ in 0..<(15 * 12) { precondition(step(5, idle: 0) == nil) }
        for i in 1...36 { precondition(step(5, idle: TimeInterval(i * 5)) == nil) }
        precondition(!engine.away && engine.stats.standCount == 0)
        for _ in 0..<(9 * 12) { _ = step(5, idle: 0) }

        precondition(engine.sitSeconds == 2730, "Expected 2730s, got \(engine.sitSeconds)")
        _ = step(5, idle: 5)
        _ = step(5, idle: 10)
        let fired = step(5, idle: 15)
        precondition(fired == .naturalPause, "Expected naturalPause, got \(String(describing: fired))")
    }

    static func testAgentWaitWindowEarlyNudge(base: Date) {
        var engine = RhythmEngine()
        let cfg = RhythmConfig(useAgentWindow: true)
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        var t: TimeInterval = 0
        for _ in 0..<(20 * 12) {
            t += 5
            let r = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0), config: cfg)
            precondition(r == nil)
        }
        t += 20
        precondition(
            engine.tick(
                SampleInput(now: base.addingTimeInterval(t), idleSeconds: 20, agentBusy: true, agentName: "Claude"),
                config: cfg) == nil)

        for _ in 0..<(13 * 12) {
            t += 5
            precondition(
                engine.tick(
                    SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1, agentBusy: true, agentName: "Claude"),
                    config: cfg) == nil)
        }
        t += 5
        precondition(
            engine.tick(
                SampleInput(now: base.addingTimeInterval(t), idleSeconds: 3, agentBusy: true, agentName: "Claude"),
                config: cfg) == nil)

        t += 12
        let nudge = engine.tick(
            SampleInput(now: base.addingTimeInterval(t), idleSeconds: 12, agentBusy: true, agentName: "Claude"), config: cfg)
        precondition(nudge == .agentWindow)
        precondition(engine.activeAgentName == "Claude")
        precondition(engine.awaitingStand)
        precondition(engine.escalation == .gentleCard)

        engine.startRest(now: base.addingTimeInterval(t), durationSeconds: 120)
        precondition(engine.isResting && engine.escalation == .none && !engine.awaitingStand)
        t += 120
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 120), config: cfg)
        precondition(!engine.isResting)
        precondition(engine.sitSeconds == 0)
        precondition(engine.stats.standCount == 1 && engine.stats.agentBreaks == 1)
        precondition(engine.stats.segments.contains { $0.kind == .agentRest })
    }

    static func testTypingHoldOffAndHardRedline(base: Date) {
        var engine = RhythmEngine()
        var cfg = RhythmConfig()
        cfg.sitTargetMinutes = 40
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        for stepIdx in 1..<(55 * 12) {
            let now = base.addingTimeInterval(TimeInterval(stepIdx * 5))
            let r = engine.tick(SampleInput(now: now, idleSeconds: 2), config: cfg)
            precondition(r == nil, "Unexpected interruption at \(stepIdx * 5)s")
        }
        let hard = engine.tick(SampleInput(now: base.addingTimeInterval(55 * 60), idleSeconds: 2), config: cfg)
        precondition(hard == .hardLimit)
    }

    static func testAwayRollbackAndScreenLock(base: Date) {
        var engine = RhythmEngine()
        let cfg = RhythmConfig()
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        var t: TimeInterval = 0
        for _ in 0..<(20 * 12) {
            t += 5
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0), config: cfg)
        }
        precondition(engine.sitSeconds == 1200 && engine.stats.longestSitSeconds == 1200)

        for i in 1...60 {
            t += 5
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: TimeInterval(i * 5)), config: cfg)
        }
        precondition(engine.away)
        precondition(engine.sitSeconds == 0)
        precondition(engine.stats.standCount == 1)
        precondition(engine.stats.longestSitSeconds == 1200, "Longest inflated to \(engine.stats.longestSitSeconds)")

        for _ in 0..<(15 * 12) {
            t += 5
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0), config: cfg)
        }
        precondition(!engine.away && engine.sitSeconds == 900)

        t += 5
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 5, lockedOrAsleep: true), config: cfg)
        t += 25
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0, lockedOrAsleep: false), config: cfg)
        precondition(engine.sitSeconds >= 900 && engine.stats.standCount == 1)

        t += 5
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 5, lockedOrAsleep: true), config: cfg)
        t += 100
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0, lockedOrAsleep: false), config: cfg)
        precondition(engine.sitSeconds == 0 && engine.stats.standCount == 2)
    }

    static func testShieldsHonestRestAndBedtime(base: Date, cal: Calendar) {
        var engine = RhythmEngine()
        var cfg = RhythmConfig()
        cfg.sitTargetMinutes = 30
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        var t: TimeInterval = 0
        for _ in 0..<(31 * 12) {
            t += 5
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0, shield: .microphone), config: cfg)
        }
        t += 20
        precondition(
            engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 20, shield: .microphone), config: cfg)
                == nil)
        precondition(engine.escalation == .none)
        t += 5
        precondition(
            engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 25, shield: nil), config: cfg)
                == .naturalPause)

        let beforeSit = engine.sitSeconds
        engine.startRest(now: base.addingTimeInterval(t), durationSeconds: 120)
        t += 15
        let counted = engine.finishRest(now: base.addingTimeInterval(t), targetDuration: 120)
        precondition(!counted && engine.stats.standCount == 0 && engine.sitSeconds == beforeSit)

        var nightEngine = RhythmEngine()
        var nightCfg = RhythmConfig()
        nightCfg.bedtimeMinutes = 23 * 60 + 30
        let lateEvening = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 23, minute: 31))!
        precondition(
            nightEngine.tick(SampleInput(now: lateEvening.addingTimeInterval(-120), idleSeconds: 0), config: nightCfg) == nil
        )
        let bedNudge = nightEngine.tick(SampleInput(now: lateEvening, idleSeconds: 10), config: nightCfg)
        precondition(bedNudge == .bedtime)
        precondition(!nightEngine.awaitingStand)
        nightEngine.muteBedtimeTonight(now: lateEvening, bedtimeMinutes: nightCfg.bedtimeMinutes)
        var nightCursor = lateEvening
        for _ in 0..<45 {
            nightCursor = nightCursor.addingTimeInterval(60)
            precondition(nightEngine.tick(SampleInput(now: nightCursor, idleSeconds: 10), config: nightCfg) == nil)
        }
        precondition(!nightEngine.isBedtimeOverdue(now: nightCursor, config: nightCfg))
    }

    static func testZeroClickAutoStand105Seconds(base: Date) {
        var engine = RhythmEngine()
        let cfg = RhythmConfig(useAgentWindow: true)
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        var t: TimeInterval = 0
        for _ in 0..<36 {
            t += 60
            _ = engine.tick(
                SampleInput(now: base.addingTimeInterval(t), idleSeconds: 2, agentBusy: true, agentName: "Codex"),
                config: cfg)
        }
        // Trigger opportunistic Agent nudge at 15s idle
        t += 15
        let fired = engine.tick(
            SampleInput(now: base.addingTimeInterval(t), idleSeconds: 15, agentBusy: true, agentName: "Codex"), config: cfg)
        precondition(fired == .agentWindow)
        precondition(engine.awaitingStand)
        precondition(engine.autoStandProgressSeconds == 15)

        // Brief keystroke resets progress to 0 while keeping awaitingStand armed
        t += 3
        _ = engine.tick(
            SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1, agentBusy: true, agentName: "Codex"), config: cfg)
        precondition(engine.awaitingStand && engine.autoStandProgressSeconds == 0)

        // Hands off keyboard/mouse: 10s (<15s -> 0), 45s (-> 45), 104s (-> 104), 105s (-> completes!)
        t += 10
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 10), config: cfg)
        precondition(engine.autoStandProgressSeconds == 0)

        t += 35
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 45), config: cfg)
        precondition(engine.autoStandProgressSeconds == 45)

        t += 59
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 104), config: cfg)
        precondition(engine.awaitingStand && engine.autoStandProgressSeconds == 104 && engine.stats.standCount == 0)

        t += 1
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 105), config: cfg)
        precondition(engine.stats.standCount == 1)
        precondition(engine.stats.agentBreaks == 1)
        precondition(engine.completedBreakCount == 1)
        precondition(engine.sitSeconds == 0)
        precondition(!engine.awaitingStand && engine.autoStandProgressSeconds == 0)
        precondition(engine.escalation == .none && engine.activeNudge == nil)
        precondition(engine.stats.segments.last?.kind == .agentRest)

        // Staying away past 5 minutes must not double-count standCount or accumulate fake sitSeconds
        t += 220
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 325), config: cfg)
        precondition(engine.stats.standCount == 1 && engine.completedBreakCount == 1 && engine.sitSeconds == 0)

        // Touch input again -> starts clean new focus stretch
        t += 5
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 0), config: cfg)
        precondition(!engine.away)
    }

    static func testThreeTierEscalationAndCabin90sUnlock(base: Date) {
        var engine = RhythmEngine()
        var cfg = RhythmConfig()
        cfg.sitTargetMinutes = 45
        cfg.maxEscalation = 3
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        var t: TimeInterval = 0
        // Sit 45m + 15s pause -> L1 gentleCard
        for _ in 0..<45 {
            t += 60
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1), config: cfg)
        }
        t += 15
        let l1 = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 15), config: cfg)
        precondition(l1 == .naturalPause && engine.escalation == .gentleCard)

        // User dismisses card and keeps typing to 55m (45 + 10) -> L2 edgeAura
        engine.dismissNudge(now: base.addingTimeInterval(t), config: cfg)
        precondition(engine.escalation == .none)
        for _ in 0..<10 {
            t += 60
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1), config: cfg)
        }
        precondition(engine.escalation == .edgeAura, "Expected edgeAura at 55m, got \(engine.escalation)")

        // Respect maxEscalation = 2 cap even past 65m
        var capped2 = cfg
        capped2.maxEscalation = 2
        for _ in 0..<10 {
            t += 60
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1), config: capped2)
        }
        precondition(engine.escalation == .edgeAura)

        // With maxEscalation = 3 at 65m+ -> L3 breathingCabin
        t += 5
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1), config: cfg)
        precondition(engine.escalation == .breathingCabin)

        // Fullscreen shield immediately suppresses L3 cabin to .none
        t += 5
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1, shield: .fullscreen), config: cfg)
        precondition(engine.escalation == .none)

        // Exiting fullscreen restores L3 cabin
        t += 5
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1, shield: nil), config: cfg)
        precondition(engine.escalation == .breathingCabin && engine.awaitingStand)

        // Inside L3 cabin, 90s of hands-off (idle >= 90) unlocks screen and completes qualified break!
        t += 45
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 45), config: cfg)
        precondition(engine.autoStandProgressSeconds == 45 && engine.escalation == .breathingCabin)

        t += 45
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 90), config: cfg)
        precondition(engine.escalation == .none)
        precondition(engine.sitSeconds == 0)
        precondition(engine.stats.standCount == 1 && engine.completedBreakCount == 1)
    }

    static func testTimelineSegmentCoalescingAndBounds(base: Date) {
        var engine = RhythmEngine()
        var cfg = RhythmConfig()
        cfg.sitTargetMinutes = 30
        _ = engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)

        var t: TimeInterval = 0
        // 29 minutes of normal focus ticks coalesce into 1 .focus segment
        for _ in 0..<(29 * 4) {
            t += 15
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1), config: cfg)
        }
        precondition(engine.stats.segments.count == 1 && engine.stats.segments[0].kind == .focus)

        // Cross 30m target for 6 minutes -> appends 1 .overTarget segment
        for _ in 0..<(6 * 4) {
            t += 15
            _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 1), config: cfg)
        }
        precondition(engine.stats.segments.count == 2)
        precondition(engine.stats.segments[0].kind == .focus && engine.stats.segments[1].kind == .overTarget)

        // Take a 2-minute guided rest -> appends .rest without overlapping previous segments
        engine.startRest(now: base.addingTimeInterval(t), durationSeconds: 120)
        t += 120
        _ = engine.tick(SampleInput(now: base.addingTimeInterval(t), idleSeconds: 120), config: cfg)
        precondition(engine.stats.segments.count == 3 && engine.stats.segments[2].kind == .rest)

        var prevEnd = 0
        var ids = Set<String>()
        for seg in engine.stats.segments {
            precondition(seg.startMinute >= 0 && seg.endMinute <= 1440 && seg.startMinute < seg.endMinute)
            precondition(seg.startMinute >= prevEnd, "Overlapping segment \(seg)")
            precondition(ids.insert(seg.id).inserted, "Duplicate segment id \(seg.id)")
            prevEnd = seg.endMinute
        }
    }

    static func testGuidedRestStandVsTicketThresholdAndConfig(base: Date) {
        let legacyConfigJSON = Data("{\"sitTargetMinutes\":45,\"restSeconds\":120}".utf8)
        let decodedCfg = try! JSONDecoder().decode(RhythmConfig.self, from: legacyConfigJSON)
        precondition(decodedCfg.gameSoundEnabled == true, "Legacy RhythmConfig should default gameSoundEnabled to true")

        var cfg = RhythmConfig()
        func trial(_ duration: Int, _ observed: Int, _ stand: Int, _ ticket: Int) {
            var item = RhythmEngine()
            cfg.restSeconds = duration
            _ = item.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)
            item.startRest(now: base, durationSeconds: duration)
            let end = base.addingTimeInterval(Double(observed))
            item.tick(SampleInput(now: end, idleSeconds: Double(observed)), config: cfg)
            if observed < duration { _ = item.finishRest(now: end, targetDuration: duration) }
            precondition(item.stats.standCount == stand && item.completedBreakCount == stand)
            precondition(item.completedTicketBreakCount == ticket && item.stats.inferredBreaks == 0)
        }
        trial(120, 15, 0, 0)
        trial(120, 65, 1, 0)
        trial(120, 119, 1, 0)
        trial(120, 120, 1, 1)
        trial(60, 60, 1, 0)
        trial(180, 75, 1, 0)
        trial(180, 120, 1, 1)
        trial(300, 300, 1, 1)
    }

    static func testNoPhantomBreakOrLateInterruption(_ base: Date) {
        let config = RhythmConfig(useAgentWindow: true)
        var missing = RhythmEngine(initialSitSeconds: 1200)
        _ = missing.tick(SampleInput(now: base, idleSeconds: 0), config: config)
        missing.startRest(now: base, durationSeconds: 120)
        _ = missing.tick(SampleInput(now: base.addingTimeInterval(432), idleSeconds: 0), config: config)
        precondition(missing.stats.standCount == 0 && missing.completedTicketBreakCount == 0)
        var lock = RhythmEngine(initialSitSeconds: 1200)
        _ = lock.tick(SampleInput(now: base, idleSeconds: 0), config: config)
        _ = lock.tick(SampleInput(now: base.addingTimeInterval(5), idleSeconds: 0, lockedOrAsleep: true), config: config)
        _ = lock.tick(SampleInput(now: base.addingTimeInterval(93), idleSeconds: 0), config: config)
        precondition(lock.stats.standCount == 0, "A lock lasting 88 seconds cannot earn a break")
        var sleeping = RhythmEngine(initialSitSeconds: 1200)
        _ = sleeping.tick(SampleInput(now: base, idleSeconds: 0), config: config)
        sleeping.startRest(now: base, durationSeconds: 300)
        _ = sleeping.tick(SampleInput(now: base.addingTimeInterval(2), idleSeconds: 0, lockedOrAsleep: true), config: config)
        _ = sleeping.tick(SampleInput(now: base.addingTimeInterval(338), idleSeconds: 0), config: config)
        precondition(sleeping.stats.standCount == 1 && sleeping.completedTicketBreakCount == 1)
        let late = Calendar.current.date(bySettingHour: 23, minute: 30, second: 10, of: base)!
        var night = RhythmEngine(initialSitSeconds: 4200)
        precondition(night.tick(SampleInput(now: late, idleSeconds: 4), config: config) == .bedtime)
        _ = night.tick(SampleInput(now: late.addingTimeInterval(5), idleSeconds: 4), config: config)
        precondition(night.activeNudge == .bedtime && night.escalation == .gentleCard && !night.awaitingStand)
        var paused = RhythmEngine(initialSitSeconds: 2200)
        let agent = SampleInput(now: base, idleSeconds: 15, agentBusy: true)
        precondition(paused.tick(agent, config: config) == .agentWindow)
        paused.dismissNudge(now: base, config: config)
        _ = paused.tick(SampleInput(now: base.addingTimeInterval(1), idleSeconds: 16, agentBusy: true), config: config)
        precondition(paused.activeNudge == nil && !paused.awaitingStand)
    }

    static func testRestNeedsHandsOff(_ base: Date) {
        for duration in [60, 120] {
            var engine = RhythmEngine(initialSitSeconds: 900)
            var cfg = RhythmConfig()
            cfg.restSeconds = duration
            engine.tick(SampleInput(now: base, idleSeconds: 0), config: cfg)
            engine.startRest(now: base, durationSeconds: duration)
            for i in 1...duration {
                engine.tick(SampleInput(now: base.addingTimeInterval(Double(i)), idleSeconds: 0), config: cfg)
            }
            precondition(!engine.isResting && engine.lastRestInterrupted)
            precondition(engine.stats.standCount == 0 && engine.completedTicketBreakCount == 0)
            precondition(engine.sitSeconds == 900 + duration)
            precondition(!engine.stats.segments.contains { $0.kind == .rest })
        }
        var auto = RhythmEngine(initialSitSeconds: 2800)
        auto.tick(SampleInput(now: base, idleSeconds: 15), config: RhythmConfig())
        auto.tick(SampleInput(now: base.addingTimeInterval(90), idleSeconds: 105), config: RhythmConfig())
        precondition(auto.stats.inferredBreaks == 1 && auto.stats.standCount == 1)

    }
}
