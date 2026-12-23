import SwiftUI
import AppKit

struct EdgeAuraStripView: View {
    var pulseOpacity: Double = 0.68

    private let warmAmber = Color(red: 0.965, green: 0.625, blue: 0.145)
    private let softGold = Color(red: 0.985, green: 0.755, blue: 0.245)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        warmAmber.opacity(0.95),
                        BrandPalette.emerald.opacity(0.75),
                        softGold,
                        BrandPalette.emerald.opacity(0.75),
                        warmAmber.opacity(0.95)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .mask(
                    LinearGradient(
                        colors: [.white, .white.opacity(0.52), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                HStack {
                    RadialGradient(
                        colors: [warmAmber.opacity(0.92), .clear],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: min(140, geo.size.width * 0.18)
                    )
                    .frame(width: min(160, geo.size.width * 0.22), height: geo.size.height)

                    Spacer(minLength: 0)

                    RadialGradient(
                        colors: [warmAmber.opacity(0.92), .clear],
                        center: .topTrailing,
                        startRadius: 2,
                        endRadius: min(140, geo.size.width * 0.18)
                    )
                    .frame(width: min(160, geo.size.width * 0.22), height: geo.size.height)
                }
            }
            .opacity(pulseOpacity)
        }
    }
}

private struct LiveEdgeAuraView: View {
    @State private var breathing = false

    var body: some View {
        EdgeAuraStripView(pulseOpacity: breathing ? 0.78 : 0.38)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                    breathing = true
                }
            }
    }
}

struct EdgeAuraPreviewView: View {
    var sitMinutes: Int

    init(sitMinutes: Int = 56) {
        self.sitMinutes = sitMinutes
    }

    @MainActor
    init(store: DeskStore) {
        self.sitMinutes = max(55, store.sitMinutes)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(red: 0.08, green: 0.10, blue: 0.13)

            EdgeAuraStripView(pulseOpacity: 0.76)
                .frame(height: 8)

            VStack(spacing: 6) {
                Spacer(minLength: 18)
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(red: 0.965, green: 0.635, blue: 0.180))
                        .frame(width: 7, height: 7)
                    Text("L2 顶缘呼吸微光 · 已连坐 \(sitMinutes) 分钟 · 键鼠完全穿透零打断")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white.opacity(0.08), in: Capsule())
                Spacer(minLength: 12)
            }
        }
        .frame(minWidth: 420, minHeight: 72)
    }
}

@MainActor
final class AmbientEdgeAuraController {
    private(set) var panel: NSPanel?

    var isVisible: Bool {
        panel != nil
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }

    func show(store: DeskStore) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let full = screen.frame
        let stripFrame = NSRect(
            x: full.minX,
            y: full.maxY - 8,
            width: full.width,
            height: 8
        )

        if let existing = panel {
            existing.setFrame(stripFrame, display: true)
            #if INTEGRATION
            existing.alphaValue = 0
            #endif
            existing.orderFrontRegardless()
            return
        }

        let p = NSPanel(
            contentRect: stripFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.becomesKeyOnlyIfNeeded = true
        p.hidesOnDeactivate = false
        p.isFloatingPanel = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = NSHostingView(rootView: LiveEdgeAuraView())
        p.setFrame(stripFrame, display: true)
        #if INTEGRATION
        p.alphaValue = 0
        p.ignoresMouseEvents = true
        #endif
        p.orderFrontRegardless()
        panel = p
    }
}

struct BreathingCabinView: View {
    static let cardSize = NSSize(width: 440, height: 310)
    @ObservedObject var store: DeskStore
    var isPreview: Bool
    var onDismissPreview: (() -> Void)?

    init(
        store: DeskStore,
        isPreview: Bool = false,
        onDismissPreview: (() -> Void)? = nil
    ) {
        self.store = store
        self.isPreview = isPreview
        self.onDismissPreview = onDismissPreview
    }

    private var effectiveSitMinutes: Int {
        isPreview ? max(store.config.sitTargetMinutes + 20, store.sitMinutes) : max(1, store.sitMinutes)
    }

    private var handsOffActive: Bool {
        !store.isResting && store.autoStandProgressSeconds >= 15
    }

    private var handsOffFraction: Double {
        min(1.0, max(0.0, Double(store.autoStandProgressSeconds) / 90.0))
    }

    private var primaryHeadline: String {
        if store.isResting {
            return "休息中 · 剩余 \(countdownLabel(store.restRemaining))"
        }
        if handsOffActive {
            return "已离手 \(store.autoStandProgressSeconds) / 90 秒 · 正在记录"
        }
        return "已连续使用 \(effectiveSitMinutes) 分钟，起来走一走吧"
    }

    private var secondaryGuidance: String {
        store.isResting ? "放下键鼠，继续操作会结束计时" : "离开键鼠 90 秒会自动记录，也可以选择稍后再提醒"
    }

    private var restButtonTitle: String {
        if store.isResting {
            return "结束休息"
        }
        let sec = store.config.restSeconds
        if sec % 60 == 0 {
            return "开始 \(sec / 60) 分钟起身活动"
        }
        return "开始 \(sec) 秒起身活动"
    }

    private var agentBannerText: (text: String, finished: Bool)? {
        if store.activeAgent.busy {
            let name = store.activeAgent.name ?? "Agent"
            return ("⚡ \(name) 正在后台跑活，放心离开屏幕", false)
        }
        if let doneName = store.agentFinishedDuringRest {
            return ("✅ \(doneName) 已跑完任务，活动完刚好验收", true)
        }
        return nil
    }

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.08, blue: 0.10)
                .opacity(0.90)
                .ignoresSafeArea()
                .onTapGesture {
                    if isPreview {
                        onDismissPreview?()
                    }
                }

            cabinCard
                .frame(width: Self.cardSize.width, height: Self.cardSize.height)
        }
        .environment(\.colorScheme, .dark)
    }

    private var cabinCard: some View {
        VStack(spacing: 9) {
            ZStack {
                HStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(store.isResting ? BrandPalette.emerald : Color(red: 0.965, green: 0.635, blue: 0.180))
                            .frame(width: 6.5, height: 6.5)
                        Text(isPreview ? "呼吸休息舱 · 预览" : "呼吸休息舱")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.76))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(.white.opacity(0.08), in: Capsule())

                    Spacer()

                    if isPreview {
                        Button {
                            onDismissPreview?()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.62))
                                .frame(width: 24, height: 24)
                                .background(.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)

                centerAvatar
                    .padding(.top, 6)
            }
            .frame(height: 78)

            VStack(spacing: 5) {
                Text(primaryHeadline)
                    .font(.system(size: 17.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)

                Text(secondaryGuidance)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(red: 0.45, green: 0.91, blue: 0.64))
                    .lineLimit(1)
                    .minimumScaleFactor(0.90)

                if handsOffActive {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(0.12))
                            Capsule()
                                .fill(BrandPalette.emerald)
                                .frame(width: max(8, geo.size.width * handsOffFraction))
                        }
                    }
                    .frame(width: 280, height: 5)
                    .padding(.top, 2)
                }
            }

            VStack(spacing: 7) {
                if let agentInfo = agentBannerText {
                    HStack(spacing: 6) {
                        Text(agentInfo.text)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(
                                agentInfo.finished
                                    ? Color(red: 0.35, green: 0.93, blue: 0.59)
                                    : Color(red: 0.98, green: 0.78, blue: 0.32)
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.88)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        (agentInfo.finished ? BrandPalette.emerald : Color(red: 0.95, green: 0.62, blue: 0.14))
                            .opacity(0.15),
                        in: Capsule()
                    )
                }

                HStack(spacing: 7) {
                    Image(systemName: store.currentTip.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(BrandPalette.darkEmerald)
                    Text(store.currentTip.detail)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Button {
                    if store.isResting {
                        _ = store.completeOrEndRest()
                        if isPreview { onDismissPreview?() }
                    } else {
                        if isPreview { onDismissPreview?() }
                        store.startRest()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: store.isResting ? "checkmark.circle.fill" : "figure.walk")
                            .font(.system(size: 13, weight: .semibold))
                        Text(restButtonTitle)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(BrandPalette.emerald, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    if isPreview {
                        onDismissPreview?()
                    } else {
                        store.snooze(minutes: 15)
                    }
                } label: {
                    Text("紧急赶工，延后 15 分钟")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(.white.opacity(0.11), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(width: Self.cardSize.width, height: Self.cardSize.height)
        .background(
            Color(red: 0.095, green: 0.118, blue: 0.142).opacity(0.98),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var centerAvatar: some View {
        if store.config.mimiMode {
            MimiAvatarView(
                mood: store.isResting ? .charging : .pouting,
                size: 72,
                haptics: false
            ) {
                if !isPreview { store.petInPanel() }
            }
        } else {
            ZStack {
                Circle()
                    .fill(BrandPalette.emerald.opacity(0.16))
                    .frame(width: 72, height: 72)
                Circle()
                    .strokeBorder(BrandPalette.emerald.opacity(0.55), lineWidth: 2)
                    .frame(width: 64, height: 64)
                Image(systemName: store.isResting ? "leaf.fill" : "figure.walk")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(BrandPalette.darkEmerald)
            }
        }
    }
}

@MainActor
final class BreathingCabinController {
    private(set) var panel: NSPanel?
    private(set) var isPreviewing: Bool = false
    var onDismissPreview: (() -> Void)?

    var cardFrame: CGRect? {
        guard let frame = panel?.frame else { return nil }
        let size = BreathingCabinView.cardSize
        return CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    var isVisible: Bool {
        panel != nil
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        isPreviewing = false
    }

    func show(store: DeskStore, isPreview: Bool = false) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        hide()
        isPreviewing = isPreview

        let frame = screen.frame
        let p = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.becomesKeyOnlyIfNeeded = true
        p.hidesOnDeactivate = false
        p.isFloatingPanel = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isReleasedWhenClosed = false
        p.animationBehavior = .alertPanel
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.contentView = NSHostingView(
            rootView: BreathingCabinView(
                store: store,
                isPreview: isPreview
            ) { [weak self] in
                self?.hide()
                self?.onDismissPreview?()
            }
        )
        p.setFrame(frame, display: true)
        #if INTEGRATION
        p.alphaValue = 0
        p.ignoresMouseEvents = true
        #endif
        p.orderFrontRegardless()
        panel = p
    }
}
