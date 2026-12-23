import AppKit
import SwiftUI

private final class DelayedOrca: @unchecked Sendable {
    let gate = DispatchSemaphore(value: 0)
    let started = DispatchSemaphore(value: 0)
    let reading: MimiQuota
    init(_ row: MimiQuota) { reading = row }
    func load() -> [MimiQuota]? {
        started.signal()
        guard gate.wait(timeout: .now() + 3) == .success else { return nil }
        return [reading]
    }
}

@MainActor @main struct MimiQuotaLinkTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        let now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let store = DeskStore(folder: temp, now: now)
        store.updateConfig {
            $0.watchOrca = true
            $0.quotaMode = .desktop
        }
        store.sample(now: now, idle: 0)
        precondition(store.config.quotaMode == .desktop && store.config.quotaPin == nil && store.mayReadQuota)
        let c = MimiQuota(
            source: .codex, updated: now,
            meters: [
                MimiMeter(kind: .window("周"), value: 65, until: now.addingTimeInterval(9900)),
                MimiMeter(kind: .credits, value: 8787.63),
            ])
        let d = MimiQuota(source: .deepseek, updated: now, meters: [MimiMeter(kind: .cash("CNY"), value: 9876.54)])
        let q = MimiQuota(source: .codex, alternate: 1, updated: now, meters: [MimiMeter(kind: .window("周"), value: 2)])
        let fake = DelayedOrca(c)
        var pid: Int32? = 42
        var t = 400.0
        let link = MimiQuotaLink(host: { pid }, read: { fake.load() }, uptime: { t })
        func pump(_ done: () -> Bool) {
            let until = Date().addingTimeInterval(4)
            while !done(), Date() < until { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        }
        func pending(line: Int = #line) {
            var didStart = false
            pump {
                didStart = fake.started.wait(timeout: .now()) == .success
                return didStart
            }
            precondition(didStart && store.wallet.reading, "No request at test line \(line)")
        }
        link.poll(store)
        pending()
        for _ in 0...30 { link.poll(store, force: true) }
        precondition(fake.started.wait(timeout: .now() + 0.03) == .timedOut)
        store.setFocus(minutes: 30)
        link.poll(store)
        precondition(store.wallet == MimiWallet())
        fake.gate.signal()
        pump { !link.inFlight }
        precondition(!link.inFlight && store.wallet == MimiWallet())
        store.setFocus(minutes: 0)
        link.poll(store)
        pending()
        fake.gate.signal()
        pump { !link.inFlight }
        precondition(store.wallet.rows == [c])
        link.poll(store)
        precondition(!link.inFlight)
        pid = nil
        link.poll(store)
        precondition(store.wallet.rows.isEmpty && store.wallet.status == .offline)
        pid = 73
        link.poll(store)
        pending()
        pid = 100
        fake.gate.signal()
        pump { !link.inFlight }
        precondition(store.wallet.rows.isEmpty)
        link.poll(store)
        pending()
        fake.gate.signal()
        pump { !link.inFlight }
        precondition(store.wallet.rows == [c])
        t += 181
        link.poll(store)
        pending()
        store.updateConfig { $0.watchOrca = false }
        link.poll(store)
        fake.gate.signal()
        pump { !link.inFlight }
        precondition(!store.mayReadQuota && store.wallet == MimiWallet())
        print("One read at a time, privacy gates, relaunch, throttle and discarded late results passed")

        store.updateConfig { $0.watchOrca = true }
        let sample = MimiWallet(status: .ready, rows: [c, d, q], checked: now)
        store.wallet = MimiWallet(status: .ready, rows: [d], checked: now)
        precondition(store.quotaTag(at: now)?.contains("查看余额") == true)
        store.wallet = sample
        precondition(store.quotaTag(at: now)?.contains("65%") == true)
        precondition(store.quotaTag(at: now.addingTimeInterval(991))?.contains("65%") != true)
        store.updateConfig { $0.quotaPin = .deepseek }
        precondition(store.quotaTag(at: now)?.contains("¥9876.54") == true)
        store.wallet.rows = [q]
        precondition(store.quotaTag(at: now)?.contains("2%") != true)
        store.wallet = sample
        store.wallet.rows = [
            MimiQuota(source: .mistralVibe, updated: now, meters: [MimiMeter(kind: .cash("USD"), value: 12345678.098)])
        ]
        store.updateConfig { $0.quotaPin = .mistralVibe }
        precondition(store.quotaTag(at: now)?.contains("查看余额") == true, "Long amount ellipsized")
        store.updateConfig { $0.quotaPin = .deepseek }
        store.wallet = sample
        var events = 0
        store.onRefreshQuota = { events += 1 }
        let menu = NSMenu()
        store.addQuotaMenu(to: menu)
        let sub = menu.items.first { $0.title.contains("余额") }!.submenu!
        let labels = sub.items.map(\.title).joined(separator: " ")
        precondition(
            labels.contains("65%") && labels.contains("备用 1") && labels.contains("¥9876.54")
                && labels.contains("8787.63"))
        let refresh = sub.items.firstIndex { $0.title.contains("刷新") }!
        sub.performActionForItem(at: refresh)
        precondition(events == 1)
        store.updateConfig { $0.quotaMode = .menu }
        precondition(store.quotaTag(at: now) == nil && store.mayReadQuota)
        store.save(force: true)
        let file = temp.appendingPathComponent("rhythm_v2.json")
        let saved = try String(contentsOf: file, encoding: .utf8)
        for forbidden in ["8787.63", "9876.54", "rateLimits", "accountId", "wallet", "updatedAt", "creditBalance"] {
            precondition(!saved.contains(forbidden))
        }
        let reopened = DeskStore(folder: temp, now: now)
        precondition(reopened.config.quotaPin == .deepseek && reopened.config.quotaMode == .menu)
        precondition(reopened.wallet == MimiWallet())
        store.updateConfig { $0.quotaMode = .off }
        precondition(!store.mayReadQuota)
        store.updateConfig { $0.quotaMode = .desktop }
        store.startRest()
        precondition(!store.mayReadQuota)
        let quiet = NSMenu()
        store.addQuotaMenu(to: quiet)
        precondition(quiet.items.isEmpty)
        precondition(!app.isActive)
        print("Menu, refresh, selected provider, no fallback to spare, storage boundary and rest passed")
    }
}
