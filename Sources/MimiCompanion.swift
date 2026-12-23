import AppKit
import SwiftUI

enum MimiMood: Equatable {
    case energetic
    case agentWave
    case pouting
    case charging
    case celebrating
    case sleeping
}

extension MimiMood {
    @MainActor
    static func from(store: DeskStore) -> MimiMood {
        if store.atBedtime || store.activeNudge == .bedtime || !store.allowsCompanion { return .sleeping }
        if store.isResting || store.away || (store.awaitingStand && store.autoStandProgressSeconds >= 15) {
            return .charging
        }
        if store.isOverTarget || store.escalation >= .edgeAura || store.activeNudge == .hardLimit {
            return .pouting
        }
        if store.activeAgent.busy || store.activeNudge == .agentWindow || store.agentFinishedDuringRest != nil {
            return .agentWave
        }
        if store.hasTicket && store.justEarnedReward { return .celebrating }
        return .energetic
    }
}

enum HapticEngine {
    private static var isHeadlessTest: Bool {
        #if TESTING || INTEGRATION
            return true
        #else
            return ProcessInfo.processInfo.environment["XIAOXIE_DISABLE_HAPTICS"] == "1"
        #endif
    }

    static func tap() {
        guard !isHeadlessTest else { return }
        performOnMain(.alignment)
    }

    static func purr() {
        guard !isHeadlessTest else { return }
        performOnMain(.levelChange)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.085) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    static func jackpot() {
        guard !isHeadlessTest else { return }
        performOnMain(.generic)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.075) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.155) {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
    }

    private static func performOnMain(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        if Thread.isMainThread {
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        } else {
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }
        }
    }
}

private struct MimiTactileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.86 : 1.0)
    }
}

private enum MimiStyle {
    static let emerald = Color(red: 0.027, green: 0.757, blue: 0.376)
    static let pine = Color(red: 0.022, green: 0.588, blue: 0.298)
    static let darkEmerald = Color(red: 0.125, green: 0.835, blue: 0.455)
    static let warmGold = Color(red: 0.961, green: 0.620, blue: 0.043)
    static let mimiYellow = Color(red: 0.996, green: 0.812, blue: 0.267)
    static let coralAmber = Color(red: 0.886, green: 0.435, blue: 0.114)

    static let tabbyOrange = Color(red: 0.965, green: 0.616, blue: 0.286)
    static let tabbyStripe = Color(red: 0.796, green: 0.388, blue: 0.118)
    static let tabbyOutline = Color(red: 0.580, green: 0.267, blue: 0.067)
    static let tabbyCream = Color(red: 0.992, green: 0.933, blue: 0.871)
    static let tabbyPink = Color(red: 0.976, green: 0.569, blue: 0.553)

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.125, green: 0.142, blue: 0.162)
            : Color.white
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.09)
            : Color(red: 0.06, green: 0.09, blue: 0.16).opacity(0.085)
    }

    static func haloFill(_ mood: MimiMood, scheme: ColorScheme) -> [Color] {
        if scheme == .dark {
            switch mood {
            case .celebrating:
                return [Color(red: 0.30, green: 0.22, blue: 0.08), Color(red: 0.16, green: 0.19, blue: 0.15)]
            case .agentWave, .charging:
                return [Color(red: 0.10, green: 0.25, blue: 0.18), Color(red: 0.14, green: 0.16, blue: 0.19)]
            case .pouting:
                return [Color(red: 0.29, green: 0.17, blue: 0.10), Color(red: 0.17, green: 0.13, blue: 0.13)]
            case .sleeping:
                return [Color(red: 0.22, green: 0.19, blue: 0.12), Color(red: 0.13, green: 0.15, blue: 0.18)]
            case .energetic:
                return [Color(red: 0.27, green: 0.21, blue: 0.10), Color(red: 0.16, green: 0.15, blue: 0.14)]
            }
        } else {
            switch mood {
            case .celebrating:
                return [Color(red: 1.0, green: 0.945, blue: 0.745), Color(red: 0.910, green: 0.988, blue: 0.941)]
            case .agentWave, .charging:
                return [Color(red: 0.902, green: 0.984, blue: 0.933), Color(red: 0.996, green: 0.969, blue: 0.875)]
            case .pouting:
                return [Color(red: 1.0, green: 0.918, blue: 0.824), Color(red: 0.996, green: 0.957, blue: 0.882)]
            case .sleeping:
                return [Color(red: 0.988, green: 0.953, blue: 0.855), Color(red: 0.941, green: 0.953, blue: 0.969)]
            case .energetic:
                return [Color(red: 1.0, green: 0.961, blue: 0.835), Color(red: 0.996, green: 0.925, blue: 0.765)]
            }
        }
    }

    static func haloStroke(_ mood: MimiMood, scheme: ColorScheme) -> Color {
        switch mood {
        case .celebrating:
            return warmGold.opacity(scheme == .dark ? 0.85 : 0.75)
        case .agentWave, .charging:
            return (scheme == .dark ? darkEmerald : emerald).opacity(0.75)
        case .pouting:
            return coralAmber.opacity(0.75)
        case .sleeping:
            return warmGold.opacity(0.45)
        case .energetic:
            return warmGold.opacity(scheme == .dark ? 0.55 : 0.62)
        }
    }

    static func badgeIcon(_ mood: MimiMood) -> String {
        switch mood {
        case .energetic: return "❤️"
        case .agentWave: return "⚡"
        case .pouting: return "💢"
        case .charging: return "⚡"
        case .celebrating: return "✨"
        case .sleeping: return "💤"
        }
    }
}

struct MimiAvatarView: View {
    let mood: MimiMood
    var size: CGFloat = 44
    var interactive: Bool = true
    var haptics: Bool = true
    var onPet: (() -> Void)? = nil

    @Environment(\.colorScheme) private var scheme
    @State private var bounceScale: CGFloat = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var touches = 0
    @State private var heartVisible = false

    private static let cachedMimiImage: NSImage? = resolveMimiImage()

    static func loadMimiImage() -> NSImage? {
        if let cached = cachedMimiImage {
            return cached
        }
        return resolveMimiImage()
    }

    private static func resolveMimiImage() -> NSImage? {
        if let bundleURL = Bundle.main.url(forResource: "mimi", withExtension: "png"),
            let image = NSImage(contentsOf: bundleURL),
            image.isValid
        {
            return image
        }
        #if TESTING || INTEGRATION
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Assets/mimi.png")
        if FileManager.default.fileExists(atPath: cwdURL.path),
            let image = NSImage(contentsOf: cwdURL),
            image.isValid
        {
            return image
        }
        let sourceRootURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Assets/mimi.png")
        if FileManager.default.fileExists(atPath: sourceRootURL.path),
            let image = NSImage(contentsOf: sourceRootURL),
            image.isValid
        {
            return image
        }
        #endif
        return nil
    }

    init(mood: MimiMood, size: CGFloat = 44, interactive: Bool = true, haptics: Bool = true, onPet: (() -> Void)? = nil) {
        self.mood = mood
        self.size = size
        self.interactive = interactive
        self.haptics = haptics
        self.onPet = onPet
    }

    var body: some View {
        Group {
            if interactive {
                Button(action: triggerPet) {
                    avatarCore
                }
                .buttonStyle(MimiTactileButtonStyle())
                .accessibilityLabel("摸摸橘猫咪咪")
            } else {
                avatarCore
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .top) {
            if heartVisible {
                Image(systemName: "heart.fill")
                    .font(.system(size: max(12, size * 0.29), weight: .bold))
                    .foregroundStyle(Color(ink: 0xE83564))
                    .padding(3)
                    .background(Color(ink: 0xFFF9E7), in: Circle())
                    .offset(x: (touches.isMultiple(of: 2) ? -1 : 1) * size * 0.38, y: -size * 0.085)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var avatarCore: some View {
        let pillSide = max(15, round(size * 0.35))
        return ZStack(alignment: .bottomTrailing) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: MimiStyle.haloFill(mood, scheme: scheme),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .strokeBorder(MimiStyle.haloStroke(mood, scheme: scheme), lineWidth: max(1.2, size * 0.034))

                Canvas { c, canvasSize in
                    let f = MSketch(g: c).joint(canvasSize.width / 2, canvasSize.height * 0.54, 0, size / 157)
                    let pose: MimiPose =
                        switch mood {
                        case .sleeping, .charging: .sleeping
                        case .pouting: .bat
                        case .agentWave: .watching
                        case .celebrating: .welcome
                        case .energetic: .curious
                        }
                    MimiDrawing(pose: pose, time: 1).face(f)
                }
                .frame(width: size, height: size)
                .scaleEffect(bounceScale)
            }
            .frame(width: size, height: size)

            ZStack {
                Circle()
                    .fill(MimiStyle.card(scheme))
                Circle()
                    .strokeBorder(MimiStyle.haloStroke(mood, scheme: scheme).opacity(0.6), lineWidth: 1)
                Text(MimiStyle.badgeIcon(mood))
                    .font(.system(size: max(8.5, pillSide * 0.56)))
            }
            .frame(width: pillSide, height: pillSide)
            .offset(x: 2, y: 2)
        }
    }

    private func triggerPet() {
        if haptics { HapticEngine.purr() }
        onPet?()
        touches += 1
        let current = touches
        heartVisible = true
        if !reduce {
            withAnimation(.spring(response: 0.20, dampingFraction: 0.48)) {
                bounceScale = 1.12
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                guard touches == current else { return }
                withAnimation(.spring(response: 0.26, dampingFraction: 0.62)) {
                    bounceScale = 1.0
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) {
            if touches == current { heartVisible = false }
        }
    }
}
