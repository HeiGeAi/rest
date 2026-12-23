import AppKit
import Foundation

/// Independent of the task feed. Usage can take seconds when Orca's own cache
/// needs a refresh. Neither its latency nor a failed read can block task notices.
@MainActor final class MimiQuotaLink {
    private let host: () -> Int32?
    private let read: @Sendable () -> [MimiQuota]?
    private let uptime: () -> TimeInterval
    private var pid: Int32?
    private var generation = 0
    private var next = 0.0
    private(set) var inFlight = false

    init(
        host: @escaping () -> Int32? = {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca")
                .first(where: { $0.isFinishedLaunching && !$0.isTerminated })?.processIdentifier
        },
        read: @escaping @Sendable () -> [MimiQuota]? = {
            guard let data = MimiReads().accounts() else { return nil }
            return try? MimiQuota.decode(data)
        }, uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.host = host
        self.read = read
        self.uptime = uptime
    }

    func poll(_ store: DeskStore, force: Bool = false) {
        let allowed = store.mayReadQuota
        let live = allowed ? host() : nil
        if pid != live {
            pid = live
            generation += 1
            next = 0
            store.clearQuota()
        }
        guard let live else {
            store.clearQuota(offline: allowed)
            return
        }
        guard !inFlight, force || uptime() >= next else { return }
        inFlight = true
        store.wallet.reading = true
        let request = generation
        let reader = read
        Task { [weak self, weak store] in
            let rows = await Task.detached(priority: .utility) { reader() }.value
            guard let self, let store else { return }
            self.inFlight = false
            guard request == self.generation, store.mayReadQuota, self.host() == live else {
                self.next = 0
                self.pid = nil
                store.clearQuota()
                return
            }
            // Replace the complete snapshot, including on error. Never merge
            // balances across provider changes, switches or failed readings.
            self.next = self.uptime() + (rows == nil ? 60 : 120)
            store.wallet = MimiWallet(status: rows == nil ? .failed : .ready, rows: rows ?? [], checked: Date())
        }
    }
}

extension DeskStore {
    var mayReadQuota: Bool {
        mayReadBoard && !isResting && config.watchOrca && config.quotaMode != .off
    }

    func clearQuota(offline: Bool = false) {
        let empty = MimiWallet(status: offline ? .offline : .idle)
        guard wallet != empty else { return }
        quotaMenu?.cancelTracking()
        quotaMenu?.removeAllItems()
        quotaMenu = nil
        wallet = empty
    }

    var quotaStatus: String {
        if !config.mimiMode { return "开启咪咪陪伴后可查看" }
        if !config.watchOrca { return "请在 AI 联动中连接 Orca" }
        if config.quotaMode == .off { return "余额读取已关闭" }
        if !mayReadQuota { return "安静时段暂停读取" }
        if wallet.reading { return "正在读取 Orca…" }
        switch wallet.status {
        case .offline: return "等待本机 Orca 启动"
        case .failed: return "读取失败，可稍后刷新"
        case .idle: return "等待连接 Orca"
        case .ready:
            if wallet.rows.isEmpty { return "Orca 暂无可用读数" }
            if !wallet.rows.contains(where: { !$0.available(at: now).isEmpty }) { return "上次读数已过期" }
            if let stamp = wallet.checked { return timeOfDayLabel(stamp) + " 读取" }
            return "已连接"
        }
    }

    func quotaTag(at date: Date) -> String? {
        guard mayReadQuota, config.quotaMode == .desktop else { return nil }
        guard let (row, meter) = wallet.featured(config.quotaPin, at: date) else {
            if wallet.rows.isEmpty { return nil }
            if let pin = config.quotaPin { return pin.shortName + " 暂无读数" }
            return "Orca · 查看余额"
        }
        let name = row.source.shortName + " "
        if config.quotaPin == nil && meter.isBalance { return name + "查看余额" }
        // Count full-width characters twice. Fall back to the action instead
        // of clipping significant digits in the 132-point desktop label.
        func fits(_ label: String) -> Bool {
            label.unicodeScalars.reduce(0) { $0 + ($1.isASCII ? 1 : 2) } <= 19
        }
        switch meter.kind {
        case .window(let title):
            let term = title.replacingOccurrences(of: "Gemini · ", with: "G ")
                .replacingOccurrences(of: "第三方 · ", with: "第三方 ")
                .replacingOccurrences(of: " 小时", with: "h")
            let full = name + term + "剩余 " + meter.text
            if fits(full) { return full }
            let brief = name + "剩余 " + meter.text
            return fits(brief) ? brief : name + "查看额度"
        case .resets:
            let count = name + "可重置 " + meter.text
            return fits(count) ? count : name + "查看额度"
        default:
            if row.restricted { return name + "余额受限" }
            if !fits(name + meter.text) { return name + "查看余额" }
            return name + meter.text
        }
    }

    @objc private func requestQuota(_ item: NSMenuItem) {
        guard mayReadQuota, !wallet.reading else { return }
        onRefreshQuota?()
    }

    @objc private func selectQuota(_ item: NSMenuItem) {
        guard mayReadQuota else { return }
        let pin = (item.representedObject as? String).flatMap(MimiSource.init(rawValue:))
        updateConfig { $0.quotaPin = pin }
    }

    func addQuotaMenu(to menu: NSMenu) {
        guard mayReadQuota else { return }
        let parent = NSMenuItem(title: "Orca 账户余额", action: nil, keyEquivalent: "")
        let details = NSMenu()
        func line(_ label: String, indent: Int = 0) {
            let item = NSMenuItem(title: label, action: nil, keyEquivalent: "")
            item.indentationLevel = indent
            item.isEnabled = false
            details.addItem(item)
        }
        line("本机 Orca  ·  " + quotaStatus)
        let refresh = NSMenuItem(title: "刷新余额", action: #selector(requestQuota(_:)), keyEquivalent: "")
        refresh.target = self
        if wallet.reading {
            refresh.title = "正在刷新…"
            refresh.action = nil
            refresh.isEnabled = false
        }
        details.addItem(refresh)
        if config.quotaMode == .desktop && !wallet.rows.isEmpty {
            let choose = NSMenuItem(title: "咪咪头顶显示", action: nil, keyEquivalent: "")
            let pins = NSMenu()
            func option(_ source: MimiSource?) {
                let entry = NSMenuItem(
                    title: source?.name ?? "自动 · 优先显示最低余量", action: #selector(selectQuota(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = source?.rawValue
                entry.state = config.quotaPin == source ? .on : .off
                pins.addItem(entry)
            }
            option(nil)
            for row in wallet.rows where row.current { option(row.source) }
            choose.submenu = pins
            details.addItem(choose)
        }
        for row in wallet.rows {
            details.addItem(.separator())
            let title = row.title + (row.restricted ? " · 余额受限" : "")
            line(title + "   ·   " + timeOfDayLabel(row.updated) + " 更新")
            if !row.fresh(at: now) {
                line("读数已过期，等待 Orca 更新", indent: 1)
                continue
            }
            for meter in row.meters {
                let label = meter.label + (meter.remaining == nil ? "" : "剩余")
                let value = meter.expired(at: now) ? "" : meter.text
                let info = meter.detail(at: now)
                line(label + "   " + value + (info.isEmpty ? "" : "    " + info), indent: 1)
            }
        }
        parent.submenu = details
        quotaMenu = details
        menu.addItem(parent)
    }
}
