import Foundation

enum EscalationLevel: Int, Codable, Comparable {
    case none = 0
    case gentleCard = 1
    case edgeAura = 2
    case breathingCabin = 3

    static func < (lhs: EscalationLevel, rhs: EscalationLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

enum NudgeReason: String, Codable, Equatable {
    case agentWindow
    case naturalPause
    case hardLimit
    case bedtime

    var badgeText: String {
        switch self {
        case .agentWindow: return "趁空小歇"
        case .naturalPause: return "起身活动"
        case .hardLimit: return "久坐满时"
        case .bedtime: return "晚间收工"
        }
    }
}

enum ShieldReason: String, Codable, Equatable {
    case microphone
    case meetingOrRecording
    case fullscreen

    var label: String {
        switch self {
        case .microphone: return "收音免打扰"
        case .meetingOrRecording: return "会议录屏免打扰"
        case .fullscreen: return "全屏免打扰"
        }
    }

    var symbol: String {
        switch self {
        case .microphone: return "mic.fill"
        case .meetingOrRecording: return "video.fill"
        case .fullscreen: return "rectangle.inset.filled"
        }
    }
}

struct TimelineSegment: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        case focus
        case overTarget
        case rest
        case agentRest
    }

    var id: String { "\(startMinute)-\(kind.rawValue)" }
    var startMinute: Int
    var endMinute: Int
    var kind: Kind

    init(startMinute: Int, endMinute: Int, kind: Kind) {
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.kind = kind
    }
}

struct DailyStats: Codable, Equatable {
    var activeSeconds: Int = 0
    var longestSitSeconds: Int = 0
    var standCount: Int = 0
    var agentBreaks: Int = 0
    var handsPlayed: Int = 0
    var inferredBreaks: Int = 0
    var legacyBreaks: Int = 0
    var segments: [TimelineSegment] = []

    init(
        activeSeconds: Int = 0,
        longestSitSeconds: Int = 0,
        standCount: Int = 0,
        agentBreaks: Int = 0,
        handsPlayed: Int = 0,
        segments: [TimelineSegment] = []
    ) {
        self.activeSeconds = activeSeconds
        self.longestSitSeconds = longestSitSeconds
        self.standCount = standCount
        self.agentBreaks = agentBreaks
        self.handsPlayed = handsPlayed
        self.segments = segments
    }

    enum CodingKeys: String, CodingKey {
        case activeSeconds
        case longestSitSeconds
        case standCount
        case agentBreaks
        case handsPlayed
        case inferredBreaks
        case legacyBreaks
        case segments
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.activeSeconds = try c.decodeIfPresent(Int.self, forKey: .activeSeconds) ?? 0
        self.longestSitSeconds = try c.decodeIfPresent(Int.self, forKey: .longestSitSeconds) ?? 0
        self.standCount = try c.decodeIfPresent(Int.self, forKey: .standCount) ?? 0
        self.agentBreaks = try c.decodeIfPresent(Int.self, forKey: .agentBreaks) ?? 0
        self.inferredBreaks = min(self.standCount, max(0, try c.decodeIfPresent(Int.self, forKey: .inferredBreaks) ?? 0))
        self.handsPlayed = try c.decodeIfPresent(Int.self, forKey: .handsPlayed) ?? 0
        let unclassified = c.contains(.inferredBreaks) ? 0 : self.standCount
        self.legacyBreaks = max(
            0, min(self.standCount, try c.decodeIfPresent(Int.self, forKey: .legacyBreaks) ?? unclassified))
        self.segments = try c.decodeIfPresent([TimelineSegment].self, forKey: .segments) ?? []
    }
}

enum DeskPetMode: String, Codable, CaseIterable {
    case stroll = "自由散步"
    case occasional = "偶尔探头"
    case always = "常驻"
    case off = "隐藏"
}

/// Remember only the final location of the pet, as fractions of usable
/// space. No input device positions, display serial numbers or motion log.
struct MimiSpot: Codable, Equatable {
    var display: Int
    var x, y: Double
}

struct RhythmConfig: Codable, Equatable {
    var sitTargetMinutes: Int = 45
    var restSeconds: Int = 120
    var dailyStandGoal: Int = 6
    var useAgentWindow: Bool = false
    var useSmartShield: Bool = true
    var useFloatingCard: Bool = true
    var showMenuMinutes: Bool = true
    var bedtimeEnabled: Bool = true
    var bedtimeMinutes: Int = 23 * 60 + 30
    var mimiMode: Bool = true
    var arcadeEnabled = true
    var adaptiveTiming = true
    // A 5.1 app must still be able to decode the entire journal on rollback.
    // Keep desktopMode on disk in its original three-value vocabulary.
    private var cornerMode: DeskPetMode = .occasional
    private var desktopPreference: DeskPetMode = .stroll
    var desktopMode: DeskPetMode {
        get { cornerMode == .off ? .off : desktopPreference }
        set {
            if newValue != .off { desktopPreference = newValue }
            cornerMode = newValue == .stroll ? .occasional : newValue
        }
    }

    mutating func toggleDesktop() {
        desktopMode = desktopMode == .off ? desktopPreference : .off
    }

    var desktopSpot: MimiSpot?
    var passThrough = false
    var watchOrca = false
    var quotaMode: MimiQuotaMode = .off
    var quotaPin: MimiSource?
    var watchDSH = false
    var dshPort = 3080
    var signalMimi = true
    var desktopLeft = false {
        didSet { if oldValue != desktopLeft { desktopSpot = nil } }
    }
    var maxEscalation: Int = 3
    var enableHotKeys: Bool = true
    var gameSoundEnabled: Bool = true

    init(
        sitTargetMinutes: Int = 45,
        restSeconds: Int = 120,
        dailyStandGoal: Int = 6,
        useAgentWindow: Bool = false,
        useSmartShield: Bool = true,
        useFloatingCard: Bool = true,
        showMenuMinutes: Bool = true,
        bedtimeEnabled: Bool = true,
        bedtimeMinutes: Int = 23 * 60 + 30,
        mimiMode: Bool = true,
        maxEscalation: Int = 3,
        enableHotKeys: Bool = true,
        gameSoundEnabled: Bool = true
    ) {
        self.sitTargetMinutes = sitTargetMinutes
        self.restSeconds = restSeconds
        self.dailyStandGoal = dailyStandGoal
        self.useAgentWindow = useAgentWindow
        self.useSmartShield = useSmartShield
        self.useFloatingCard = useFloatingCard
        self.showMenuMinutes = showMenuMinutes
        self.bedtimeEnabled = bedtimeEnabled
        self.bedtimeMinutes = bedtimeMinutes
        self.mimiMode = mimiMode
        self.maxEscalation = maxEscalation
        self.enableHotKeys = enableHotKeys
        self.gameSoundEnabled = gameSoundEnabled
    }

    enum CodingKeys: String, CodingKey {
        case sitTargetMinutes
        case restSeconds
        case dailyStandGoal
        case useAgentWindow
        case useSmartShield
        case useFloatingCard
        case showMenuMinutes
        case bedtimeEnabled
        case bedtimeMinutes
        case mimiMode, arcadeEnabled, adaptiveTiming, desktopPreference, desktopLeft
        case desktopSpot, passThrough, watchOrca, watchDSH, dshPort, signalMimi
        case quotaMode, quotaPin
        case cornerMode = "desktopMode"
        case maxEscalation
        case enableHotKeys
        case gameSoundEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sitTargetMinutes = try c.decodeIfPresent(Int.self, forKey: .sitTargetMinutes) ?? 45
        self.restSeconds = try c.decodeIfPresent(Int.self, forKey: .restSeconds) ?? 120
        self.dailyStandGoal = try c.decodeIfPresent(Int.self, forKey: .dailyStandGoal) ?? 6
        self.useAgentWindow = try c.decodeIfPresent(Bool.self, forKey: .useAgentWindow) ?? false
        self.useSmartShield = try c.decodeIfPresent(Bool.self, forKey: .useSmartShield) ?? true
        self.useFloatingCard = try c.decodeIfPresent(Bool.self, forKey: .useFloatingCard) ?? true
        self.showMenuMinutes = try c.decodeIfPresent(Bool.self, forKey: .showMenuMinutes) ?? true
        self.bedtimeEnabled = try c.decodeIfPresent(Bool.self, forKey: .bedtimeEnabled) ?? true
        self.bedtimeMinutes = try c.decodeIfPresent(Int.self, forKey: .bedtimeMinutes) ?? (23 * 60 + 30)
        self.arcadeEnabled = try c.decodeIfPresent(Bool.self, forKey: .arcadeEnabled) ?? true
        self.adaptiveTiming = try c.decodeIfPresent(Bool.self, forKey: .adaptiveTiming) ?? true
        self.cornerMode = try c.decodeIfPresent(DeskPetMode.self, forKey: .cornerMode) ?? .occasional
        self.desktopLeft = try c.decodeIfPresent(Bool.self, forKey: .desktopLeft) ?? false
        desktopSpot = try c.decodeIfPresent(MimiSpot.self, forKey: .desktopSpot)
        passThrough = try c.decodeIfPresent(Bool.self, forKey: .passThrough) ?? false
        watchOrca = try c.decodeIfPresent(Bool.self, forKey: .watchOrca) ?? false
        quotaMode = (try? c.decode(MimiQuotaMode.self, forKey: .quotaMode)) ?? .off
        quotaPin = try? c.decode(MimiSource.self, forKey: .quotaPin)
        watchDSH = try c.decodeIfPresent(Bool.self, forKey: .watchDSH) ?? false
        dshPort = try c.decodeIfPresent(Int.self, forKey: .dshPort) ?? 3080
        signalMimi = try c.decodeIfPresent(Bool.self, forKey: .signalMimi) ?? true
        self.mimiMode = try c.decodeIfPresent(Bool.self, forKey: .mimiMode) ?? true
        // The separate preference survives a temporary hide. Legacy fixed,
        // hidden and disabled setups keep their previous behavior.
        let preferred = try c.decodeIfPresent(DeskPetMode.self, forKey: .desktopPreference)
        if let preferred, preferred != .off {
            desktopPreference = preferred
        } else if cornerMode == .always {
            desktopPreference = .always
        } else {
            desktopPreference = mimiMode && cornerMode == .occasional ? .stroll : .occasional
        }
        self.maxEscalation = try c.decodeIfPresent(Int.self, forKey: .maxEscalation) ?? 3
        self.enableHotKeys = try c.decodeIfPresent(Bool.self, forKey: .enableHotKeys) ?? true
        self.gameSoundEnabled = try c.decodeIfPresent(Bool.self, forKey: .gameSoundEnabled) ?? true
    }

    mutating func sanitize() {
        sitTargetMinutes = min(120, max(15, sitTargetMinutes))
        restSeconds = min(600, max(30, restSeconds))
        dailyStandGoal = min(16, max(2, dailyStandGoal))
        bedtimeMinutes = min(1439, max(0, bedtimeMinutes))
        maxEscalation = min(3, max(1, maxEscalation))
        if !(1...65535).contains(dshPort) { dshPort = 3080 }
    }
}

struct SampleInput {
    var now: Date
    var idleSeconds: TimeInterval
    var agentBusy: Bool = false
    var agentName: String? = nil
    var shield: ShieldReason? = nil
    var focusing: Bool = false
    var lockedOrAsleep: Bool = false
    var earlyReminderHold = false
}

/// Pure, deterministic sedentary and break rhythm state machine.
/// Supports zero-click hands-off break completion, three-tier escalation, and 24-hour timeline segments.
struct RhythmEngine {
    static let awayIdleThreshold: TimeInterval = 300
    static let lockBreakThreshold: TimeInterval = 90
    static let autoStandIdleStart: TimeInterval = 15
    static let autoStandThreshold: TimeInterval = 105
    static let cabinAutoStandThreshold: TimeInterval = 90
    static let minSitToCountBreak: Int = 600
    static let minGuidedRestToCount: Int = 60
    static let minGuidedRestForTicket: Int = 120
    static let typingHoldOffIdle: TimeInterval = 12
    static let agentWaitMinIdle: TimeInterval = 10
    static let agentWaitMaxIdle: TimeInterval = 180
    static let agentWindowRatio: Double = 0.70
    static let edgeAuraExtraSeconds: Int = 10 * 60
    static let hardLimitExtraSeconds: Int = 15 * 60
    static let breathingCabinExtraSeconds: Int = 20 * 60
    static let nudgeCooldownSeconds: TimeInterval = 12 * 60
    static let bedtimeRepeatSeconds: TimeInterval = 30 * 60
    static let maxTimelineSegments: Int = 180

    private(set) var stats: DailyStats
    private(set) var sitSeconds: Int = 0
    private(set) var away: Bool = false
    private(set) var awaitingStand: Bool = false
    private(set) var autoStandProgressSeconds: Int = 0
    private(set) var escalation: EscalationLevel = .none
    private(set) var activeNudge: NudgeReason? = nil
    private(set) var activeAgentName: String? = nil
    private(set) var completedBreakCount: Int = 0
    private(set) var completedTicketBreakCount: Int = 0

    private var lastSample: Date?
    private var lastIdleSeconds: TimeInterval = 0
    private var fraction: TimeInterval = 0
    private var unconfirmedIdleCarry: Int = 0
    private var autoStoodAway: Bool = false
    private var awaitingAgentBreak: Bool = false
    private var awaitingBaselineIdle: TimeInterval = 0
    private var lockStart: Date?
    private var restStart: Date?
    private var restEnd: Date?
    private var restFromAgent: Bool = false
    private var observedRestSeconds = 0
    private var restTarget = 120
    private(set) var lastRestInterrupted = false
    private(set) var snoozeUntil: Date?
    private var lastNudgeAt: Date = .distantPast
    private var lastBedtimeAt: Date = .distantPast
    private var dismissedBedtimeAnchor: String?

    init(stats: DailyStats = DailyStats(), initialSitSeconds: Int = 0) {
        self.stats = stats
        self.sitSeconds = max(0, initialSitSeconds)
    }

    var isResting: Bool { restEnd != nil }

    func isSnoozed(at now: Date) -> Bool {
        guard let until = snoozeUntil else { return false }
        return now < until
    }

    func restRemaining(at now: Date) -> Int {
        guard let end = restEnd else { return 0 }
        return max(1, Int(ceil(end.timeIntervalSince(now))))
    }

    func sitProgress(targetMinutes: Int) -> Double {
        let target = Double(max(1, targetMinutes) * 60)
        return min(1.35, Double(sitSeconds) / target)
    }

    func inAgentWindow(targetMinutes: Int) -> Bool {
        let threshold = Int((Double(max(1, targetMinutes) * 60) * Self.agentWindowRatio).rounded())
        return sitSeconds >= threshold
    }

    mutating func recordHandPlayed() {
        stats.handsPlayed += 1
    }

    mutating func refreshEscalation(now: Date, config: RhythmConfig, focusing: Bool, shield: ShieldReason?) {
        let effectiveShield = config.useSmartShield ? shield : nil
        // Revalidate the invitation immediately when preferences change.
        // Never convert a withdrawn invitation into a completed break.
        let stillDue: Bool
        switch activeNudge {
        case .agentWindow: stillDue = config.useAgentWindow && inAgentWindow(targetMinutes: config.sitTargetMinutes)
        case .naturalPause: stillDue = sitSeconds >= config.sitTargetMinutes * 60
        case .hardLimit: stillDue = sitSeconds >= config.sitTargetMinutes * 60 + Self.hardLimitExtraSeconds
        case .bedtime: stillDue = isBedtimeOverdue(now: now, config: config)
        case nil: stillDue = true
        }
        if !stillDue {
            activeNudge = nil
            activeAgentName = nil
            lastNudgeAt = .distantPast
        }
        let suppressed = focusing || isResting || away || lockStart != nil || effectiveShield != nil || isSnoozed(at: now)
        escalation = evaluateEscalation(config: config, suppressed: suppressed)
        if suppressed || escalation == .none || activeNudge == .bedtime {
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
        }
    }

    mutating func startRest(now: Date, durationSeconds: Int, fromAgent: Bool = false) {
        guard durationSeconds > 0 else {
            cancelRest(now: now, countIfQualified: false)
            return
        }
        restStart = now
        restTarget = durationSeconds
        lastRestInterrupted = false
        observedRestSeconds = 0
        restEnd = now.addingTimeInterval(TimeInterval(durationSeconds))
        restFromAgent = fromAgent || (activeNudge == .agentWindow) || awaitingAgentBreak
        activeNudge = nil
        awaitingStand = false
        awaitingAgentBreak = false
        awaitingBaselineIdle = 0
        autoStandProgressSeconds = 0
        autoStoodAway = false
        away = false
        escalation = .none
        snoozeUntil = nil
    }

    /// Count observed breaks of at least a minute. Guided tickets require two minutes.
    @discardableResult
    mutating func finishRest(now: Date, targetDuration: Int) -> Bool {
        guard let start = restStart else {
            restEnd = nil
            return false
        }
        // A timer alone cannot demonstrate a break. Only credit observed hands-off time.
        let elapsed = min(observedRestSeconds, max(0, Int(now.timeIntervalSince(start))))
        let required = Self.minGuidedRestToCount
        let ticketRequired = Self.minGuidedRestForTicket
        let qualified = elapsed >= required
        let wasAgent = restFromAgent
        restStart = nil
        restEnd = nil
        restFromAgent = false
        activeNudge = nil
        awaitingStand = false
        awaitingAgentBreak = false
        awaitingBaselineIdle = 0
        autoStandProgressSeconds = 0
        escalation = .none
        if qualified {
            recordSegment(
                from: start, to: start.addingTimeInterval(Double(elapsed)), on: now, kind: wasAgent ? .agentRest : .rest)
            stats.standCount += 1
            if wasAgent { stats.agentBreaks += 1 }
            completedBreakCount += 1
            if elapsed >= ticketRequired {
                completedTicketBreakCount += 1
            }
            sitSeconds = 0
            unconfirmedIdleCarry = 0
            fraction = 0
            snoozeUntil = nil
            lastNudgeAt = .distantPast
        } else {
            snoozeUntil = now.addingTimeInterval(300)
        }
        return qualified
    }

    mutating func cancelRest(now: Date, countIfQualified: Bool) {
        if countIfQualified {
            _ = finishRest(now: now, targetDuration: Self.minGuidedRestToCount)
        } else {
            restStart = nil
            restEnd = nil
            restFromAgent = false
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
            escalation = .none
            snoozeUntil = now.addingTimeInterval(300)
        }
    }

    mutating func snooze(now: Date, minutes: Int = 10) {
        activeNudge = nil
        awaitingStand = false
        awaitingAgentBreak = false
        awaitingBaselineIdle = 0
        autoStandProgressSeconds = 0
        escalation = .none
        snoozeUntil = now.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        lastNudgeAt = .distantPast
    }

    mutating func dismissNudge(now: Date, config: RhythmConfig) {
        if activeNudge == .bedtime {
            dismissedBedtimeAnchor = Self.bedtimeAnchor(for: now, bedtimeMinutes: config.bedtimeMinutes)
        }
        activeNudge = nil
        lastNudgeAt = now
        let nextEscalation = evaluateEscalation(
            config: config, suppressed: away || isResting || lockStart != nil || isSnoozed(at: now))
        escalation = nextEscalation
        if nextEscalation < .edgeAura {
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
        }
    }

    mutating func muteBedtimeTonight(now: Date, bedtimeMinutes: Int) {
        dismissedBedtimeAnchor = Self.bedtimeAnchor(for: now, bedtimeMinutes: bedtimeMinutes)
        if activeNudge == .bedtime {
            activeNudge = nil
            if escalation == .gentleCard {
                escalation = .none
            }
        }
    }

    func isBedtimeOverdue(now: Date, config: RhythmConfig) -> Bool {
        guard config.bedtimeEnabled else { return false }
        guard Self.minutesSinceBedtime(now: now, bedtimeMinutes: config.bedtimeMinutes) != nil else {
            return false
        }
        let anchor = Self.bedtimeAnchor(for: now, bedtimeMinutes: config.bedtimeMinutes)
        return dismissedBedtimeAnchor != anchor
    }

    /// Advances engine state and returns a newly fired nudge reason (only on transition to surface a card or alert).
    @discardableResult
    mutating func tick(_ input: SampleInput, config: RhythmConfig, existingDay: DailyStats? = nil) -> NudgeReason? {
        let calendar = Calendar.current
        let now = input.now
        let previous = lastSample ?? now
        let prevIdle = lastIdleSeconds
        lastIdleSeconds = input.idleSeconds
        let rawDelta = max(0, now.timeIntervalSince(previous))
        var activeDelta = rawDelta
        lastSample = now

        let dayChanged = !calendar.isDate(previous, inSameDayAs: now)
        if dayChanged {
            // A clock correction or time zone change can revisit a saved day.
            stats = existingDay ?? DailyStats()
            if sitSeconds > 0 && !away && !input.lockedOrAsleep && rawDelta < Self.awayIdleThreshold {
                stats.longestSitSeconds = max(stats.longestSitSeconds, sitSeconds)
            }
        }

        // Let the first mouse-up settle. Any later activity ends a guided timer.
        if let start = restStart, let end = restEnd {
            let run = max(0, now.timeIntervalSince(start))
            let locked = lockStart != nil || (input.lockedOrAsleep && rawDelta <= 5)
            let observed = locked ? run : min(run, max(0, input.idleSeconds))
            let interrupted = run >= 4 && observed + 2.0 < run
            if !interrupted {
                observedRestSeconds = min(restTarget, Int(observed))
            }
            let complete = now >= end && observedRestSeconds >= restTarget
            if interrupted || complete {
                let prior = observedRestSeconds
                let qualified = finishRest(now: now, targetDuration: restTarget)
                lastRestInterrupted = interrupted && !qualified
                if interrupted {
                    if !qualified {
                        let active =
                            rawDelta >= Self.awayIdleThreshold
                            ? 0 : Int(min(run, max(0, now.timeIntervalSince(calendar.startOfDay(for: now)))))
                        stats.activeSeconds += active
                        sitSeconds += active
                        stats.longestSitSeconds = max(stats.longestSitSeconds, sitSeconds)
                        if active > 0 {
                            recordSegment(
                                from: start, to: now, on: now,
                                kind: sitSeconds >= config.sitTargetMinutes * 60 ? .overTarget : .focus)
                        }
                    }
                    activeDelta = qualified ? max(0, min(rawDelta, run - Double(prior))) : 0
                } else {
                    activeDelta = 0
                    // Wait for fresh input before announcing a return, even for guided rest.
                    away = true
                    autoStoodAway = true
                }
            }
        }

        // 2. Screen lock and system sleep handling.
        if input.lockedOrAsleep {
            if lockStart == nil { lockStart = now }
            activeNudge = nil
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
            escalation = .none
            return nil
        } else if let lockedAt = lockStart {
            let lockDuration = now.timeIntervalSince(lockedAt)
            lockStart = nil
            autoStoodAway = false
            away = false
            if lockDuration >= Self.lockBreakThreshold && !isResting {
                completeNaturalBreak(from: lockedAt, to: now, on: now, count: calendar.isDate(lockedAt, inSameDayAs: now))
            }
            activeDelta = 0
            fraction = 0
        }

        // A suspended process, a clock change or a stale sample cannot prove a break.
        if rawDelta >= Self.awayIdleThreshold && !isResting {
            let observed = input.idleSeconds >= Self.awayIdleThreshold
            let end = min(now, previous.addingTimeInterval(Self.awayIdleThreshold))
            completeNaturalBreak(from: previous, to: end, on: now, count: observed && !dayChanged)
            autoStoodAway = false
            away = observed
            escalation = .none
            return nil
        }

        // Commit a timeline segment only after the timer has qualified.
        if isResting {
            activeNudge = nil
            awaitingStand = false
            autoStandProgressSeconds = 0
            escalation = .none
            return nil
        }

        // 5. Handle post-auto-stand away state until user touches keyboard or mouse again.
        if autoStoodAway {
            if input.idleSeconds < Self.autoStandIdleStart || input.idleSeconds < prevIdle {
                autoStoodAway = false
                away = false
                fraction = 0
                unconfirmedIdleCarry = 0
            } else {
                away = true
                activeNudge = nil
                awaitingStand = false
                autoStandProgressSeconds = 0
                escalation = .none
                return nil
            }
        }

        if let until = snoozeUntil, now >= until {
            snoozeUntil = nil
        }
        let activeShield = config.useSmartShield ? input.shield : nil
        let isSnoozedNow = isSnoozed(at: now)
        let isSuppressed = input.focusing || activeShield != nil || isSnoozedNow

        // 6. Zero-click hands-off auto-stand check (105s after nudge, or 90s inside L3 cabin).
        if awaitingStand && !isSuppressed {
            if input.agentBusy {
                awaitingAgentBreak = true
                if activeAgentName == nil { activeAgentName = input.agentName }
            }
            if input.idleSeconds < awaitingBaselineIdle {
                awaitingBaselineIdle = 0
            }

            let projectedSit = sitSeconds + Int(activeDelta)
            let cabinThresholdSec = (config.sitTargetMinutes * 60) + Self.breathingCabinExtraSeconds
            let inCabin = config.maxEscalation >= 3 && (escalation == .breathingCabin || projectedSit >= cabinThresholdSec)
            let requiredIdle = inCabin ? Self.cabinAutoStandThreshold : Self.autoStandThreshold

            let didComplete: Bool
            if awaitingBaselineIdle >= requiredIdle {
                let postNudgeIdle = max(0, input.idleSeconds - awaitingBaselineIdle)
                autoStandProgressSeconds =
                    postNudgeIdle >= Self.autoStandIdleStart ? Int(min(requiredIdle, postNudgeIdle)) : 0
                didComplete = postNudgeIdle >= requiredIdle
            } else {
                autoStandProgressSeconds =
                    input.idleSeconds >= Self.autoStandIdleStart ? Int(min(requiredIdle, input.idleSeconds)) : 0
                didComplete = input.idleSeconds >= requiredIdle
            }

            if didComplete {
                let rollback = min(sitSeconds, unconfirmedIdleCarry)
                sitSeconds = max(0, sitSeconds - rollback)
                stats.activeSeconds = max(0, stats.activeSeconds - rollback)

                let breakStart = now.addingTimeInterval(-requiredIdle)
                trimSittingSegments(from: breakStart, on: now)
                recordSegment(from: breakStart, to: now, on: now, kind: awaitingAgentBreak ? .agentRest : .rest)

                stats.standCount += 1
                stats.inferredBreaks += 1
                if awaitingAgentBreak { stats.agentBreaks += 1 }
                completedBreakCount += 1
                completedTicketBreakCount += 1

                sitSeconds = 0
                unconfirmedIdleCarry = 0
                fraction = 0
                activeNudge = nil
                activeAgentName = nil
                awaitingStand = false
                awaitingAgentBreak = false
                awaitingBaselineIdle = 0
                autoStandProgressSeconds = 0
                snoozeUntil = nil
                lastNudgeAt = .distantPast
                escalation = .none
                away = true
                autoStoodAway = true
                return nil
            }
        }

        // 7. Evaluate 5-minute away break vs active desk sitting.
        if input.idleSeconds >= Self.awayIdleThreshold {
            if !away {
                let rollback = min(sitSeconds, unconfirmedIdleCarry)
                sitSeconds = max(0, sitSeconds - rollback)
                stats.activeSeconds = max(0, stats.activeSeconds - rollback)
                let awayStart = now.addingTimeInterval(-Self.awayIdleThreshold)
                trimSittingSegments(from: awayStart, on: now)
                completeNaturalBreak(from: awayStart, to: now, on: now)
                away = true
            }
            activeNudge = nil
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
            escalation = .none
            return nil
        }

        if away {
            away = false
            autoStoodAway = false
            fraction = 0
            unconfirmedIdleCarry = 0
        }

        // 8. User is at the desk (idle < 5 min, including reading or watching Agent output).
        let targetSec = config.sitTargetMinutes * 60
        if activeDelta > 0 {
            let midnight = calendar.startOfDay(for: now)
            fraction += min(activeDelta, max(0, now.timeIntervalSince(midnight)))
            let whole = Int(fraction)
            fraction -= Double(whole)
            if whole > 0 {
                sitSeconds += whole
                stats.activeSeconds += whole
                if input.idleSeconds >= 5 {
                    unconfirmedIdleCarry = min(Int(Self.awayIdleThreshold), unconfirmedIdleCarry + whole)
                } else {
                    unconfirmedIdleCarry = 0
                }
                let confirmedSit = max(0, sitSeconds - unconfirmedIdleCarry)
                stats.longestSitSeconds = max(stats.longestSitSeconds, confirmedSit)
                let segKind: TimelineSegment.Kind = sitSeconds >= targetSec ? .overTarget : .focus
                recordSegment(from: previous, to: now, on: now, kind: segKind)
            }
        } else if input.idleSeconds < 5 {
            unconfirmedIdleCarry = 0
            stats.longestSitSeconds = max(stats.longestSitSeconds, sitSeconds)
        }

        // 9. Suppression gates (Focus mode, Smart Shield, Snooze).
        if input.focusing || activeShield != nil {
            activeNudge = nil
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
            escalation = .none
            return nil
        }
        if isSnoozedNow {
            activeNudge = nil
            awaitingStand = false
            awaitingAgentBreak = false
            awaitingBaselineIdle = 0
            autoStandProgressSeconds = 0
            escalation = .none
            return nil
        }

        // 10. Determine candidate nudge reason.
        let hardLimitSec = targetSec + Self.hardLimitExtraSeconds
        let agentThresholdSec = Int((Double(targetSec) * Self.agentWindowRatio).rounded())

        var candidate: NudgeReason? = nil

        let night = isBedtimeOverdue(now: now, config: config)
        if activeNudge == .bedtime && !night { activeNudge = nil }
        if night, input.idleSeconds < 120,
            now.timeIntervalSince(lastBedtimeAt) >= Self.bedtimeRepeatSeconds
        {
            candidate = .bedtime
        } else if activeNudge == .bedtime {
            // Keep the same quiet message instead of replacing it one poll later.
            candidate = nil
        } else if sitSeconds >= hardLimitSec {
            candidate = .hardLimit
        } else if sitSeconds >= targetSec && input.idleSeconds >= Self.typingHoldOffIdle {
            candidate = .naturalPause
        } else if config.useAgentWindow && !input.earlyReminderHold
            && sitSeconds >= agentThresholdSec
            && input.agentBusy
            && input.idleSeconds >= Self.agentWaitMinIdle
            && input.idleSeconds <= Self.agentWaitMaxIdle
        {
            candidate = .agentWindow
        }

        var firedReason: NudgeReason? = nil
        if let reason = candidate {
            let cooldown = reason == .bedtime ? Self.bedtimeRepeatSeconds : Self.nudgeCooldownSeconds
            if reason == .bedtime || now.timeIntervalSince(lastNudgeAt) >= cooldown {
                activeNudge = reason
                activeAgentName = reason == .agentWindow ? input.agentName : nil
                lastNudgeAt = now
                if reason == .bedtime {
                    lastBedtimeAt = now
                    awaitingStand = false
                    awaitingAgentBreak = false
                }
                firedReason = reason
            }
        }

        escalation = evaluateEscalation(config: config, suppressed: false)

        if let currentNudge = activeNudge, currentNudge != .bedtime {
            if !awaitingStand {
                awaitingStand = true
                awaitingAgentBreak = (currentNudge == .agentWindow) || input.agentBusy
                awaitingBaselineIdle = input.idleSeconds
            } else if currentNudge == .agentWindow || input.agentBusy {
                awaitingAgentBreak = true
            }
        } else if escalation >= .edgeAura {
            if !awaitingStand {
                awaitingStand = true
                awaitingAgentBreak = input.agentBusy
                awaitingBaselineIdle = input.idleSeconds
            } else if input.agentBusy {
                awaitingAgentBreak = true
            }
        }

        if awaitingStand {
            let requiredIdle = escalation == .breathingCabin ? Self.cabinAutoStandThreshold : Self.autoStandThreshold
            if awaitingBaselineIdle >= requiredIdle {
                let postNudgeIdle = max(0, input.idleSeconds - awaitingBaselineIdle)
                autoStandProgressSeconds =
                    postNudgeIdle >= Self.autoStandIdleStart ? Int(min(requiredIdle, postNudgeIdle)) : 0
            } else {
                autoStandProgressSeconds =
                    input.idleSeconds >= Self.autoStandIdleStart ? Int(min(requiredIdle, input.idleSeconds)) : 0
            }
        } else {
            autoStandProgressSeconds = 0
        }

        return firedReason
    }

    private func evaluateEscalation(config: RhythmConfig, suppressed: Bool) -> EscalationLevel {
        guard !suppressed else { return .none }
        if activeNudge == .bedtime { return .gentleCard }
        let maxLevel = min(3, max(1, config.maxEscalation))
        let targetSec = config.sitTargetMinutes * 60
        if sitSeconds >= targetSec + Self.breathingCabinExtraSeconds && maxLevel >= 3 {
            return .breathingCabin
        }
        if sitSeconds >= targetSec + Self.edgeAuraExtraSeconds && maxLevel >= 2 {
            return .edgeAura
        }
        if activeNudge != nil {
            return .gentleCard
        }
        return .none
    }

    private mutating func completeNaturalBreak(from startDate: Date, to endDate: Date, on dayDate: Date, count: Bool = true)
    {
        if count && sitSeconds >= Self.minSitToCountBreak {
            let wasAgent = awaitingAgentBreak || (activeNudge == .agentWindow)
            let cappedEnd = min(endDate, startDate.addingTimeInterval(Self.awayIdleThreshold))
            if Calendar.current.isDate(startDate, inSameDayAs: dayDate)
                || Calendar.current.isDate(cappedEnd, inSameDayAs: dayDate)
            {
                recordSegment(from: startDate, to: cappedEnd, on: dayDate, kind: wasAgent ? .agentRest : .rest)
            }
            stats.standCount += 1
            stats.inferredBreaks += 1
            if wasAgent { stats.agentBreaks += 1 }
            completedBreakCount += 1
            completedTicketBreakCount += 1
        }
        sitSeconds = 0
        unconfirmedIdleCarry = 0
        fraction = 0
        activeNudge = nil
        activeAgentName = nil
        awaitingStand = false
        awaitingAgentBreak = false
        awaitingBaselineIdle = 0
        autoStandProgressSeconds = 0
        escalation = .none
        snoozeUntil = nil
        lastNudgeAt = .distantPast
    }

    private static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let h = calendar.component(.hour, from: date)
        let m = calendar.component(.minute, from: date)
        return min(1440, max(0, h * 60 + m))
    }

    private mutating func recordSegment(from startDate: Date, to endDate: Date, on dayDate: Date, kind: TimelineSegment.Kind)
    {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: dayDate)
        guard endDate > dayStart else { return }
        let clampedStart = max(startDate, dayStart)
        guard endDate >= clampedStart else { return }

        var sMin = Self.minuteOfDay(clampedStart, calendar: cal)
        let rawEnd = Self.minuteOfDay(endDate, calendar: cal)
        var eMin = min(1440, max(sMin + 1, rawEnd))
        if sMin >= 1440 {
            sMin = 1439
            eMin = 1440
        }

        let isRestKind = (kind == .rest || kind == .agentRest)

        while let last = stats.segments.last {
            if last.kind == kind && sMin <= last.endMinute && eMin >= last.startMinute {
                var merged = last
                merged.startMinute = min(last.startMinute, sMin)
                merged.endMinute = max(last.endMinute, eMin)
                stats.segments[stats.segments.count - 1] = merged
                capSegments()
                return
            }

            if last.endMinute <= sMin {
                break
            }

            let lastIsRest = (last.kind == .rest || last.kind == .agentRest)
            if !isRestKind && lastIsRest {
                sMin = last.endMinute
                if sMin >= eMin {
                    return
                }
                break
            }

            if last.startMinute >= sMin {
                stats.segments.removeLast()
            } else {
                stats.segments[stats.segments.count - 1].endMinute = sMin
                break
            }
        }

        guard sMin < eMin else { return }
        if let last = stats.segments.last, last.kind == kind, sMin <= last.endMinute {
            stats.segments[stats.segments.count - 1].endMinute = max(last.endMinute, eMin)
        } else {
            stats.segments.append(TimelineSegment(startMinute: sMin, endMinute: eMin, kind: kind))
        }
        capSegments()
    }

    private mutating func trimSittingSegments(from cutoffDate: Date, on dayDate: Date) {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: dayDate)
        let cutoffMin = Self.minuteOfDay(max(cutoffDate, dayStart), calendar: cal)
        while let last = stats.segments.last {
            guard last.kind == .focus || last.kind == .overTarget else { break }
            if last.endMinute <= cutoffMin { break }
            if last.startMinute >= cutoffMin {
                stats.segments.removeLast()
            } else {
                stats.segments[stats.segments.count - 1].endMinute = cutoffMin
                break
            }
        }
    }

    private mutating func capSegments() {
        if stats.segments.count > Self.maxTimelineSegments {
            stats.segments.removeFirst(stats.segments.count - Self.maxTimelineSegments)
        }
    }

    /// Returns 0..<240 when current clock time is within the 4-hour late-night window starting at `bedtimeMinutes`.
    static func minutesSinceBedtime(now: Date, bedtimeMinutes: Int) -> Int? {
        guard (0..<1440).contains(bedtimeMinutes) else { return nil }
        let cal = Calendar.current
        let current = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let diff = (current - bedtimeMinutes + 1440) % 1440
        return diff < 240 ? diff : nil
    }

    /// Keys a night window (e.g. 23:30..03:30) to the calendar date on which bedtime began.
    static func bedtimeAnchor(for now: Date, bedtimeMinutes: Int) -> String {
        let diff = minutesSinceBedtime(now: now, bedtimeMinutes: bedtimeMinutes) ?? 0
        let anchorDate = now.addingTimeInterval(-TimeInterval(diff * 60))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = Calendar.current.timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: anchorDate)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }
}
