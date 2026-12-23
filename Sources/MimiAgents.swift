import Darwin
import Foundation

/// Local read-only adapters. These are deliberately narrow decoders. Neither
/// reply text nor the terminal name, workspace, balances or pet dialogue
/// becomes a model property. Only the reducer sees the session identifiers.
enum MimiPhase: String, Equatable {
    case idle, thinking, working, organizing, waiting, ended, success, failure
    var label: String {
        switch self {
        case .idle: return "空闲"
        case .thinking: return "思考中"
        case .working: return "进行中"
        case .organizing: return "整理中"
        case .waiting: return "等你处理"
        case .ended: return "本轮已结束"
        case .success: return "已完成"
        case .failure: return "出错了"
        }
    }
    var isBusy: Bool { self == .working || self == .thinking || self == .organizing }
    var priority: Int {
        switch self {
        case .waiting: return 5
        case .failure: return 4
        case .ended, .success: return 3
        case .working, .thinking: return 2
        case .organizing: return 1
        case .idle: return 0
        }
    }
}

struct MimiSignal: Equatable {
    var source: String
    var phase: MimiPhase
    var time: Date
    var text: String { source + " · " + phase.label }
}

struct MimiCounts: Equatable {
    var title: String
    var busy = 0
    var waiting = 0
    var detail: String {
        if waiting > 0 && busy > 0 { return "\(busy) 项进行中，\(waiting) 项等你处理" }
        if waiting > 0 { return "\(waiting) 项等你处理" }
        if busy > 0 { return "\(busy) 项进行中" }
        return "空闲"
    }
}

struct MimiBoard: Equatable {
    struct Orca: Equatable {
        var online = false
        var partial = false
        var groups = [MimiCounts]()
        var busy: Int { groups.reduce(0) { $0 + $1.busy } }
        var waiting: Int { groups.reduce(0) { $0 + $1.waiting } }
        var detail: String {
            if !online { return "未连接" }
            return MimiCounts(title: "Orca", busy: busy, waiting: waiting).detail + (partial ? "（部分）" : "")
        }
    }
    struct DSH: Equatable {
        var online = false
        var phase = MimiPhase.idle
    }
    var orca = Orca()
    var dsh = DSH()
    var notice: MimiSignal?
    var waiting: Int { orca.waiting + (dsh.phase == .waiting ? 1 : 0) }
    var busy: Int { orca.busy + (dsh.phase.isBusy ? 1 : 0) }
    var countPrefix: String { orca.partial ? "至少 " : "" }
    var summary: String? {
        if waiting > 0 { return countPrefix + "\(waiting) 项等你处理" }
        if busy > 0 { return countPrefix + "\(busy) 项进行中" }
        return orca.partial ? "部分任务" : nil
    }
}

private struct OrcaEnvelope: Decodable {
    struct Entry: Decodable {
        let orcaSessionId: String?
        let paneKey: String?
        let state: String?
        let agent: String?
        let updatedAt: Int64?
        var provider: String {
            switch agent?.lowercased() {
            case "codex": return "Codex"
            case "claude", "claude-code": return "Claude"
            case "antigravity", "agy": return "Antigravity"
            case "gemini": return "Gemini"
            case "pi": return "Pi"
            case "dsh", "deepseek": return "DSH"
            case "opencode": return "OpenCode"
            case "kimi": return "Kimi"
            default: return "Orca"
            }
        }
    }
    struct Listing: Decodable {
        let agents: [Entry]
        let truncated: Bool?
    }
    let ok: Bool
    let result: Listing
}

private struct DSHEnvelope: Decodable {
    struct Snapshot: Decodable { let state: String? }
    struct Leaf: Decodable {
        let counter: Int64
        let data: Snapshot?
    }
    struct Sections: Decodable { let workStatus: Leaf }
    let sections: Sections
    var phase: MimiPhase {
        switch sections.workStatus.data?.state {
        case "thinking": return .thinking
        case "working": return .working
        case "result": return .organizing
        case "waiting": return .waiting
        case "success": return .success
        case "error": return .failure
        default: return .idle
        }
    }
}

struct MimiLedger {
    private struct Sample {
        let provider: String
        let phase: MimiPhase
        let stamp: Int64
    }
    private var previous: [String: Sample]?
    private var previousDSH: Sample?
    private var lastNormal: Date?

    mutating func consume(orca: Data?, dsh: Data?, at time: Date) -> MimiBoard {
        var next = MimiBoard()
        var candidates = [MimiSignal]()
        let decoder = JSONDecoder()
        if let orca, let input = try? decoder.decode(OrcaEnvelope.self, from: orca), input.ok {
            let partial = input.result.truncated == true
            var live = [String: Sample]()
            for item in input.result.agents {
                let phase: MimiPhase
                switch item.state {
                case "working": phase = .working
                case "blocked", "waiting": phase = .waiting
                case "done": phase = .ended
                default: continue
                }
                // A pane can be reused by a different provider. A pane name
                // and an Orca session id also occupy separate namespaces.
                let key: String
                if let id = item.orcaSessionId, !id.isEmpty {
                    key = item.provider + ":session:" + id
                } else if let pane = item.paneKey, !pane.isEmpty {
                    key = item.provider + ":pane:" + pane
                } else { continue }
                let stamp = item.updatedAt ?? 0
                if let old = live[key], old.stamp >= stamp { continue }
                if let old = previous?[key], stamp > 0, old.stamp > stamp {
                    live[key] = old
                } else {
                    live[key] = Sample(provider: item.provider, phase: phase, stamp: stamp)
                }
            }
            var groups = [String: MimiCounts]()
            for (key, item) in live {
                let name = item.provider
                if item.phase == .waiting { groups[name, default: MimiCounts(title: name)].waiting += 1 }
                if item.phase == .working { groups[name, default: MimiCounts(title: name)].busy += 1 }
                guard !partial, let previous, previous[key]?.phase != item.phase else { continue }
                if let old = previous[key], item.stamp < old.stamp { continue }
                if item.phase == .ended && previous[key] == nil { continue }
                candidates.append(MimiSignal(source: name, phase: item.phase, time: time))
            }
            next.orca = .init(
                online: true, partial: partial,
                groups: groups.values.sorted {
                    $0.waiting != $1.waiting
                        ? $0.waiting > $1.waiting : $0.busy != $1.busy ? $0.busy > $1.busy : $0.title < $1.title
                })
            previous = partial ? nil : live
        } else {
            previous = nil
        }
        if let dsh, let feed = try? decoder.decode(DSHEnvelope.self, from: dsh) {
            let current = Sample(provider: "DSH", phase: feed.phase, stamp: feed.sections.workStatus.counter)
            next.dsh = .init(online: true, phase: current.phase)
            if let old = previousDSH, current.stamp > old.stamp, current.phase != old.phase, current.phase != .idle {
                candidates.append(MimiSignal(source: "DSH", phase: current.phase, time: time))
            }
            previousDSH = current
        } else {
            previousDSH = nil
        }
        // Never infer completion from silence, a missing session, or a
        // truncated result. Bursts of events become one quiet notice.
        candidates.sort {
            $0.phase.priority != $1.phase.priority ? $0.phase.priority > $1.phase.priority : $0.source < $1.source
        }
        if let lead = candidates.first {
            let urgent = lead.phase.priority >= 3
            if urgent || time.timeIntervalSince(lastNormal ?? .distantPast) >= 9.5 {
                next.notice = lead
                if !urgent { lastNormal = time }
            }
        }
        return next
    }
}

/// Runs only on the companion background queue. Never opens an application,
/// contacts a remote Orca host, spawns a shell or reads an agent transcript.
struct MimiReads {
    func orca() -> Data? {
        read(
            "/Applications/Orca.app/Contents/Resources/bin/orca", ["agent", "list", "--environment", "local", "--json"])
    }

    // The account command is host-only and deliberately rejects an environment flag.
    // Orca may update stale provider readings during this call.
    func accounts() -> Data? {
        read("/Applications/Orca.app/Contents/Resources/bin/orca", ["account", "list", "--json"], timeout: 20)
    }

    func dsh(port: Int) -> Data? {
        guard (1...65535).contains(port) else { return nil }
        // Ignore user curlrc and proxies. No redirect following or request body.
        return read(
            "/usr/bin/curl",
            [
                "-q", "--noproxy", "*", "--proto", "=http", "--fail", "--silent",
                "--max-time", "1.6", "--max-filesize", "2097152", "http://127.0.0.1:\(port)/dsh-pet-7340/state",
            ])
    }

    #if TESTING
        func testTimeout() -> Data? {
            read(CommandLine.arguments[0], ["slow-test-reader"], timeout: 0.25)
        }
    #endif
    private func read(_ executable: String, _ arguments: [String], timeout: Double = 4) -> Data? {
        guard FileManager.default.isExecutableFile(atPath: executable) else { return nil }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        task.environment = [
            "HOME": NSHomeDirectory(), "USER": NSUserName(), "LANG": "en_US.UTF-8",
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": NSTemporaryDirectory(),
        ]
        task.standardInput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        task.standardOutput = pipe
        let finished = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in finished.signal() }
        let stop = DispatchTime.now() + timeout
        do { try task.run() } catch { return nil }
        defer {
            try? pipe.fileHandleForReading.close()
            if task.isRunning { task.terminate() }
        }
        // A child can ignore TERM, close stdout early or leave a descendant
        // holding the pipe. Bound both reading and waiting for termination.
        let fd = pipe.fileHandleForReading.fileDescriptor
        var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        var bytes = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let now = DispatchTime.now()
            guard now < stop else { return nil }
            let ms = Int32((stop.uptimeNanoseconds - now.uptimeNanoseconds) / 1_000_000) + 1
            let ready = Darwin.poll(&event, 1, ms)
            if ready < 0 && errno == EINTR { continue }
            guard ready > 0, event.revents & Int16(POLLIN | POLLHUP) != 0 else { return nil }
            let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if count == 0 { break }
            if count < 0 && errno == EINTR { continue }
            guard count > 0, bytes.count + count <= 2_097_152 else { return nil }
            bytes.append(buffer, count: count)
        }
        guard finished.wait(timeout: stop) == .success else { return nil }
        return task.terminationStatus == 0 && !bytes.isEmpty ? bytes : nil
    }
}
