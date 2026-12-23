import SwiftUI

extension PondSplash {
    func cue(chain: Int) -> ArcadeAudio.SoundKey {
        if jackpot || litMoon { return jackpot ? .moon : .tide }
        if points > 0 { return .droplet(min(10, max(0, chain - 1))) }
        return blocked ? .pierce : .foam
    }
}

/// Time and disk writes are intentionally independent. The store commits a
/// pass once, holds an in-memory tally, and saves the result at most once.
@MainActor private final class PondController: ObservableObject {
    @Published private(set) var game: MoonPond
    let preview: Bool
    let previousBest: Int
    private var timer: Timer?
    private var tick = 0.0
    private weak var store: DeskStore?

    init(store: DeskStore, sample: MoonPond?, bestBefore: Int?) {
        self.store = store
        preview = sample != nil
        previousBest = bestBefore ?? store.state.pond.best
        game = sample ?? MoonPond(seed: UInt64.random(in: 1...990))
    }
    deinit { timer?.invalidate() }
    private var live: Bool {
        guard let store, !preview, store.panelVisible, store.tab == .rewards, store.allowsArcade else { return false }
        return game.stage == .playing || (game.stage == .ready && store.canFish)
    }
    func start(reduced: Bool) {
        guard live else { return }
        timer?.invalidate()
        game.reduced = reduced
        tick = ProcessInfo.processInfo.systemUptime
        let rate: Double = reduced ? 24 : (game.stage == .ready ? 27 : 60)
        let source = Timer(timeInterval: 1 / rate, repeats: true) { [weak self] sender in
            MainActor.assumeIsolated {
                guard let self else {
                    sender.invalidate()
                    return
                }
                self.step()
            }
        }
        timer = source
        source.tolerance = 0.001
        RunLoop.main.add(source, forMode: .common)
    }
    func stop() {
        guard !preview else { return }
        timer?.invalidate()
        timer = nil
        if game.stage == .playing { store?.endPondRound() }
        ArcadeAudio.quiet()
    }
    private func step() {
        guard live, let store else {
            stop()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        game.advance(now - tick)
        tick = now
        if game.stage == .finished {
            timer?.invalidate()
            timer = nil
            store.endPondRound()
            ArcadeAudio.play(.victoryFanfare, store: store)
        }
    }
    func move(from start: CGPoint, to p: CGPoint) {
        guard live else { return }
        if game.net == nil { game.press(start) }
        game.drag(p)
    }
    func release(_ p: CGPoint) {
        guard live, let store else { return }
        step()
        guard live else { return }
        let ready = game.stage == .ready
        var next = game
        let splash = next.release(at: p) { store.beginPondRound() }
        game = next
        guard let splash else { return }
        if game.stage == .playing {
            store.updatePond(
                score: game.score, caught: game.caught, net: game.largest, chain: game.longestChain, moons: game.moons)
            if ready { start(reduced: game.reduced) }
        }
        ArcadeAudio.play(splash.cue(chain: game.chain), store: store)
        if splash.jackpot || splash.litMoon { HapticEngine.jackpot() } else if splash.points > 0 { HapticEngine.tap() }
    }
}

struct PondStageView: View {
    @ObservedObject var store: DeskStore
    @StateObject private var session: PondController
    @State private var pointer: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme

    init(store: DeskStore, preview: MoonPond?, aim: CGPoint? = nil, bestBefore: Int? = nil) {
        _pointer = State(initialValue: aim)
        self.store = store
        _session = StateObject(wrappedValue: PondController(store: store, sample: preview, bestBefore: bestBefore))
    }
    var body: some View {
        let game = session.game
        let closed = game.stage == .ready && !store.canFish && !session.preview
        let scene = PondScene(
            pond: game, pointer: pointer, best: session.previousBest, closed: closed, book: store.state.pond)
        VStack(spacing: 0) {
            Canvas { c, _ in scene.draw(MSketch(g: c)) }
                .frame(width: 360, height: PondScene.height)
                .overlay(alignment: .bottom) {
                    if !closed && game.stage != .finished && !session.preview {
                        Rectangle().fill(Color.clear)
                            .frame(width: 360, height: MoonPond.pool.height)
                            .contentShape(Rectangle())
                            .onContinuousHover { state in
                                if case .active(let pt) = state { pointer = pt } else { pointer = nil }
                            }
                            .gesture(
                                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                                    .onChanged { session.move(from: $0.startLocation, to: $0.location) }
                                    .onEnded { session.release($0.location) }
                            )
                            .accessibilityLabel("按住画圈，松手收网。点鱼可单捞，避开紫色刺豚。")
                    }
                }
                .accessibilityValue("得分 \(game.score)，还剩 \(Int(ceil(game.remaining))) 秒")
            footer(game, closed: closed)
                .frame(width: 360, height: 62)
        }
        .frame(width: 360, height: 448)
        .onAppear { session.start(reduced: reduced) }
        .onChange(of: store.panelVisible) { _, visible in
            if visible { session.start(reduced: reduced) } else { session.stop() }
        }
        .onChange(of: reduced) { _, value in session.start(reduced: value) }
        .onDisappear { session.stop() }
    }

    @ViewBuilder private func footer(_ game: MoonPond, closed: Bool) -> some View {
        if closed {
            HStack {
                Text("离手休息两分钟，再来捞一局。")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                Spacer()
                action("歇 2 分钟") {
                    store.tab = .today
                    store.startRest(customSeconds: 120)
                }
            }.padding(.top, 7)
        } else if game.stage == .finished {
            HStack {
                if game.moons > 0 && store.state.pond.moons == game.moons {
                    Text("金色小鱼住进鱼缸啦").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.secondary)
                }
                Spacer()
                action("带咪咪回家") { store.tab = .today }
                if game.moons == 0 || store.state.pond.moons != game.moons { Spacer() }
            }.padding(.top, 6)
        } else if game.stage == .ready && game.net == nil {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("按住圈鱼，松手收网").font(.system(size: 15.5, weight: .bold))
                    Text("点一下也能捞，避开紫色刺豚。")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(store.state.pond.welcomeUsed ? "捞到才开局" : "首局免票")
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .foregroundStyle(BrandPalette.accent(scheme))
                    .background(BrandPalette.accent(scheme).opacity(0.09), in: Capsule())
            }.padding(.top, 7)
        } else {
            PondProgress(game: game).padding(.top, 6)
        }
    }
    private func action(_ title: String, _ select: @escaping () -> Void) -> some View {
        Button(action: select) {
            Text(title).font(.system(size: 14, weight: .bold))
                .padding(.horizontal, 24).frame(height: 39)
                .background(Color(ink: 0x156856), in: Capsule()).foregroundStyle(.white)
        }.buttonStyle(.plain)
    }
}

struct PondProgress: View {
    let game: MoonPond
    @Environment(\.colorScheme) private var scheme
    private var message: String {
        let fish = game.selection
        if game.net != nil {
            if game.danger { return "有刺豚，小心破网" }
            if !fish.isEmpty { return "松手捞起 \(fish.count) 条" }
            return "把鱼圈在网里"
        }
        if let recent = game.splashes.last {
            if recent.blocked { return "绕开紫色刺豚" }
            if recent.jackpot { return "月亮鱼到手！" }
            if recent.litMoon { return "月光潮来了！" }
        }
        if game.tide > 0 {
            return game.splashes.last?.jackpot == true || !game.fish.contains(where: { $0.visible && $0.kind == .moon })
                ? "抓紧捞金鱼" : "快捞月亮鱼！"
        }
        if game.chain > 1 { return "\(game.chain) 连捞" }
        return "一网多捞，分数更高"
    }
    var body: some View {
        let active = game.tide > 0
        let accent = active ? Color(ink: scheme == .dark ? 0xFFD983 : 0xBC6419) : BrandPalette.accent(scheme)
        VStack(spacing: 8) {
            HStack {
                Text(message).font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(game.danger ? Color(ink: scheme == .dark ? 0xFF9FA6 : 0xAF2940) : .primary)
                Spacer()
                Text(active ? "月光潮  \(Int(ceil(game.tide))) 秒" : "月光潮  \(game.charge) / \(MoonPond.goal)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(accent)
            }
            if active {
                Capsule().fill(accent.opacity(0.15)).frame(height: 6)
                    .overlay(alignment: .leading) {
                        Capsule().fill(accent).frame(width: 360 * game.tide / MoonPond.tideDuration, height: 6)
                    }
            } else {
                HStack(spacing: 5) {
                    ForEach(0..<MoonPond.goal, id: \.self) { i in
                        Capsule().fill(accent.opacity(i < game.charge ? 1 : 0.18)).frame(height: 6)
                    }
                }
            }
        }
    }
}
