import SwiftUI

struct RoomSurface: View, Equatable {
    let art: MimiRoomArt
    var body: some View {
        Canvas { c, size in art.room(MSketch(g: c).joint(0, 0, 0, size.width / 360)) }
            .accessibilityHidden(true)
    }
}

/// This transparent reference view never receives input. It has the exact
/// bounds and orientation of the artwork, including inside a status popover.
private struct RoomClock: NSViewRepresentable {
    var track: Bool
    var reduced: Bool
    var advance: (Date, CGPoint?) -> Void

    final class Plane: NSView {
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        var advance: ((Date, CGPoint?) -> Void)?
        var track = false
        var reduced = false
        private var timer: Timer?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            schedule()
        }

        func schedule() {
            timer?.invalidate()
            timer = nil
            guard window != nil, advance != nil, !reduced || track else { return }
            let period = reduced ? 1.0 / 12 : (track ? 1.0 / 30 : 1.0 / 15)
            let timer = Timer(timeInterval: period, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, window.isVisible, !self.isHiddenOrHasHiddenAncestor else {
                        return
                    }
                    let point = self.track ? self.convert(window.mouseLocationOutsideOfEventStream, from: nil) : nil
                    self.advance?(Date(), point)
                }
            }
            timer.tolerance = period * 0.12
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func makeNSView(context: Context) -> Plane { Plane() }
    func updateNSView(_ view: Plane, context: Context) {
        let restart = view.advance == nil || view.track != track || view.reduced != reduced
        view.advance = advance
        view.track = track
        view.reduced = reduced
        if restart { view.schedule() }
    }
    static func dismantleNSView(_ view: Plane, coordinator: ()) {
        view.advance = nil
        view.schedule()
    }
}

struct LivingMimi: View {
    let art: MimiRoomArt
    let moment: MimiMoment
    var animate = true
    var tracking = false
    var interaction = MimiInteraction()
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var clock = Date()
    @State private var sight = MimiSight()
    @State private var movement = MimiMovement()
    @State private var stance: MimiBlend?

    private func advance(_ date: Date, _ point: CGPoint?) {
        let play = interaction.frame(at: date, game: art.game, reduced: reduce)
        let pose = play.active ? MimiPose.watching : moment.pose
        if !reduce {
            stance = movement.sample(
                pose, at: date.timeIntervalSinceReferenceDate,
                age: date.timeIntervalSince(moment.began))
        }
        let toy = reduce ? nil : stance?.toy(game: art.game)
        if let focus = play.heldItem ?? toy ?? point {
            var center = play.focus
            if !play.active {
                let blend = !reduce ? stance ?? MimiBlend(pose) : MimiBlend(pose)
                center.x += (art.tree ? 141 * blend[.climb] : 0) - 34 * blend[.stretch] - 40 * blend[.flop]
                center.x += (art.bed ? 70 : -30) * blend[.sleeping]
                center.y += (art.tree ? -58 * blend[.climb] : 0) + 41 * blend[.stretch] + 42 * blend[.flop]
                center.y += (art.bed ? 32 : 49) * blend[.sleeping]
            }
            let delta = CGPoint(x: focus.x - center.x, y: focus.y - center.y)
            var next = sight
            next.follow(delta, radius: 54, at: date, reduced: reduce)
            if !reduce || next.eyes != sight.eyes || next.head != sight.head { sight = next }
        }
        if !reduce { clock = date }
    }

    private var drawing: MimiDrawing {
        let now = animate ? max(clock, moment.began) : moment.began.addingTimeInterval(1.15)
        let play = tracking ? interaction.frame(at: now, game: art.game, reduced: reduce) : MimiPlayFrame()
        let pose: MimiPose = play.active ? .watching : moment.pose
        return MimiDrawing(
            pose: pose, time: animate ? now.timeIntervalSinceReferenceDate : 1.2,
            elapsed: now.timeIntervalSince(moment.began), gaze: tracking ? sight.eyes : .zero,
            reduced: reduce, headDirection: tracking ? sight.head : .zero, play: play, dimLight: art.night,
            slowBlink: tracking && !play.active && !reduce ? sight.slowBlink : 0,
            performance: animate && !reduce ? stance : nil, shoulderDirection: tracking ? sight.shoulders : .zero)
    }

    var body: some View {
        let cat = drawing
        let mark = cat.play.heldItem == nil ? moment.touchIndex : 0
        ZStack {
            RoomSurface(art: art).equatable()
            Canvas { c, size in
                art.action(MSketch(g: c).joint(0, 0, 0, size.width / 360), cat: cat, touchIndex: mark)
            }
            .accessibilityHidden(true)
        }
        .background {
            if animate {
                RoomClock(track: tracking, reduced: reduce, advance: advance)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
    }
}

struct MimiHomeView: View {
    @ObservedObject var store: DeskStore
    var sceneOverride: MimiMoment? = nil
    @State private var interaction = MimiInteraction()
    @State private var stroke = MimiStroke()
    @State private var consumed: MimiItem?
    @State private var hovered: MimiItem?
    @State private var showingAlbum = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var accent: Color { scheme == .dark ? Color(ink: 0x76DDB9) : Color(ink: 0x126959) }
    private var goals: Int { store.config.dailyStandGoal }
    private var rests: Int { store.todayStats.standCount }
    private var game: Bool { store.config.arcadeEnabled && store.allowsArcade }

    var body: some View {
        if showingAlbum {
            MimiAlbum(store: store) { showingAlbum = false }
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                // A scheduled tick can predate the very click that invalidated this view.
                let moment = sceneOverride ?? store.expression(at: Date())
                VStack(spacing: 10) {
                    room(moment)
                    rhythm(moment)
                    actions
                }
                .frame(width: 360, height: 448, alignment: .top)
            }
        }
    }

    @ViewBuilder private func room(_ moment: MimiMoment) -> some View {
        let life = store.state.life
        let target = petTarget(moment.pose)
        let art = MimiRoomArt(
            light: MimiLight.at(store.now), minutes: store.roomMinutes, box: life.hasBox,
            bed: life.hasBed, tree: life.hasTree, meal: store.availableMeals > 0,
            game: game, ticket: store.canFish, keepsake: store.state.pond.moons > 0)
        ZStack(alignment: .topLeading) {
            LivingMimi(
                art: art, moment: moment, animate: store.panelVisible && sceneOverride == nil,
                tracking: store.panelVisible && sceneOverride == nil && !store.quietPet,
                interaction: interaction.drag?.item == .fish && !art.meal ? MimiInteraction() : interaction
            )
            .frame(width: 360, height: 240)
            if store.canPlayWithMimi {
                hit(art.meal ? "把小鱼拖到嘴边，或点一下喂鱼" : "看看饭碗", 42, 202, 66, 51) {
                    if consumed != .fish { feed() }
                }
                .simultaneousGesture(drag(.fish, target: target))
                hit("拖动毛线球，松手抛给咪咪", game ? 284 : 307, 211, 44, 48) {
                    if consumed != .yarn { yarn() }
                }
                .simultaneousGesture(drag(.yarn, target: target))
                if game { hit("打开咪咪捞月", 331, 202, 48, 62) { store.tab = .rewards } }
                if life.hasTree {
                    hit("爬上猫爬架", 310, 122, 76, 112) {
                        if moment.pose == .climb { pet() } else { store.react(.climb, words: "原来你头顶长这样呀。") }
                    }
                }
                if life.hasBox {
                    hit("钻纸箱", 62, 160, 75, 46) { store.react(.box, words: "快递到了，拆开是我。") }
                }
                if life.hasBed {
                    hit("窝一会儿", 248, 174, 62, 34) { store.react(.sleeping, words: "给我留半个垫子就行。") }
                }
                hit("一起伸懒腰", 83, 64, 93, 80) { store.react(.stretch, words: "窗外好亮，陪我看看远处。") }
            }
            if store.canPetInPanel {
                hit("点一下、来回摸，或按住拖动咪咪", target.midX, target.midY, target.width, target.height) {
                    if consumed != .cat { pet() }
                }
                .simultaneousGesture(drag(.cat, target: target))
            }
        }
        .frame(width: 360, height: 240)
        .coordinateSpace(name: "mimiRoom")
        .contentShape(Rectangle())
        .onContinuousHover { hover in
            guard interaction.drag == nil else { return }
            switch hover {
            case .active(let pt):
                if target.contains(pt) {
                    hovered = .cat
                } else if abs(pt.x - MimiInteraction.ballHome(game: game).x) <= 21 && abs(pt.y - 211) <= 23 {
                    hovered = .yarn
                } else if abs(pt.x - 42) <= 31 && abs(pt.y - 202) <= 25 {
                    hovered = .fish
                } else {
                    hovered = nil
                }
                _ = rub(pt, inside: target)
            case .ended:
                hovered = nil
                stroke = MimiStroke()
            }
        }
        .onChange(of: store.quietPet) { _, _ in resetGesture() }
        .onChange(of: store.canPlayWithMimi) { _, allowed in
            if !allowed && interaction.drag?.item != .cat { resetGesture() }
        }
        .onDisappear { resetGesture() }
        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(
                BrandPalette.border(scheme), lineWidth: 1
            )
            .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("咪咪的小窝")
    }

    private func resetGesture() {
        hovered = nil
        interaction = MimiInteraction()
        stroke = MimiStroke()
        consumed = nil
    }

    private func drag(_ item: MimiItem, target: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("mimiRoom"))
            .onChanged { value in
                guard store.panelVisible && sceneOverride == nil && store.canPetInPanel else { return }
                if interaction.drag == nil {
                    hovered = nil
                    stroke = MimiStroke()
                    consumed = nil
                }
                // Use the same clock as the canvas. A macOS drag timestamp can be
                // relative to system uptime even though SwiftUI exposes it as a Date.
                interaction.move(item, from: value.startLocation, to: value.location, at: Date())
                if interaction.drag?.moved == true { consumed = item }
                if item == .cat && rub(value.location, inside: target) {
                    interaction.recordStroke()
                    consumed = item
                }
            }
            .onEnded { value in
                let play = store.canPlayWithMimi && (item != .fish || store.availableMeals > 0)
                let outcome = interaction.end(
                    at: value.location, time: Date(), play: play, quiet: store.quietPet, reduced: reduce)
                stroke = MimiStroke()
                if outcome != .tap {
                    // Mouse-up can activate the transparent button as well.
                    consumed = item
                    DispatchQueue.main.async { if consumed == item { consumed = nil } }
                }
                guard store.panelVisible && sceneOverride == nil && store.canPetInPanel else { return }
                switch outcome {
                case .pet: pet()
                case .throwBall: store.react(.watching, words: "看我的爪子！")
                case .feed: feed()
                case .tap, .handled, .cancel: break
                }
            }
    }

    private func hit(
        _ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
        _ action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { Color.clear.frame(width: w, height: h).contentShape(Rectangle()) }
            .buttonStyle(.plain).position(x: x, y: y).accessibilityLabel(name).help(name)
    }
    private func petTarget(_ pose: MimiPose) -> CGRect {
        switch pose {
        case .climb where store.state.life.hasTree:
            return CGRect(x: 275, y: 20, width: 74, height: 85)
        case .sleeping where store.state.life.hasBed:
            return CGRect(x: 191, y: 96, width: 128, height: 83)
        case .sleeping, .stretch:
            return CGRect(x: 76, y: 84, width: 163, height: 126)
        case .flop:
            return CGRect(x: 75, y: 44, width: 169, height: 168)
        case .yarn, .eating:
            return CGRect(x: 65, y: 36, width: 161, height: 174)
        default:
            return CGRect(x: 96, y: 36, width: 145, height: 174)
        }
    }
    private func rub(_ point: CGPoint, inside target: CGRect) -> Bool {
        guard store.canPetInPanel, sceneOverride == nil, store.panelVisible else { return false }
        let date = Date()
        guard stroke.sample(target.contains(point) ? point : nil, at: date) else { return false }
        if !store.quietPet { interaction.caress(at: point, time: date) }
        store.petInPanel(at: date)
        return true
    }
    private func pet() {
        guard store.canPetInPanel else { return }
        stroke = MimiStroke()
        store.petInPanel()
        if !store.quietPet { HapticEngine.purr() }
    }
    private func feed() { if store.feedMimi() { HapticEngine.tap() } }
    private func yarn() {
        store.react(.yarn, words: "我没扑空，是球自己跑了。")
        HapticEngine.tap()
    }

    private var context: String {
        if store.focusing { return "专注期间暂停提醒" }
        if store.sensedShield != nil { return "桌面咪咪和游戏已暂停" }
        if store.atBedtime { return "\(clockLabel(store.config.bedtimeMinutes)) 收工 · 记下明天第一件事" }
        if store.isResting { return "剩余 \(countdownLabel(store.restRemaining)) · 继续操作会结束计时" }
        if store.away { return "已暂停计时 · 等你回来" }
        if let name = store.agentFinishedDuringRest { return "\(name) 已完成 · 今天休息了 \(rests) 次" }
        if store.resumedWork { return "未满一分钟，本次不计入休息" }
        if store.pausedUntil != nil { return "本轮 \(store.sitMinutes) 分钟 · 提醒已延后" }
        if store.awaitingStand {
            let idle = min(store.handsOffGoal, store.autoStandProgressSeconds)
            return "已用 \(store.sitMinutes) 分钟 · 离手 \(idle)/\(store.handsOffGoal) 秒"
        }
        if store.isOverTarget { return "连续使用 \(store.sitMinutes) 分钟 · 可以起来走走了" }
        let mins = max(1, (store.config.sitTargetMinutes * 60 - store.sitSeconds + 59) / 60)
        if store.config.signalMimi, let count = store.board.summary {
            return "AI \(count) · 距休息 \(mins) 分钟"
        }
        let who = store.activeAgent.busy ? "\(store.activeAgent.name ?? "Agent") 忙着 · " : ""
        return "\(who)本轮 \(store.sitMinutes) 分钟 · 距目标 \(mins) 分钟"
    }

    private var primary: String {
        if store.focusing { return "结束专注" }
        if store.isResting { return "结束休息" }
        if store.atBedtime { return store.isBedtimeOverdue ? "今晚静音" : "已静音" }
        if store.away { return "暂停中" }
        return "歇 \(compactDuration(store.config.restSeconds))"
    }
    private func mainAction() {
        if store.focusing {
            store.setFocus(minutes: 0)
        } else if store.isResting {
            _ = store.completeOrEndRest()
        } else if store.atBedtime {
            store.muteBedtimeTonight()
        } else {
            store.startRest()
        }
    }

    private func caption(_ moment: MimiMoment) -> String {
        guard !store.quietPet else { return moment.words }
        guard let drag = interaction.drag, drag.moved else {
            if store.canPlayWithMimi && !moment.isPet && store.pausedUntil == nil && !store.resumedWork
                && [.curious, .typing, .watching].contains(moment.pose)
            {
                if hovered == .cat { return "点点我，按住还能抱起来。" }
                if hovered == .yarn { return "拖动毛线球，松手抛给我。" }
                if hovered == .fish && store.availableMeals > 0 { return "把小鱼拖到我嘴边吧。" }
            }
            return moment.words
        }
        switch drag.item {
        case .cat: return "抱稳啦，松手我就跳下来。"
        case .yarn: return "松手扔给我，我来接！"
        case .fish:
            if store.availableMeals == 0 { return "歇一会儿，碗里就有鱼啦。" }
            return drag.canFeed ? "啊呜，松手就吃！" : "把小鱼送到我嘴边吧。"
        }
    }

    private func rhythm(_ m: MimiMoment) -> some View {
        VStack(spacing: 11) {
            HStack(spacing: 5) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(caption(m)).font(.system(size: 14.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.79)
                    Text(context).font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 1)
                Button(action: mainAction) {
                    Text(primary).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 35)
                        .background(Color(ink: store.atBedtime ? 0x645687 : 0x166C5D), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(
                    store.away && !store.isResting
                        || (store.atBedtime && !store.isBedtimeOverdue && !store.focusing && !store.isResting))
            }
            Divider()
            Button {
                store.tab = .insights
            } label: {
                HStack(spacing: 10) {
                    Text("今日休息").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    HStack(spacing: 3) {
                        ForEach(0..<goals, id: \.self) { i in
                            Capsule().fill(i < rests ? accent : accent.opacity(0.13)).frame(height: 7)
                        }
                    }
                    Text("\(rests) / \(goals)").font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(accent).monospacedDigit().fixedSize()
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(
                        .secondary)
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain).help("含离手估算，点开洞察查看详情")
        }
        .padding(.horizontal, 15).frame(width: 360, height: 117)
        .background(BrandPalette.card(scheme), in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(BrandPalette.border(scheme), lineWidth: 1).allowsHitTesting(
                false)
        }
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 5) {
            if store.canPlayWithMimi {
                tool(store.availableMeals > 0 ? "喂鱼 \(store.availableMeals)" : "饭碗", "fish.fill", 0xB95D37) { feed() }
                tool("逗一逗", "volleyball.fill", 0xB64764) { yarn() }
                if game {
                    tool("咪咪捞月", "moon.stars.fill", 0x47619C, dot: store.canFish) {
                        store.tab = .rewards
                    }
                }
            } else if store.activeNudge != nil && !store.atBedtime && !store.isResting && store.mayInterrupt {
                tool("十分钟后", "clock.arrow.circlepath", 0x956537) { store.snooze() }
                tool("这次跳过", "forward.end.fill", 0x50678E) { store.dismissNudge() }
            } else if !store.isResting {
                tool("今天的记录", "chart.bar.fill", 0x50678E) { store.tab = .insights }
            } else {
                Text("离开键鼠，休息满一分钟才会记录").font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            if !store.isResting { tool("小相册", "photo.on.rectangle.angled", 0x276A5E) { showingAlbum = true } }
        }
        .frame(height: 67)
        .background(BrandPalette.card(scheme), in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(BrandPalette.border(scheme), lineWidth: 1).allowsHitTesting(
                false)
        }
    }
    private func tool(
        _ name: String, _ symbol: String, _ tint: Int, dot: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                    .foregroundStyle(
                        scheme == .dark
                            ? Color(
                                ink: [
                                    0xB95D37: 0xFFBB84, 0xB64764: 0xFF9DAD, 0xA45172: 0xFDA5C8, 0x50678E: 0xB6CBFF,
                                    0x956537: 0xFFD092,
                                ][tint] ?? 0x86E3CE) : Color(ink: tint)
                    )
                    .frame(height: 20)
                    .overlay(alignment: .topTrailing) {
                        if dot { Circle().fill(Color(ink: 0xF09B44)).frame(width: 7, height: 7).offset(x: 5, y: -1) }
                    }
                Text(name).font(.system(size: 11.5, weight: .medium))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct MimiAlbum: View {
    @ObservedObject var store: DeskStore
    var close: () -> Void
    @State private var selected = 0
    private var life: MimiLife { store.state.life }
    private var photos: [String] { life.photoDays }
    private var index: Int { max(0, photos.count - 1 - selected) }
    private var picture: (MimiPose, String) {
        let moments: [(MimiPose, String)] = [
            (.flop, "肚皮晒太阳"), (.pillow, "抱着月亮睡"), (.yarn, "滚远的毛线球"),
            (.box, "橘猫快递"), (.wash, "饭后洗脸"), (.stretch, "一起来伸懒腰"), (.welcome, "回家啦"),
        ]
        return photos.isEmpty ? (.curious, "入住第一张") : moments[index % moments.count]
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(action: close) {
                    Label("小窝", systemImage: "chevron.left").font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.plain)
                Spacer()
                Text("咪咪的小相册").font(.system(size: 15, weight: .bold))
                Spacer()
                Text("\(photos.count) 张").font(.system(size: 12)).foregroundStyle(.secondary).frame(
                    width: 42, alignment: .trailing)
            }.frame(height: 23)
            HStack(spacing: 17) {
                page(-1)
                VStack(spacing: 8) {
                    let art = MimiRoomArt(
                        light: photos.isEmpty
                            ? .daylight : (picture.0 == .pillow ? .moon : MimiLight.allCases[index % 3]),
                        minutes: 600, box: !photos.isEmpty, bed: !photos.isEmpty, tree: !photos.isEmpty,
                        meal: false, game: false, ticket: false)
                    LivingMimi(
                        art: art, moment: MimiMoment(pose: picture.0, began: store.now, words: ""), animate: false
                    )
                    .frame(width: 210, height: 140)
                    HStack {
                        Text(picture.1).font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Text(photos.isEmpty ? "入住留念" : photos[index]).font(.system(size: 11, design: .rounded))
                    }.foregroundStyle(Color(ink: 0x6C4836))
                }
                .frame(width: 210).padding(9).background(Color(ink: 0xFFFCF3))
                .shadow(color: .black.opacity(0.12), radius: 5, y: 3).rotationEffect(.degrees(-2))
                .accessibilityElement(children: .combine)
                page(1)
            }.frame(height: 201)
            HStack {
                Text("累计达标 \(life.goalDays.count) 天").font(.system(size: 14, weight: .bold))
                Spacer()
                let next = life.nextFurniture
                Text("再达标 \(next.0-life.goalDays.count) 天，得\(next.1)").font(.system(size: 12)).foregroundStyle(
                    .secondary)
            }
            HStack(spacing: 6) {
                milestone(1, "纸箱", "shippingbox.fill", .box)
                milestone(3, "软垫猫窝", "bed.double.fill", .sleeping)
                milestone(5, "猫爬架", "tree.fill", .climb)
                milestone(7, "纪念照", "camera.fill", nil)
            }
            Text("今天第一次休息有小鱼，第三次再加一餐。\n达标日不用连续，每满七天留一张纪念插画。")
                .font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).frame(width: 360, height: 444)
    }
    private func page(_ sign: Int) -> some View {
        Button {
            selected -= sign
        } label: {
            Image(systemName: sign < 0 ? "chevron.left" : "chevron.right").frame(width: 26, height: 42)
        }.buttonStyle(.plain)
            .disabled(index + sign < 0 || index + sign >= photos.count)
            .opacity(photos.count > 1 ? 1 : 0)
            .accessibilityLabel(sign < 0 ? "上一张" : "下一张")
    }
    private func milestone(_ count: Int, _ name: String, _ symbol: String, _ pose: MimiPose?) -> some View {
        let ready = life.goalDays.count >= count
        return Button {
            if let pose, ready {
                store.react(pose, words: "这件是我的啦。")
                close()
            }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: ready ? symbol : "lock.fill").font(.system(size: 16))
                Text(name).font(.system(size: 12, weight: .medium))
                Text(count == 7 ? "每 7 天" : "\(count) 天").font(.system(size: 10)).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity).frame(height: 74)
                .background(Color.primary.opacity(0.046), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(ready ? Color.primary : Color.secondary)
        }.buttonStyle(.plain).disabled(!ready || pose == nil || !store.canPlayWithMimi)
    }
}
