import Foundation

/// Coordinates are in logical cat units, before the 0.55 desktop drawing scale.
/// A complete stride moves the window by 39.6 points. In stance the paw moves
/// the opposite distance in local coordinates. Only the airborne paw advances.
struct MimiGait {
    static let scale = 0.55
    static let stride = 72.0
    var amount = 0.0
    var direction = 1.0
    var travel = 0.0
    var motion = 0.0

    // Normal strolls keep their original 39.6 pt stride. For a diagonal
    // approach, project the stance along both screen axes and shorten the
    // contact fraction as the cat lengthens her stride.
    var incline = 0.0
    var stepSpan = Self.stride
    var horizontal: Double { sqrt(max(0, 1 - incline * incline)) }
    var headingX: Double { direction * horizontal }
    var floorInset: Double { 25 * abs(incline) * amount }
    var phase: Double { travel / (stepSpan * Self.scale) }
    var sway: Double { sin(phase * 2 * .pi) * motion }
    var bob: Double { cos(phase * 4 * .pi - 0.52) * motion }
    var turn: Double { headingX * amount }

    func mix(_ seated: Double, _ walking: Double) -> Double {
        seated + (walking - seated) * amount
    }

    struct Foot {
        var x: Double
        var depth: Double
        var lift: Double
        var pitch: Double
    }

    func foot(fore: Bool, near: Bool) -> Foot {
        // Hind, fore, opposite hind, opposite fore. The rear paw comes
        // forward as the forepaw on that side is being picked up.
        let p = (phase + (near ? 0 : 0.5) + (fore ? 0.78 : 1.0)).truncatingRemainder(dividingBy: 1)
        let stance = min(0.62, 46 / stepSpan)
        let swing = max(0, (p - stance) / (1 - stance))
        let lift = swing == 0 ? 0 : pow(sin(swing * .pi), 2)
        let track = (stance / 2 - p + mimiEase(swing)) * stepSpan
        let center = fore ? 33.0 : -31.0
        let spread = abs(incline) * (near ? 1.0 : -1.0) * (fore ? 13 : 25)
        return Foot(
            x: headingX * (center + track) + spread, depth: -incline * track,
            lift: lift * (fore ? 15.0 : 12.5), pitch: headingX * 19 * sin(2 * .pi * swing) * lift)
    }
}

/// The cursor's position is sampled in screen coordinates only while visible.
/// Walking underneath a stationary cursor must not stroke or wake the cat.
struct MimiPointerIntent {
    private var previous: CGPoint?
    private var lastMovement: Double?

    mutating func update(point: CGPoint, inside: Bool, at time: Double) -> Bool {
        defer { previous = point }
        guard inside else {
            lastMovement = nil
            return false
        }
        if let old = previous, hypot(point.x - old.x, point.y - old.y) > 0.45 { lastMovement = time }
        // Let the user finish a stroke and dwell, then resume independent
        // play even if they put their hand down without moving away.
        guard let lastMovement else { return false }
        return (0...1.8).contains(time - lastMovement)
    }
}

/// A short, bounded trip alternates with unhurried stops. All state stays in
/// memory. The same time and seed can be replayed in a private test panel.
struct MimiStroll {
    enum Stage { case looking, rising, walking, settling, yawning, napping, stretching }
    struct Frame {
        var x: Double
        var gait = MimiGait()
        var pose: MimiPose = .curious
        var stage: Stage = .looking
        var elapsed = 0.0
    }

    private(set) var frame: Frame
    private(set) var lastTick = 0.0
    private var started = false
    private var width: Double
    private var seed: UInt64
    private var duration = 2.35
    private var startX = 0.0
    private var distance = 0.0
    private var speed = 0.0
    private var ramp = 0.0
    private var sitFrom = 1.0
    private var trips = 0
    private var untilNap = 2
    private var wasStill = false

    init(seed: UInt64, width: Double, left: Bool) {
        let usable = max(0, width)
        self.seed = seed
        self.width = usable
        frame = Frame(x: left ? 0 : usable)
        frame.gait.direction = left ? 1 : -1
    }

    private mutating func pick(_ low: Double, _ high: Double) -> Double {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return low + (high - low) * Double(seed >> 32) / 4_294_967_296
    }

    private mutating func begin(_ stage: Stage, _ length: Double, _ pose: MimiPose = .curious) {
        frame.stage = stage
        duration = length
        frame.elapsed = 0
        frame.pose = pose
    }

    mutating func resize(width new: Double) {
        let target = max(0, new)
        guard target != width else { return }
        frame.x = width > 0 ? frame.x / width * target : 0
        width = target
        if frame.gait.amount > 0 {
            sitFrom = frame.gait.amount
            begin(.settling, 0.45)
        }
    }

    mutating func place(at offset: Double, pause: Double = 6) {
        frame.x = max(0, min(width, offset))
        frame.gait = MimiGait(direction: frame.x > width / 2 ? -1 : 1)
        begin(.looking, pause)
        started = false
        if untilNap == 0 { untilNap = 2 }
    }

    mutating func wake() {
        untilNap = 3
        begin(.stretching, 2.15, .stretch)
    }

    private mutating func planTrip() {
        guard width >= 60 else {
            begin(.looking, 8)
            return
        }
        var sign = frame.gait.direction
        let ahead = sign > 0 ? width - frame.x : frame.x
        if ahead < min(width * 0.45, 120) || (ahead < 260 && width - ahead > 300 && pick(0, 1) < 0.24) {
            sign *= -1
        }
        let available = sign > 0 ? width - frame.x : frame.x
        startX = frame.x
        let desired = trips == 0 ? pick(170, 245) : pick(145, 385)
        distance = min(available, desired)
        if available - distance < 70 { distance = available }
        speed = pick(50, 72)
        ramp = min(0.42, 0.65 * distance / speed)
        frame.gait = MimiGait(direction: sign)
        begin(.rising, 0.57)
    }

    private mutating func stopForAttention() {
        if frame.stage == .settling { return }
        if frame.gait.amount > 0 {
            sitFrom = frame.gait.amount
            begin(.settling, 0.34)
        } else {
            if frame.stage == .napping || frame.stage == .yawning { untilNap = 3 }
            if frame.stage != .looking || frame.pose != .curious { begin(.looking, 3) }
            duration = max(duration, frame.elapsed + 2.5)
        }
    }

    /// Start a new trip after a deliberate call, or stretch awake first.
    mutating func summon() {
        if frame.stage == .napping || frame.stage == .yawning {
            untilNap = 3
            begin(.stretching, 2.0, .stretch)
        } else if frame.stage == .looking {
            duration = frame.elapsed + 0.65
            frame.pose = .curious
        }
    }

    mutating func advance(at time: Double, engaged: Bool = false, reduced: Bool = false) -> Frame {
        guard time.isFinite else { return frame }
        let delta = started ? time - lastTick : 0
        started = true
        lastTick = time
        let dt = delta > 0 && delta < 0.65 ? min(0.12, delta) : 0
        if reduced {
            if !wasStill {
                frame.gait = MimiGait(direction: frame.gait.direction)
                begin(.looking, 2.35)
            }
            wasStill = true
            return frame
        }
        wasStill = false
        if engaged { stopForAttention() }
        frame.elapsed += dt
        let u = min(1, frame.elapsed / duration)
        switch frame.stage {
        case .looking:
            if u >= 1 && !engaged {
                if untilNap == 0 { begin(.yawning, 2.3, .yawn) } else { planTrip() }
            }
        case .rising:
            frame.gait.amount = mimiEase(u)
            if u >= 1 { begin(.walking, distance / speed + ramp) }
        case .walking:
            let t = min(duration, frame.elapsed)
            let remain = duration - t
            let travelled: Double
            if t < ramp {
                travelled = speed * t * t / (2 * ramp)
            } else if remain < ramp {
                travelled = distance - speed * remain * remain / (2 * ramp)
            } else {
                travelled = speed * (t - ramp / 2)
            }
            frame.gait.travel = travelled
            frame.gait.motion = min(1, min(t, remain) / ramp)
            frame.x = min(width, max(0, startX + travelled * frame.gait.direction))
            if u >= 1 {
                trips += 1
                untilNap = max(0, untilNap - 1)
                sitFrom = 1
                begin(.settling, 0.61)
            }
        case .settling:
            frame.gait.amount = sitFrom * (1 - mimiEase(u))
            frame.gait.motion = min(frame.gait.motion, frame.gait.amount)
            if u >= 1 {
                let pause = engaged ? 3.5 : (untilNap == 0 ? 1.8 : trips <= 1 ? 6.0 : pick(10, 23))
                begin(.looking, pause)
            }
        case .yawning:
            if u >= 1 { begin(.napping, pick(19, 37), .sleeping) }
        case .napping:
            if u >= 1 {
                untilNap = Int(pick(3, 6))
                begin(.stretching, 2.8, .stretch)
            }
        case .stretching:
            if u >= 1 { begin(.looking, pick(4, 8)) }
        }
        return frame
    }
}
