import AppKit
import CoreGraphics
import SwiftUI

// The unbundled test and demo executables use the same metadata as the shipped app.
enum AppIdentity {
    private static let info: [String: Any] = {
        #if TESTING || INTEGRATION
            let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Info.plist")
            guard let data = try? Data(contentsOf: file),
                let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                    as? [String: Any]
            else { preconditionFailure("Missing Info.plist in the source tree") }
            return plist
        #else
            return Bundle.main.infoDictionary ?? [:]
        #endif
    }()

    static let name = info["CFBundleDisplayName"] as? String ?? "休息休息"
    static let version = info["CFBundleShortVersionString"] as? String ?? ""
    static let versionLabel = version.isEmpty ? name : "\(name) \(version)"
}

struct BadgeSpec: Equatable {
    enum Style: Equatable {
        case quietTemplate
        case emeraldPill
        case amberPill
    }
    var style: Style
    var progress: Int  // 0...100 quantized
    var text: String
    var symbol: String?
}

@MainActor
enum MenuBarBadgeRenderer {
    static func makeSpec(store: DeskStore, previewing: Bool) -> BadgeSpec {
        if previewing {
            return BadgeSpec(style: .emeraldPill, progress: 80, text: "趁空 36m", symbol: "bolt.fill")
        }
        if store.isResting {
            return BadgeSpec(
                style: .emeraldPill,
                progress: 100,
                text: countdownLabel(store.restRemaining),
                symbol: "figure.walk"
            )
        }
        if store.focusing {
            return BadgeSpec(
                style: .quietTemplate,
                progress: 0,
                text: store.config.showMenuMinutes ? "专注" : "",
                symbol: "moon.fill"
            )
        }
        if store.activeShield != nil {
            return BadgeSpec(style: .quietTemplate, progress: 0, text: "", symbol: store.activeShield?.symbol)
        }
        if store.isBedtimeOverdue && !store.away {
            return BadgeSpec(style: .amberPill, progress: 100, text: "收工", symbol: "moon.stars.fill")
        }
        if store.pausedUntil != nil {
            return BadgeSpec(
                style: .quietTemplate, progress: 0, text: store.config.showMenuMinutes ? "稍后" : "", symbol: "clock")
        }
        if store.escalation == .edgeAura || store.escalation == .breathingCabin {
            return BadgeSpec(
                style: .amberPill,
                progress: 100,
                text: "起身 \(store.sitMinutes)m",
                symbol: "figure.walk"
            )
        }
        if let nudge = store.activeNudge {
            switch nudge {
            case .agentWindow:
                return BadgeSpec(
                    style: .emeraldPill,
                    progress: 85,
                    text: "趁空 \(store.sitMinutes)m",
                    symbol: "bolt.fill"
                )
            case .bedtime:
                return BadgeSpec(
                    style: .amberPill,
                    progress: 100,
                    text: "收工",
                    symbol: "moon.stars.fill"
                )
            case .naturalPause, .hardLimit:
                return BadgeSpec(
                    style: .amberPill,
                    progress: 100,
                    text: "起身 \(store.sitMinutes)m",
                    symbol: "figure.walk"
                )
            }
        }
        if store.isOverTarget {
            return BadgeSpec(
                style: .amberPill,
                progress: 100,
                text: "起身 \(store.sitMinutes)m",
                symbol: "figure.walk"
            )
        }
        if store.away {
            return BadgeSpec(
                style: .quietTemplate,
                progress: 0,
                text: store.config.showMenuMinutes ? "离席" : "",
                symbol: "pause.fill"
            )
        }

        let target = Double(max(1, store.config.sitTargetMinutes * 60))
        let pct = min(100, max(0, Int((Double(store.sitSeconds) / target * 100).rounded())))
        let label = store.config.showMenuMinutes ? "\(store.sitMinutes)m" : ""
        let shieldSym = store.activeShield == .microphone ? "mic.fill" : nil
        return BadgeSpec(style: .quietTemplate, progress: pct, text: label, symbol: shieldSym)
    }

    static func render(_ spec: BadgeSpec) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let isPill = spec.style != .quietTemplate
        let textColor: NSColor = isPill ? .white : .black
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
        ]
        let attrStr = NSAttributedString(string: spec.text, attributes: attrs)
        let textSize = spec.text.isEmpty ? .zero : attrStr.size()

        let height: CGFloat = 20
        let hPad: CGFloat = isPill ? 7.5 : 3.0
        let iconSpace: CGFloat = 14.0
        let gap: CGFloat = spec.text.isEmpty ? 0 : 4.5
        let width = ceil(hPad * 2 + iconSpace + gap + textSize.width)

        let image = NSImage(size: NSSize(width: max(20, width), height: height), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setShouldAntialias(true)

            if isPill {
                let pillRect = rect.insetBy(dx: 0.5, dy: 0.5)
                let pillPath = NSBezierPath(
                    roundedRect: pillRect,
                    xRadius: pillRect.height / 2,
                    yRadius: pillRect.height / 2
                )
                switch spec.style {
                case .emeraldPill:
                    NSColor(srgbRed: 0.027, green: 0.715, blue: 0.360, alpha: 1.0).setFill()
                    pillPath.fill()
                case .amberPill:
                    NSColor(srgbRed: 0.875, green: 0.505, blue: 0.088, alpha: 1.0).setFill()
                    pillPath.fill()
                case .quietTemplate:
                    break
                }
            }

            let iconCenter = CGPoint(x: hPad + iconSpace / 2, y: rect.midY)
            if let sym = spec.symbol,
                let sf = NSImage(systemSymbolName: sym, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
            {
                let tinted = NSImage(size: sf.size, flipped: false) { r in
                    sf.draw(in: r)
                    textColor.set()
                    r.fill(using: .sourceAtop)
                    return true
                }
                let s = tinted.size
                tinted.draw(
                    in: NSRect(
                        x: iconCenter.x - s.width / 2,
                        y: iconCenter.y - s.height / 2,
                        width: s.width,
                        height: s.height
                    )
                )
            } else {
                let radius: CGFloat = 5.4
                let lineW: CGFloat = 1.85
                ctx.setLineWidth(lineW)
                ctx.setStrokeColor(textColor.withAlphaComponent(0.26).cgColor)
                ctx.addArc(center: iconCenter, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
                ctx.strokePath()

                if spec.progress > 0 {
                    let frac = CGFloat(spec.progress) / 100.0
                    let start: CGFloat = .pi / 2
                    let end = start - frac * (.pi * 2)
                    ctx.setLineCap(.round)
                    ctx.setStrokeColor(textColor.cgColor)
                    ctx.addArc(center: iconCenter, radius: radius, startAngle: start, endAngle: end, clockwise: true)
                    ctx.strokePath()
                } else {
                    ctx.setFillColor(textColor.withAlphaComponent(0.65).cgColor)
                    ctx.fillEllipse(in: CGRect(x: iconCenter.x - 1.4, y: iconCenter.y - 1.4, width: 2.8, height: 2.8))
                }
            }

            if !spec.text.isEmpty {
                let textX = hPad + iconSpace + gap
                let textY = (rect.height - textSize.height) / 2 - 0.3
                attrStr.draw(at: NSPoint(x: textX, y: textY))
            }
            return true
        }
        image.isTemplate = !isPill
        return image
    }
}

enum FloatingCardMode: Equatable {
    case nudge(previewReason: NudgeReason? = nil)
    case rest

    var preferredSize: NSSize {
        switch self {
        case .nudge:
            return NSSize(width: 368, height: 124)
        case .rest:
            return NSSize(width: 368, height: 82)
        }
    }
}

struct FloatingCardView: View {
    @ObservedObject var store: DeskStore
    var explicitMode: FloatingCardMode?
    var onClose: () -> Void

    init(
        store: DeskStore,
        mode: FloatingCardMode,
        onClose: @escaping () -> Void = {}
    ) {
        self.store = store
        self.explicitMode = mode
        self.onClose = onClose
    }

    private var resolvedMode: FloatingCardMode {
        if let explicitMode {
            if case .nudge(let preview) = explicitMode, preview == nil, store.isResting {
                return .rest
            }
            return explicitMode
        }
        if store.isResting {
            return .rest
        }
        return .nudge(previewReason: nil)
    }

    var body: some View {
        Group {
            switch resolvedMode {
            case .rest:
                restCard
            case .nudge(let previewReason):
                nudgeCard(previewReason: previewReason)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private func mimiMood(for reason: NudgeReason) -> MimiMood {
        switch reason {
        case .agentWindow:
            return .agentWave
        case .bedtime:
            return .sleeping
        case .hardLimit:
            return .pouting
        case .naturalPause:
            return store.isOverTarget ? .pouting : .energetic
        }
    }

    private func nudgeCard(previewReason: NudgeReason?) -> some View {
        let reason = previewReason ?? store.activeNudge ?? .agentWindow
        let isWarn = reason == .hardLimit || reason == .bedtime
        let badgeColor =
            isWarn
            ? Color(red: 0.96, green: 0.63, blue: 0.18)
            : Color(red: 0.13, green: 0.85, blue: 0.46)
        let headline =
            previewReason != nil
            ? "Claude 正在跑任务，趁空起来走走"
            : store.cardHeadline(for: reason)
        let subline =
            previewReason != nil
            ? "连续使用 36 分钟 · \(store.currentTip.detail)"
            : store.cardSubline(for: reason)
        let restLabel =
            store.config.restSeconds % 60 == 0
            ? "起身 \(store.config.restSeconds / 60) 分钟"
            : "起身 \(store.config.restSeconds) 秒"
        let handsOffProgress = store.awaitingStand && store.autoStandProgressSeconds >= 15

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(
                        systemName: reason == .agentWindow
                            ? "bolt.fill"
                            : (reason == .bedtime ? "moon.stars.fill" : "figure.walk")
                    )
                    .font(.system(size: 10, weight: .bold))
                    Text(reason.badgeText)
                        .font(.system(size: 10.5, weight: .bold))
                }
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(badgeColor.opacity(0.16), in: Capsule())

                if reason != .bedtime {
                    Text(
                        handsOffProgress
                            ? "已离手 \(store.autoStandProgressSeconds)/\(store.handsOffGoal) 秒"
                            : "离开键鼠 \(store.handsOffGoal) 秒自动记录"
                    )
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(
                        handsOffProgress
                            ? Color(red: 0.35, green: 0.93, blue: 0.59)
                            : .white.opacity(0.64)
                    )
                    .lineLimit(1)
                }

                Spacer(minLength: 2)

                Button {
                    if previewReason != nil {
                        onClose()
                    } else {
                        store.dismissNudge()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                if store.config.mimiMode {
                    MimiAvatarView(mood: mimiMood(for: reason), size: 40, haptics: false) {
                        if previewReason == nil { store.petInPanel() }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(headline)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.86)

                    Text(subline)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                if reason != .bedtime {
                    Button {
                        if previewReason != nil { onClose() }
                        store.startRest()
                    } label: {
                        Text(restLabel)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .frame(height: 26)
                            .background(BrandPalette.emerald, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    if previewReason != nil {
                        onClose()
                    } else if reason == .bedtime {
                        store.muteBedtimeTonight()
                    } else {
                        store.snooze(minutes: 10)
                    }
                } label: {
                    Text(reason == .bedtime ? "今晚不再提醒" : "延后 10 分钟")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .background(.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                if store.config.mimiMode && reason != .bedtime {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("起来走走")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color(red: 0.96, green: 0.75, blue: 0.25))
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .frame(width: 368, height: 124)
        .background(
            Color(red: 0.082, green: 0.102, blue: 0.120).opacity(0.97),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.13), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var restCard: some View {
        let total = Double(max(1, store.config.restSeconds))
        let frac = min(1.0, max(0.0, Double(store.restRemaining) / total))

        return HStack(spacing: 11) {
            if store.config.mimiMode {
                MimiAvatarView(mood: .charging, size: 40, haptics: false) {
                    store.petInPanel()
                }
            } else {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.14), lineWidth: 3.5)
                    Circle()
                        .trim(from: 0, to: frac)
                        .stroke(BrandPalette.emerald, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(countdownLabel(store.restRemaining))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if store.config.mimiMode {
                        Text(countdownLabel(store.restRemaining))
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 0.35, green: 0.93, blue: 0.59))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(BrandPalette.emerald.opacity(0.18), in: Capsule())
                    }

                    if let doneAgent = store.agentFinishedDuringRest {
                        Text("\(doneAgent) 已完成")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(red: 0.35, green: 0.93, blue: 0.59))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(BrandPalette.emerald.opacity(0.16), in: Capsule())
                            .lineLimit(1)
                    } else {
                        Text("离开椅子活动一下")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                }

                Text(
                    store.agentFinishedDuringRest != nil
                        ? "回来后再看结果，可以安心走走"
                        : store.currentTip.detail
                )
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.88)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 5) {
                Button {
                    _ = store.completeOrEndRest()
                } label: {
                    Text("结束")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 23)
                        .background(BrandPalette.emerald, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    onClose()
                } label: {
                    Text("收起")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.60))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .frame(width: 368, height: 82)
        .background(
            Color(red: 0.082, green: 0.102, blue: 0.120).opacity(0.97),
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(.white.opacity(0.13), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

}

@MainActor
final class FloatingNudgeController {
    private(set) var panel: NSPanel?
    private(set) var activeMode: FloatingCardMode?
    private var autoHideTimer: Timer?
    var onDismissPreview: (() -> Void)?

    var isPreviewing: Bool {
        if case .nudge(.some) = activeMode { return true }
        return false
    }

    private func dismiss() {
        let preview = isPreviewing
        hide()
        if preview { onDismissPreview?() }
    }

    func avoidMimi(_ frame: CGRect) {
        guard let panel, let screen = panel.screen,
              panel.frame.intersects(frame.insetBy(dx: -10, dy: -10)) else { return }
        let floor = MimiFloor(id: 0, visible: screen.visibleFrame, size: panel.frame.size)
        let destination = floor.avoiding(frame, frame: panel.frame, cursor: NSEvent.mouseLocation)
        if destination != panel.frame { panel.setFrame(destination, display: false) }
    }

    func hide() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        activeMode = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func show(store: DeskStore, previewReason: NudgeReason? = nil) {
        let mode: FloatingCardMode =
            (store.isResting && previewReason == nil)
            ? .rest
            : .nudge(previewReason: previewReason)
        let duration: TimeInterval? = (mode == .rest) ? nil : (previewReason != nil ? 10.0 : 18.0)
        present(
            store: store,
            mode: mode,
            avoidCursor: previewReason == nil,
            autoHideAfter: duration
        )
    }

    private func present(
        store: DeskStore,
        mode: FloatingCardMode,
        avoidCursor: Bool,
        autoHideAfter: TimeInterval?
    ) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        hide()

        let size = mode.preferredSize
        let visible = screen.visibleFrame
        let x = visible.maxX - size.width - 16
        var y = visible.maxY - size.height - 12

        let candidate = NSRect(origin: NSPoint(x: x, y: y), size: size)
        if avoidCursor && candidate.insetBy(dx: -16, dy: -16).contains(NSEvent.mouseLocation) {
            y = max(visible.minY + 24, y - size.height - 20)
        }
        let frame = NSRect(origin: NSPoint(x: x, y: y), size: size)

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
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        p.animationBehavior = .utilityWindow
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.contentView = NSHostingView(
            rootView: FloatingCardView(
                store: store,
                mode: mode
            ) { [weak self] in
                self?.dismiss()
            }
        )
        p.setFrame(frame, display: true)
        #if INTEGRATION
            p.alphaValue = 0
            p.ignoresMouseEvents = true
        #endif
        p.orderFrontRegardless()
        self.panel = p
        self.activeMode = mode

        if let duration = autoHideAfter {
            autoHideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismiss() }
            }
        }
    }
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    static let panelSize = NSSize(width: 392, height: 516)

    let store: DeskStore
    var sensor: EnvironmentSensing
    var statusItem: NSStatusItem!
    let popover = NSPopover()
    let hud = FloatingNudgeController()
    let desktop = DesktopMimiController()
    private let agentLink = MimiAgentLink()
    private let quotaLink = MimiQuotaLink()
    let edgeAura = AmbientEdgeAuraController()
    let cabin = BreathingCabinController()
    var hotKeys: HotKeyManager!
    var sampleTimer: Timer?

    private var sleepReasons = Set<String>()
    private var lastBadgeSpec: BadgeSpec?
    private weak var lastCabin: NSPanel?
    private var fallbackWindow: NSWindow?
    private var timerIsFast: Bool?
    private var launched = false

    init(store: DeskStore, sensor: EnvironmentSensing = LiveEnvironmentSensor()) {
        self.store = store
        self.sensor = sensor
        super.init()
        self.hotKeys = HotKeyManager(store: store)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        #if !INTEGRATION
            statusItem.autosaveName = "XiaoXieStatusItemV2"
        #endif
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
            button.setAccessibilityLabel(AppIdentity.name)
        }

        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentSize = Self.panelSize
        popover.contentViewController = NSHostingController(
            rootView: PanelHost(store: store, panel: makeRootPanelView())
        )

        #if !INTEGRATION
            store.onRefreshQuota = { [weak self] in
                guard let self else { return }
                self.quotaLink.poll(self.store, force: true)
            }
        #endif
        hud.onDismissPreview = { [weak self] in
            self?.syncDesktop()
            self?.refreshStatusItem()
            self?.refreshTimerCadence()
        }
        cabin.onDismissPreview = hud.onDismissPreview
        store.onUpdateUI = { [weak self] in
            guard let self else { return }
            if !self.store.mayInterrupt || (!self.store.config.useFloatingCard && !self.hud.isPreviewing) {
                self.hud.hide()
            }
            #if !INTEGRATION
                self.agentLink.poll(self.store)
                self.quotaLink.poll(self.store)
            #endif
            self.syncDesktop()
            self.refreshStatusItem()
            self.hotKeys.sync(enabled: self.store.config.enableHotKeys)
            self.refreshTimerCadence()
        }
        store.onShowCard = { [weak self] _ in
            guard let self else { return }
            guard self.store.config.useFloatingCard, self.store.mayInterrupt,
                !self.popover.isShown,
                self.fallbackWindow?.isVisible != true,
                self.sleepReasons.isEmpty,
                self.store.escalation != .breathingCabin
            else { return }
            self.hud.show(store: self.store)
        }
        store.onHideCard = { [weak self] in
            guard let self else { return }
            self.hud.hide()
        }
        store.onRestStateChanged = { [weak self] resting in
            guard let self else { return }
            if resting {
                self.edgeAura.hide()
                if !self.cabin.isPreviewing {
                    self.cabin.hide()
                }
            }
            self.refreshTimerCadence()
            self.refreshStatusItem()
        }
        store.onEscalationChanged = { [weak self] level in
            guard let self else { return }
            self.applyEscalation(level)
            self.refreshTimerCadence()
            self.refreshStatusItem()
        }
        store.onCallMimi = { [weak self] in self?.summonMimi() }

        hotKeys.sync(enabled: store.config.enableHotKeys)
        registerSystemObservers()
        pollOnce()
        applyEscalation(store.escalation)
        refreshTimerCadence()
        launched = true

        #if INTEGRATION
            runIntegrationSuite(self)
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        sampleTimer?.invalidate()
        hotKeys.unregister()
        desktop.hide()
        hud.hide()
        edgeAura.hide()
        cabin.hide()
        store.endPondRound()
        store.save(force: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        #if INTEGRATION
            preconditionFailure("The hidden test app received an activation event")
        #else
            if store.tab == .settings { store.refreshLogin() }
        #endif
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if launched && !popover.isShown {
            presentPanel(forceWindow: true)
        }
        return false
    }

    private func makeRootPanelView() -> RootPanelView {
        RootPanelView(
            store: store,
            onPreviewCard: { [weak self] in
                self?.triggerPreview()
            },
            onPreviewCabin: { [weak self] in
                self?.previewCabin()
            }
        )
    }

    private func syncDesktop(summon: Bool = false) {
        desktop.previewLevel = cabin.isPreviewing ? .breathingCabin : (hud.isPreviewing ? .gentleCard : nil)
        desktop.cabinCard = cabin.cardFrame
        let invitation = store.standInvitation != nil || desktop.previewLevel != nil
        let covered = !sleepReasons.isEmpty || (!invitation && (cabin.isVisible || hud.panel != nil))
        desktop.sync(store, covered: covered, summon: summon)
        if invitation, let pet = desktop.panel {
            hud.avoidMimi(desktop.invitationBounds ?? pet.frame)
            // A real cabin covers the whole display. Both panels are floating,
            // so order the pet above it just once, without making either key.
            if let panel = cabin.panel, lastCabin !== panel { pet.orderFrontRegardless() }
        }
        lastCabin = cabin.panel
    }

    private func summonMimi() {
        popover.performClose(nil)
        fallbackWindow?.orderOut(nil)
        store.panelVisible = false
        pollOnce()
        syncDesktop(summon: true)
        refreshTimerCadence()
    }

    private var needsFastTimer: Bool {
        desktop.visible || store.panelVisible || store.isResting || store.awaitingStand
            || store.escalation == .breathingCabin
    }

    private func refreshTimerCadence() {
        let fast = needsFastTimer
        guard timerIsFast != fast else { return }
        configureTimer(fast: fast)
    }

    private func configureTimer(fast: Bool) {
        sampleTimer?.invalidate()
        timerIsFast = fast
        #if INTEGRATION
            return
        #else
            let interval: TimeInterval = fast ? 1.0 : 5.0
            let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.pollOnce() }
            }
            t.tolerance = fast ? 0.1 : 0.6
            RunLoop.main.add(t, forMode: .common)
            sampleTimer = t
        #endif
    }

    private func applyEscalation(_ level: EscalationLevel) {
        guard sleepReasons.isEmpty else {
            edgeAura.hide()
            cabin.hide()
            return
        }
        switch level {
        case .none, .gentleCard:
            edgeAura.hide()
            if !cabin.isPreviewing {
                cabin.hide()
            }
        case .edgeAura:
            if !cabin.isPreviewing {
                cabin.hide()
            }
            edgeAura.show(store: store)
        case .breathingCabin:
            edgeAura.hide()
            hud.hide()
            popover.performClose(nil)
            cabin.show(store: store, isPreview: false)
        }
    }

    private func registerSystemObservers() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(handleSleepEvent(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(
            self, selector: #selector(handleSleepEvent(_:)), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(
            self, selector: #selector(handleSleepEvent(_:)), name: NSWorkspace.sessionDidResignActiveNotification,
            object: nil)

        ws.addObserver(self, selector: #selector(handleWakeEvent(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(
            self, selector: #selector(handleWakeEvent(_:)), name: NSWorkspace.screensDidWakeNotification, object: nil)
        ws.addObserver(
            self, selector: #selector(handleWakeEvent(_:)), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil
        )

        let dist = DistributedNotificationCenter.default()
        dist.addObserver(
            self, selector: #selector(handleScreenLocked), name: NSNotification.Name("com.apple.screenIsLocked"), object: nil
        )
        dist.addObserver(
            self, selector: #selector(handleScreenUnlocked), name: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil)
    }

    @objc func handleSleepEvent(_ note: Notification) {
        if note.name == NSWorkspace.willSleepNotification { sleepReasons.insert("sleep") }
        if note.name == NSWorkspace.screensDidSleepNotification { sleepReasons.insert("screen") }
        if note.name == NSWorkspace.sessionDidResignActiveNotification { sleepReasons.insert("session") }
        popover.performClose(nil)
        fallbackWindow?.orderOut(nil)
        hud.hide()
        edgeAura.hide()
        cabin.hide()
        desktop.hide()
        store.panelVisible = false
        store.setSystemSleeping(true, at: Date())
    }

    @objc func handleWakeEvent(_ note: Notification) {
        if note.name == NSWorkspace.didWakeNotification { sleepReasons.remove("sleep") }
        if note.name == NSWorkspace.screensDidWakeNotification { sleepReasons.remove("screen") }
        if note.name == NSWorkspace.sessionDidBecomeActiveNotification { sleepReasons.remove("session") }
        if sleepReasons.isEmpty {
            store.setSystemSleeping(false, at: Date())
            pollOnce()
            applyEscalation(store.escalation)
        }
    }

    @objc func handleScreenLocked() {
        sleepReasons.insert("lock")
        popover.performClose(nil)
        fallbackWindow?.orderOut(nil)
        hud.hide()
        edgeAura.hide()
        cabin.hide()
        desktop.hide()
        store.panelVisible = false
        store.setSystemSleeping(true, at: Date())
    }

    @objc func handleScreenUnlocked() {
        sleepReasons.remove("lock")
        if sleepReasons.isEmpty {
            store.setSystemSleeping(false, at: Date())
            pollOnce()
            applyEscalation(store.escalation)
        }
    }

    func pollOnce() {
        guard sleepReasons.isEmpty else { return }
        let now = Date()
        let idle = sensor.idleSeconds()
        let shield = sensor.shieldReason()
        let agent = store.config.useAgentWindow ? sensor.agentPulse(now: now, idleSeconds: idle) : .idle
        store.sample(now: now, idle: idle, agent: agent, shield: shield)
        #if !INTEGRATION
            agentLink.poll(store)
        #endif
    }

    func refreshStatusItem() {
        guard let button = statusItem?.button else { return }
        let spec = MenuBarBadgeRenderer.makeSpec(store: store, previewing: hud.isPreviewing)
        if spec != lastBadgeSpec {
            button.image = MenuBarBadgeRenderer.render(spec)
            lastBadgeSpec = spec
        }
        let tip: String
        if store.isResting {
            tip = "\(AppIdentity.name) · 休息剩余 \(countdownLabel(store.restRemaining))"
        } else if store.focusing {
            tip = "\(AppIdentity.name) · 专注静音至 \(store.focusEndText)"
        } else if store.isBedtimeOverdue {
            tip = "\(AppIdentity.name) · 到收工时间了"
        } else {
            tip = "\(AppIdentity.name) · 连续使用 \(store.sitMinutes) 分钟 · 今日休息 \(store.todayStats.standCount)/\(store.config.dailyStandGoal) 次"
        }
        if button.toolTip != tip {
            button.toolTip = tip
        }
    }

    private func preparePreview() {
        popover.performClose(nil)
        fallbackWindow?.orderOut(nil)
        store.panelVisible = false
        hud.hide()
        if cabin.isPreviewing { cabin.hide() }
    }

    func triggerPreview() {
        preparePreview()
        hud.show(store: store, previewReason: .agentWindow)
        syncDesktop()
        refreshStatusItem()
        refreshTimerCadence()
    }

    func previewCabin() {
        preparePreview()
        cabin.show(store: store, isPreview: true)
        syncDesktop()
        refreshStatusItem()
        refreshTimerCadence()
    }

    func openRewardsPanel() {
        guard store.allowsArcade else { return }
        hud.hide()
        store.tab = .rewards
        presentPanel(forceWindow: false)
    }

    @objc func handleStatusClick(_ sender: Any?) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            popover.performClose(nil)
            let menu = buildContextMenu()
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            if store.tab == .rewards && !store.allowsArcade { store.tab = .today }
            presentPanel(forceWindow: false)
        }
    }

    func presentPanel(forceWindow: Bool) {
        guard let button = statusItem.button else { return }
        pollOnce()
        if !store.isResting {
            hud.hide()
        }
        if cabin.isPreviewing {
            cabin.hide()
        }
        store.panelVisible = true
        syncDesktop()
        refreshTimerCadence()
        NSApp.activate()

        if forceWindow || button.window?.screen == nil || !statusItem.isVisible {
            if fallbackWindow == nil {
                let win = NSWindow(
                    contentRect: NSRect(origin: .zero, size: Self.panelSize),
                    styleMask: [.titled, .closable],
                    backing: .buffered,
                    defer: false
                )
                win.title = AppIdentity.name
                win.isReleasedWhenClosed = false
                win.delegate = self
                win.contentView = NSHostingView(rootView: PanelHost(store: store, panel: makeRootPanelView()))
                win.center()
                fallbackWindow = win
            }
            fallbackWindow?.makeKeyAndOrderFront(nil)
            return
        }

        fallbackWindow?.orderOut(nil)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { panelClosed() }

    func windowWillClose(_ notification: Notification) { panelClosed() }

    private func panelClosed() {
        store.panelVisible = false
        store.tab = .today
        store.save(force: true)
        syncDesktop()
        refreshTimerCadence()
    }

    func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        func item(_ title: String, tag: Int) {
            let m = NSMenuItem(title: title, action: #selector(handleMenuAction(_:)), keyEquivalent: "")
            m.target = self
            m.tag = tag
            menu.addItem(m)
        }

        item("打开\(AppIdentity.name)", tag: 1)
        if store.config.mimiMode {
            if store.mayPositionMimi {
                item("调整咪咪的位置", tag: 5)
            } else if store.config.desktopMode != .off && store.canPlayWithMimi, let call = desktop.callTitle {
                item(call, tag: 5)
            }
            if store.config.desktopMode != .off {
                if store.config.desktopSpot != nil { item("让咪咪回到底边", tag: 7) }
                item(store.config.passThrough ? "恢复桌面拖动" : "开启点击穿透", tag: 8)
            }
            item(store.config.desktopMode == .off ? "显示桌面咪咪" : "隐藏桌面咪咪", tag: 6)
            store.addAgentMenu(to: menu)
            store.addQuotaMenu(to: menu)
        }
        if store.canFish { item("咪咪捞月", tag: 4) }
        if store.isResting {
            item("结束当前休息", tag: 11)
            item("取消休息", tag: 12)
        } else if !store.focusing {
            let restText =
                store.config.restSeconds % 60 == 0
                ? "立即起身活动 \(store.config.restSeconds / 60) 分钟"
                : "立即起身活动 \(store.config.restSeconds) 秒"
            item(restText, tag: 10)
        }
        menu.addItem(.separator())

        if store.focusing {
            item("恢复提醒", tag: 0)
        } else {
            item("专注 30 分钟", tag: 30)
            item("专注 1 小时", tag: 60)
            item("专注 2 小时", tag: 120)
            item("今天不再提醒", tag: -1)
        }
        menu.addItem(.separator())
        item("偏好设置…", tag: 2)
        item("退出\(AppIdentity.name)", tag: 3)
        return menu
    }

    @objc func handleMenuAction(_ sender: NSMenuItem) {
        switch sender.tag {
        case 1:
            DispatchQueue.main.async {
                self.store.tab = .today
                self.presentPanel(forceWindow: false)
            }
        case 2:
            DispatchQueue.main.async {
                self.store.tab = .settings
                self.presentPanel(forceWindow: false)
            }
        case 3:
            NSApp.terminate(nil)
        case 4:
            DispatchQueue.main.async {
                self.openRewardsPanel()
            }
        case 5:
            summonMimi()
        case 6:
            store.updateConfig { $0.toggleDesktop() }
        case 7:
            desktop.returnToEdge(store)
        case 8:
            store.updateConfig { $0.passThrough.toggle() }
        case 10:
            store.startRest()
        case 11:
            _ = store.completeOrEndRest()
        case 12:
            store.cancelRest()
        default:
            store.setFocus(minutes: sender.tag)
        }
    }
}

#if !TESTING
    @main
    struct XiaoXieMain {
        @MainActor static func main() {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            #if INTEGRATION
                let folder = FileManager.default.temporaryDirectory
                    .appendingPathComponent("XiaoXieV2Checks-\(UUID().uuidString)", isDirectory: true)
            #else
                let folder = DeskStore.defaultFolder
            #endif
            #if INTEGRATION
                let controller = AppController(store: DeskStore(folder: folder), sensor: MockEnvironmentSensor())
            #else
                let controller = AppController(store: DeskStore(folder: folder))
            #endif
            app.delegate = controller
            withExtendedLifetime(controller) {
                app.run()
            }
        }
    }
#endif
