import AppKit
import Foundation

@MainActor @main struct Gates {
    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        for i in 0...10 {
            let row = MimiQuota(source: .codex, updated: now, meters: [MimiMeter(kind: .credits, value: 54321.12)])
            let store = DeskStore(folder: dir.appendingPathComponent(String(i)), now: now)
            store.updateConfig {
                $0.watchOrca = true
                $0.quotaMode = .desktop
            }
            store.sample(now: now, idle: 0)
            store.wallet = MimiWallet(status: .ready, rows: [row], checked: now)
            let menu = NSMenu()
            store.addQuotaMenu(to: menu)
            let detail = menu.items.first!.submenu!
            precondition(!detail.items.isEmpty)
            let link = MimiQuotaLink(
                host: { preconditionFailure("Checked an unavailable source for case \(i)") },
                read: { preconditionFailure("unexpected IO") })
            store.onUpdateUI = { [weak store] in if let store { link.poll(store) } }
            switch i {
            case 0: store.sample(now: now, idle: 0, shield: .microphone)
            case 1: store.sample(now: now, idle: 0, shield: .meetingOrRecording)
            case 2: store.sample(now: now, idle: 0, shield: .fullscreen)
            case 3: store.setSystemSleeping(true, at: now)
            case 4:
                store.sample(
                    now: now.addingTimeInterval(RhythmEngine.awayIdleThreshold), idle: RhythmEngine.awayIdleThreshold)
            case 5: store.setFocus(minutes: 30)
            case 6: store.startRest()
            case 7: store.updateConfig { $0.mimiMode = false }
            case 8: store.updateConfig { $0.watchOrca = false }
            case 9: store.updateConfig { $0.quotaMode = .off }
            default:
                store.sample(now: Calendar.current.date(bySettingHour: 23, minute: 58, second: 0, of: now)!, idle: 0)
            }
            precondition(
                !store.mayReadQuota && !link.inFlight && store.wallet == MimiWallet() && detail.items.isEmpty,
                "Protection \(i)")
        }
        print(
            TimeZone.current.identifier,
            "11 synthetic privacy cases: menu cleared, no reads, empty wallet. No app activation:", !NSApp.isActive)
    }
}
