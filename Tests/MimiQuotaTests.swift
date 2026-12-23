import Foundation

@main struct MimiQuotaTests {
    static func main() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let valid = #""updatedAt":1800000000000,"status":"ok""#
        let week = #""weekly":{"windowMinutes":10080,"usedPercent":28.4,"resetsAt":1800086400000}"#
        let cash =
            #""prepaidBalance":{"available":true,"entries":[{"currencyCode":"CNY","total":18.07,"granted":10,"toppedUp":8.07},{"currencyCode":"USD","total":0.004},{"currencyCode":"DO_NOT_SHOW","total":999}]}"#
        let credits = #""extraUsage":{"balance":50.5,"enabled":true,"unit":"credits","unlimited":false}"#
        let promo = #""rateLimitResetCredits":{"availableCount":3,"totalEarnedCount":22,"nextExpiresAt":1800003600000}"#
        let account =
            #""codex":{"activeAccountId":"PRIVATE_ID","accounts":[{"id":"PRIVATE_ID","email":"PRIVATE_EMAIL"},{"id":"OTHER_PRIVATE_ID"}]}"#
        let slot = #""usageMetadata":{"readingAccount":{"runtime":"host","accountId":"PRIVATE_ID"}}"#
        let primary = #""codex":{"provider":"codex",\#(valid),\#(slot),\#(week),\#(credits),\#(promo)}"#
        let spare =
            #""inactiveCodexAccounts":[{"accountId":"PRIVATE_ID","rateLimits":{"provider":"codex",\#(valid),\#(week)}},{"accountId":"OTHER_PRIVATE_ID","isFetching":false,"rateLimits":{"provider":"codex",\#(valid),\#(week)}}]"#
        let prepaid = #""deepseek":{"provider":"deepseek",\#(valid),\#(cash)}"#
        let agy =
            #""antigravity":{"provider":"antigravity",\#(valid),"buckets":[{"id":"gemini-5h","name":"PRIVATE_UNTRUSTED","windowMinutes":300,"usedPercent":11.3},{"id":"3p-weekly","windowMinutes":10080,"usedPercent":78}]}"#
        func read(_ body: String, accounts: String = "") throws -> [MimiQuota] {
            let json = #"{"ok":true,"result":{\#(accounts.isEmpty ? "" : accounts + ",")"rateLimits":{\#(body)}}}"#
            return try MimiQuota.decode(Data(json.utf8))
        }
        let rows = try read([primary, spare, prepaid, agy].joined(separator: ","), accounts: account)
        let current = rows.filter(\.current)
        precondition(current.count == 3 && rows.count == 4)
        precondition(!String(describing: rows).contains("PRIVATE"))
        let codex = current.first { $0.source == .codex }!
        let payment = current.first { $0.source == .deepseek }!
        let ag = current.first { $0.source == .antigravity }!
        precondition(codex.meters.count == 3 && codex.meters.first { $0.kind == .credits }?.text == "50.5 积分")
        precondition(codex.meters.first { $0.kind == .resets }?.text == "3 次")
        precondition(codex.representative(at: now)?.text == "71.6%")
        precondition(payment.meters.map(\.text) == ["¥18.07", "$0.004"])
        precondition(ag.meters.map(\.label) == ["Gemini · 5 小时", "第三方 · 周"])
        precondition(ag.representative(at: now)?.text == "22%")
        precondition(codex.representative(at: now.addingTimeInterval(901)) == nil)
        precondition(codex.meters.first { $0.kind == .resets }?.expired(at: now.addingTimeInterval(3601)) == true)
        precondition(codex.meters.first { $0.kind == .window("周") }?.until == now.addingTimeInterval(86400))
        print("Active, inactive, time windows, reset grants, credit units, model pools and currencies passed")
        for incorrect in [
            primary.replacingOccurrences(of: "PRIVATE_ID", with: "STALE"),
            primary.replacingOccurrences(of: "host", with: "wsl"),
            primary.replacingOccurrences(of: "ok", with: "error"),
            primary.replacingOccurrences(of: "ok", with: "fetching"),
            primary.replacingOccurrences(of: #""provider":"codex""#, with: #""provider":"grok""#),
            primary + #","codexTarget":{"runtime":"wsl"}"#,
            #""codex":{"status":"ok","provider":"codex",\#(week)}"#,
            #""claude":{"provider":"claude",\#(valid),"extraUsage":{"enabled":true,"unit":"currency","currencyCode":"USD","balance":null}}"#,
            #""cursor":{"provider":"cursor",\#(valid),"extraUsage":{"enabled":false,"unit":"credits","balance":1}}"#,
            #""deepseek":{"provider":"deepseek","status":"unavailable",\#(cash)}"#,
        ] {
            let refused = try read(incorrect, accounts: account)
            precondition(refused.isEmpty, "Stale, wrong-account, wrong-runtime or missing reading accepted")
        }
        let mixed = try read(prepaid + #","claude":false,"codex":"malformed","badKey":"SECRET""#)
        precondition(mixed == [payment])
        let oldWindow = try read(
            #""zcode":{"provider":"zcode",\#(valid),"session":{"windowMinutes":300,"usedPercent":32,"resetsAt":1799999999000}}"#
        )
        precondition(oldWindow.first?.representative(at: now) == nil)
        let zero = try read(
            prepaid.replacingOccurrences(of: "18.07", with: "0").replacingOccurrences(of: "true", with: "false"))
        precondition(zero.first?.meters.first?.text == "¥0.00" && zero.first?.restricted == true)
        let unlimited = try read(
            #""claude":{"provider":"claude",\#(valid),"extraUsage":{"enabled":true,"unit":"credits","unlimited":true,"balance":0}}"#
        )
        precondition(unlimited.first?.meters.first?.text == "不限量")
        for invalid in ["{}", "invalid", #"{"ok":false,"result":{"rateLimits":{}}}"#] {
            precondition((try? MimiQuota.decode(Data(invalid.utf8))) == nil)
        }
        print("Missing vs zero, capped vs unlimited, malformed siblings, stale, account and runtime isolation passed")
    }
}
