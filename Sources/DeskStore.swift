import AppKit
import Foundation
import ServiceManagement
import SwiftUI

enum PanelTab: String, CaseIterable {
    case today = "今日"
    case insights = "洞察"
    case rewards = "咪咪捞月"
    case settings = "设置"

    var symbol: String {
        switch self {
        case .today: return "gauge.with.dots.needle.33percent"
        case .insights: return "chart.bar.xaxis"
        case .rewards: return "sparkles"
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct RecoveryTip: Equatable {
    var title: String
    var detail: String
    var symbol: String

    static let library: [RecoveryTip] = [
        RecoveryTip(title: "接水远眺", detail: "去接半杯温水，站在窗边看远处 20 秒", symbol: "cup.and.saucer.fill"),
        RecoveryTip(title: "起身走走", detail: "离开椅子走 50 步，站立做 5 次踮脚提踵", symbol: "figure.walk"),
        RecoveryTip(title: "开肩扩胸", detail: "站立双手背后交叉，缓慢扩胸深呼吸 5 次", symbol: "figure.cooldown"),
        RecoveryTip(title: "离屏慢走", detail: "在屋里慢走两分钟，视线离开电脑与手机", symbol: "shoeprints.fill"),
        RecoveryTip(title: "放松肩颈", detail: "站立收下巴轻向后靠，左右缓倾放松斜方肌", symbol: "person.bust"),
        RecoveryTip(title: "润眼慢眨", detail: "闭眼深呼吸 10 秒，再看 6 米外完整慢眨眼", symbol: "eye"),
    ]
}

/// Separate from legacy scores. No paths or per-cast history are stored.
struct PondBook: Codable, Equatable {
    var welcomeUsed = false
    var rounds = 0
    var best = 0
    var biggestNet = 0
    var bestChain = 0
    var total = 0
    var moons = 0
}

struct PersistedState: Codable {
    var pond = PondBook()
    var version: Int = 4
    var config: RhythmConfig = RhythmConfig()
    var focusUntil: Date? = nil
    var tipIndex: Int = 0
    var currentSitSeconds: Int = 0
    var savedAt: Date? = nil
    var rewardCredits: Int = 0
    var totalGodHandsWon: Int = 0
    var petCountToday: Int = 0
    var unlockedTalismans: [String] = []
    var tableRecords: [String: Int] = [:]
    var bestSingleSlap: Int = 0
    var life = MimiLife()
    var days: [String: DailyStats] = [:]
    fileprivate var didClampCreditsOnDecode: Bool = false

    init(
        version: Int = 4,
        config: RhythmConfig = RhythmConfig(),
        focusUntil: Date? = nil,
        tipIndex: Int = 0,
        currentSitSeconds: Int = 0,
        savedAt: Date? = nil,
        rewardCredits: Int = 0,
        totalGodHandsWon: Int = 0,
        petCountToday: Int = 0,
        unlockedTalismans: [String] = [],
        days: [String: DailyStats] = [:],
        tableRecords: [String: Int] = [:],
        bestSingleSlap: Int = 0
    ) {
        self.version = version
        self.config = config
        self.focusUntil = focusUntil
        self.tipIndex = tipIndex
        self.currentSitSeconds = currentSitSeconds
        self.savedAt = savedAt
        self.rewardCredits = min(1, max(0, rewardCredits))
        self.totalGodHandsWon = totalGodHandsWon
        self.petCountToday = petCountToday
        self.unlockedTalismans = unlockedTalismans
        self.tableRecords = tableRecords
        self.bestSingleSlap = max(0, bestSingleSlap)
        self.days = days
    }

    enum CodingKeys: String, CodingKey {
        case version
        case config
        case focusUntil
        case tipIndex
        case currentSitSeconds
        case savedAt
        case rewardCredits
        case totalGodHandsWon
        case petCountToday
        case unlockedTalismans
        case tableRecords
        case bestSingleSlap
        case life
        case pond
        case days
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 3
        self.config = try c.decodeIfPresent(RhythmConfig.self, forKey: .config) ?? RhythmConfig()
        self.focusUntil = try c.decodeIfPresent(Date.self, forKey: .focusUntil)
        let savedTip = try c.decodeIfPresent(Int.self, forKey: .tipIndex) ?? 0
        self.tipIndex = abs(savedTip % RecoveryTip.library.count)
        self.currentSitSeconds = try c.decodeIfPresent(Int.self, forKey: .currentSitSeconds) ?? 0
        self.savedAt = try c.decodeIfPresent(Date.self, forKey: .savedAt)
        let rawCredits = try c.decodeIfPresent(Int.self, forKey: .rewardCredits) ?? 0
        let clampedCredits = min(1, max(0, rawCredits))
        self.rewardCredits = clampedCredits
        self.didClampCreditsOnDecode = (rawCredits != clampedCredits)
        self.totalGodHandsWon = try c.decodeIfPresent(Int.self, forKey: .totalGodHandsWon) ?? 0
        self.petCountToday = try c.decodeIfPresent(Int.self, forKey: .petCountToday) ?? 0
        self.unlockedTalismans = try c.decodeIfPresent([String].self, forKey: .unlockedTalismans) ?? []
        self.tableRecords = try c.decodeIfPresent([String: Int].self, forKey: .tableRecords) ?? [:]
        self.bestSingleSlap = max(0, try c.decodeIfPresent(Int.self, forKey: .bestSingleSlap) ?? 0)
        self.pond = try c.decodeIfPresent(PondBook.self, forKey: .pond) ?? PondBook()
        self.life = try c.decodeIfPresent(MimiLife.self, forKey: .life) ?? MimiLife()
        self.days = try c.decodeIfPresent([String: DailyStats].self, forKey: .days) ?? [:]
    }
}

private struct LegacyV1File: Decodable {
    struct Prefs: Decodable {
        var bedtime: Int?
    }
    struct Day: Decodable {
        var active: Int?
        var longest: Int?
        var breaks: Int?
    }
    var prefs: Prefs?
    var days: [String: Day]?
}

func dayKey(_ date: Date) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = Calendar.current.timeZone
    let c = cal.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
}

func clockLabel(_ minutes: Int) -> String {
    let clamped = ((minutes % 1440) + 1440) % 1440
    return String(format: "%02d:%02d", clamped / 60, clamped % 60)
}

func timeOfDayLabel(_ date: Date) -> String {
    let c = Calendar.current
    return clockLabel(c.component(.hour, from: date) * 60 + c.component(.minute, from: date))
}

func compactDuration(_ seconds: Int) -> String {
    let m = max(0, seconds) / 60
    if seconds > 0 && m == 0 { return "不足 1 分" }
    if m < 60 { return "\(m) 分钟" }
    let h = m / 60
    let rem = m % 60
    return rem == 0 ? "\(h) 小时" : "\(h) 小时 \(rem) 分"
}

func countdownLabel(_ seconds: Int) -> String {
    let s = max(0, seconds)
    return String(format: "%d:%02d", s / 60, s % 60)
}

@MainActor
final class DeskStore: ObservableObject {
    static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("local.blake.XiaoXie", isDirectory: true)
    }

    let folder: URL
    var storageURL: URL { folder.appendingPathComponent("rhythm_v2.json") }
    var legacyURL: URL { folder.appendingPathComponent("rhythm.json") }

    @Published var tab: PanelTab = .today {
        didSet { if oldValue == .rewards && tab != .rewards { endPondRound() } }
    }
    @Published var panelVisible = false {
        didSet { if !panelVisible { endPondRound() } }
    }
    var onCallMimi: (() -> Void)?
    @Published private(set) var state = PersistedState()
    @Published private(set) var now: Date
    @Published private(set) var sitSeconds: Int = 0
    @Published private(set) var away: Bool = false
    @Published private(set) var awaitingStand: Bool = false
    @Published private(set) var autoStandProgressSeconds: Int = 0
    @Published private(set) var escalation: EscalationLevel = .none
    @Published private(set) var activeNudge: NudgeReason? = nil
    // Desktop status is deliberately separate from automatic break eligibility.
    @Published var board = MimiBoard()
    @Published var wallet = MimiWallet()
    var onRefreshQuota: (() -> Void)?
    weak var quotaMenu: NSMenu?
    @Published var lastBoardRefresh: Date?
    @Published private(set) var activeAgent: AgentPulse = .idle
    @Published private(set) var agentFinishedDuringRest: String? = nil
    @Published private(set) var activeShield: ShieldReason? = nil
    @Published private(set) var restRemaining: Int = 0
    @Published private(set) var justEarnedReward: Bool = false
    @Published private(set) var fault: String = ""
    @Published var loginEnabled: Bool = false
    @Published var loginNeedsApproval: Bool = false
    @Published var loginMessage: String = ""

    private var engine: RhythmEngine
    private var blockedStorage = false
    private var dirty = false
    private var lastDiskSave = Date.distantPast
    private var lockedOrAsleep = false
    private var pendingRewardNotify = false
    private var watchedAgentName: String? = nil {
        didSet { if watchedAgentName == nil { watchedSession = nil } }
    }
    private var watchedSession: String? = nil
    private func watch(_ agent: AgentPulse) {
        watchedAgentName = agent.name
        watchedSession = agent.key
        agentFinishedDuringRest = nil
        agentFinishedClearAt = nil
    }
    private var agentFinishedClearAt: Date? = nil

    var onUpdateUI: (() -> Void)?
    var onShowCard: ((NudgeReason) -> Void)?
    var onHideCard: (() -> Void)?
    var onEscalationChanged: ((EscalationLevel) -> Void)?
    var onRestStateChanged: ((Bool) -> Void)?
    var onRewardReady: (() -> Void)?

    var config: RhythmConfig { state.config }

    var todayStats: DailyStats {
        state.days[dayKey(now)] ?? DailyStats()
    }

    var focusing: Bool {
        guard let until = state.focusUntil else { return false }
        return until > now
    }

    var isResting: Bool { engine.isResting && restRemaining > 0 }

    var atBedtime: Bool {
        config.bedtimeEnabled && RhythmEngine.minutesSinceBedtime(now: now, bedtimeMinutes: config.bedtimeMinutes) != nil
    }
    var mayInterrupt: Bool { !focusing && activeShield == nil && !lockedOrAsleep }
    var allowsCompanion: Bool { config.mimiMode && mayInterrupt && sensedShield == nil }
    var allowsArcade: Bool {
        allowsCompanion && config.arcadeEnabled && !atBedtime && !isResting && !away
            && !awaitingStand && !isOverTarget
    }
    var hasTicket: Bool { state.rewardCredits > 0 && allowsArcade }
    var idleDuration: Int { Int(max(0, min(3600, latestIdle))) }
    var handsOffGoal: Int {
        Int(escalation == .breathingCabin ? RhythmEngine.cabinAutoStandThreshold : RhythmEngine.autoStandThreshold)
    }
    var pausedUntil: String? {
        guard let end = engine.snoozeUntil, end > now else { return nil }
        return timeOfDayLabel(end)
    }
    var resumedWork: Bool { restInterruptedUntil.map { now < $0 } ?? false }
    private var restInterruptedUntil: Date?
    private var latestIdle: TimeInterval = 0
    private(set) var sensedShield: ShieldReason?

    var currentTip: RecoveryTip {
        let list = RecoveryTip.library
        let idx = abs(state.tipIndex % list.count)
        return list[idx]
    }

    var sitMinutes: Int { sitSeconds / 60 }

    var isOverTarget: Bool {
        sitSeconds >= config.sitTargetMinutes * 60
    }

    var isInAgentWindow: Bool {
        engine.inAgentWindow(targetMinutes: config.sitTargetMinutes)
    }

    var isBedtimeOverdue: Bool {
        engine.isBedtimeOverdue(now: now, config: config)
    }

    var focusEndText: String {
        guard let until = state.focusUntil, focusing else { return "" }
        let prefix = Calendar.current.isDate(until, inSameDayAs: now) ? "" : "次日 "
        return prefix + timeOfDayLabel(until)
    }

    var vitalityScore: Int {
        let stats = todayStats
        let goal = max(1, config.dailyStandGoal)
        let targetSec = max(900, config.sitTargetMinutes * 60)

        // 1. Stand rhythm vs daily goal (0..50)
        let standScore: Double
        if stats.activeSeconds == 0 && sitSeconds == 0 && stats.standCount == 0 {
            standScore = 42.0
        } else {
            let expectedSoFar = min(goal, max(1, stats.activeSeconds / targetSec))
            let paceRatio = min(1.0, Double(stats.standCount) / Double(expectedSoFar))
            let goalRatio = min(1.0, Double(stats.standCount) / Double(goal))
            standScore = paceRatio * 30.0 + goalRatio * 20.0
        }

        // 2. Longest continuous sit < 60m control (0..35)
        let effectiveLongest = max(stats.longestSitSeconds, sitSeconds)
        let redlineSec = 60 * 60
        let sitControlScore: Double
        if effectiveLongest <= targetSec {
            sitControlScore = 35.0
        } else if effectiveLongest < redlineSec {
            let span = Double(max(1, redlineSec - targetSec))
            let ratio = Double(effectiveLongest - targetSec) / span
            sitControlScore = 35.0 - ratio * 9.0
        } else {
            let overMinutes = Double(effectiveLongest - redlineSec) / 60.0
            sitControlScore = max(0.0, 16.0 - overMinutes * 0.5)
        }

        // 3. Late-night bedtime compliance (0..15)
        let bedtimeScore: Double
        if isBedtimeOverdue {
            let overMins = RhythmEngine.minutesSinceBedtime(now: now, bedtimeMinutes: config.bedtimeMinutes) ?? 30
            bedtimeScore = Double(max(0, 15 - max(5, overMins / 4)))
        } else {
            bedtimeScore = 15.0
        }

        let total = Int((standScore + sitControlScore + bedtimeScore).rounded())
        return min(100, max(0, total))
    }

    init(folder: URL, now: Date = Date()) {
        self.folder = folder
        self.now = now
        self.engine = RhythmEngine()

        let fm = FileManager.default
        if fm.fileExists(atPath: storageURL.path) {
            do {
                let raw = try Data(contentsOf: storageURL)
                var loaded = try JSONDecoder().decode(PersistedState.self, from: raw)
                // Older encoders would discard unknown fields on the next save.
                guard loaded.version <= state.version else {
                    blockedStorage = true
                    fault = "记录来自更高版本，请升级后再保存。原文件已保留。"
                    return
                }
                loaded.config.sanitize()
                if loaded.version < state.version {
                    for day in loaded.days.keys.sorted()
                    where (loaded.days[day]?.standCount ?? 0) >= loaded.config.dailyStandGoal {
                        loaded.life.markGoal(day)
                    }
                    loaded.version = state.version
                    self.dirty = true
                }
                if loaded.didClampCreditsOnDecode {
                    loaded.didClampCreditsOnDecode = false
                    self.dirty = true
                }
                if let savedAt = loaded.savedAt, !Calendar.current.isDate(savedAt, inSameDayAs: now) {
                    loaded.petCountToday = 0
                }
                loaded.life.expire(before: now)
                self.state = loaded
            } catch {
                self.blockedStorage = true
                self.fault = "本地节律文件损坏，已保护原文件未覆盖"
            }
        } else if fm.fileExists(atPath: legacyURL.path) {
            if let raw = try? Data(contentsOf: legacyURL),
                let v1 = try? JSONDecoder().decode(LegacyV1File.self, from: raw)
            {
                var migrated = PersistedState()
                if let bed = v1.prefs?.bedtime {
                    migrated.config.bedtimeMinutes = bed
                }
                if let v1Days = v1.days {
                    for (k, d) in v1Days {
                        migrated.days[k] = DailyStats(
                            activeSeconds: max(0, d.active ?? 0),
                            longestSitSeconds: max(0, d.longest ?? 0),
                            standCount: 0,
                            agentBreaks: 0
                        )
                    }
                }
                migrated.config.sanitize()
                self.state = migrated
                self.dirty = true
            }
        }

        let key = dayKey(now)
        let initialStats = state.days[key] ?? DailyStats()
        var carrySit = 0
        if let savedAt = state.savedAt,
            now.timeIntervalSince(savedAt) < RhythmEngine.awayIdleThreshold,
            now >= savedAt
        {
            carrySit = max(0, state.currentSitSeconds)
        }
        self.engine = RhythmEngine(stats: initialStats, initialSitSeconds: carrySit)
        self.sitSeconds = engine.sitSeconds

        _ = engine.tick(
            SampleInput(now: now, idleSeconds: 0, focusing: focusing, lockedOrAsleep: false),
            config: state.config
        )
        syncFromEngine()
        if dirty { save(force: true) }
    }

    func sample(
        now date: Date,
        idle: TimeInterval,
        agent: AgentPulse = .idle,
        shield: ShieldReason? = nil
    ) {
        let dayChanged = !Calendar.current.isDate(now, inSameDayAs: date)
        if dayChanged {
            state.life.expire(before: date)
            state.petCountToday = 0
            dirty = true
            save(force: true)
        }
        now = date
        let agent = config.useAgentWindow ? agent : .idle
        activeAgent = agent
        if agent.busy {
            agentFinishedDuringRest = nil
            agentFinishedClearAt = nil
        }
        let idle = idle.isFinite && idle >= 0 ? idle : 0
        latestIdle = idle
        sensedShield = shield
        activeShield = config.useSmartShield ? shield : nil
        if !allowsCompanion || atBedtime {
            pendingRewardNotify = false
            justEarnedReward = false
        }

        if state.focusUntil != nil && !focusing {
            state.focusUntil = nil
            dirty = true
        }

        let wasResting = engine.isResting
        let wasAway = away
        let wasAwaitingStand = engine.awaitingStand
        let wasNudge = engine.activeNudge
        let prevBreaks = engine.completedBreakCount
        let prevTicketBreaks = engine.completedTicketBreakCount

        if (wasResting || wasAwaitingStand || wasAway) && agent.busy && watchedSession == nil {
            watch(agent)
        }

        let fired = engine.tick(
            SampleInput(
                now: date,
                idleSeconds: idle,
                agentBusy: agent.busy,
                agentName: agent.name,
                shield: activeShield,
                focusing: focusing,
                lockedOrAsleep: lockedOrAsleep,
                earlyReminderHold: earlyQuiet
            ),
            config: state.config,
            existingDay: dayChanged ? state.days[dayKey(date)] : nil
        )

        syncFromEngine()

        if !wasAwaitingStand && awaitingStand && agent.busy { watch(agent) }
        // File silence, stale state, a tool boundary and another session are not completion.
        if let name = watchedAgentName, let id = watchedSession,
            agent.finishedIDs.contains(id)
        {
            if !agent.busy && (wasResting || wasAwaitingStand || wasAway || isResting || awaitingStand) {
                agentFinishedDuringRest = name
                agentFinishedClearAt = nil
            }
            watchedAgentName = nil
        }
        if !isResting && !awaitingStand && !away { watchedAgentName = nil }

        // Clear agentFinishedDuringRest 30s after rest/break ends on the next sit stretch.
        if agentFinishedDuringRest != nil {
            if isResting || awaitingStand || away || lockedOrAsleep {
                agentFinishedClearAt = nil
            } else {
                if agentFinishedClearAt == nil {
                    agentFinishedClearAt = date.addingTimeInterval(30)
                }
                if let clearAt = agentFinishedClearAt, date >= clearAt {
                    agentFinishedDuringRest = nil
                    agentFinishedClearAt = nil
                }
            }
        }

        if (wasAway && !away || engine.completedBreakCount > prevBreaks && !away)
            && !isResting && allowsCompanion && !atBedtime
        {
            react(.welcome, words: todayStats.standCount.isMultiple(of: 2) ? "椅子给你暖好了。" : "回来啦，给你挪个位置。")
        }
        // Handle newly earned ticket-eligible breaks (non-stacking 1-ticket cap).
        if engine.completedTicketBreakCount > prevTicketBreaks {
            grantBreakReward(handsOnNow: !away && !isResting && !lockedOrAsleep && idle < RhythmEngine.autoStandIdleStart)
        }

        if pendingRewardNotify && !away && !isResting && !lockedOrAsleep && idle < RhythmEngine.autoStandIdleStart {
            pendingRewardNotify = false
            if config.mimiMode && hasTicket {
                onRewardReady?()
            }
        }

        // Gently retire menu bar reward celebration flag 5 minutes into a fresh focus block if unplayed.
        if tab == .rewards && !allowsArcade { tab = .today }
        if justEarnedReward && !isResting && !away && sitSeconds >= 300 {
            justEarnedReward = false
        }

        if wasResting && !engine.isResting {
            if engine.lastRestInterrupted { restInterruptedUntil = date.addingTimeInterval(8) }
            onRestStateChanged?(false)
            onHideCard?()
            dirty = true
            save(force: true)
        } else if (!wasAway && away) || (wasNudge != nil && activeNudge == nil && fired == nil) {
            onHideCard?()
        }

        if let reason = fired {
            if reason != .bedtime {
                state.tipIndex = (state.tipIndex + 1) % RecoveryTip.library.count
            }
            dirty = true
            if config.useFloatingCard {
                onShowCard?(reason)
            }
            save(force: true)
        } else if dirty {
            save(force: engine.completedBreakCount > prevBreaks)
        }

        onUpdateUI?()
    }

    func setSystemSleeping(_ sleeping: Bool, at date: Date? = nil) {
        let timestamp = date ?? now
        lockedOrAsleep = sleeping
        if sleeping {
            moment = nil
            reactions = MimiReactions()
            onHideCard?()
        }
        sample(now: timestamp, idle: sleeping ? RhythmEngine.awayIdleThreshold : 0, agent: activeAgent, shield: activeShield)
        if sleeping {
            save(force: true)
        }
    }

    func startRest(customSeconds: Int? = nil) {
        guard !focusing && !isResting else { return }
        restInterruptedUntil = nil
        #if !TESTING && !INTEGRATION
            // The menu click can be several seconds after the last background sample.
            now = Date()
        #endif
        let duration = customSeconds ?? config.restSeconds
        let fromAgent = activeNudge == .agentWindow || activeAgent.busy
        watch(activeAgent)
        engine.startRest(now: now, durationSeconds: duration, fromAgent: fromAgent)
        syncFromEngine()
        onRestStateChanged?(true)
        if config.useFloatingCard && mayInterrupt {
            onShowCard?(.naturalPause)
        } else {
            onHideCard?()
        }
        onUpdateUI?()
    }

    @discardableResult
    func completeOrEndRest() -> Bool {
        let prevTicketBreaks = engine.completedTicketBreakCount
        let qualified = engine.finishRest(now: now, targetDuration: config.restSeconds)
        watchedAgentName = nil
        if agentFinishedDuringRest != nil {
            agentFinishedClearAt = now.addingTimeInterval(30)
        }
        syncFromEngine()
        onRestStateChanged?(false)
        onHideCard?()
        if engine.completedTicketBreakCount > prevTicketBreaks {
            grantBreakReward(handsOnNow: true)
            if pendingRewardNotify {
                pendingRewardNotify = false
                if config.mimiMode && hasTicket {
                    onRewardReady?()
                }
            }
        }
        dirty = true
        save(force: true)
        onUpdateUI?()
        return qualified
    }

    func cancelRest() {
        engine.cancelRest(now: now, countIfQualified: false)
        watchedAgentName = nil
        syncFromEngine()
        onRestStateChanged?(false)
        onHideCard?()
        onUpdateUI?()
    }

    func snooze(minutes: Int = 10) {
        rememberPostponement()
        engine.snooze(now: now, minutes: minutes)
        watchedAgentName = nil
        syncFromEngine()
        onHideCard?()
        onUpdateUI?()
    }

    func dismissNudge() {
        rememberPostponement()
        engine.dismissNudge(now: now, config: config)
        if !awaitingStand {
            watchedAgentName = nil
        }
        syncFromEngine()
        onHideCard?()
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    func muteBedtimeTonight() {
        engine.muteBedtimeTonight(now: now, bedtimeMinutes: config.bedtimeMinutes)
        syncFromEngine()
        onHideCard?()
        onUpdateUI?()
    }

    func setFocus(minutes: Int) {
        if minutes != 0 {
            pendingRewardNotify = false
            justEarnedReward = false
        }
        if minutes != 0 && tab == .rewards { tab = .today }
        if engine.isResting {
            engine.cancelRest(now: now, countIfQualified: false)
            onRestStateChanged?(false)
        }
        if minutes < 0 {
            state.focusUntil = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))
        } else if minutes > 0 {
            state.focusUntil = now.addingTimeInterval(TimeInterval(minutes * 60))
        } else {
            state.focusUntil = nil
        }
        watchedAgentName = nil
        engine.dismissNudge(now: now, config: config)
        engine.refreshEscalation(now: now, config: config, focusing: focusing, shield: activeShield)
        syncFromEngine()
        onHideCard?()
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    func updateConfig(_ mutate: (inout RhythmConfig) -> Void) {
        mutate(&state.config)
        state.config.sanitize()
        if !config.adaptiveTiming || !config.useAgentWindow { state.life.clearPreferences() }
        if !config.mimiMode {
            moment = nil
            reactions = MimiReactions()
        }
        if !state.config.useAgentWindow {
            activeAgent = .idle
            watch(.idle)
        }
        activeShield = state.config.useSmartShield ? sensedShield : nil
        if !config.mimiMode || !config.arcadeEnabled {
            pendingRewardNotify = false
            justEarnedReward = false
            if tab == .rewards { tab = .today }
        }
        let hadNudge = activeNudge != nil
        engine.refreshEscalation(now: now, config: state.config, focusing: focusing, shield: activeShield)
        syncFromEngine()
        if hadNudge && activeNudge == nil { onHideCard?() }
        if !awaitingStand && !isResting && !away { watchedAgentName = nil }
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    func nextTip() {
        state.tipIndex = (state.tipIndex + 1) % RecoveryTip.library.count
        dirty = true
        onUpdateUI?()
    }

    @Published private(set) var moment: MimiMoment?
    private var reactions = MimiReactions()
    // Direct affection in an already open panel never unlocks play or changes reminders.
    var canPetInPanel: Bool { config.mimiMode && !lockedOrAsleep }
    var quietPet: Bool { !allowsCompanion || atBedtime || isResting || away }
    var canPlayWithMimi: Bool {
        allowsCompanion && !atBedtime && !isResting && !away && !awaitingStand && !isOverTarget
    }
    // A stand invitation is visible even when play is paused. Keep the
    // engine's pause, snooze and dismissal decisions authoritative.
    var canShowDesktopMimi: Bool {
        !quietPet && !panelVisible && tab != .rewards && config.desktopMode != .off
    }
    var standInvitation: EscalationLevel? {
        guard !quietPet, awaitingStand || escalation >= .edgeAura else { return nil }
        return max(.gentleCard, escalation)
    }
    var mayPositionMimi: Bool {
        !quietPet && (isOverTarget || awaitingStand) && config.desktopMode != .off && !config.passThrough
    }
    var roomMinutes: Int {
        Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
    }
    func expression(at date: Date) -> MimiMoment {
        let live = moment.flatMap { $0.active(at: date) ? $0 : nil }
        func idle(_ pose: MimiPose, _ text: String, phase: Int? = nil, cycle: Int = 83) -> MimiMoment {
            if canPetInPanel, let live, live.isPet {
                return MimiMoment(pose: pose, began: live.began, words: text, touchIndex: live.touchIndex)
            }
            // A periodic expression has a single start even across one-second panel refreshes.
            let begin: Date
            if let phase {
                let seconds = date.timeIntervalSinceReferenceDate
                begin = Date(timeIntervalSinceReferenceDate: floor(seconds / Double(cycle)) * Double(cycle) + Double(phase))
            } else {
                begin = date.addingTimeInterval(-1.2)
            }
            return MimiMoment(pose: pose, began: begin, words: text)
        }
        if focusing { return idle(.sleeping, "专注到 \(focusEndText)，我也眯一会儿。") }
        if let shield = sensedShield { return idle(.sleeping, shield.label + "，我不出声。") }
        if atBedtime { return idle(.pillow, "枕头拿好了，今天到这儿吧。") }
        if isResting { return idle(.sleeping, "你去走走，我来暖椅子。") }
        if away { return idle(.sleeping, "我先替你坐一会儿。") }
        if let live, canPetInPanel, live.isPet || (canPlayWithMimi && live.pose != .welcome) { return live }
        if resumedWork { return idle(.watching, "看到你回来，计时停了。") }
        if let until = pausedUntil { return idle(.watching, "好，\(until) 之前不催你。") }
        if awaitingStand || isOverTarget {
            if activeNudge == .agentWindow { return idle(.stretch, "正好有空，一起伸个懒腰？") }
            if escalation >= .edgeAura { return idle(.waiting, "我在门口等你，一起走两步。") }
            return idle(.stretch, "我伸完懒腰啦，轮到你了。")
        }
        if let live { return live }
        if let name = agentFinishedDuringRest { return idle(.welcome, "\(name) 刚刚忙完了。") }
        if activeAgent.busy { return idle(.watching, earlyQuiet ? "这个点你常忙，我静静陪着。" : "你等它写，我陪你等。") }
        let seconds = Int(date.timeIntervalSinceReferenceDate)
        if idleDuration < 3 && sitSeconds > 60 && seconds % 17 < 6 { return idle(.typing, "你敲两下，我也敲两下。", phase: 0, cycle: 17) }
        let beat = seconds % 83
        if (15..<19).contains(beat) { return idle(.wash, "先把爪子洗干净。", phase: 15) }
        if (47..<51).contains(beat) { return idle(.yawn, "刚才那个哈欠，有点大。", phase: 47) }
        if (69..<74).contains(beat) { return idle(.stretch, "伸个懒腰，再陪你一会儿。", phase: 69) }
        if idleDuration >= 48 { return idle(.sleeping, "你在看东西呀，我趴一会儿。") }
        if state.petCountToday == 0 { return idle(.curious, "按住我拖一拖，试试抱起来。") }
        if availableMeals > 0 { return idle(.curious, "咦，碗里是不是多了条鱼？") }
        let lines = ["动动鼠标，我看得见。", "走两步的时候，叫上我。", "按住我拖一拖，试试抱起来。", "毛线球可以拖着扔给我。"]
        return idle(.curious, lines[abs(seconds / 53) % lines.count])
    }
    private var activeRound = false
    var earlyQuiet: Bool { config.adaptiveTiming && config.useAgentWindow && state.life.quietHour(at: now) }
    var availableMeals: Int { state.life.available(on: dayKey(now), breaks: todayStats.standCount) }

    private func rememberPostponement() {
        guard config.adaptiveTiming && config.useAgentWindow && activeNudge == .agentWindow else { return }
        state.life.postpone(at: now)
        dirty = true
        save(force: true)
    }

    func petMimi(at date: Date = Date()) {
        guard canPlayWithMimi else { return }
        petInPanel(at: date)
    }

    func petInPanel(at date: Date = Date()) {
        guard canPetInPanel else { return }
        moment = reactions.pet(at: date)
        state.petCountToday += 1
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    func react(_ pose: MimiPose, words: String, at date: Date = Date()) {
        guard canPlayWithMimi else { return }
        if pose == .welcome, let moment, moment.isPet, moment.active(at: date) { return }
        moment = MimiMoment(pose: pose, began: date, words: words)
    }

    @discardableResult
    func feedMimi(at date: Date = Date()) -> Bool {
        guard canPlayWithMimi else { return false }
        guard state.life.offer(on: dayKey(now), breaks: todayStats.standCount) else {
            react(
                .waiting,
                words: todayStats.standCount == 0
                    ? "歇一回，碗里就有小鱼。" : (todayStats.standCount < 3 ? "歇够三回，还有一顿。" : "吃饱啦，陪我玩会儿吧。"), at: date)
            return false
        }
        react(.eating, words: state.life.bowlsServed == 1 ? "这条鱼，头也归我。" : "再来一口，就一小口。", at: date)
        dirty = true
        save(force: true)
        return true
    }

    private var runningPond: PondBook?
    var canFish: Bool {
        allowsArcade && !activeRound && !blockedStorage && (!state.pond.welcomeUsed || hasTicket)
    }

    /// A single welcome game is independent of activity credit, even when a
    /// credit is already saved. The first successful cast commits the pass.
    func beginPondRound() -> Bool {
        guard canFish, panelVisible, tab == .rewards else { return false }
        let oldBook = state.pond
        let credits = state.rewardCredits
        let earned = justEarnedReward
        let notify = pendingRewardNotify
        activeRound = true
        if state.pond.welcomeUsed {
            state.rewardCredits = 0
            justEarnedReward = false
            pendingRewardNotify = false
        } else {
            state.pond.welcomeUsed = true
        }
        dirty = true
        save(force: true)
        guard fault.isEmpty else {
            state.pond = oldBook
            state.rewardCredits = credits
            justEarnedReward = earned
            pendingRewardNotify = notify
            activeRound = false
            return false
        }
        runningPond = PondBook()
        onUpdateUI?()
        return true
    }

    func updatePond(score: Int, caught: Int, net: Int, chain: Int, moons: Int) {
        guard runningPond != nil else { return }
        runningPond = PondBook(best: score, biggestNet: net, bestChain: chain, total: caught, moons: moons)
    }
    /// Closing a popover may also change tabs and subsequently tear down
    /// the view. The first of those events wins and settles this run once.
    func endPondRound() {
        guard let run = runningPond else { return }
        runningPond = nil
        activeRound = false
        var book = state.pond
        book.rounds += 1
        book.total += run.total
        book.moons += run.moons
        book.best = max(book.best, run.best)
        book.biggestNet = max(book.biggestNet, run.biggestNet)
        book.bestChain = max(book.bestChain, run.bestChain)
        state.pond = book
        engine.recordHandPlayed()
        syncFromEngine()
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    #if TESTING || INTEGRATION
    // Build legacy test records without shipping any game or credit controls.
    @discardableResult
    func claimRoundTicket() -> Bool {
        guard hasTicket && !activeRound else { return false }
        activeRound = true
        state.rewardCredits = 0
        justEarnedReward = false
        pendingRewardNotify = false
        dirty = true
        save(force: true)
        onUpdateUI?()
        return true
    }

    func recordArcadeFinish(tableID: String, score: Int, bestSlapInRun: Int, medalIDs: [String]) {
        guard activeRound else { return }
        activeRound = false
        if !tableID.isEmpty {
            state.tableRecords[tableID] = max(state.tableRecords[tableID] ?? 0, max(0, score))
        }
        state.bestSingleSlap = max(state.bestSingleSlap, max(0, bestSlapInRun))
        state.totalGodHandsWon += 1
        engine.recordHandPlayed()
        for id in medalIDs where !id.isEmpty && !state.unlockedTalismans.contains(id) {
            state.unlockedTalismans.append(id)
        }
        // A newly earned ticket belongs to the next round.
        syncFromEngine()
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    @discardableResult
    func consumeRewardCredit(talismanID: String) -> Bool {
        guard claimRoundTicket() else { return false }
        recordArcadeFinish(
            tableID: "legacy",
            score: 10,
            bestSlapInRun: 1,
            medalIDs: talismanID.isEmpty ? [] : [talismanID]
        )
        return true
    }

    func grantDemoCreditForTest() {
        state.rewardCredits = 1
        justEarnedReward = true
        dirty = true
        save(force: true)
        onUpdateUI?()
    }

    #endif

    func cardHeadline(for reason: NudgeReason) -> String {
        switch reason {
        case .agentWindow:
            let who = activeAgent.name ?? engine.activeAgentName ?? "Agent"
            return "\(who) 正在跑任务，趁空起来走走"
        case .naturalPause:
            return "已连坐 \(max(config.sitTargetMinutes, sitMinutes)) 分钟，起身活动一下"
        case .hardLimit:
            return "连续久坐 \(sitMinutes) 分钟，站起来缓一缓"
        case .bedtime:
            return "已过 \(clockLabel(config.bedtimeMinutes)) 收工线，今天先到这儿吧"
        }
    }

    func cardSubline(for reason: NudgeReason) -> String {
        switch reason {
        case .agentWindow:
            return "已连坐 \(sitMinutes) 分钟 · \(currentTip.detail)"
        case .naturalPause, .hardLimit:
            return currentTip.detail
        case .bedtime:
            return "记下明天第一件事，合上电脑准备休息"
        }
    }

    private func grantBreakReward(handsOnNow: Bool) {
        guard config.mimiMode, config.arcadeEnabled else { return }
        state.rewardCredits = 1
        dirty = true
        guard allowsCompanion && !atBedtime else {
            justEarnedReward = false
            pendingRewardNotify = false
            return
        }
        justEarnedReward = true
        if handsOnNow && !isResting && !away {
            pendingRewardNotify = false
            if config.mimiMode && hasTicket {
                onRewardReady?()
            }
        } else {
            pendingRewardNotify = true
        }
    }

    private func syncFromEngine() {
        sitSeconds = engine.sitSeconds
        away = engine.away
        awaitingStand = engine.awaitingStand
        autoStandProgressSeconds = engine.autoStandProgressSeconds
        activeNudge = engine.activeNudge
        restRemaining = engine.restRemaining(at: now)

        let nextEscalation = engine.escalation
        if escalation != nextEscalation {
            escalation = nextEscalation
            onEscalationChanged?(nextEscalation)
        }

        let key = dayKey(now)
        if engine.stats.standCount >= config.dailyStandGoal && !state.life.goalDays.contains(key) {
            state.life.markGoal(key)
            dirty = true
        }
        if state.days[key] != engine.stats {
            state.days[key] = engine.stats
            dirty = true
            if state.days.count > 35 {
                let keep = Set(state.days.keys.sorted().suffix(35))
                state.days = state.days.filter { keep.contains($0.key) }
            }
        }
        if state.currentSitSeconds != sitSeconds {
            state.currentSitSeconds = sitSeconds
            dirty = true
        }
    }

    func save(force: Bool) {
        guard !blockedStorage, dirty, force || now.timeIntervalSince(lastDiskSave) >= 90 else {
            return
        }
        lastDiskSave = now
        state.savedAt = now
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let payload = try JSONEncoder().encode(state)
            let staging = folder.appendingPathComponent(".rhythm_v2-" + UUID().uuidString)
            defer { try? fm.removeItem(at: staging) }
            guard fm.createFile(atPath: staging.path, contents: payload, attributes: [.posixPermissions: 0o600]),
                rename(staging.path, storageURL.path) == 0
            else {
                fault = "无法写入本地节律数据，请检查目录权限"
                return
            }
            dirty = false
            if !fault.isEmpty { fault = "" }
        } catch {
            fault = "无法保存设置与统计，请检查本机存储"
        }
    }

    func refreshLogin() {
        let status = SMAppService.mainApp.status
        loginEnabled = status == .enabled
        loginNeedsApproval = status == .requiresApproval
    }

    func setLogin(_ enabled: Bool) {
        loginMessage = ""
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginMessage = "请在系统设置的登录项中确认权限"
        }
        refreshLogin()
    }
}
