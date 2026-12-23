import SwiftUI

struct MimiBalancePage: View {
    @ObservedObject var store: DeskStore
    @State var selected: String? = nil
    @Environment(\.colorScheme) private var scheme

    private var rows: [MimiQuota] { store.mayReadQuota ? store.wallet.rows : [] }
    private var current: MimiQuota? { rows.first { $0.id == selected } }
    private var choices: [MimiSource] {
        MimiSource.allCases.filter { item in
            item == store.config.quotaPin || rows.contains { $0.current && $0.source == item }
        }
    }
    private var featured: (MimiQuota, MimiMeter)? {
        guard store.mayReadQuota else { return nil }
        if let current { return current.representative(at: store.now).map { (current, $0) } }
        return store.wallet.featured(store.config.quotaPin, at: store.now)
    }
    private var context: String {
        guard let (row, meter) = featured else {
            if let current { return current.title }
            if !rows.isEmpty, let pin = store.config.quotaPin { return pin.name }
            return "Orca 账户余额"
        }
        let section = meter.label + (meter.remaining == nil ? "" : "剩余")
        return row.title + "  ·  " + section
    }
    private var caption: String {
        guard let (row, meter) = featured else {
            if !rows.isEmpty { return "暂时没有有效读数" }
            return "Orca 可能联网更新，余额不写入本地记录"
        }
        if row.restricted { return "本机 Orca 提示余额受限" }
        let extra = row.available(at: store.now).first { $0.isBalance && $0 != meter }
        let suffix = meter.detail(at: store.now)
        var words = [String]()
        if let extra { words.append(extra.text) }
        if !suffix.isEmpty { words.append(suffix) }
        if words.isEmpty { words.append(timeOfDayLabel(row.updated) + " 更新") }
        return words.joined(separator: "  ·  ")
    }
    private var placeholder: String {
        if !store.config.mimiMode || store.config.quotaMode == .off { return "已关闭" }
        if !store.config.watchOrca { return "未连接" }
        if !store.mayReadQuota { return "已暂停" }
        if store.wallet.reading { return "读取中" }
        if store.wallet.status == .offline { return "Orca 离线" }
        if store.wallet.status == .failed { return "暂不可用" }
        return "待更新"
    }

    private var guide: String {
        if !store.config.mimiMode { return "开启咪咪陪伴后，在这里查看余额" }
        if !store.config.watchOrca { return "在“AI 联动”中开启本机 Orca 连接" }
        if store.config.quotaMode == .off { return "在下方选择余额显示位置即可开启" }
        if !store.mayReadQuota { return "安静时段结束后自动恢复" }
        if store.wallet.status == .offline { return "打开 Orca 后会自动连接" }
        if store.wallet.status == .failed { return "请检查 Orca 的用量面板，稍后再刷新" }
        if store.wallet.reading { return "正在查看本机账户" }
        return "请检查 Orca 是否有可用的额度数据"
    }

    private var hero: some View {
        let value = featured?.1
        let live = value != nil
        return ZStack(alignment: .leading) {
            LinearGradient(
                colors: [Color(ink: 0x123D38), Color(ink: 0x22685C)], startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Canvas { ctx, size in
                let b = MSketch(g: ctx)
                let x = size.width - 61
                b.dot(x, 74, 70, 70, .white.opacity(0.045))
                b.dot(x, 74, 55, 55, .white.opacity(0.05))
                for (delta, y, r) in [(-60.0, 23.0, 2.6), (34, 14, 2.1), (-48, 52, 1.8), (51, 41, 1.6)] {
                    let star = b.joint(x + delta, y, 10)
                    star.dot(0, 0, r, 0.7, .white.opacity(0.85))
                    star.dot(0, 0, 0.7, r, .white.opacity(0.85))
                }
                b.dot(x, 86, 44, 4, Color(ink: 0x103B38, 0.65))
                MimiDrawing(
                    pose: live ? .bat : .pillow, time: 1.52, elapsed: 1.3,
                    gaze: CGPoint(x: -0.42, y: -0.06), reduced: true
                ).draw(b.joint(x, 86, 0, 0.49))
            }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: "wallet.bifold.fill").foregroundStyle(Color(ink: 0xA3EDCE))
                    Text(context)
                }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                HStack(spacing: 13) {
                    Text(value?.text ?? placeholder).font(
                        .system(size: live ? 29 : 23, weight: .bold, design: .rounded)
                    ).minimumScaleFactor(0.52)
                    if let left = value?.remaining {
                        GeometryReader { proxy in
                            Capsule().fill(.white.opacity(0.19)).overlay(alignment: .leading) {
                                Capsule().fill(Color(ink: left <= 15 ? 0xFFCB86 : 0x96E9C7))
                                    .frame(width: max(0, proxy.size.width * left / 100))
                            }
                        }.frame(width: 72, height: 5)
                    }
                }.frame(height: 35)
                Text(caption).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.83))
            }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.78).foregroundStyle(.white)
                .frame(width: 214, alignment: .leading).padding(.leading, 16)
        }.frame(height: 94).clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var bar: some View {
        HStack(spacing: 7) {
            if current != nil {
                Button {
                    selected = nil
                } label: {
                    Label("全部账户", systemImage: "chevron.left")
                }.buttonStyle(.plain).foregroundStyle(BrandPalette.accent(scheme))
            } else {
                Text("账户明细").fontWeight(.semibold)
                if !rows.isEmpty {
                    Text("\(rows.count)").foregroundStyle(.secondary)
                    if rows.count > 4 { Text("下滑查看更多").font(.system(size: 10.5)).foregroundStyle(.secondary) }
                }
            }
            Spacer(minLength: 2)
            if !rows.isEmpty {
                Text(store.quotaStatus).foregroundStyle(.secondary).monospacedDigit().font(.system(size: 11))
            }
            Button {
                store.onRefreshQuota?()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }.controlSize(.small).disabled(!store.mayReadQuota || store.wallet.reading)
        }.lineLimit(1).minimumScaleFactor(0.85).font(.system(size: 12)).padding(.horizontal, 5).frame(height: 23)
    }

    private func leading(_ meter: MimiMeter?, warn: Bool) -> some View {
        let tint = BrandPalette.accent(scheme, warn: warn || (meter?.remaining ?? 100) <= 15)
        return ZStack {
            if let remaining = meter?.remaining {
                Circle().stroke(tint.opacity(0.16), lineWidth: 3)
                Circle().trim(from: 0, to: remaining / 100).stroke(
                    tint, style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            } else {
                Image(
                    systemName: meter == nil
                        ? "clock" : meter?.kind == .resets ? "arrow.counterclockwise.circle.fill" : "creditcard.fill"
                )
                .font(.system(size: 15)).foregroundStyle(meter == nil ? Color.secondary : tint)
            }
        }.frame(width: 16, height: 16).padding(.horizontal, 2)
    }

    private func line(_ row: MimiQuota, meter: MimiMeter?, detail: Bool) -> some View {
        let valid = row.fresh(at: store.now) && meter?.expired(at: store.now) == false
        let value = valid ? meter : nil
        let title = detail ? (meter?.label ?? "") + (meter?.remaining == nil ? "" : "额度") : row.title
        let stamp = value?.detail(at: store.now) ?? ""
        let info =
            !valid
            ? "等待 Orca 更新" : row.restricted ? "余额受限" : !stamp.isEmpty ? stamp : timeOfDayLabel(row.updated) + " 更新"
        let right = value.map { (detail || $0.remaining == nil ? "" : $0.label + "剩余 ") + $0.text } ?? "待更新"
        return HStack(spacing: 9) {
            leading(value, warn: row.restricted)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.3, weight: .semibold))
                Text(info).font(.system(size: 10.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Text(right).monospacedDigit().font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(valid ? Color.primary : Color.secondary)
            if !detail {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            }
        }.lineLimit(1).minimumScaleFactor(0.78).padding(.horizontal, 13).frame(height: 40)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle().fill(BrandPalette.border(scheme)).frame(height: 0.6).padding(.leading, 42)
            }
    }

    private var list: some View {
        Group {
            if let current {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(current.meters.enumerated()), id: \.offset) { _, meter in
                            line(current, meter: meter, detail: true)
                        }
                    }
                }.id(current.id)
            } else if !rows.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(rows) { row in
                            Button {
                                selected = row.id
                            } label: {
                                line(row, meter: row.representative(at: store.now), detail: false)
                            }.buttonStyle(.plain).help("查看全部额度、余额和重置时间")
                        }
                    }
                }
            } else {
                VStack(spacing: 9) {
                    Image(systemName: "wallet.bifold").font(.system(size: 27)).foregroundStyle(.secondary)
                    Text(guide).font(.system(size: 13, weight: .medium))
                    Text("会话进度和休息记录不受影响").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth: .infinity, minHeight: 160, maxHeight: 160)
            .background(BrandPalette.card(scheme)).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BrandPalette.border(scheme)))
    }

    private var settings: some View {
        VStack(spacing: 0) {
            HStack {
                Text("余额显示")
                Spacer()
                Picker(
                    "余额显示",
                    selection: Binding(
                        get: { store.config.quotaMode }, set: { m in store.updateConfig { $0.quotaMode = m } })
                ) {
                    ForEach(MimiQuotaMode.allCases, id: \.self) { option in Text(option.title).tag(option) }
                }.pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(width: 224)
            }.frame(height: 33)
            Divider()
            HStack {
                Text("咪咪头顶")
                Spacer()
                Picker(
                    "咪咪头顶",
                    selection: Binding(
                        get: { store.config.quotaPin }, set: { p in store.updateConfig { $0.quotaPin = p } })
                ) {
                    Text("自动 · 优先显示最低余量").tag(nil as MimiSource?)
                    ForEach(choices, id: \.self) { item in Text(item.name).tag(Optional(item)) }
                }.labelsHidden().controlSize(.small).frame(width: 185)
            }.frame(height: 33).disabled(store.config.quotaMode != .desktop)
        }.font(.system(size: 12)).padding(.horizontal, 14)
            .background(BrandPalette.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BrandPalette.border(scheme)))
    }

    var body: some View {
        VStack(spacing: 7) {
            hero
            bar
            list
            settings
            Text(
                store.config.quotaMode == .desktop
                    ? "鼠标停在咪咪头顶的提示条上可查看余额。固定工具后，头顶优先显示它的金额或积分。"
                    : "右键菜单栏图标可查看余额。Orca 可能联网更新用量。关闭后停止读取并清空余额。"
            )
            .font(.system(size: 11)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(
                horizontal: false, vertical: true
            )
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
        }.onChange(of: store.wallet.checked) { _, _ in
            // Other accounts are numbered per response. Never carry a selection
            // forward to an unrelated login that now occupies the same slot.
            if current?.current != true { selected = nil }
        }
    }
}
