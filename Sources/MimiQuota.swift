import Foundation

/// These are the only names that can enter the menu, the desktop or a preference.
/// Orca account labels, error messages, model names and logins can be arbitrary text.
enum MimiSource: String, CaseIterable, CodingKey, Codable {
    case codex, claude, antigravity, deepseek, zcode, gemini, cursor, copilot
    case opencodeGo, kimi, minimax, grok, muse, mistralVibe

    var wireName: String {
        switch self {
        case .opencodeGo: return "opencode-go"
        case .mistralVibe: return "mistral-vibe"
        default: return rawValue
        }
    }
    var name: String {
        switch self {
        case .opencodeGo: return "OpenCode Go"
        case .mistralVibe: return "Mistral Vibe"
        case .deepseek: return "DeepSeek"
        case .zcode: return "ZCode"
        case .minimax: return "MiniMax"
        default: return rawValue.capitalized
        }
    }
    var shortName: String {
        switch self {
        case .antigravity: return "AGY"
        case .opencodeGo: return "OpenCode"
        default: return name
        }
    }
}

struct MimiMeter: Equatable {
    enum Kind: Equatable {
        case window(String)
        case cash(String)
        case credits, unlimited, resets
    }
    let kind: Kind
    let value: Double
    var until: Date?

    var label: String {
        switch kind {
        case .window(let title): return title
        case .cash(let code): return code + " 余额"
        case .credits, .unlimited: return "可用积分"
        case .resets: return "可用重置"
        }
    }
    var remaining: Double? {
        if case .window = kind { return value }
        return nil
    }
    var isBalance: Bool {
        switch kind {
        case .cash, .credits, .unlimited: return true
        default: return false
        }
    }
    private func amount(minimum: Int) -> String {
        // Keep small positive prepaid balances distinct from a reported zero.
        if value != 0 && abs(value) < 0.0001 { return value < 0 ? ">-0.0001" : "<0.0001" }
        var digits = String(format: "%.4f", value)
        while digits.last == "0", let dot = digits.firstIndex(of: "."),
            digits.distance(from: dot, to: digits.endIndex) > minimum + 1
        { digits.removeLast() }
        if digits.last == "." { digits.removeLast() }
        return digits
    }
    var text: String {
        switch kind {
        case .window:
            if value > 0 && value < 0.1 { return "<0.1%" }
            if value < 100 && value > 99.9 { return ">99.9%" }
            return value == value.rounded() ? "\(Int(value))%" : String(format: "%.1f%%", value)
        case .cash(let code):
            let symbol = ["CNY": "¥", "USD": "$", "EUR": "€", "GBP": "£"][code] ?? (code + " ")
            return symbol + amount(minimum: 2)
        case .credits: return amount(minimum: 0) + " 积分"
        case .unlimited: return "不限量"
        case .resets: return "\(Int(value)) 次"
        }
    }
    func expired(at now: Date) -> Bool { until.map { $0 <= now } ?? false }

    func detail(at now: Date) -> String {
        guard let until else { return "" }
        if expired(at: now) { return "待更新" }
        let c = Calendar.current
        let day =
            c.isDate(until, inSameDayAs: now)
            ? "今天"
            : c.isDate(until, inSameDayAs: c.date(byAdding: .day, value: 1, to: now) ?? now)
                ? "明天" : "\(c.component(.month, from: until))/\(c.component(.day, from: until))"
        let clock = String(format: "%02d:%02d", c.component(.hour, from: until), c.component(.minute, from: until))
        return day + " " + clock + (kind == .resets ? " 到期" : " 重置")
    }
}

/// Lightweight presentation data. Inactive accounts get an ordinal valid for
/// the current response only, never a stable identifier.
struct MimiQuota: Equatable, Identifiable {
    let source: MimiSource
    var alternate = 0
    let updated: Date
    let meters: [MimiMeter]
    var restricted = false
    var current: Bool { alternate == 0 }
    var id: String { source.rawValue + String(alternate) }
    var title: String { current ? source.name : "\(source.name) · 备用 \(alternate)" }

    func fresh(at date: Date) -> Bool { (-60...900).contains(date.timeIntervalSince(updated)) }
    func available(at date: Date) -> [MimiMeter] {
        fresh(at: date) ? meters.filter { !$0.expired(at: date) } : []
    }
    func representative(at date: Date) -> MimiMeter? {
        let valid = available(at: date)
        let tightest = valid.filter { $0.remaining != nil }.min { $0.value < $1.value }
        return tightest ?? valid.first(where: \.isBalance) ?? valid.first
    }
    static func decode(_ data: Data) throws -> [MimiQuota] {
        let result = try JSONDecoder().decode(OrcaQuotaReply.self, from: data)
        guard result.ok else { throw CocoaError(.fileReadCorruptFile) }
        return result.result.rows
    }
}

// The identifiers below only exist while validating a single JSON response.
// Deliberately skip the unrelated agent, login, key, plan and dialogue fields.
private struct OrcaQuotaReply: Decodable {
    let ok: Bool
    let result: Payload

    struct Slot: Decodable {
        let accountId: String?
        let runtime: String?
    }
    struct Identity: Decodable { let id: String? }
    struct Accounts: Decodable {
        struct Targets: Decodable { let host: String? }
        let accounts: [Identity]?
        let activeAccountId: String?
        let activeAccountIdsByRuntime: Targets?
        var selected: String? {
            if let targets = activeAccountIdsByRuntime { return targets.host }
            return activeAccountId
        }
    }
    struct Other: Decodable {
        let accountId: String
        let active: Bool?
        let selected: Bool?
        let isFetching: Bool?
        let rateLimits: Reading?
    }
    struct Payload: Decodable {
        enum Key: String, CodingKey {
            case rateLimits, codexTarget, claudeTarget, antigravityTarget
            case inactiveCodexAccounts, inactiveClaudeAccounts, antigravityAccounts
        }
        var rows = [MimiQuota]()

        init(from decoder: Decoder) throws {
            let root = try decoder.container(keyedBy: Key.self)
            let logins = try decoder.container(keyedBy: MimiSource.self)
            let limits = try root.nestedContainer(keyedBy: MimiSource.self, forKey: .rateLimits)
            let extra = try root.nestedContainer(keyedBy: Key.self, forKey: .rateLimits)
            var alternate = [MimiQuota]()
            for source in MimiSource.allCases {
                let target: Key?
                let other: Key?
                switch source {
                case .codex:
                    target = .codexTarget
                    other = .inactiveCodexAccounts
                case .claude:
                    target = .claudeTarget
                    other = .inactiveClaudeAccounts
                case .antigravity:
                    target = .antigravityTarget
                    other = .antigravityAccounts
                default:
                    target = nil
                    other = nil
                }
                let accounts = target == nil ? nil : try? logins.decode(Accounts.self, forKey: source)
                var expected = accounts?.selected
                if let target {
                    if logins.contains(source) && accounts == nil { continue }
                    if extra.contains(target) {
                        guard let slot = try? extra.decode(Slot.self, forKey: target), slot.runtime == "host" else { continue }
                        // During account switches the selected account, host slot and
                        // reading can refer to different snapshots. Wait for agreement.
                        if let id = slot.accountId {
                            guard !id.isEmpty, expected == nil || expected == id else { continue }
                            expected = id
                        }
                    }
                }
                if let reading = try? limits.decode(Reading.self, forKey: source),
                    let row = reading.row(for: source, expected: expected)
                {
                    rows.append(row)
                }
                guard let other, let known = accounts?.accounts,
                    let list = try? extra.decode([Other].self, forKey: other)
                else { continue }
                var seen = Set<String>()
                var number = 0
                for item in list where item.active != true && item.selected != true && item.isFetching != true {
                    let id = item.accountId
                    guard !id.isEmpty, id != expected, known.contains(where: { $0.id == id }),
                        !seen.contains(id), var row = item.rateLimits?.row(for: source, expected: id)
                    else { continue }
                    seen.insert(id)
                    number += 1
                    row.alternate = number
                    alternate.append(row)
                }
            }
            rows.append(contentsOf: alternate)
        }
    }

    struct Window: Decodable {
        let usedPercent: Double
        let windowMinutes: Int?
        let resetsAt: Double?
        let id: String?
        var label: String {
            guard let minutes = windowMinutes, (1...525600).contains(minutes) else { return "周期" }
            switch minutes {
            case 10080: return "周"
            case 43200: return "月"
            case _ where minutes.isMultiple(of: 1440): return "\(minutes / 1440) 天"
            case _ where minutes.isMultiple(of: 60): return "\(minutes / 60) 小时"
            default: return "\(minutes) 分钟"
            }
        }
        func meter(named label: String) -> MimiMeter? {
            guard usedPercent.isFinite, usedPercent >= 0 else { return nil }
            let resets = date(resetsAt)
            if let resetsAt, resetsAt != 0, resets == nil { return nil }
            let amount = max(0, 100 - usedPercent)
            return MimiMeter(kind: .window(label), value: (amount * 1e8).rounded() / 1e8, until: resets)
        }
    }
    struct Reading: Decodable {
        struct Origin: Decodable {
            let readingAccount: Slot?
            let account: Identity?
            let unverifiableOwner: Bool?
        }
        struct Extra: Decodable {
            let unit: String
            let enabled: Bool
            let balance: Double?
            let unlimited: Bool?
            let currencyCode: String?
            let resetsAt: Double?
        }
        struct Funds: Decodable {
            struct Entry: Decodable {
                let currencyCode: String
                let total: Double
            }
            let available: Bool
            let entries: [Entry]
        }
        struct Grants: Decodable {
            let availableCount: Int
            let nextExpiresAt: Double?
        }
        let provider: String
        let status: String
        let updatedAt: Double
        let usageMetadata: Origin?
        let session, weekly, monthly, fableWeekly: Window?
        let buckets: [Window]?
        let prepaidBalance: Funds?
        let extraUsage: Extra?
        let rateLimitResetCredits: Grants?

        func row(for source: MimiSource, expected: String?) -> MimiQuota? {
            guard provider == source.wireName, status == "ok", let updated = date(updatedAt),
                usageMetadata?.unverifiableOwner != true
            else { return nil }
            if let who = usageMetadata?.readingAccount, who.runtime != "host" || who.accountId != expected {
                return nil
            }
            if let id = usageMetadata?.account?.id, let expected, id != expected { return nil }
            var meters = [MimiMeter]()
            func add(_ meter: MimiMeter?) {
                if let meter, !meters.contains(meter) { meters.append(meter) }
            }
            // Model-specific pools are more informative than their aggregate.
            // Never use arbitrary provider-supplied strings on the desktop.
            let models = ["gemini-5h": "Gemini", "gemini-weekly": "Gemini", "3p-5h": "第三方", "3p-weekly": "第三方"]
            let pools = buckets ?? []
            let grouped = source == .antigravity && pools.contains { models[$0.id ?? ""] != nil }
            if !grouped {
                if let session { add(session.meter(named: session.label)) }
                add(weekly?.meter(named: "周"))
                add(monthly?.meter(named: "月"))
            }
            add(fableWeekly?.meter(named: "Fable · 周"))
            for (index, pool) in pools.prefix(32).enumerated() {
                let model = models[pool.id ?? ""] ?? "分组 \(index+1)"
                add(pool.meter(named: model + " · " + pool.label))
            }
            func money(_ value: Double?, _ currency: String?, until: Date? = nil) {
                guard let currency, currency.count == 3, currency.utf8.allSatisfy({ (65...90).contains($0) }),
                    let value, value.isFinite, abs(value) < 1e15
                else { return }
                add(MimiMeter(kind: .cash(currency), value: value, until: until))
            }
            for entry in (prepaidBalance?.entries ?? []).prefix(12) { money(entry.total, entry.currencyCode) }
            if let extra = extraUsage, extra.enabled {
                let end = date(extra.resetsAt)
                if extra.unit == "currency" { money(extra.balance, extra.currencyCode, until: end) }
                if extra.unit == "credits" {
                    if extra.unlimited == true {
                        add(MimiMeter(kind: .unlimited, value: 0, until: end))
                    } else if let amount = extra.balance, amount.isFinite, abs(amount) < 1e15 {
                        add(MimiMeter(kind: .credits, value: amount, until: end))
                    }
                }
            }
            if let grants = rateLimitResetCredits, (0...999999).contains(grants.availableCount) {
                add(MimiMeter(kind: .resets, value: Double(grants.availableCount), until: date(grants.nextExpiresAt)))
            }
            guard !meters.isEmpty else { return nil }
            return MimiQuota(
                source: source, updated: updated, meters: meters, restricted: prepaidBalance?.available == false)
        }
    }
    static func date(_ ms: Double?) -> Date? {
        guard let ms, (978_307_200_000...4_102_444_800_000).contains(ms) else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }
}

enum MimiQuotaMode: String, Codable, CaseIterable {
    case desktop, menu, off
    var title: String {
        switch self {
        case .desktop: return "咪咪和菜单"
        case .menu: return "仅菜单"
        case .off: return "关闭"
        }
    }
}

/// These readings have no Codable conformance and are never part of PersistedState.
struct MimiWallet: Equatable {
    enum Status { case idle, offline, ready, failed }
    var status: Status = .idle
    var rows = [MimiQuota]()
    var checked: Date?
    var reading = false

    func featured(_ pin: MimiSource?, at now: Date) -> (MimiQuota, MimiMeter)? {
        let choices = rows.filter(\.current)
        if let pin {
            guard let row = choices.first(where: { $0.source == pin }) else { return nil }
            let money = row.available(at: now).first(where: \.isBalance)
            guard let item = money ?? row.representative(at: now) else { return nil }
            return (row, item)
        }
        return choices.compactMap { row in row.representative(at: now).map { (row, $0) } }
            .min { ($0.1.remaining ?? 101) < ($1.1.remaining ?? 101) }
    }
}
