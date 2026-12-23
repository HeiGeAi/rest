import AppKit
import SwiftUI

/// Deterministic synthetic balances. No adapter is instantiated by this test.
@main @MainActor struct MimiQuotaPreview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }
        let now = Calendar.current.date(bySettingHour: 16, minute: 14, second: 0, of: Date())!
        let store = DeskStore(folder: tmp, now: now)
        store.updateConfig {
            $0.watchOrca = true
            $0.quotaMode = .desktop
        }
        store.sample(now: now, idle: 0)
        store.tab = .settings
        let today = now.addingTimeInterval(3600 * 2)
        let tomorrow = now.addingTimeInterval(3600 * 24)
        let codex = MimiQuota(
            source: .codex, updated: now.addingTimeInterval(-180),
            meters: [
                MimiMeter(kind: .window("周"), value: 28, until: tomorrow),
                MimiMeter(kind: .credits, value: 68.5),
                MimiMeter(kind: .resets, value: 2, until: tomorrow),
            ])
        let more = MimiQuota(
            source: .antigravity, updated: now,
            meters: [
                MimiMeter(kind: .window("Gemini · 5 小时"), value: 62, until: today),
                MimiMeter(kind: .window("Gemini · 周"), value: 48, until: tomorrow),
                MimiMeter(kind: .window("第三方 · 5 小时"), value: 50, until: today),
                MimiMeter(kind: .window("第三方 · 周"), value: 84, until: tomorrow),
            ])
        let payment = MimiQuota(source: .deepseek, updated: now, meters: [MimiMeter(kind: .cash("CNY"), value: 32.86)])
        let zcode = MimiQuota(
            source: .zcode, updated: now,
            meters: [
                MimiMeter(kind: .window("5 小时"), value: 75, until: today),
                MimiMeter(kind: .window("周"), value: 60, until: tomorrow),
            ])
        let spare = MimiQuota(
            source: .codex, alternate: 1, updated: now,
            meters: [MimiMeter(kind: .window("周"), value: 8, until: tomorrow)])
        store.wallet = MimiWallet(status: .ready, rows: [codex, payment, more, zcode, spare], checked: now)
        let gaze = MimiGaze()
        gaze.display(MimiStroll.Frame(x: 0))
        func capture<V: View>(_ body: V, _ size: CGSize, _ file: String, dark: Bool = false) throws -> NSBitmapImageRep
        {
            let bounds = CGRect(origin: .zero, size: size)
            let host = NSHostingView(rootView: body.environment(\.colorScheme, dark ? .dark : .light))
            let panel = NSPanel(
                contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.alphaValue = 0
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.appearance = panel.appearance
            panel.contentView = host
            panel.setContentSize(size)
            host.frame = bounds
            RunLoop.current.run(until: Date().addingTimeInterval(0.18))
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            if file == "desktop-long" || file == "desktop-cash" {
                let tone = rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh * 4 / 112)!.usingColorSpace(.sRGB)!
                precondition(tone.blueComponent < 0.38 && tone.greenComponent > tone.redComponent,
                    "Balance tag must be visible in the native rendering")
            }
            guard let bytes = rep.representation(using: .png, properties: [:]) else { fatalError() }
            try bytes.write(to: URL(fileURLWithPath: "Checks/" + file + ".png"))
            precondition(!app.isActive && !panel.isMainWindow && !panel.isKeyWindow)
            panel.contentView = nil
            return rep
        }

        func panel(_ file: String, dark: Bool = false) throws {
            let rep = try capture(
                RootPanelView(store: store, settingsPage: 4), AppController.panelSize, file, dark: dark)
            let x = rep.pixelsWide / 10
            let y = rep.pixelsHigh * 112 / 516
            let color = rep.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
            precondition(
                color.greenComponent > color.redComponent + 0.08, "Balance panel did not render the usage hero")
        }
        func pet() -> some View {
            CornerMimi(store: store, gaze: gaze, arrival: Date().addingTimeInterval(-4))
        }
        try panel("settings-balance")
        try panel("settings-balance-dark", dark: true)
        let demo = VStack(spacing: 5) {
            MimiQuotaCard(wallet: store.wallet, pin: nil, now: now)
            pet()
        }.frame(width: 324, height: 454)
            .background(
                LinearGradient(
                    colors: [Color(ink: 0x4B6486), Color(ink: 0x263A5D)], startPoint: .topLeading,
                    endPoint: .bottomTrailing))
        _ = try capture(demo, CGSize(width: 324, height: 454), "desktop-balance", dark: true)
        store.updateConfig { $0.quotaPin = .deepseek }
        try panel("settings-balance-pinned")
        _ = try capture(pet().background(Color(ink: 0x405878)), DesktopMimiController.panelSize, "desktop-cash")
        for detail in [codex, more] {
            _ = try capture(
                MimiBalancePage(store: store, selected: detail.id)
                    .frame(width: 360, height: 402, alignment: .top).padding(16).background(
                        BrandPalette.canvas(.light)),
                CGSize(width: 392, height: 434), "balance-detail-" + detail.source.rawValue)
        }
        let large = MimiQuota(
            source: .mistralVibe, updated: now, meters: [MimiMeter(kind: .cash("USD"), value: 12345678.098)])
        let small = MimiQuota(source: .deepseek, updated: now, meters: [MimiMeter(kind: .cash("CNY"), value: 0.0003)])
        store.wallet = MimiWallet(status: .ready, rows: [large, small, more], checked: now)
        store.updateConfig { $0.quotaPin = .mistralVibe }
        try panel("settings-balance-long")
        precondition(store.quotaTag(at: now)?.contains("查看余额") == true, "A clipped cash amount is misleading")
        _ = try capture(pet().background(Color(ink: 0x405878)), DesktopMimiController.panelSize, "desktop-long")
        store.updateConfig { $0.quotaPin = .deepseek }
        store.wallet = MimiWallet(status: .offline)
        try panel("settings-balance-offline")
        store.wallet = MimiWallet(
            status: .ready,
            rows: [
                MimiQuota(source: .deepseek, updated: now.addingTimeInterval(-901), meters: payment.meters)
            ], checked: now)
        try panel("settings-balance-stale", dark: true)
        precondition(!app.isActive)
        print(
            "Synthetic balance UI: light, dark, pinned, hover, cash, offline, stale. Frontmost unchanged",
            NSWorkspace.shared.frontmostApplication?.processIdentifier == front)
    }
}
