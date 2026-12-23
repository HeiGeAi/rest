import AppKit
import SwiftUI

@main @MainActor struct MimiLinkTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let date = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let store = DeskStore(folder: temp, now: date)
        store.updateConfig { $0.watchOrca = true }
        store.sample(now: date, idle: 0)
        let link = MimiAgentLink()
        let count = store.state.petCountToday
        let reward = store.state.rewardCredits
        precondition(store.config.watchOrca && !store.config.watchDSH && store.config.dshPort == 3080)
        precondition(store.config.signalMimi && !store.config.passThrough)
        if CommandLine.arguments.contains("live") {
            link.poll(store)
            let until = Date().addingTimeInterval(6)
            while !store.board.orca.online && Date() < until {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            precondition(store.board.orca.online && store.board.notice == nil && !app.isActive)
            print("App-level Orca read succeeded. Busy", store.board.orca.busy, "waiting", store.board.orca.waiting)
        }
        var ledger = MimiLedger()
        func data(_ value: String) -> Data {
            Data(
                """
                {"ok":true,"result":{"truncated":false,"agents":[{"orcaSessionId":"SESSION_SECRET","agent":"codex","state":"\(value)","lastAssistantMessage":"UNSAVED_REPLY"}]}}
                """.utf8)
        }
        _ = ledger.consume(orca: data("working"), dsh: nil, at: Date().addingTimeInterval(-20))
        store.board = ledger.consume(orca: data("blocked"), dsh: nil, at: Date())
        precondition(store.board.waiting == 1 && store.board.busy == 0 && store.board.notice?.phase == .waiting)
        precondition(store.mimiBadge(at: Date(), asleep: false)?.highlight == .waiting)
        precondition(store.mimiBadge(at: Date(), asleep: true) == nil)
        precondition(store.mimiBadge(at: Date().addingTimeInterval(16), asleep: false)?.message.contains("1") == true)
        store.setFocus(minutes: 30)
        precondition(store.mimiBadge(at: Date(), asleep: false) == nil)
        link.poll(store)
        precondition(!store.board.orca.online)
        store.setFocus(minutes: 0)
        store.updateConfig {
            $0.watchOrca = false
            $0.dshPort = 99999
        }
        precondition(store.config.dshPort == 3080)
        link.poll(store)
        precondition(store.board == MimiBoard())
        store.save(force: true)
        let raw = try String(contentsOf: temp.appendingPathComponent("rhythm_v2.json"), encoding: .utf8)
        precondition(
            !raw.contains("SESSION_SECRET") && !raw.contains("UNSAVED_REPLY") && !raw.contains("orcaSessionId"))
        precondition(store.state.rewardCredits == reward && store.state.petCountToday == count && !store.isResting)
        print("AI companion pause, no leakage into storage, no interference with breaks, pets or credits passed")
    }
}
