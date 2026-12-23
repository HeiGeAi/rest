import Foundation

/// Synthetic data only. No real account, home folder, or active desktop is needed.
@main @MainActor
struct ReleaseSafetyTests {
    static func main() throws {
        var failures = 0
        func check(_ ok: Bool, _ what: String) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { failures += 1 }
        }
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let start = Calendar.current.date(from: DateComponents(year: 2025, month: 4, day: 3, hour: 11))!
        let decoded = try JSONDecoder().decode(RhythmConfig.self, from: Data("{}".utf8))
        let fresh = RhythmConfig()
        check([fresh, decoded].allSatisfy { !$0.watchOrca && !$0.watchDSH && !$0.useAgentWindow && $0.quotaMode == .off },
              "Missing settings and fresh installs require opting in to integrations")
        var optedIn = fresh
        optedIn.useAgentWindow = true
        optedIn.watchOrca = true
        optedIn.quotaMode = .desktop
        let kept = try JSONDecoder().decode(RhythmConfig.self, from: JSONEncoder().encode(optedIn))
        check(kept == optedIn, "Saved opt-in settings survive migration")

        let nextFile = root.appendingPathComponent("rhythm_v2.json")
        let nextData = Data(#"{"version":99,"futureSetting":{"keep":true}}"#.utf8)
        try nextData.write(to: nextFile)
        let future = DeskStore(folder: root, now: start)
        future.updateConfig { $0.sitTargetMinutes = 35 }
        future.sample(now: start.addingTimeInterval(5), idle: 0)
        future.save(force: true)
        let reread = try Data(contentsOf: nextFile)
        check(!future.fault.isEmpty && reread == nextData, "A newer journal stays byte-identical")

        for raw in [Int.min, Int.max] {
            let place = root.appendingPathComponent("tip-\(raw)")
            try fm.createDirectory(at: place, withIntermediateDirectories: true)
            try Data(#"{"version":4,"tipIndex":\#(raw)}"#.utf8).write(to: place.appendingPathComponent("rhythm_v2.json"))
            let tips = DeskStore(folder: place, now: start)
            _ = tips.currentTip
            tips.nextTip()
            check(RecoveryTip.library.indices.contains(tips.state.tipIndex), "Invalid tip index is normalized")
        }

        let folder = root.appendingPathComponent("dates")
        let travel = DeskStore(folder: folder, now: start)
        travel.sample(now: start.addingTimeInterval(60), idle: 0)
        let previous = travel.todayStats.activeSeconds
        travel.sample(now: start.addingTimeInterval(86400), idle: 0)
        travel.sample(now: start.addingTimeInterval(120), idle: 0)
        check(previous > 0 && travel.todayStats.activeSeconds >= previous, "Returning to an existing day keeps its history")

        for (label, minutes, idle, busy) in [
            ("regular", 45, 15.0, false), ("aura", 56, 0.0, false), ("agent", 35, 14.0, true),
            ("hard limit", 61, 0.0, false), ("cabin", 66, 0.0, false),
        ] {
            let store = DeskStore(folder: root.appendingPathComponent(label), now: start)
            store.updateConfig { $0.useAgentWindow = busy }
            for minute in 1...minutes {
                store.sample(now: start.addingTimeInterval(Double(minute * 60)), idle: 0)
            }
            store.sample(now: store.now.addingTimeInterval(idle), idle: idle, agent: AgentPulse(busy: busy, name: "Demo"))
            precondition(store.awaitingStand && store.standInvitation != nil)
            let seated = store.sitSeconds
            let hadCard = store.activeNudge != nil
            var closed = false
            store.onHideCard = { closed = true }
            store.updateConfig { $0.sitTargetMinutes = 90 }
            check(store.standInvitation == nil && store.activeNudge == nil && !store.awaitingStand
                && store.autoStandProgressSeconds == 0 && store.escalation == .none && store.sitSeconds == seated
                && (!hadCard || closed), "Raising target clears only the obsolete \(label) invitation")
            store.sample(now: store.now.addingTimeInterval(106), idle: 106)
            check(store.todayStats.standCount == 0 && !store.hasTicket, "No phantom break after clearing \(label)")
        }

        let reminder = DeskStore(folder: root.appendingPathComponent("rest"), now: start)
        reminder.startRest(customSeconds: 120)
        reminder.updateConfig { $0.sitTargetMinutes = 75 }
        check(reminder.isResting && reminder.restRemaining == 120, "Target edits keep a guided break running")

        func balance(_ active: String, _ target: String, _ attribution: String = "") throws -> [MimiQuota] {
            let login = active.isEmpty ? "" : #""codex":{"activeAccountId":"\#(active)"},"#
            let owner = attribution.isEmpty ? "" : #","usageMetadata":{"readingAccount":{"runtime":"host","accountId":"\#(attribution)"}}"#
            let body = """
                {"ok":true,"result":{\(login)"rateLimits":{
                  "codexTarget":{"runtime":"host","accountId":"\(target)"},
                  "codex":{"provider":"codex","updatedAt":1800000000000,"status":"ok",
                      "weekly":{"windowMinutes":10080,"usedPercent":25}\(owner)}
                }}}
                """
            return try MimiQuota.decode(Data(body.utf8))
        }
        check(try balance("main", "other").isEmpty, "Mismatched host slot cannot display a stale balance")
        check(try balance("main", "other", "main").isEmpty, "Stale metadata cannot override a switched account")
        check(try balance("", "main", "main").count == 1, "Host slot can validate an attributed reading")
        check(try balance("", "main", "other").isEmpty, "A mismatched reading stays hidden")
        check(try balance("main", "main", "main").count == 1, "Matched balance remains available")
        guard failures == 0 else { exit(1) }
        print("ReleaseSafetyTests passed")
    }
}
