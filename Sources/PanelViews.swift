import AppKit
import ServiceManagement
import SwiftUI

enum BrandPalette {
    static let emerald = Color(red: 0.027, green: 0.757, blue: 0.376)  // #07C160
    static let pine = Color(red: 0.022, green: 0.588, blue: 0.298)  // #06964C
    static let darkEmerald = Color(red: 0.125, green: 0.835, blue: 0.455)
    static let amber = Color(red: 0.886, green: 0.525, blue: 0.094)  // #E28618
    static let darkAmber = Color(red: 0.965, green: 0.635, blue: 0.180)

    static func accent(_ scheme: ColorScheme, warn: Bool = false) -> Color {
        if warn {
            return scheme == .dark ? darkAmber : amber
        }
        return scheme == .dark ? darkEmerald : pine
    }

    static func fillAccent(_ scheme: ColorScheme, warn: Bool = false) -> Color {
        if warn {
            return scheme == .dark ? darkAmber : amber
        }
        return emerald
    }

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(ink: 0x1C2126)
            : Color(ink: 0xFAF7F0)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(ink: 0x292F35)
            : Color.white
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.085)
            : Color(red: 0.06, green: 0.09, blue: 0.16).opacity(0.085)
    }
}

private struct SurfaceCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var horizontalPadding: CGFloat
    var verticalPadding: CGFloat
    @ViewBuilder var content: () -> Content

    init(padding: CGFloat = 14, @ViewBuilder content: @escaping () -> Content) {
        self.horizontalPadding = padding
        self.verticalPadding = padding
        self.content = content
    }

    init(horizontalPadding: CGFloat, verticalPadding: CGFloat, @ViewBuilder content: @escaping () -> Content) {
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.content = content
    }

    var body: some View {
        content()
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(BrandPalette.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(BrandPalette.border(scheme), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

private struct RingGauge: View {
    var progress: Double
    var autoStandProgress: Double = 0
    var warn: Bool
    var resting: Bool
    var showAgentArc: Bool
    var symbol: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let clamped = min(1.0, max(0.0, progress))
        let autoClamped = min(1.0, max(0.0, autoStandProgress))
        let color = resting ? BrandPalette.emerald : BrandPalette.fillAccent(scheme, warn: warn)
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(scheme == .dark ? 0.13 : 0.08), lineWidth: 6)

            if !resting && showAgentArc {
                Circle()
                    .trim(from: 0.70, to: 1.0)
                    .stroke(BrandPalette.emerald.opacity(0.22), style: StrokeStyle(lineWidth: 6, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }

            Circle()
                .trim(from: 0, to: max(clamped, resting ? 0.04 : 0.0))
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))

            if autoClamped > 0 && !resting {
                Circle()
                    .inset(by: 7.5)
                    .trim(from: 0, to: max(0.06, autoClamped))
                    .stroke(BrandPalette.emerald, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }

            Image(systemName: symbol)
                .font(.system(size: 17.5, weight: .semibold))
                .foregroundStyle(
                    resting || autoClamped > 0
                        ? BrandPalette.emerald
                        : (warn || clamped >= 0.70 ? color : Color.secondary)
                )
        }
        .frame(width: 58, height: 58)
    }
}

/// The status item owns the hosting controller all day. Release expensive content
/// and its animation timelines as soon as the user closes the panel.
struct PanelHost: View {
    @ObservedObject var store: DeskStore
    let panel: RootPanelView
    var body: some View {
        if store.panelVisible { panel } else { Color.clear.frame(width: 392, height: 516) }
    }
}

struct RootPanelView: View {
    @ObservedObject var store: DeskStore
    @Environment(\.colorScheme) private var scheme
    var onPreviewCard: (() -> Void)?
    var onPreviewCabin: (() -> Void)?
    var gamePreview: MoonPond? = nil
    var previewPose: MimiMoment?
    var settingsPage = 0

    init(
        store: DeskStore,
        onPreviewCard: (() -> Void)? = nil,
        onPreviewCabin: (() -> Void)? = nil,
        gamePreview: MoonPond? = nil,
        previewPose: MimiMoment? = nil, settingsPage: Int = 0
    ) {
        self.store = store
        self.onPreviewCard = onPreviewCard
        self.onPreviewCabin = onPreviewCabin
        self.gamePreview = gamePreview
        self.previewPose = previewPose
        self.settingsPage = settingsPage
    }

    var body: some View {
        VStack(spacing: 12) {
            headerBar
            Group {
                switch store.tab {
                case .today:
                    if store.config.mimiMode {
                        MimiHomeView(store: store, sceneOverride: previewPose)
                    } else {
                        TodayDashboardView(store: store)
                    }
                case .insights:
                    InsightsView(store: store)
                case .rewards:
                    if store.allowsArcade || gamePreview != nil {
                        PondStageView(store: store, preview: gamePreview)
                    } else if store.config.mimiMode {
                        MimiHomeView(store: store)
                    } else {
                        TodayDashboardView(store: store)
                    }
                case .settings:
                    SettingsPanelView(
                        store: store,
                        onPreviewCard: onPreviewCard,
                        onPreviewCabin: onPreviewCabin, page: settingsPage
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .frame(width: 392, height: 516)
        .background(BrandPalette.canvas(scheme))
        .tint(BrandPalette.accent(scheme))
        .overlay(alignment: .top) {
            if !store.fault.isEmpty {
                Text(store.fault)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.88), in: Capsule())
                    .padding(.top, 6)
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(BrandPalette.emerald)
                Text(AppIdentity.name)
                    .font(.system(size: 15, weight: .bold))
            }
            .fixedSize()

            Spacer(minLength: 5)
            if store.tab == .rewards {
                Text("咪咪捞月").font(.system(size: 15, weight: .bold))
                Spacer(minLength: 5)
                Button {
                    store.tab = .today
                } label: {
                    Label("回小窝", systemImage: "chevron.left")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 10).frame(height: 28)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }.buttonStyle(.plain)
            } else {
                HStack(spacing: 2) {
                    ForEach([PanelTab.today, .insights, .settings], id: \.self) { item in
                        let selected = store.tab == item
                        Button {
                            store.tab = item
                        } label: {
                            Text(item == .today && store.config.mimiMode ? "小窝" : item.rawValue)
                                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? Color.primary : .secondary)
                                .frame(width: 57, height: 25)
                                .background(selected ? BrandPalette.card(scheme) : Color.clear, in: Capsule())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(2).background(Color.primary.opacity(scheme == .dark ? 0.10 : 0.055), in: Capsule())
            }
            Spacer().frame(width: 3)
            Menu {
                if store.focusing {
                    Button("结束专注静音") { store.setFocus(minutes: 0) }
                } else {
                    Button("专注 30 分钟") { store.setFocus(minutes: 30) }
                    Button("专注 1 小时") { store.setFocus(minutes: 60) }
                    Button("专注 2 小时") { store.setFocus(minutes: 120) }
                    Button("今日静音") { store.setFocus(minutes: -1) }
                }
                Divider()
                Button("预览右上角轻卡") { onPreviewCard?() }
                Button("预览呼吸休息舱") { onPreviewCabin?() }
                Button("打开本地数据目录") {
                    try? FileManager.default.createDirectory(
                        at: store.folder,
                        withIntermediateDirectories: true,
                        attributes: [.posixPermissions: 0o700]
                    )
                    NSWorkspace.shared.open(store.folder)
                }
                Divider()
                Button("退出\(AppIdentity.name)") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 24)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("更多操作")
        }
        .frame(height: 30)
    }

}

private struct TodayDashboardView: View {
    @ObservedObject var store: DeskStore
    @Environment(\.colorScheme) private var scheme

    private var warnSit: Bool {
        store.isOverTarget && !store.isResting
    }

    private var showAutoStandBar: Bool {
        store.awaitingStand && store.autoStandProgressSeconds >= 15 && !store.isResting
    }

    private var heroKicker: String {
        if store.focusing { return "专注到 \(store.focusEndText)" }
        if let shield = store.activeShield { return shield.label }
        if store.isResting { return "休息倒计时" }
        if store.atBedtime { return "已到 \(clockLabel(store.config.bedtimeMinutes)) 收工时间" }
        if store.away { return "键鼠空闲，已暂停计时" }
        if let until = store.pausedUntil { return "\(until) 前暂停提醒" }
        if let done = store.agentFinishedDuringRest { return "\(done) 已完成" }
        if store.awaitingStand && store.autoStandProgressSeconds >= 15 {
            return "已离手 \(store.autoStandProgressSeconds)/\(store.handsOffGoal) 秒"
        }
        if store.escalation == .breathingCabin { return "呼吸休息舱已开启" }
        if store.isOverTarget { return "已到提醒时间，起来走走吧" }
        if store.activeAgent.busy { return "\(store.activeAgent.name ?? "Agent") 正在运行" }
        return "当前连续使用"
    }

    private var kickerColor: Color {
        if store.agentFinishedDuringRest != nil || store.isResting || showAutoStandBar {
            return BrandPalette.accent(scheme)
        }
        if store.escalation == .breathingCabin
            || store.escalation == .edgeAura
            || warnSit
            || store.activeNudge == .bedtime
        {
            return BrandPalette.accent(scheme, warn: true)
        }
        if store.activeNudge == .agentWindow
            || (store.isInAgentWindow && store.config.useAgentWindow && store.activeAgent.busy)
        {
            return BrandPalette.accent(scheme)
        }
        return Color.secondary
    }

    private var gaugeSymbol: String {
        if store.agentFinishedDuringRest != nil { return "checkmark.seal.fill" }
        if store.isResting { return "cup.and.saucer.fill" }
        if store.focusing { return "moon.fill" }
        if showAutoStandBar { return "figure.walk.motion" }
        if store.activeNudge == .agentWindow || (store.isInAgentWindow && store.activeAgent.busy) {
            return "bolt.fill"
        }
        if warnSit { return "figure.walk" }
        if store.away { return "checkmark" }
        return "figure.seated.side.right"
    }

    private var ringProgress: Double {
        if store.isResting {
            let total = Double(max(1, store.config.restSeconds))
            return Double(store.restRemaining) / total
        }
        let total = Double(max(1, store.config.sitTargetMinutes * 60))
        return Double(store.sitSeconds) / total
    }

    private var autoStandRatio: Double {
        guard showAutoStandBar else { return 0 }
        return Double(min(store.handsOffGoal, max(0, store.autoStandProgressSeconds))) / Double(store.handsOffGoal)
    }

    var body: some View {
        VStack(spacing: 13) {
            heroCard(compact: false)
            standGoalCard(compact: false)
            bottomMetricsGrid(compact: false)
        }
    }

    private func heroCard(compact: Bool) -> some View {
        SurfaceCard(padding: compact ? 14 : 16) {
            VStack(alignment: .leading, spacing: compact ? 10.5 : 13) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(heroKicker)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(kickerColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)

                        if store.isResting {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(countdownLabel(store.restRemaining))
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                Text("剩余")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text("\(store.sitMinutes)")
                                    .font(.system(size: 38, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(warnSit ? BrandPalette.accent(scheme, warn: true) : Color.primary)
                                Text("/ \(store.config.sitTargetMinutes) 分钟")
                                    .font(.system(size: 13, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    RingGauge(
                        progress: ringProgress,
                        autoStandProgress: autoStandRatio,
                        warn: warnSit,
                        resting: store.isResting,
                        showAgentArc: store.config.useAgentWindow,
                        symbol: gaugeSymbol
                    )
                }

                VStack(spacing: 4.5) {
                    horizonBar
                    if showAutoStandBar {
                        autoStandBar
                    }
                }

                HStack(spacing: 7) {
                    Image(systemName: store.currentTip.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(BrandPalette.accent(scheme))
                        .frame(width: 16)
                    Text(store.currentTip.detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.90)
                    Spacer(minLength: 2)
                    Button {
                        store.nextTip()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("换一条微动作建议")
                }

                HStack(spacing: 8) {
                    if store.isResting {
                        Button {
                            _ = store.completeOrEndRest()
                        } label: {
                            Label("结束休息", systemImage: "checkmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(BrandPalette.emerald, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.cancelRest()
                        } label: {
                            Text("取消")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .background(
                                    Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else if store.focusing {
                        Button {
                            store.setFocus(minutes: 0)
                        } label: {
                            Label("恢复久坐节律提醒", systemImage: "play.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(BrandPalette.emerald, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else {
                        let restMinText =
                            store.config.restSeconds % 60 == 0
                            ? "\(store.config.restSeconds / 60) 分钟"
                            : "\(store.config.restSeconds) 秒"
                        Button {
                            store.startRest()
                        } label: {
                            Label("起身活动 \(restMinText)", systemImage: "figure.walk")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(
                                    warnSit ? BrandPalette.fillAccent(scheme, warn: true) : BrandPalette.emerald,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)

                        if store.isBedtimeOverdue {
                            Button {
                                store.muteBedtimeTonight()
                            } label: {
                                Text("今晚静音")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                                    .background(
                                        Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        } else if store.activeNudge != nil || store.isOverTarget || store.awaitingStand {
                            Button {
                                store.snooze(minutes: 10)
                            } label: {
                                Text("延后 10m")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                                    .background(
                                        Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Menu {
                                Button("专注 30 分钟") { store.setFocus(minutes: 30) }
                                Button("专注 1 小时") { store.setFocus(minutes: 60) }
                                Button("专注 2 小时") { store.setFocus(minutes: 120) }
                                Divider()
                                Button("今日静音") { store.setFocus(minutes: -1) }
                            } label: {
                                HStack(spacing: 3) {
                                    Text("专注")
                                        .font(.system(size: 12, weight: .medium))
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 8.5, weight: .semibold))
                                }
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 11)
                                .frame(height: 34)
                                .background(
                                    Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }
                    }
                }
            }
        }
    }

    private var horizonBar: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let ratio = min(1.0, max(0.0, ringProgress))
            let color =
                store.isResting
                ? BrandPalette.emerald
                : BrandPalette.fillAccent(scheme, warn: warnSit)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(scheme == .dark ? 0.12 : 0.07))
                    .frame(height: 6)

                if !store.isResting && store.config.useAgentWindow {
                    Capsule()
                        .fill(BrandPalette.emerald.opacity(0.20))
                        .frame(width: width * 0.30, height: 6)
                        .offset(x: width * 0.70)

                    Rectangle()
                        .fill(BrandPalette.card(scheme))
                        .frame(width: 1.5, height: 6)
                        .offset(x: width * 0.70)
                }

                if ratio > 0 {
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, width * ratio), height: 6)
                }
            }
        }
        .frame(height: 6)
    }

    private var autoStandBar: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(BrandPalette.emerald.opacity(scheme == .dark ? 0.18 : 0.13))
                    .frame(height: 4.5)
                Capsule()
                    .fill(BrandPalette.emerald)
                    .frame(width: max(6, width * autoStandRatio), height: 4.5)
                    .animation(.linear(duration: 0.25), value: autoStandRatio)
            }
        }
        .frame(height: 4.5)
    }

    private func standGoalCard(compact: Bool) -> some View {
        let stats = store.todayStats
        let goal = max(1, store.config.dailyStandGoal)
        let reached = stats.standCount >= goal
        return SurfaceCard(padding: compact ? 13 : 15) {
            VStack(alignment: .leading, spacing: compact ? 9.5 : 12) {
                HStack(spacing: 6) {
                    Text("今日休息")
                        .font(.system(size: 13, weight: .semibold))

                    Text("趁空 \(stats.agentBreaks) 次")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(stats.agentBreaks > 0 ? BrandPalette.accent(scheme) : .secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            stats.agentBreaks > 0
                                ? BrandPalette.emerald.opacity(0.13)
                                : Color.primary.opacity(scheme == .dark ? 0.09 : 0.055),
                            in: Capsule()
                        )

                    Spacer()

                    if reached {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(BrandPalette.emerald)
                    }

                    Text("\(stats.standCount) / \(goal) 次")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(reached ? BrandPalette.accent(scheme) : Color.primary)
                }

                HStack(spacing: 5) {
                    ForEach(0..<goal, id: \.self) { index in
                        let lit = index < stats.standCount
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(lit ? BrandPalette.emerald : Color.primary.opacity(scheme == .dark ? 0.10 : 0.065))
                            .frame(height: compact ? 10 : 12)
                    }
                }
            }
        }
    }

    private func bottomMetricsGrid(compact: Bool) -> some View {
        let stats = store.todayStats
        let longestMin = stats.longestSitSeconds / 60
        let overRedline = longestMin > store.config.sitTargetMinutes
        let bedtimeOver = store.isBedtimeOverdue
        let cardPad: CGFloat = compact ? 13 : 16
        let rowSpacing: CGFloat = compact ? 6 : 8.5

        return HStack(spacing: 10) {
            SurfaceCard(padding: cardPad) {
                VStack(alignment: .leading, spacing: rowSpacing) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(overRedline ? BrandPalette.fillAccent(scheme, warn: true) : BrandPalette.emerald)
                            .frame(width: 6, height: 6)
                        Text("最长连续使用")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    Text("\(longestMin) 分钟")
                        .font(.system(size: 19.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(overRedline ? BrandPalette.accent(scheme, warn: true) : Color.primary)
                    Text("提醒间隔 \(store.config.sitTargetMinutes) 分钟")
                        .font(.system(size: 11))
                        .foregroundStyle(overRedline ? BrandPalette.accent(scheme, warn: true) : .secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SurfaceCard(padding: cardPad) {
                VStack(alignment: .leading, spacing: rowSpacing) {
                    HStack(spacing: 5) {
                        Image(systemName: bedtimeOver ? "moon.stars.fill" : "clock")
                            .font(.system(size: 11))
                            .foregroundStyle(bedtimeOver ? BrandPalette.accent(scheme, warn: true) : .secondary)
                        Text(store.config.bedtimeEnabled ? "夜间收工" : "今日屏前")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if store.config.bedtimeEnabled {
                            Button("静音") {
                                store.muteBedtimeTonight()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(
                                bedtimeOver
                                    ? BrandPalette.accent(scheme, warn: true)
                                    : Color.secondary.opacity(0.85)
                            )
                        }
                    }

                    if store.config.bedtimeEnabled {
                        Text(clockLabel(store.config.bedtimeMinutes))
                            .font(.system(size: 19.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(bedtimeOver ? BrandPalette.accent(scheme, warn: true) : Color.primary)
                    } else {
                        Text(compactDuration(stats.activeSeconds))
                            .font(.system(size: 18.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                    }

                    Text(bedtimeOver ? "已过收工线" : "屏前 \(compactDuration(stats.activeSeconds))")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(bedtimeOver ? BrandPalette.accent(scheme, warn: true) : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct InsightsView: View {
    @ObservedObject var store: DeskStore
    @State private var selectedIndex: Int = 6
    @Environment(\.colorScheme) private var scheme

    private var dates: [Date] {
        (0..<7).map { offset in
            Calendar.current.date(byAdding: .day, value: offset - 6, to: store.now) ?? store.now
        }
    }

    private var records: [DailyStats] {
        dates.map { store.state.days[dayKey($0)] ?? DailyStats() }
    }

    var body: some View {
        let items = records
        let goal = max(1, store.config.dailyStandGoal)
        let totalStands = items.reduce(0) { $0 + $1.standCount }
        let goalDays = items.filter { $0.standCount >= goal }.count
        let maxBar = max(goal, items.map(\.standCount).max() ?? 1)
        let safeIndex = min(6, max(0, selectedIndex))
        let picked = items[safeIndex]
        let score = store.vitalityScore
        let scoreWarn = score < 80
        let today = store.todayStats
        let hasActivity = today.activeSeconds > 0 || today.standCount > 0

        VStack(alignment: .leading, spacing: 10) {
            SurfaceCard(padding: 14) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("今日节律评分")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)

                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(hasActivity ? "\(score)" : "暂无")
                                    .font(.system(size: 32, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(
                                        scoreWarn
                                            ? BrandPalette.accent(scheme, warn: true)
                                            : BrandPalette.accent(scheme)
                                    )
                                Text(hasActivity ? "/ 100" : "")
                                    .font(.system(size: 13, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 4)

                        VStack(alignment: .trailing, spacing: 7) {
                            Text("趁空休息 \(today.agentBreaks) 次 · 最长连续使用 \(today.longestSitSeconds / 60)m")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                legendDot(
                                    label: "专注",
                                    color: scheme == .dark
                                        ? Color(red: 0.42, green: 0.52, blue: 0.62).opacity(0.75)
                                        : Color(red: 0.28, green: 0.37, blue: 0.46).opacity(0.45)
                                )
                                legendDot(label: "休息", color: BrandPalette.emerald)
                                legendDot(label: "超时", color: BrandPalette.fillAccent(scheme, warn: true))
                            }
                        }
                    }

                    TimelineStrip(
                        segments: effectiveTodaySegments,
                        bedtimeMinutes: store.config.bedtimeEnabled ? store.config.bedtimeMinutes : nil
                    )
                }
            }

            SurfaceCard(padding: 14) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("近 7 天休息")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text("\(totalStands)")
                                    .font(.system(size: 27, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                Text("次")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        Text("达标 \(goalDays) / 7 天")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(BrandPalette.accent(scheme))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(BrandPalette.emerald.opacity(0.13), in: Capsule())
                    }

                    ZStack(alignment: .bottom) {
                        GeometryReader { geo in
                            let h = geo.size.height
                            let barZone: CGFloat = 100
                            let bottomOffset: CGFloat = 20
                            let goalY = h - bottomOffset - (CGFloat(goal) / CGFloat(maxBar) * barZone)
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: goalY))
                                path.addLine(to: CGPoint(x: geo.size.width, y: goalY))
                            }
                            .stroke(
                                BrandPalette.emerald.opacity(0.40),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                            )
                        }
                        .frame(height: 140)

                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(0..<7, id: \.self) { idx in
                                let d = dates[idx]
                                let count = items[idx].standCount
                                let isSelected = idx == safeIndex
                                let barHeight =
                                    count > 0
                                    ? max(8, CGFloat(count) / CGFloat(maxBar) * 100)
                                    : 4
                                let label =
                                    idx == 6
                                    ? "今日"
                                    : "\(Calendar.current.component(.month, from: d))/\(Calendar.current.component(.day, from: d))"

                                Button {
                                    selectedIndex = idx
                                } label: {
                                    VStack(spacing: 5) {
                                        Text("\(count)")
                                            .font(.system(size: 11, weight: isSelected ? .bold : .regular))
                                            .monospacedDigit()
                                            .foregroundStyle(isSelected ? BrandPalette.accent(scheme) : .secondary)

                                        ZStack(alignment: .bottom) {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045))
                                                .frame(width: 28, height: 100)
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(
                                                    isSelected
                                                        ? BrandPalette.emerald
                                                        : Color.primary.opacity(scheme == .dark ? 0.24 : 0.16)
                                                )
                                                .frame(width: 28, height: barHeight)
                                        }

                                        Text(label)
                                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                                            .monospacedDigit()
                                            .foregroundStyle(isSelected ? BrandPalette.accent(scheme) : .secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(safeIndex == 6 ? "今日明细" : dayKey(dates[safeIndex]))
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(
                                picked.legacyBreaks > 0
                                    ? "离手估算 \(picked.inferredBreaks) 次 · 旧版未分类 \(picked.legacyBreaks) 次"
                                    : "离手估算 \(picked.inferredBreaks) 次 · 趁空 \(picked.agentBreaks) 次"
                            )
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit().foregroundStyle(.secondary)
                        }

                        HStack(spacing: 8) {
                            statCell("休息", "\(picked.standCount) 次")
                            statCell(
                                "最长连续使用",
                                "\(picked.longestSitSeconds / 60) 分钟",
                                warn: picked.longestSitSeconds > store.config.sitTargetMinutes * 60
                            )
                            statCell("屏前活跃", compactDuration(picked.activeSeconds))
                        }
                    }
                }
            }
        }
    }

    private var effectiveTodaySegments: [TimelineSegment] {
        let recorded = store.todayStats.segments
        if !recorded.isEmpty {
            return recorded
        }
        guard store.sitSeconds >= 60, !store.away else {
            return []
        }
        let cal = Calendar.current
        let nowMin = cal.component(.hour, from: store.now) * 60 + cal.component(.minute, from: store.now)
        let startMin = max(0, nowMin - store.sitMinutes)
        guard nowMin > startMin else { return [] }
        let target = store.config.sitTargetMinutes
        if store.sitMinutes <= target {
            return [TimelineSegment(startMinute: startMin, endMinute: nowMin, kind: .focus)]
        }
        let splitMin = min(nowMin, startMin + target)
        return [
            TimelineSegment(startMinute: startMin, endMinute: splitMin, kind: .focus),
            TimelineSegment(startMinute: splitMin, endMinute: nowMin, kind: .overTarget),
        ]
    }

    private func legendDot(label: String, color: Color) -> some View {
        HStack(spacing: 3.5) {
            Circle()
                .fill(color)
                .frame(width: 5.5, height: 5.5)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func statCell(_ title: String, _ value: String, warn: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(warn ? BrandPalette.accent(scheme, warn: true) : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.84)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.primary.opacity(scheme == .dark ? 0.07 : 0.04),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
    }
}

private struct TimelineStrip: View {
    var segments: [TimelineSegment]
    var bedtimeMinutes: Int?
    @Environment(\.colorScheme) private var scheme

    private let startBound: Int = 480  // 08:00
    private let endBound: Int = 1440  // 24:00
    private var span: CGFloat { CGFloat(endBound - startBound) }

    private let ticks: [(minute: Int, label: String)] = [
        (540, "09:00"),
        (840, "14:00"),
        (1140, "19:00"),
        (1410, "23:30"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geo in
                let w = geo.size.width
                let sitSegments = segments.filter { $0.kind == .focus || $0.kind == .overTarget }
                let breakSegments = segments.filter { $0.kind == .rest || $0.kind == .agentRest }

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.09 : 0.055))
                        .frame(height: 16)

                    ForEach([540, 840, 1140], id: \.self) { m in
                        Rectangle()
                            .fill(Color.primary.opacity(scheme == .dark ? 0.11 : 0.075))
                            .frame(width: 1, height: 16)
                            .offset(x: xOffset(for: m, width: w))
                    }

                    if let bed = bedtimeMinutes, bed >= startBound, bed <= endBound {
                        Rectangle()
                            .fill(BrandPalette.fillAccent(scheme, warn: true).opacity(0.45))
                            .frame(width: 1, height: 16)
                            .offset(x: min(w - 1, xOffset(for: bed, width: w)))
                    }

                    ForEach(sitSegments) { seg in
                        if let box = barRect(for: seg, width: w, minWidth: 2.0) {
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(color(for: seg.kind))
                                .frame(width: box.width, height: 12)
                                .offset(x: box.x)
                        }
                    }

                    ForEach(breakSegments) { seg in
                        if let box = barRect(for: seg, width: w, minWidth: 4.0) {
                            Capsule()
                                .fill(BrandPalette.emerald)
                                .frame(width: box.width, height: 16)
                                .overlay {
                                    Capsule()
                                        .strokeBorder(BrandPalette.card(scheme), lineWidth: 0.8)
                                }
                                .offset(x: box.x)
                        }
                    }
                }
            }
            .frame(height: 16)

            GeometryReader { geo in
                let w = geo.size.width
                let labelW: CGFloat = 38
                ZStack(alignment: .topLeading) {
                    ForEach(0..<ticks.count, id: \.self) { idx in
                        let tick = ticks[idx]
                        let rawX = xOffset(for: tick.minute, width: w)
                        let clampedX =
                            idx == ticks.count - 1
                            ? max(0, w - labelW)
                            : max(0, min(w - labelW, rawX - labelW * 0.5))

                        Text(tick.label)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary.opacity(0.85))
                            .lineLimit(1)
                            .fixedSize()
                            .frame(width: labelW, alignment: idx == ticks.count - 1 ? .trailing : .center)
                            .offset(x: clampedX)
                    }
                }
            }
            .frame(height: 14)
        }
    }

    private func xOffset(for minute: Int, width: CGFloat) -> CGFloat {
        let ratio = CGFloat(min(endBound, max(startBound, minute)) - startBound) / span
        return ratio * width
    }

    private func barRect(for seg: TimelineSegment, width: CGFloat, minWidth: CGFloat) -> (x: CGFloat, width: CGFloat)? {
        let s = max(startBound, min(endBound, seg.startMinute))
        let e = max(startBound, min(endBound, max(seg.startMinute, seg.endMinute)))
        guard seg.endMinute > startBound && seg.startMinute < endBound else {
            return nil
        }
        let startX = CGFloat(s - startBound) / span * width
        let rawW = CGFloat(max(1, e - s)) / span * width
        let finalW = max(minWidth, rawW)
        let clampedX = min(max(0, width - finalW), startX)
        return (clampedX, finalW)
    }

    private func color(for kind: TimelineSegment.Kind) -> Color {
        switch kind {
        case .focus:
            return scheme == .dark
                ? Color(red: 0.42, green: 0.52, blue: 0.62).opacity(0.66)
                : Color(red: 0.28, green: 0.37, blue: 0.46).opacity(0.38)
        case .overTarget:
            return BrandPalette.fillAccent(scheme, warn: true).opacity(0.92)
        case .rest, .agentRest:
            return BrandPalette.emerald
        }
    }
}

private struct SettingsPanelView: View {
    @ObservedObject var store: DeskStore
    let onPreviewCard: (() -> Void)?
    let onPreviewCabin: (() -> Void)?
    @State var page: Int
    @Environment(\.colorScheme) private var scheme

    private func binding<T>(_ key: WritableKeyPath<RhythmConfig, T>) -> Binding<T> {
        Binding(get: { store.config[keyPath: key] }, set: { value in store.updateConfig { $0[keyPath: key] = value } })
    }
    private var clock: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: store.config.bedtimeMinutes / 60,
                    minute: store.config.bedtimeMinutes % 60, second: 0, of: store.now) ?? store.now
            },
            set: { date in
                let c = Calendar.current
                let mins = c.component(.hour, from: date) * 60 + c.component(.minute, from: date)
                store.updateConfig { $0.bedtimeMinutes = mins }
            })
    }
    var body: some View {
        VStack(spacing: 12) {
            Picker("设置分类", selection: $page) {
                Text("休息提醒").tag(0)
                Text("咪咪").tag(1)
                Text("AI 联动").tag(3)
                Text("余额").tag(4)
                Text("通用").tag(2)
            }.pickerStyle(.segmented).labelsHidden().padding(.top, 3)
            if page == 0 { reminders } else if page == 1 { companion } else if page == 3 { agents }
            else if page == 4 { MimiBalancePage(store: store) } else { general }
            Spacer(minLength: 0)
        }.frame(width: 360, height: 446, alignment: .top)
            .onAppear {
                #if !INTEGRATION
                    store.refreshLogin()
                #endif
            }
    }

    private var reminders: some View {
        VStack(spacing: 10) {
            SurfaceCard(horizontalPadding: 14, verticalPadding: 7) {
                VStack(spacing: 1) {
                    options("连续使用", "timer", \.sitTargetMinutes, [20, 30, 40, 45, 50, 60, 75, 90]) { "\($0) 分钟" }
                    Divider()
                    options("每次休息", "figure.walk", \.restSeconds, [60, 120, 180, 300]) {
                        $0 % 60 == 0 ? "\($0/60) 分钟" : "\($0) 秒"
                    }
                    Divider()
                    options("每日休息目标", "flag", \.dailyStandGoal, Array(2...16)) { "\($0) 次" }
                    Divider()
                    row("收工时间", "moon.stars") {
                        DatePicker("收工时间", selection: clock, displayedComponents: .hourAndMinute)
                            .labelsHidden().controlSize(.small).disabled(!store.config.bedtimeEnabled)
                        toggle("提醒收工", \.bedtimeEnabled)
                    }
                }
            }
            SurfaceCard(horizontalPadding: 14, verticalPadding: 7) {
                VStack(spacing: 1) {
                    row("提醒强度", "sun.max") {
                        Button("预览舱") { onPreviewCabin?() }.buttonStyle(.borderless).font(.system(size: 11))
                        Picker("最高提醒级别", selection: binding(\.maxEscalation)) {
                            Text("轻提醒").tag(1)
                            Text("边缘微光").tag(2)
                            Text("呼吸休息舱").tag(3)
                        }.labelsHidden().frame(width: 114).controlSize(.small)
                    }
                    Divider()
                    row("右上角浮卡", "rectangle.topthird.inset.filled") {
                        Button("预览") { onPreviewCard?() }.buttonStyle(.borderless).font(.system(size: 11))
                        toggle("右上角浮卡", \.useFloatingCard)
                    }
                    Divider()
                    row("Agent 运行时趁空提醒", "bolt") { toggle("趁空提醒", \.useAgentWindow) }
                    Divider()
                    row("记住常推迟的时段", "clock.arrow.circlepath") {
                        toggle("记住常推迟的时段", \.adaptiveTiming).disabled(!store.config.useAgentWindow)
                    }
                }
            }
            note("趁空提醒会读取本机会话日志末尾的任务标记。记住推迟后，七天内有两天在同一时段推迟，就跳过这个时段的趁空提醒。")
        }
    }

    private var companion: some View {
        VStack(spacing: 10) {
            SurfaceCard(horizontalPadding: 14, verticalPadding: 8) {
                VStack(spacing: 3) {
                    row("咪咪陪伴", "pawprint.fill") { toggle("咪咪陪伴", \.mimiMode) }
                    Divider()
                    row("桌面咪咪", "macwindow") {
                        Picker("桌面咪咪", selection: binding(\.desktopMode)) {
                            ForEach(DeskPetMode.allCases, id: \.self) { mode in
                                Text(mode == .always ? "固定位置" : mode.rawValue).tag(mode)
                            }
                        }.labelsHidden().frame(width: 117).controlSize(.small).disabled(!store.config.mimiMode)
                    }
                    Divider()
                    row("出发位置", "rectangle.inset.bottomright.filled") {
                        if store.config.desktopSpot != nil {
                            Text("上次落点").font(.system(size: 11.5)).foregroundStyle(.secondary)
                            Button("回到底边") { store.updateConfig { $0.desktopSpot = nil } }.controlSize(.small)
                        } else {
                            Picker("出现位置", selection: binding(\.desktopLeft)) {
                                Text("左下角").tag(true)
                                Text("右下角").tag(false)
                            }.labelsHidden().pickerStyle(.segmented).frame(width: 148)
                        }
                    }.disabled(!store.config.mimiMode || store.config.desktopMode == .off)
                    Divider()
                    row("点击穿透", "cursorarrow.motionlines") {
                        toggle("点击穿透", \.passThrough)
                    }.disabled(!store.config.mimiMode || store.config.desktopMode == .off)
                }
            }
            note(
                store.config.passThrough
                    ? "点击会传给下面的窗口。想挪动咪咪，先关掉点击穿透。"
                    : "按住咪咪拖到桌面任意位置，轻甩会滑一小段。右键可以让她睡觉、固定位置或查看 AI 进度。")
            SurfaceCard(horizontalPadding: 14, verticalPadding: 8) {
                VStack(spacing: 3) {
                    row("咪咪捞月", "moon.stars.fill") { toggle("咪咪捞月", \.arcadeEnabled) }
                    Divider()
                    row("局内音效", "speaker.wave.2") { toggle("局内音效", \.gameSoundEnabled) }
                        .disabled(!store.config.arcadeEnabled)
                }.disabled(!store.config.mimiMode)
            }
            note("首局免票。手动休息满两分钟可再玩一局，最多存一局。")
            if store.config.mimiMode && store.config.desktopMode != .off {
                Button(store.mayPositionMimi ? "调整咪咪的位置" : "叫咪咪来桌面") { store.onCallMimi?() }
                    .disabled(!store.canPlayWithMimi && !store.mayPositionMimi).controlSize(.regular)
            }
        }
    }
    private var agents: some View {
        VStack(spacing: 10) {
            MimiAgentOverview(
                board: store.board, lastUpdate: store.lastBoardRefresh,
                allowed: store.mayReadBoard, enabled: store.config.watchOrca || store.config.watchDSH)
            SurfaceCard(horizontalPadding: 14, verticalPadding: 6) {
                VStack(spacing: 2) {
                    row("Orca", "point.3.connected.trianglepath.dotted") {
                        if store.config.watchOrca {
                            sourceLabel(store.board.orca.online)
                        }
                        toggle("连接本机 Orca", \.watchOrca)
                    }
                    Divider()
                    row("DSH-pet", "pawprint.fill") {
                        if store.config.watchDSH {
                            sourceLabel(store.board.dsh.online, detail: store.board.dsh.phase.label)
                        }
                        toggle("连接本机 DSH-pet", \.watchDSH)
                    }
                    if store.config.watchDSH {
                        Divider()
                        row("本机端口", "network") {
                            MimiPortField(store: store)
                        }
                    }
                    Divider()
                    row("桌面任务提示", "bubble.left.fill") {
                        toggle("桌面任务提示", \.signalMimi)
                    }
                }
            }
            note(
                store.config.watchDSH
                    ? "DSH-pet 需在本机运行，仅提供进度。余额来自 Orca，可在余额页关闭。"
                    : "进度来自本机任务状态。余额可单独关闭。专注、收音和会议期间暂停联动。")
            Button {
                if let folder = MimiPackLocation.folder {
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            } label: {
                Label("在访达中显示 Orca 咪咪宠物包", systemImage: "folder")
            }
            .buttonStyle(.borderless).font(.system(size: 12, weight: .medium))
            .disabled(MimiPackLocation.folder == nil)
            .help("在 Orca 的宠物菜单选择导入 .codex-pet，选中咪咪文件夹或里面的 pet.json。")
        }
    }

    private func sourceLabel(_ ready: Bool, detail: String = "已连接") -> some View {
        let text = !store.mayReadBoard ? "已暂停" : store.lastBoardRefresh == nil ? "连接中" : ready ? detail : "未连接"
        return Text(text).font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(ready && store.mayReadBoard ? BrandPalette.accent(scheme) : Color.secondary)
            .padding(.trailing, 4)
    }

    private var general: some View {
        VStack(spacing: 13) {
            SurfaceCard(horizontalPadding: 14, verticalPadding: 9) {
                VStack(spacing: 4) {
                    row("会议、全屏和收音时暂停提醒", "mic.slash") { toggle("智能免打扰", \.useSmartShield) }
                    Divider()
                    row("菜单栏显示分钟", "menubar.rectangle") { toggle("菜单栏显示分钟", \.showMenuMinutes) }
                    Divider()
                    row("快捷键 ⌃⌥R 和 ⌃⌥F", "command") { toggle("快捷键", \.enableHotKeys) }
                    Divider()
                    row("登录时自动启动", "power") {
                        if store.loginNeedsApproval || !store.loginMessage.isEmpty {
                            Button("需授权") { SMAppService.openSystemSettingsLoginItems() }
                                .buttonStyle(.borderless).help(store.loginMessage)
                        }
                        Toggle("登录时自动启动", isOn: Binding(get: { store.loginEnabled }, set: { store.setLogin($0) }))
                            .toggleStyle(.switch).labelsHidden().controlSize(.small)
                    }
                }
            }
            note("快捷键 ⌃⌥R 开始休息，⌃⌥F 切换专注。休息由键鼠空闲和锁屏估算，无法判断你是否真的站了起来。")
            SurfaceCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(AppIdentity.versionLabel).font(.system(size: 14, weight: .semibold))
                    Text("休息记录和偏好只存本机。不保存指针轨迹、按键内容、音频、对话或余额。AI 联动可单独关闭。")
                        .font(.system(size: 12)).lineSpacing(4).foregroundStyle(.secondary)
                    Button("打开本地数据目录") { NSWorkspace.shared.open(store.folder) }.buttonStyle(.link)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(.secondary).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(
                .horizontal, 7)
    }
    private func row<Control: View>(_ text: String, _ icon: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).frame(width: 17).foregroundStyle(BrandPalette.accent(scheme))
            Text(text).font(.system(size: 12.5)).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 2)
            control()
        }.frame(height: 35)
    }
    private func toggle(_ name: String, _ key: WritableKeyPath<RhythmConfig, Bool>) -> some View {
        Toggle(name, isOn: binding(key)).toggleStyle(.switch).controlSize(.small).labelsHidden()
    }
    private func options(
        _ text: String, _ icon: String, _ key: WritableKeyPath<RhythmConfig, Int>,
        _ choices: [Int], _ label: @escaping (Int) -> String
    ) -> some View {
        row(text, icon) {
            Picker(text, selection: binding(key)) {
                ForEach(Array(Set(choices + [store.config[keyPath: key]])).sorted(), id: \.self) { item in
                    Text(label(item)).tag(item)
                }
            }.labelsHidden().frame(width: 114).controlSize(.small)
        }
    }
}
