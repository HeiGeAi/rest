import AppKit
import Foundation

/// Only one reader can run at a time. Configuration, lock or focus changes
/// invalidate replies in flight, and reconnecting establishes a new baseline.
@MainActor final class MimiAgentLink {
    private struct Options: Equatable {
        var orca: Bool
        var dsh: Int?
        init?(_ config: RhythmConfig, allowed: Bool) {
            guard allowed, config.watchOrca || config.watchDSH else { return nil }
            orca = config.watchOrca
            dsh = config.watchDSH ? config.dshPort : nil
        }
    }
    private var options: Options?
    private var generation = 0
    private var reading = false
    private var next = 0.0
    private var reducer = MimiLedger()
    private func selection(_ store: DeskStore) -> Options? {
        Options(store.config, allowed: store.mayReadBoard)
    }
    func poll(_ store: DeskStore) {
        let choice = selection(store)
        if choice != options {
            options = choice
            reducer = MimiLedger()
            generation += 1
            next = 0
            store.lastBoardRefresh = nil
            store.board = MimiBoard()
        }
        guard let choice else {
            if store.board != MimiBoard() { store.board = MimiBoard() }
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard !reading, now >= next else { return }
        reading = true
        let version = generation
        let sourceReady =
            choice.orca && !NSRunningApplication.runningApplications(withBundleIdentifier: "com.stablyai.orca").isEmpty
        let old = reducer
        Task { [weak self, weak store] in
            let result = await Task.detached(priority: .utility) {
                var ledger = old
                let reader = MimiReads()
                let orca = sourceReady ? reader.orca() : nil
                let dsh = choice.dsh.flatMap { reader.dsh(port: $0) }
                let board = ledger.consume(orca: orca, dsh: dsh, at: Date())
                return (board, ledger)
            }.value
            guard let self, let store else { return }
            self.reading = false
            guard version == self.generation, self.selection(store) == choice else {
                self.poll(store)
                return
            }
            self.reducer = result.1
            let board = result.0
            self.next = ProcessInfo.processInfo.systemUptime + (board.orca.online || board.dsh.online ? 6 : 16)
            store.lastBoardRefresh = Date()
            if store.board != board { store.board = board }
        }
    }
}

struct MimiBadge: Equatable {
    var message: String
    var highlight: MimiPhase
    var pose: MimiPose?
    var icon: String {
        switch highlight {
        case .idle: return "arrow.up.and.down.and.arrow.left.and.right"
        case .failure: return "exclamationmark.triangle.fill"
        case .waiting: return "hand.raised.fill"
        case .success: return "checkmark.circle.fill"
        case .ended: return "flag.fill"
        case .organizing: return "tray.full.fill"
        default: return "bolt.fill"
        }
    }
}

extension DeskStore {
    var mayReadBoard: Bool { allowsCompanion && !away && !atBedtime }

    func mimiBadge(at date: Date, asleep: Bool) -> MimiBadge? {
        guard config.signalMimi, canPlayWithMimi, !asleep else { return nil }
        if let notice = board.notice, (0..<5.5).contains(date.timeIntervalSince(notice.time)) {
            let action: MimiPose
            switch notice.phase {
            case .waiting: action = .bat
            case .failure: action = .watching
            case .ended, .success: action = .welcome
            default: action = .typing
            }
            return MimiBadge(message: notice.text, highlight: notice.phase, pose: action)
        }
        if board.waiting > 0 { return MimiBadge(message: board.countPrefix + "\(board.waiting) 项等你", highlight: .waiting, pose: nil) }
        if board.busy > 0 { return MimiBadge(message: board.countPrefix + "\(board.busy) 项进行中", highlight: .working, pose: nil) }
        if !board.orca.online && config.watchOrca && config.useAgentWindow && activeAgent.busy {
            return MimiBadge(message: (activeAgent.name ?? "AI") + " · 进行中", highlight: .working, pose: nil)
        }
        return nil
    }

    /// An on-demand private summary. No activity text or session title enters the menu.
    func addAgentMenu(to menu: NSMenu) {
        guard mayReadBoard, config.watchOrca || config.watchDSH else { return }
        let parent = NSMenuItem(
            title: "AI 进度" + (board.summary.map { "  ·  " + $0 } ?? ""), action: nil, keyEquivalent: "")
        let details = NSMenu()
        func line(_ label: String) {
            let i = NSMenuItem(title: label, action: nil, keyEquivalent: "")
            i.isEnabled = false
            details.addItem(i)
        }
        if config.watchOrca {
            line("Orca   " + (lastBoardRefresh == nil ? "连接中" : board.orca.detail))
            for group in board.orca.groups { line("    " + group.title + "   " + group.detail) }
        }
        if config.watchDSH { line("DSH-pet   " + (board.dsh.online ? board.dsh.phase.label : "未连接")) }
        if let t = lastBoardRefresh {
            let c = Calendar.current
            line(
                String(
                    format: "更新于 %02d:%02d:%02d", c.component(.hour, from: t), c.component(.minute, from: t),
                    c.component(.second, from: t)))
        }
        parent.submenu = details
        menu.addItem(parent)
    }
}
