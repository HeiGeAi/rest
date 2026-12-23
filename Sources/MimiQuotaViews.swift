import SwiftUI

private let mint = Color(ink: 0x8FE9CE)
private let gold = Color(ink: 0xFFD489)

private struct QuotaRing: View {
    let meter: MimiMeter?
    var width = 2.5
    var body: some View {
        ZStack {
            if let value = meter?.remaining {
                Circle().stroke(.white.opacity(0.20), lineWidth: width)
                Circle().trim(from: 0, to: value / 100)
                    .stroke(value <= 15 ? gold : mint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                Image(systemName: meter == nil ? "clock" : "creditcard.fill")
                    .resizable().scaledToFit().foregroundStyle(meter == nil ? Color.white.opacity(0.6) : gold)
            }
        }
    }
}

struct MimiQuotaPill: View {
    let text: String
    let meter: MimiMeter?
    var body: some View {
        HStack(spacing: 5) {
            QuotaRing(meter: meter, width: 1.8).frame(width: 9, height: 9)
            Text(text).monospacedDigit().font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.78)
        }
        .padding(.horizontal, 8).frame(minWidth: 110, maxWidth: 132, minHeight: 17, maxHeight: 17)
        .background(Capsule().fill(Color(ink: 0x103F3C, 0.98)))
        .overlay(Capsule().strokeBorder(mint.opacity(0.5), lineWidth: 0.7))
        .clipShape(Capsule())
        .allowsHitTesting(false)
    }
}

struct MimiQuotaCard: View {
    let wallet: MimiWallet
    let pin: MimiSource?
    let now: Date

    static func size(for n: Int) -> CGSize { CGSize(width: 284, height: 61 + 48 * min(n, 5)) }

    private var readings: [MimiQuota] {
        var all = wallet.rows
        if let pin, let i = all.firstIndex(where: { $0.current && $0.source == pin }) {
            all.insert(all.remove(at: i), at: 0)
        }
        return Array(all.prefix(5))
    }

    private func caption(_ row: MimiQuota, _ meter: MimiMeter?) -> String {
        guard let meter else { return "等 Orca 更新读数" }
        if row.restricted { return "账户余额受限" }
        let available = row.available(at: now)
        var bits = [String]()
        if let amount = available.first(where: { $0.isBalance && $0 != meter }) { bits.append(amount.text) }
        if let grant = available.first(where: { $0.kind == .resets && $0 != meter && $0.value > 0 }) {
            bits.append("可重置 " + grant.text)
        }
        if let second = available.first(where: { $0 != meter && $0.remaining != nil }), bits.isEmpty {
            bits.append(second.label + "剩余 " + second.text)
        }
        let reset = meter.detail(at: now)
        if bits.count < 2 && !reset.isEmpty { bits.append(reset) }
        if bits.isEmpty { bits.append(timeOfDayLabel(row.updated) + " 更新") }
        return bits.joined(separator: "   ·   ")
    }

    private func line(_ row: MimiQuota) -> some View {
        let main = row.representative(at: now)
        let low = main?.remaining.map { $0 <= 15 } ?? row.restricted
        return HStack(spacing: 11) {
            QuotaRing(meter: main, width: 3.1).frame(width: 19, height: 19)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(row.title).font(.system(size: 12.5, weight: .semibold))
                    Spacer(minLength: 2)
                    if let main {
                        if main.remaining != nil {
                            Text(main.label + "剩余").font(.system(size: 11)).foregroundStyle(.white.opacity(0.78))
                        } else if main.kind == .resets {
                            Text("可重置").font(.system(size: 11))
                        }
                        Text(main.text).font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(low ? gold : .white).layoutPriority(1)
                    } else {
                        Text("待更新").font(.system(size: 11, weight: .medium)).foregroundStyle(gold)
                    }
                }
                Text(caption(row, main)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(
                    .white.opacity(0.75))
            }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.78)
        }
        .padding(.horizontal, 15).frame(height: 48)
        .overlay(alignment: .top) {
            Rectangle().fill(.white.opacity(0.095)).frame(height: 0.6).padding(.horizontal, 13)
        }
    }

    var body: some View {
        let size = Self.size(for: wallet.rows.count)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "pawprint.fill").foregroundStyle(gold).font(.system(size: 12))
                Text("Orca 账户余额").font(.system(size: 12.5, weight: .semibold))
                Spacer()
                if let checked = wallet.checked {
                    Text(wallet.reading ? "正在刷新" : timeOfDayLabel(checked) + " 读取")
                        .monospacedDigit().font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.75))
                }
            }.padding(.horizontal, 14).frame(height: 34)
            ForEach(readings) { row in line(row) }
            HStack(spacing: 5) {
                Image(systemName: "computermouse")
                Text(wallet.rows.count > 5 ? "右键咪咪查看全部 \(wallet.rows.count) 个账户" : "右键咪咪查看明细和重置时间")
            }.font(.system(size: 10.5, weight: .medium)).foregroundStyle(mint)
                .frame(maxWidth: .infinity, minHeight: 27).background(.black.opacity(0.14))
        }.frame(width: size.width, height: size.height)
            .foregroundStyle(.white)
            .background(
                LinearGradient(
                    colors: [Color(ink: 0x1D524B), Color(ink: 0x102F32)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(
                    .white.opacity(0.25), lineWidth: 0.8)
            )
            .allowsHitTesting(false)
    }
}
