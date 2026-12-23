import Foundation

@main struct MimiAgentsTests {
    static func orca(_ rows: String, _ clipped: Bool = false) -> Data {
        Data(
            """
            {"ok":true,"result":{"truncated":\(clipped),"agents":[\(rows)]}}
            """.utf8)
    }
    static func agent(_ id: String, _ status: String, _ tool: String = "codex", _ t: Int = 1) -> String {
        """
        {"orcaSessionId":"\(id)","state":"\(status)","agent":"\(tool)","updatedAt":\(t),"lastAssistantMessage":"PRIVATE_SENTINEL","workspace":"PRIVATE_SENTINEL","title":"PRIVATE_SENTINEL"}
        """
    }
    static func dsh(_ state: String, _ counter: Int) -> Data {
        Data(
            """
            {"sections":{"workStatus":{"counter":\(counter),"data":{"state":"\(state)","task":"PRIVATE_SENTINEL"}},"balance":{"data":"PRIVATE_SENTINEL"}}}
            """.utf8)
    }
    static func main() {
        if CommandLine.arguments.last == "slow-test-reader" {
            signal(SIGTERM, SIG_IGN)
            Thread.sleep(forTimeInterval: 1.4)
            return
        }
        let read = MimiReads()
        if CommandLine.arguments.contains("live") {
            let data = read.orca()
            var bridge = MimiLedger()
            let state = bridge.consume(orca: data, dsh: nil, at: Date())
            print(
                "Live Orca API", state.orca.online, "working", state.orca.busy, "waiting", state.orca.waiting,
                "provider groups", state.orca.groups.count, "no historic alert", state.notice == nil)
            precondition(state.orca.online && state.notice == nil)
            return
        }
        if let port = Int(CommandLine.arguments.last ?? "") {
            var bridge = MimiLedger()
            let flags: [MimiPhase] = [.thinking, .working, .organizing, .waiting, .success, .failure, .idle]
            for phase in flags {
                let status = bridge.consume(orca: nil, dsh: read.dsh(port: port), at: Date())
                print("DSH-pet runtime state", status.dsh.phase.rawValue)
                precondition(status.dsh.online && status.dsh.phase == phase)
            }
            return
        }
        var bridge = MimiLedger()
        let time = Date(timeIntervalSinceReferenceDate: 90_000)
        let j = agent("one", "working")
        let k = agent("two", "blocked", "claude")
        var now = bridge.consume(
            orca: orca([j, j, k, agent("old", "done")].joined(separator: ",")), dsh: dsh("success", 1), at: time)
        precondition(now.orca.busy == 1 && now.orca.waiting == 1 && now.orca.groups.count == 2)
        precondition(now.notice == nil && now.dsh.online)
        precondition(!String(describing: bridge).contains("PRIVATE_SENTINEL"))
        now = bridge.consume(
            orca: orca(agent("two", "done", "claude", 2) + "," + j), dsh: dsh("thinking", 2),
            at: time.addingTimeInterval(10))
        precondition(now.notice?.phase == .ended && now.notice?.text.contains("Claude") == true)
        precondition(now.orca.busy == 1 && now.orca.waiting == 0 && now.dsh.phase == .thinking)
        now = bridge.consume(
            orca: orca(agent("one", "waiting", "codex", 2)), dsh: dsh("result", 3), at: time.addingTimeInterval(20))
        precondition(now.notice?.phase == .waiting && now.dsh.phase == .organizing)
        now = bridge.consume(orca: orca(""), dsh: dsh("error", 4), at: time.addingTimeInterval(30))
        precondition(now.notice?.phase == .failure && now.orca.busy == 0 && now.orca.waiting == 0)
        now = bridge.consume(orca: orca(""), dsh: dsh("error", 4), at: time.addingTimeInterval(40))
        precondition(now.notice == nil && now.dsh.phase == .failure)
        now = bridge.consume(orca: orca(j, true), dsh: nil, at: time.addingTimeInterval(50))
        precondition(now.orca.partial && now.notice == nil && !now.dsh.online)
        now = bridge.consume(orca: nil, dsh: nil, at: time.addingTimeInterval(60))
        precondition(!now.orca.online && now.notice == nil)
        now = bridge.consume(orca: orca(agent("one", "done")), dsh: dsh("success", 9), at: time.addingTimeInterval(70))
        precondition(now.orca.online && now.notice == nil)
        now = bridge.consume(orca: orca(j), dsh: dsh("working", 11), at: time.addingTimeInterval(80))
        precondition(now.notice?.phase == .working)
        now = bridge.consume(orca: orca(""), dsh: dsh("working", 11), at: time.addingTimeInterval(90))
        precondition(now.notice == nil && now.orca.busy == 0)
        now = bridge.consume(
            orca: orca(agent("notknown", "mysterious", "PRIVATE_SENTINEL")), dsh: dsh("success", 12),
            at: time.addingTimeInterval(100))
        precondition(now.notice?.phase == .success && !String(describing: bridge).contains("PRIVATE_SENTINEL"))
        now = bridge.consume(orca: Data("invalid".utf8), dsh: Data("{}".utf8), at: time.addingTimeInterval(110))
        precondition(!now.orca.online && !now.dsh.online && now.notice == nil)
        precondition(read.dsh(port: -1) == nil && read.dsh(port: 70000) == nil)
        var sequence = MimiLedger()
        _ = sequence.consume(orca: orca(agent("one", "working", "codex", 14)), dsh: nil, at: time)
        let late = sequence.consume(
            orca: orca(agent("one", "done", "codex", 13)), dsh: nil, at: time.addingTimeInterval(6))
        precondition(late.busy == 1 && late.notice == nil, "Out-of-order snapshots must not clear an active task")
        let current = sequence.consume(
            orca: orca(agent("one", "working", "codex", 15)), dsh: nil, at: time.addingTimeInterval(12))
        precondition(current.busy == 1 && current.notice == nil)
        let ended = sequence.consume(
            orca: orca(agent("one", "done", "codex", 16)), dsh: nil, at: time.addingTimeInterval(18))
        precondition(ended.notice?.phase == .ended && ended.busy == 0)
        print("Out-of-order task snapshots ignored")
        let start = ProcessInfo.processInfo.systemUptime
        let output = read.testTimeout()
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print("Slow subprocess duration",elapsed)
        precondition(output == nil && elapsed < 0.95, "A slow command stalled future updates")
        print("Bounded local reader passed")
        var pane = MimiLedger()
        func row(_ provider: String, _ state: String, _ t: Int) -> String {
            """
            {"paneKey":"the-same-pane","state":"\(state)","agent":"\(provider)","updatedAt":\(t)}
            """
        }
        _ = pane.consume(orca: orca(row("codex", "working", 6)), dsh: nil, at: time)
        let changed = pane.consume(orca: orca(row("claude", "done", 7)), dsh: nil, at: time.addingTimeInterval(10))
        let partial = pane.consume(orca: orca(j, true), dsh: nil, at: time.addingTimeInterval(20))
        if changed.notice != nil { print("Wrong end notice after pane changed provider") }
        if partial.summary == "1 项进行中" { print("Partial counts presented as an exact total") }
        precondition(changed.notice == nil, "A reused pane is not evidence that another provider finished")
        precondition(partial.summary?.contains("至少") == true && partial.orca.partial)
        print("Reused panes and clipped totals passed")
        print(
            "AI sources: baseline, waiting, deduplication, explicit end, DSH result, offline, malformed, truncation and privacy passed"
        )
    }
}
