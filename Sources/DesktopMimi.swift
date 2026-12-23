import AppKit
import SwiftUI

final class CornerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Keep one animation clock per escalation. Sensor and balance refreshes
/// must not keep rewinding the paw or waking her again.
struct MimiStandCue {
    let level: EscalationLevel
    let began: Date
    let approach: MimiGait
    var walk: MimiCenterWalk?
    var arrival: Date { began.addingTimeInterval(walk?.duration ?? 0) }

    func showsBubble(at date: Date, reduced: Bool) -> Bool {
        reduced || date >= arrival
    }

    // Plant the moving paws over the first half-second, before the wave.
    // Drawing and hit testing use the same interpolated turn.
    func gait(at date: Date, reduced: Bool) -> MimiGait {
        guard !reduced else { return MimiGait() }
        let elapsed = date.timeIntervalSince(began)
        if let walk, walk.duration > 0, approach.amount == 0 || elapsed > 0.5 {
            return walk.gait(at: elapsed)
        }
        guard approach.amount > 0 else { return MimiGait() }
        var step = approach
        let remaining = 1 - mimiEase(date.timeIntervalSince(began) / 0.50)
        step.amount *= remaining
        step.motion *= remaining
        return step
    }

    func action(at date: Date, reduced: Bool) -> (pose: MimiPose, age: Double) {
        guard !reduced else { return (.waiting, 1.15) }
        let t = max(0, date.timeIntervalSince(arrival))
        if t < 0.55 { return (.watching, t) }
        if t < 2.30 { return (.bat, t - 0.55) }
        if t < 4.65 { return (.stretch, t - 2.30) }
        return (.waiting, t - 4.65)
    }
}

struct MimiWalkBubble: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "figure.walk").font(.system(size: 11, weight: .bold))
            Text("起来走走吧").font(.system(size: 11, weight: .bold)).lineLimit(1)
        }
        .foregroundStyle(Color(ink: 0x603319))
        .padding(.horizontal, 9).frame(height: 18)
        .background(Capsule().fill(Color(ink: 0xFFE5A3)))
        .overlay(Capsule().strokeBorder(Color(ink: 0xAB652B), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
        .allowsHitTesting(false)
    }
}

@MainActor
final class MimiGaze: ObservableObject {
    @Published private(set) var sight = MimiSight()
    @Published private(set) var stroll: MimiStroll.Frame?
    private(set) var pixelOffset = 0.0
    @Published var play = MimiPlayFrame()
    @Published var asleep = false
    @Published private(set) var cue: MimiStandCue?
    @Published private(set) var walkClock: Date?

    func invite(_ level: EscalationLevel?, walk: MimiCenterWalk? = nil, at date: Date = Date()) {
        guard cue?.level != level || cue?.walk?.destination != walk?.destination else { return }
        cue = level.map { MimiStandCue(level: $0, began: date, approach: stroll?.gait ?? MimiGait(), walk: walk) }
        walkClock = (walk?.duration ?? 0) > 0 ? date : nil
    }

    func nextStep(at date: Date, reduced: Bool) -> CGPoint? {
        guard let cue, let walk = cue.walk, let last = walkClock else { return nil }
        let stamp = max(last, date)
        if reduced && stamp < cue.arrival {
            // An accessibility change finishes this trip for good, including
            // the drawing clock, even if the setting is toggled again.
            let still = MimiCenterWalk(from: walk.destination, to: walk.destination, turning: false)
            self.cue = MimiStandCue(level: cue.level, began: stamp.addingTimeInterval(-4.65),
                                    approach: MimiGait(), walk: still)
        }
        if reduced || stamp >= cue.arrival {
            walkClock = nil
            return walk.destination
        }
        walkClock = stamp
        return walk.point(at: stamp.timeIntervalSince(cue.began))
    }

    @Published var readingQuota = false
    var reducedMotion = false
    private var next = MimiSight()

    func display(_ frame: MimiStroll.Frame?, offset: Double = 0) {
        pixelOffset = offset
        if stroll != nil || frame != nil { stroll = frame }
    }
    func reset(keepingInvitation: Bool = false) {
        play = MimiPlayFrame()
        asleep = false
        if !keepingInvitation {
            cue = nil
            walkClock = nil
        }
        readingQuota = false
        display(nil)
        next = MimiSight()
        sight = next
    }
    func follow(dx: CGFloat, dy: CGFloat, at date: Date) {
        next.follow(CGPoint(x: dx, y: dy), radius: 32, at: date)
        if hypot(next.eyes.x - sight.eyes.x, next.eyes.y - sight.eyes.y) > 0.002
            || hypot(next.head.x - sight.head.x, next.head.y - sight.head.y) > 0.002
            || hypot(next.shoulders.x - sight.shoulders.x, next.shoulders.y - sight.shoulders.y) > 0.004
            || abs(next.slowBlink - sight.slowBlink) > 0.01
        {
            sight = next
        }
    }
}

struct CornerMimi: View {
    @ObservedObject var store: DeskStore
    @ObservedObject var gaze: MimiGaze
    @State private var movement = MimiMovement()
    let arrival: Date
    var still: MimiPose? = nil
    var snapshot: Date? = nil
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let trip = still == nil && gaze.cue == nil ? gaze.stroll : nil
        // One clock moves the real window and the paws. The fixed corner
        // retains its own timeline and the snapshot path remains deterministic.
        TimelineView(.animation(minimumInterval: 1 / 30.0, paused: reduce || still != nil || snapshot != nil || trip != nil || gaze.walkClock != nil)) { _ in
            let clock = snapshot ?? gaze.walkClock ?? (still == nil ? Date() : arrival.addingTimeInterval(1.3))
            let seconds = clock.timeIntervalSince(arrival)
            let m = store.expression(at: clock)
            let cue = gaze.cue?.action(at: clock, reduced: reduce)
            let active = cue == nil && store.canPlayWithMimi && store.moment?.active(at: clock) == true
            let idle: MimiPose = store.canPlayWithMimi ? m.pose : .watching
            let resting: MimiPose = cue?.pose ?? (active ? m.pose : (trip?.pose ?? idle))
            let play = still == nil ? gaze.play : MimiPlayFrame()
            let restingEyes = gaze.asleep || [.sleeping, .yawn, .stretch, .pillow].contains(resting)
            let available = cue == nil && still == nil && !play.holding && !active && !m.isPet && seconds > 0.5
            let badge = available ? store.mimiBadge(at: clock, asleep: restingEyes) : nil
            let eligible = available && !restingEyes
            let tag = eligible ? store.quotaTag(at: store.now) : nil
            let showQuota = tag != nil && (gaze.readingQuota || badge == nil
                || (badge?.pose == nil && seconds.truncatingRemainder(dividingBy: 12) >= 7))
            let sitting = trip == nil || trip?.stage == .looking
            let reacting = !active && sitting && resting == .curious && !reduce
            let expression = reacting ? (badge?.pose ?? resting) : resting
            let ordinary = seconds < 1.7 && resting == .curious ? MimiPose.peek : expression
            let pose = still ?? (gaze.asleep ? .sleeping : play.holding ? .watching : ordinary)
            let noticeAge =
                reacting && badge?.pose != nil ? store.board.notice.map { clock.timeIntervalSince($0.time) } : nil
            let age = active ? clock.timeIntervalSince(m.began) : (noticeAge ?? trip?.elapsed ?? seconds)
            let local = cue?.age ?? (still != nil ? seconds : age)
            let gait = reduce ? MimiGait() : (gaze.cue?.gait(at: clock, reduced: false) ?? trip?.gait ?? MimiGait())
            let stamp = clock.timeIntervalSinceReferenceDate
            let stance = movement.view(pose, at: stamp, age: local, reduced: reduce)
            let cat = MimiDrawing(
                pose: pose, time: still == nil ? clock.timeIntervalSinceReferenceDate : 1.45,
                elapsed: local, gaze: gaze.sight.eyes, reduced: reduce, headDirection: gaze.sight.head, play: play,
                slowBlink: reduce ? 0 : gaze.sight.slowBlink, performance: stance,
                shoulderDirection: gaze.sight.shoulders, gait: gait)
            let offset = trip == nil ? 0 : gaze.pixelOffset
            let slide = reduce || cue != nil ? 0 : pow(1 - max(0, min(1, seconds / 0.46)), 3) * 105
            Canvas { c, size in
                let b = MSketch(g: c).joint(size.width / 2 - 3 + offset, size.height - 7 + slide, 0, MimiGait.scale)
                cat.drawDesktop(b)
                if still == nil && cue == nil && m.isPet && !gaze.asleep && !play.holding {
                    b.petMark(ordinal: m.touchIndex, age: local, reduced: reduce)
                }
            }
            .overlay(alignment: .top) {
                if gaze.cue?.showsBubble(at: clock, reduced: reduce) == true && !play.holding {
                    MimiWalkBubble().padding(.top, 1)
                } else if showQuota, let tag {
                    MimiQuotaPill(text: tag, meter: store.wallet.featured(store.config.quotaPin, at: store.now)?.1)
                        .padding(.top, 1)
                } else if let badge {
                    MimiSignalBubble(badge: badge).padding(.top, 1)
                }
            }
            .onChange(of: pose, initial: true) { _, value in
                _ = movement.sample(value, at: stamp, age: local, reduced: reduce)
            }
        }.frame(width: DesktopMimiController.panelSize.width, height: DesktopMimiController.panelSize.height)
            .onChange(of: reduce, initial: true) { _, value in gaze.reducedMotion = value }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

@MainActor
final class DesktopMimiController {
    static let panelSize = NSSize(width: 136, height: 112)
    private var route: MimiStroll?
    private var carry = MimiCarry()
    private var settled: MimiSpot?
    private var manualSleep = false
    // The two optional overlays belong to the app controller, never the journal.
    var previewLevel: EscalationLevel?
    var cabinCard: CGRect?
    private var invitationDisplay: Int?
    private var placedDuringInvitation = false
    private var pressedForPlay = false
    private var lastAffection: Date?
    private var menuOpen = false
    private var nearPointer = false
    private weak var owner: DeskStore?
    private var floors: [MimiFloor] {
        NSScreen.screens.enumerated().map {
            MimiFloor(id: $0.offset, visible: $0.element.visibleFrame, size: Self.panelSize)
        }
    }
    private var fromLeft = false
    private var origin = CGPoint.zero
    private var intent = MimiPointerIntent()
    var tracking: Bool { hoverTimer?.isValid == true }
    var callTitle: String? {
        guard visible else { return "叫咪咪出来" }
        if manualSleep { return "叫醒咪咪" }
        guard let route else { return currentMode == .occasional ? "再陪我一会儿" : nil }
        if gaze.reducedMotion { return nil }
        switch route.frame.stage {
        case .napping, .yawning: return "叫醒咪咪"
        case .looking: return "让咪咪走走"
        default: return nil
        }
    }
    private(set) var panel: NSPanel?
    private var hoverTimer: Timer?
    private var deadline: Date?
    private var lastPeek: Date?
    private var currentMode: DeskPetMode?
    private var lastGreeting: Date?
    private var dwell = MimiStroke()
    let gaze = MimiGaze()
    let quotaHover = MimiQuotaHover()
    var visible: Bool { panel?.isVisible == true }

    private func endInspection() {
        quotaHover.close()
        if gaze.readingQuota { gaze.readingQuota = false }
    }

    func hide(keepingInvitation: Bool = false) {
        endInspection()
        hoverTimer?.invalidate()
        hoverTimer = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        dwell = MimiStroke()
        intent = MimiPointerIntent()
        if !keepingInvitation {
            route = nil
            settled = nil
            invitationDisplay = nil
            placedDuringInvitation = false
        }
        carry = MimiCarry()
        lastAffection = nil
        nearPointer = false
        pressedForPlay = false
        owner = nil
        gaze.reset(keepingInvitation: keepingInvitation)
        deadline = nil
    }

    func sync(_ store: DeskStore, covered: Bool, summon: Bool = false) {
        let mode = store.config.desktopMode
        let changed = currentMode != mode
        let now = store.now
        guard !covered, store.canShowDesktopMimi, let screen = NSScreen.main ?? NSScreen.screens.first else {
            // The popover temporarily owns the pet. Release the window,
            // tracking and hover state, but reopening the same invitation
            // must not undo a deliberate drop or start the trip again.
            let keep = !covered && store.panelVisible && mode != .off
                && store.standInvitation != nil && gaze.cue != nil
            if panel != nil || (!keep && gaze.cue != nil) { hide(keepingInvitation: keep) }
            return
        }
        currentMode = mode
        owner = store
        let level = store.standInvitation ?? previewLevel
        let inviting = level != nil
        let starting = inviting && gaze.cue == nil
        if inviting != (gaze.cue != nil) {
            // Freeze the current step, not the last persisted drop. The route
            // holds its x position and can resume after dismissal.
            if let x = route?.frame.x { route?.place(at: x) }
            dwell = MimiStroke()
            intent = MimiPointerIntent()
            pressedForPlay = false
            lastAffection = nil
        }
        if !inviting {
            gaze.invite(nil)
            invitationDisplay = nil
            placedDuringInvitation = false
        }
        gaze.asleep = manualSleep && !inviting
        if store.config.passThrough || !store.mayReadQuota || store.config.quotaMode != .desktop || inviting {
            endInspection()
        }
        if store.config.passThrough {
            panel?.ignoresMouseEvents = true
            if carry.pressed {
                // The mouse-up now belongs to the window underneath. Cancel
                // without a throw, a pet or committing an unfinished drop.
                let before = carry.originBeforePress
                carry = MimiCarry()
                gaze.play = MimiPlayFrame()
                route?.place(at: before.x - origin.x)
                dwell = MimiStroke()
                intent = MimiPointerIntent()
            }
        }
        if carry.active || menuOpen {
            if starting {
                placedDuringInvitation = carry.dragging || carry.settling
                gaze.invite(level)
            }
            return
        }
        if summon && manualSleep && store.canPlayWithMimi && !inviting {
            setSleeping(false, store: store)
        }
        let welcome =
            store.moment?.pose == .welcome && store.moment?.began != lastGreeting
            && store.moment?.active(at: Date()) == true
        if welcome { lastGreeting = store.moment?.began }
        if changed { deadline = nil }
        if mode == .occasional && !inviting {
            let since = now.timeIntervalSince(lastPeek ?? .distantPast)
            let pause = since >= 2700 && store.idleDuration >= 14 && store.idleDuration < 35
            if summon || welcome || changed || lastPeek == nil || pause {
                lastPeek = now
                deadline = now.addingTimeInterval(12)
            }
            guard let deadline, deadline > now || manualSleep else {
                if panel != nil { hide() }
                return
            }
        }
        let spot = store.config.desktopSpot
        let available = floors
        let display = available.first { $0.id == spot?.display }
            ?? available.first { $0.visible == screen.visibleFrame }
            ?? MimiFloor(id: 0, visible: screen.visibleFrame, size: Self.panelSize)
        let width = display.width
        let spotOrigin = spot.map(display.resolve)
        origin = CGPoint(x: display.start.x, y: spotOrigin?.y ?? display.start.y)
        let left = store.config.desktopLeft
        if changed || fromLeft != left || settled != spot {
            settled = spot
            dwell = MimiStroke()
            intent = MimiPointerIntent()
            route = nil
        }
        fromLeft = left
        if mode == .stroll {
            if route == nil {
                let seed = UInt64(Date().timeIntervalSinceReferenceDate * 1000)
                route = MimiStroll(seed: seed, width: width, left: left)
                if let spotOrigin { route?.place(at: spotOrigin.x - origin.x) }
            }
            route?.resize(width: width)
            if summon && store.canPlayWithMimi && !inviting { route?.summon() }
        }
        let x = origin.x + (route?.frame.x ?? spotOrigin.map { $0.x - origin.x } ?? (left ? 0 : width))
        var frame = NSRect(origin: NSPoint(x: x.rounded(), y: origin.y), size: Self.panelSize)
        if let level {
            if placedDuringInvitation {
                gaze.invite(level)
                if let cabinCard { frame = display.avoiding(cabinCard, frame: frame) }
            } else {
                // Resolve the work display only once. A passing cursor and a
                // one-second refresh must never redirect an in-progress walk.
                #if INTEGRATION
                    let pointer = CGPoint(x: display.visible.midX, y: display.visible.midY)
                #else
                    let pointer = NSEvent.mouseLocation
                #endif
                let destination = MimiFloor.invitationFloor(
                    among: available, previous: invitationDisplay, pointer: pointer, cabin: cabinCard) ?? display
                invitationDisplay = destination.id
                let current = panel?.frame.origin
                    ?? gaze.nextStep(at: Date(), reduced: gaze.reducedMotion)
                    ?? frame.origin
                let from = gaze.cue?.level == level ? gaze.cue?.walk?.start ?? current : current
                let target = destination.invitationSpot(from: from, avoiding: cabinCard)
                if gaze.cue?.level != level || gaze.cue?.walk?.destination != target {
                    let start = destination.clamp(current)
                    let overlaps = cabinCard?.intersects(CGRect(origin: start, size: Self.panelSize)) == true
                    let skip = gaze.reducedMotion || overlaps
                    let walk = MimiCenterWalk(from: skip ? target : start, to: target,
                                              turning: (gaze.stroll?.gait.amount ?? 0) > 0)
                    gaze.invite(level, walk: walk)
                    frame.origin = walk.point(at: 0)
                } else {
                    frame.origin = gaze.walkClock == nil ? target : destination.clamp(current)
                }
            }
            gaze.display(nil)
        } else {
            gaze.display(route?.frame, offset: x - frame.minX)
        }
        if let panel {
            if panel.frame != frame { panel.setFrame(frame, display: false) }
            if starting || (summon && inviting) { panel.orderFrontRegardless() }
            return
        }
        let p = CornerPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.becomesKeyOnlyIfNeeded = true
        p.level = .floating
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isOpaque = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.animationBehavior = .none
        p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient, .fullScreenNone]
        p.isMovable = false
        let bounds = CGRect(origin: .zero, size: Self.panelSize)
        let root = NSView(frame: bounds)
        let art = NSHostingView(rootView: CornerMimi(store: store, gaze: gaze, arrival: Date()))
        art.frame = bounds
        root.addSubview(art)
        let grip = MimiGripView(frame: bounds)
        grip.receive = { [weak self, weak store] event, point in
            guard let self, let store else { return }
            self.handle(event, at: point, store: store)
        }
        root.addSubview(grip)
        p.contentView = root
        p.setFrame(frame, display: true)
        #if INTEGRATION
            p.alphaValue = 0
        #endif
        p.orderFrontRegardless()
        panel = p
        #if !INTEGRATION
            startTracking(store: store) { NSEvent.mouseLocation }
        #endif
    }

    /// Reserve the straight path once so a floating card never has to chase
    /// the pet during the approach. A manual drag releases the reservation.
    var invitationBounds: CGRect? {
        guard let frame = panel?.frame else { return nil }
        guard let walk = gaze.cue?.walk, gaze.walkClock != nil else { return frame }
        return CGRect(origin: walk.start, size: frame.size).union(CGRect(origin: walk.destination, size: frame.size))
    }

    private var fps: Double {
        if gaze.walkClock != nil && !carry.active { return 60 }
        if carry.active { return 30 }
        if nearPointer && !menuOpen { return 45 }
        if gaze.cue != nil { return gaze.reducedMotion ? 10 : 18 }
        if manualSleep { return 15 }
        guard let state = route?.frame else { return 24 }
        if gaze.reducedMotion { return 10 }
        switch state.stage {
        case .napping: return state.elapsed < 1 ? 30 : 10
        case .looking: return state.elapsed < 1 ? 30 : 18
        case .rising, .walking, .settling, .yawning, .stretching: return 30
        }
    }

    func startTracking(store: DeskStore, mouse: @escaping @MainActor () -> CGPoint) {
        hoverTimer?.invalidate()
        let rate = fps
        let timer = Timer(timeInterval: 1 / rate, repeats: true) { [weak self, weak store] timer in
            MainActor.assumeIsolated {
                guard let self, let store, self.visible else {
                    timer.invalidate()
                    return
                }
                self.tick(
                    mouse: mouse(), at: Date(), uptime: ProcessInfo.processInfo.systemUptime,
                    store: store, reduced: self.gaze.reducedMotion)
                if self.visible && self.fps != rate { self.startTracking(store: store, mouse: mouse) }
            }
        }
        timer.tolerance = rate >= 30 ? 0.002 : 0.006
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    func tick(mouse: CGPoint, at date: Date, uptime: Double, store: DeskStore, reduced: Bool) {
        guard let panel, panel.isVisible, store.canShowDesktopMimi else {
            hide()
            return
        }
        if !carry.active, !menuOpen, let step = gaze.nextStep(at: date, reduced: reduced) { place(step) }
        nearPointer = !store.config.passThrough && panel.frame.insetBy(dx: -38, dy: -25).contains(mouse)
        let capture = !store.config.passThrough && (carry.pressed || menuOpen || hitsCat(mouse, at: date, store: store))
        if panel.ignoresMouseEvents == capture { panel.ignoresMouseEvents = !capture }
        let activePose = store.moment?.active(at: date) == true
        let poseNow = route?.frame.pose ?? store.expression(at: date).pose
        let inspectable = !carry.active && !menuOpen && gaze.cue == nil && !manualSleep && !activePose
            && !store.config.passThrough && ![MimiPose.sleeping, .yawn, .stretch, .pillow].contains(poseNow)
            && store.mayReadQuota && store.config.quotaMode == .desktop && !store.wallet.rows.isEmpty
        if !inspectable { endInspection() }
        let inspecting = inspectable && quotaHover.check(mouse, time: uptime, pet: panel, store: store)
        if gaze.readingQuota != inspecting { gaze.readingQuota = inspecting }
        if inspecting {
            if deadline != nil { deadline = store.now.addingTimeInterval(4) }
            dwell = MimiStroke()
            intent = MimiPointerIntent()
        }
        if carry.active {
            #if !INTEGRATION
                if carry.pressed && carry.missedRelease(buttonDown: NSEvent.pressedMouseButtons & 1 != 0, at: uptime) {
                    finishDrag(at: uptime, store: store, allowClick: false)
                }
            #endif
            if carry.settling {
                place(carry.position(at: uptime))
                if carry.landed(at: uptime) {
                    carry = MimiCarry()
                    gaze.play = MimiPlayFrame()
                    sync(store, covered: false)
                }
            }
            if carry.dragging || carry.settling { gaze.play = carry.play(at: uptime, reduced: reduced) }
            return
        }
        if menuOpen { return }
        if let cue = gaze.cue {
            let low = cue.action(at: date, reduced: reduced).pose == .stretch
            let gait = cue.gait(at: date, reduced: reduced)
            gaze.follow(
                dx: mouse.x - panel.frame.midX + (low ? 21 : 3) - 24 * gait.turn,
                dy: panel.frame.minY + (low ? 37 : 59) - mouse.y - 8 * gait.amount + gait.floorInset * MimiGait.scale, at: date)
            return
        }
        if manualSleep {
            // Preserve the slow breathing clock even with the walking timeline paused.
            if let frame = route?.frame { gaze.display(frame) }
            return
        }
        let dx = mouse.x - panel.frame.midX + 3
        let dy = panel.frame.minY + 61 - mouse.y
        guard let state = route?.frame else {
            let low = store.canPlayWithMimi && [MimiPose.flop, .stretch, .sleeping].contains(store.expression(at: date).pose)
            let x = dx + (low ? 12 : 0)
            let y = dy - (low ? 22 : 2)
            gaze.follow(dx: x, dy: y, at: date)
            let inside = x * x / 1764 + y * y / 1369 <= 1
            record(intent.update(point: mouse, inside: inside, at: uptime) ? mouse : nil, at: date, store: store)
            return
        }
        let active = store.moment?.active(at: date) == true
        let pose = active ? store.expression(at: date).pose : state.pose
        let low = [.flop, .stretch, .sleeping].contains(pose)
        let x = dx - state.gait.turn * 24 + (low ? 12 : 0)
        let y = dy - state.gait.amount * 8 - (low ? 22 : 2)
        let inside = x * x / 1764 + y * y / 1369 <= 1
        let touched = intent.update(point: mouse, inside: inside, at: uptime)
        if state.stage != .napping || touched { gaze.follow(dx: x, dy: y, at: date) }
        record(touched ? mouse : nil, at: date, store: store)
        let response = inspecting || active || store.moment?.active(at: date) == true
        // Only a recognized hover or stroke stops the walk or wakes her.
        // A pointer passing through should still catch her eye.
        guard self.panel === panel, let update = route?.advance(at: uptime, engaged: response, reduced: reduced) else {
            return
        }
        let target = origin.x + update.x
        let physical = target.rounded()
        if panel.frame.minX != physical {
            panel.setFrame(NSRect(origin: CGPoint(x: physical, y: origin.y), size: Self.panelSize), display: false)
        }
        if !reduced || state.gait.amount != 0 || state.stage != update.stage {
            gaze.display(update, offset: target - panel.frame.minX)
        }
    }

    func hover(dx: CGFloat, dy: CGFloat, at date: Date, store: DeskStore) {
        guard visible && store.canPlayWithMimi && gaze.cue == nil else { return }
        gaze.follow(dx: dx, dy: dy, at: date)
        // Includes the ears and the lower, left-facing head when she rolls over.
        let low = [.flop, .stretch, .sleeping].contains(store.expression(at: date).pose)
        let x = dx + (low ? 9 : 0)
        let y = dy - (low ? 14 : 2)
        let inside = x * x / 1764 + y * y / 1369 <= 1
        record(inside ? CGPoint(x: dx, y: dy) : nil, at: date, store: store)
    }

    private func record(_ point: CGPoint?, at date: Date, store: DeskStore) {
        guard store.canPlayWithMimi, gaze.cue == nil else { return }
        if dwell.sample(point, at: date, desktop: true) {
            lastAffection = date
            store.petMimi(at: date)
            if let expiry = deadline { deadline = max(expiry, store.now.addingTimeInterval(4)) }
        }
    }

    // The screen's empty desktop stays clickable, including the clear parts
    // of this window. Touches on the head, ears, torso and feet are accepted.
    func hitsCat(_ mouse: CGPoint, at date: Date, store: DeskStore) -> Bool {
        guard let frame = panel?.frame, frame.contains(mouse) else { return false }
        let x = mouse.x - frame.midX + 3
        let gait = gaze.cue?.gait(at: date, reduced: gaze.reducedMotion) ?? gaze.stroll?.gait ?? MimiGait()
        let y = mouse.y - frame.minY - 7 - gait.floorInset * MimiGait.scale
        let low: Bool
        if let cue = gaze.cue {
            low = cue.action(at: date, reduced: gaze.reducedMotion).pose == .stretch
        } else {
            let idle = store.canPlayWithMimi ? store.expression(at: date).pose : .watching
            let pose = store.moment?.active(at: date) == true ? idle : (gaze.stroll?.pose ?? idle)
            low = manualSleep || [.sleeping, .flop, .stretch].contains(pose)
        }
        let headX = low ? -18.0 : 24 * gait.turn + 3 * gaze.sight.head.x
        let headY = low ? 26.0 : 52 - 8 * gait.amount
        func oval(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double) -> Bool {
            let u = (x - cx) / w
            let v = (y - cy) / h
            return u * u + v * v <= 1
        }
        if oval(headX, headY, 33 - 2 * gait.amount, 25) || oval(headX - 21, headY + 17, 10, 12)
            || oval(headX + 21, headY + 17, 10, 12)
        {
            return true
        }
        if low { return oval(8, 17, 27, 18) }
        return oval(0, 22, 23 + 10 * gait.amount, 22) || (abs(x) < 20 + 12 * gait.amount && y >= 0 && y < 13)
    }

    private func place(_ point: CGPoint) {
        guard let panel else { return }
        let frame = NSRect(origin: CGPoint(x: point.x.rounded(), y: point.y.rounded()), size: Self.panelSize)
        if frame != panel.frame { panel.setFrame(frame, display: false) }
    }

    private func handle(_ event: NSEvent, at point: CGPoint, store: DeskStore) {
        guard let panel, visible, store.canShowDesktopMimi, !store.config.passThrough else { return }
        endInspection()
        switch event.type {
        case .leftMouseDown:
            guard hitsCat(point, at: Date(), store: store) else { return }
            dwell = MimiStroke()
            intent = MimiPointerIntent()
            pressedForPlay = store.canPlayWithMimi && gaze.cue == nil
            carry.start(at: point, origin: panel.frame.origin, time: event.timestamp)
            gaze.play = MimiPlayFrame()
            panel.ignoresMouseEvents = false
            if deadline != nil { deadline = store.now.addingTimeInterval(12) }
        case .leftMouseDragged, .leftMouseUp:
            guard carry.pressed, let screen = MimiFloor.nearest(to: point, among: floors) else { return }
            let position = carry.move(to: point, at: event.timestamp, over: screen)
            if carry.dragging {
                if let level = gaze.cue?.level, !placedDuringInvitation {
                    placedDuringInvitation = true
                    gaze.invite(level)
                }
                if route?.frame.gait.amount != 0 {
                    route?.place(at: position.x - origin.x)
                    gaze.display(route?.frame)
                }
                place(position)
                gaze.play = carry.play(at: event.timestamp, reduced: gaze.reducedMotion)
            }
            if event.type == .leftMouseUp { finishDrag(at: event.timestamp, store: store, allowClick: true) }
        case .rightMouseDown:
            guard hitsCat(point, at: Date(), store: store), let view = panel.contentView else { return }
            menuOpen = true
            dwell = MimiStroke()
            intent = MimiPointerIntent()
            defer { menuOpen = false }
            NSMenu.popUpContextMenu(contextMenu(store), with: event, for: view)
        default: break
        }
    }

    private func finishDrag(at time: Double, store: DeskStore, allowClick: Bool) {
        guard let panel,
            let screen = MimiFloor.nearest(to: CGPoint(x: panel.frame.midX, y: panel.frame.midY), among: floors)
        else {
            carry = MimiCarry()
            return
        }
        dwell = MimiStroke()
        intent = MimiPointerIntent()
        if let end = carry.release(at: time, over: screen, reduced: gaze.reducedMotion) {
            let target = screen.remember(end)
            origin = CGPoint(x: screen.start.x, y: end.y)
            route?.resize(width: screen.width)
            route?.place(at: end.x - origin.x)
            if gaze.cue == nil { gaze.display(route?.frame) }
            settled = target
            if deadline != nil { deadline = store.now.addingTimeInterval(12) }
            store.updateConfig { $0.desktopSpot = target }
        } else if allowClick && pressedForPlay && store.canPlayWithMimi && gaze.cue == nil {
            let now = Date()
            if manualSleep {
                setSleeping(false, store: store)
            } else if now.timeIntervalSince(lastAffection ?? .distantPast) > 0.40 {
                store.petMimi(at: now)
            }
            lastAffection = nil
        }
    }

    func setSleeping(_ sleep: Bool, store: DeskStore) {
        endInspection()
        manualSleep = sleep
        gaze.asleep = sleep
        dwell = MimiStroke()
        intent = MimiPointerIntent()
        if let x = route?.frame.x {
            route?.place(at: x)
            if !sleep { route?.wake() }
            gaze.display(route?.frame)
        } else if !sleep {
            store.react(.stretch, words: "睡好啦。")
        }
        if deadline != nil { deadline = store.now.addingTimeInterval(12) }
        // "Sleep here" is an explicit placement, just like pinning. Remember
        // the window the user actually chose, not the start of the walk.
        if sleep, let frame = panel?.frame,
            let floor = MimiFloor.nearest(to: CGPoint(x: frame.midX, y: frame.midY), among: floors)
        {
            let bed = floor.remember(frame.origin)
            if bed != store.config.desktopSpot {
                settled = bed
                store.updateConfig { $0.desktopSpot = bed }
            }
        }
    }

    func returnToEdge(_ store: DeskStore) {
        endInspection()
        carry = MimiCarry()
        gaze.play = MimiPlayFrame()
        route = nil
        settled = nil
        if gaze.cue != nil { placedDuringInvitation = true }
        store.updateConfig { $0.desktopSpot = nil }
        if visible { sync(store, covered: false) }
    }

    private static let tricks: [(title: String, pose: MimiPose, words: String)] = [
        ("玩毛线球", .yarn, "接住了！"),
        ("打个滚", .flop, "这边也晒晒。"),
        ("洗洗脸", .wash, "先把胡子理好。"),
        ("伸个懒腰", .stretch, "一起伸个懒腰？"),
        ("陪我敲键盘", .typing, "哒哒哒，轮到我了。"),
    ]

    func contextMenu(_ store: DeskStore) -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ tag: Int) {
            let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
            item.tag = tag
            item.target = self
            menu.addItem(item)
        }
        if store.canPlayWithMimi && gaze.cue == nil {
            add(manualSleep || route?.frame.stage == .napping ? "叫醒咪咪" : "在这里睡觉", 1)
            add(store.config.desktopMode == .stroll ? "固定在这里" : "从这里散步", 2)
            add("回到底边", 3)
            let toys = NSMenu()
            for (index, trick) in Self.tricks.enumerated() {
                let choice = NSMenuItem(title: trick.title, action: #selector(choose(_:)), keyEquivalent: "")
                choice.target = self
                choice.tag = 20 + index
                toys.addItem(choice)
            }
            let play = NSMenuItem(title: "陪咪咪玩", action: nil, keyEquivalent: "")
            play.submenu = toys
            menu.addItem(play)
        } else {
            if store.standInvitation != nil { add("开始休息", 6) }
            add("回到底边", 3)
        }
        store.addAgentMenu(to: menu)
        store.addQuotaMenu(to: menu)
        menu.addItem(.separator())
        add("开启点击穿透", 4)
        add("隐藏桌面咪咪", 5)
        return menu
    }

    @objc func choose(_ item: NSMenuItem) {
        guard let store = owner, store.canShowDesktopMimi else { return }
        menuOpen = false
        if item.tag == 6 {
            guard store.standInvitation != nil, !store.config.passThrough else { return }
            store.startRest()
            return
        }
        guard (3...5).contains(item.tag) || (store.canPlayWithMimi && gaze.cue == nil) else { return }
        switch item.tag {
        case 1: setSleeping(!(manualSleep || route?.frame.stage == .napping), store: store)
        case 2:
            guard let p = panel,
                let screen = MimiFloor.nearest(to: CGPoint(x: p.frame.midX, y: p.frame.midY), among: floors)
            else { return }
            let spot = screen.remember(p.frame.origin)
            store.updateConfig {
                $0.desktopSpot = spot
                $0.desktopMode = $0.desktopMode == .stroll ? .always : .stroll
            }
            sync(store, covered: false, summon: store.config.desktopMode == .stroll && !manualSleep)
        case 3: returnToEdge(store)
        case 4: store.updateConfig { $0.passThrough = true }
        case 5: store.updateConfig { $0.toggleDesktop() }
        case 20..<(20 + Self.tricks.count):
            let trick = Self.tricks[item.tag - 20]
            manualSleep = false
            gaze.asleep = false
            if let x = route?.frame.x {
                route?.place(at: x, pause: trick.pose.duration + 2)
                gaze.display(route?.frame)
            }
            if deadline != nil { deadline = store.now.addingTimeInterval(12) }
            store.react(trick.pose, words: trick.words)
        default: break
        }
    }
}
