import AppKit
import CoreAudio
import CoreGraphics
import Foundation

struct AgentPulse: Equatable {
    var busy: Bool = false
    var name: String? = nil
    // Ephemeral identifiers. Never persist session paths or messages.
    var sessionID: String? = nil
    var finishedIDs: Set<String> = []
    var key: String? { sessionID ?? name }
    static func finished(_ key: String) -> AgentPulse { AgentPulse(finishedIDs: [key]) }
    static let idle = AgentPulse(busy: false, name: nil)
}

protocol EnvironmentSensing {
    func idleSeconds() -> TimeInterval
    func shieldReason() -> ShieldReason?
    mutating func agentPulse(now: Date, idleSeconds: TimeInterval) -> AgentPulse
}

enum MicSensor {
    private static let virtualTokens = ["virtual", "blackhole", "loopback", "soundflower", "vb-cable", "ishowu"]

    /// Read-only CoreAudio hardware status check. Does not request TCC microphone permission or access audio buffers.
    static func isPhysicalMicActive() -> Bool {
        var listAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var byteSize: UInt32 = 0
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sysObj, &listAddr, 0, nil, &byteSize) == noErr,
            byteSize >= MemoryLayout<AudioDeviceID>.size
        else {
            return false
        }

        let count = Int(byteSize) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(sysObj, &listAddr, 0, nil, &byteSize, &devices) == noErr else {
            return false
        }

        for device in devices {
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamBytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(device, &streamAddr, 0, nil, &streamBytes) == noErr,
                streamBytes >= MemoryLayout<AudioStreamID>.size
            else {
                continue
            }

            var transportAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyTransportType,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var transport: UInt32 = 0
            var transportSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &transportAddr, 0, nil, &transportSize, &transport) == noErr {
                if transport == kAudioDeviceTransportTypeVirtual || transport == kAudioDeviceTransportTypeAggregate {
                    continue
                }
            }

            if let name = deviceName(device)?.lowercased(),
                virtualTokens.contains(where: { name.contains($0) })
            {
                continue
            }

            var runAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var running: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &runAddr, 0, nil, &runSize, &running) == noErr,
                running != 0
            {
                return true
            }
        }
        return false
    }

    private static func deviceName(_ id: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &cfName) == noErr,
            let value = cfName?.takeRetainedValue()
        else {
            return nil
        }
        return value as String
    }
}

enum ScreenShieldSensor {
    private static let protectedBundles: Set<String> = [
        "us.zoom.xos",
        "com.tencent.meeting",
        "com.apple.facetime",
        "com.microsoft.teams",
        "com.microsoft.teams2",
        "com.obsproject.obs-studio",
        "com.apple.screencaptureui",
        "pl.maketheweb.cleanshotx",
        "net.telestream.screenflow10",
        "com.apple.iwork.keynote",
        "com.microsoft.powerpoint",
    ]

    static func evaluate(
        options: NSApplication.PresentationOptions,
        frontmostBundleID: String?,
        micActive: Bool
    ) -> ShieldReason? {
        if micActive { return .microphone }
        if let bundle = frontmostBundleID?.lowercased(), protectedBundles.contains(bundle) {
            return .meetingOrRecording
        }
        if !options.intersection([.fullScreen, .hideMenuBar, .hideDock]).isEmpty {
            return .fullscreen
        }
        return nil
    }
}

/// Lightweight, read-only local AI Agent turn detector (Claude Code, Codex, Antigravity).
/// Inspect only structural fields in a bounded local tail. No messages are retained.
struct LocalAgentWatcher {
    private let home: URL
    private var lastHumanInputAt: Date = .distantPast
    private var wasMidTurn: [String: Bool] = [:]
    private var humanLatchedTurn: Set<String> = []
    private var initializedFiles: Set<String> = []
    private var didBaseline = false
    private var cachedCandidates: [(path: String, kind: Kind)] = []
    private var markers: [String: (Date, Marker)] = [:]
    private var lastDirectoryScanAt: Date = .distantPast

    private enum Kind: String {
        case claude = "Claude"
        case codex = "Codex"
        case agy = "Antigravity"
    }

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    mutating func poll(now: Date, idleSeconds: TimeInterval) -> AgentPulse {
        let estimatedLastInput = now.addingTimeInterval(-max(0, idleSeconds))
        if estimatedLastInput > lastHumanInputAt {
            lastHumanInputAt = estimatedLastInput
        }
        guard now.timeIntervalSince(lastHumanInputAt) <= 900 else {
            return .idle
        }

        if now.timeIntervalSince(lastDirectoryScanAt) >= 10 {
            refreshCandidates(now: now)
            lastDirectoryScanAt = now
        }

        let fm = FileManager.default
        let isBaseline = !didBaseline
        didBaseline = true
        let humanRecentlyTyped = now.timeIntervalSince(lastHumanInputAt) <= 60
        var activeHit: AgentPulse? = nil
        var finished: Set<String> = []

        for item in cachedCandidates {
            guard let attrs = try? fm.attributesOfItem(atPath: item.path),
                let mtime = attrs[.modificationDate] as? Date
            else {
                continue
            }
            let age = now.timeIntervalSince(mtime)
            let created = (attrs[.creationDate] as? Date) ?? .distantPast
            let marker: Marker
            if age > 35 {
                marker = .uncertain
            } else if let cached = markers[item.path], cached.0 == mtime {
                marker = cached.1
            } else {
                marker = Self.marker(path: item.path, kind: item.kind)
                markers[item.path] = (mtime, marker)
            }
            let midTurn = marker == .working || (marker == .recent && age <= (item.kind == .agy ? 20 : 18))
            let prevMid = wasMidTurn[item.path] ?? false
            initializedFiles.insert(item.path)
            wasMidTurn[item.path] = midTurn

            if !midTurn {
                if marker == .complete, humanLatchedTurn.contains(item.path) {
                    finished.insert(item.path)
                }
                if marker == .complete || marker == .stopped || age > 900 {
                    humanLatchedTurn.remove(item.path)
                }
                continue
            }

            let newlyCreated = now.timeIntervalSince(created) <= 75
            let canLatchOnBaseline = newlyCreated && idleSeconds < 30
            if !prevMid && (!isBaseline || canLatchOnBaseline)
                && (humanRecentlyTyped || abs(mtime.timeIntervalSince(lastHumanInputAt)) <= 50)
            {
                humanLatchedTurn.insert(item.path)
            }

            if activeHit == nil && humanLatchedTurn.contains(item.path) {
                activeHit = AgentPulse(busy: true, name: item.kind.rawValue, sessionID: item.path)
            }
        }

        if initializedFiles.count > 96 {
            let valid = Set(cachedCandidates.map(\.path))
            initializedFiles = initializedFiles.intersection(valid)
            wasMidTurn = wasMidTurn.filter { valid.contains($0.key) }
            humanLatchedTurn = humanLatchedTurn.intersection(valid)
        }
        var result = activeHit ?? .idle
        result.finishedIDs = finished
        return result
    }

    private mutating func refreshCandidates(now: Date) {
        let fm = FileManager.default
        var list: [(String, Kind)] = []

        let claudeRoot = home.appendingPathComponent(".claude/projects", isDirectory: true)
        if let projDirs = try? fm.contentsOfDirectory(
            at: claudeRoot, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
        {
            for dir in projDirs {
                guard
                    let files = try? fm.contentsOfDirectory(
                        at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
                else { continue }
                for f in files where f.pathExtension == "jsonl" {
                    if let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                        now.timeIntervalSince(m) <= 3600
                    {
                        list.append((f.path, .claude))
                    }
                }
            }
        }

        let cal = Calendar(identifier: .gregorian)
        for offset in [0, -1] {
            if let d = cal.date(byAdding: .day, value: offset, to: now) {
                let c = cal.dateComponents([.year, .month, .day], from: d)
                let rel = String(format: ".codex/sessions/%04d/%02d/%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
                let folder = home.appendingPathComponent(rel, isDirectory: true)
                if let files = try? fm.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
                {
                    for f in files where f.pathExtension == "jsonl" {
                        if let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                            now.timeIntervalSince(m) <= 3600
                        {
                            list.append((f.path, .codex))
                        }
                    }
                }
            }
        }

        let agyRoot = home.appendingPathComponent("Library/Application Support/orca/agy-sessions", isDirectory: true)
        if let sessions = try? fm.contentsOfDirectory(
            at: agyRoot, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        {
            for s in sessions {
                let brain = s.appendingPathComponent("brain", isDirectory: true)
                guard
                    let convs = try? fm.contentsOfDirectory(
                        at: brain, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                else { continue }
                for conv in convs {
                    let t = conv.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                    if let attrs = try? fm.attributesOfItem(atPath: t.path),
                        let m = attrs[.modificationDate] as? Date,
                        now.timeIntervalSince(m) <= 3600
                    {
                        list.append((t.path, .agy))
                    }
                }
            }
        }

        let valid = Set(list.map { $0.0 })
        markers = markers.filter { valid.contains($0.key) }
        cachedCandidates = list.sorted { $0.0 < $1.0 }
    }

    private enum Marker { case working, recent, complete, uncertain, stopped }

    private static func marker(path: String, kind: Kind) -> Marker {
        if kind == .agy { return .recent }
        guard let tail = readTail(path: path, maxBytes: 12288) else { return .uncertain }
        for line in tail.split(separator: "\n").reversed() {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            else { return .uncertain }
            let type = obj["type"] as? String
            if kind == .codex {
                let event = (obj["payload"] as? [String: Any])?["type"] as? String ?? type
                switch event {
                case "task_started": return .working
                case "task_complete": return .complete
                case "turn_aborted", "error", "task_cancelled": return .stopped
                case "custom_tool_call", "function_call", "function_call_output", "agent_reasoning": return .recent
                default: continue
                }
            } else {
                let reason = (obj["message"] as? [String: Any])?["stop_reason"] as? String ?? obj["stop_reason"] as? String
                if reason == "end_turn", type == "assistant" { return .complete }
                if reason == "tool_use" || type == "api-request" || type == "tool_result" { return .working }
                if type == "cost-state" { return .stopped }
                if type == "assistant" || type == "user" { return .uncertain }
            }
        }
        return .uncertain
    }

    private static func readTail(path: String, maxBytes: Int) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd(), end > 0 else { return nil }
        let offset = end > UInt64(maxBytes) ? end - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.read(upToCount: maxBytes) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}

struct LiveEnvironmentSensor: EnvironmentSensing {
    private var watcher = LocalAgentWatcher()

    init() {}

    func idleSeconds() -> TimeInterval {
        let value = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: CGEventType(rawValue: UInt32.max)!
        )
        return value.isFinite && value >= 0 ? value : 0
    }

    func shieldReason() -> ShieldReason? {
        let mic = MicSensor.isPhysicalMicActive()
        let appID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let opts = NSApp?.currentSystemPresentationOptions ?? []
        return ScreenShieldSensor.evaluate(options: opts, frontmostBundleID: appID, micActive: mic)
    }

    mutating func agentPulse(now: Date, idleSeconds: TimeInterval) -> AgentPulse {
        watcher.poll(now: now, idleSeconds: idleSeconds)
    }
}
