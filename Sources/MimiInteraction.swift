import CoreGraphics
import Foundation

/// The pupil leads the head. A far point keeps its direction instead of
/// saturating both axes independently or snapping back to centre.
struct MimiSight: Equatable {
    var eyes = CGPoint.zero
    var head = CGPoint.zero
    private var last: Date?
    private var metAt: Date?
    private var restingAt: Date?
    private var fixation = CGPoint.zero
    private var neckSpeed = CGPoint.zero
    private(set) var shoulders = CGPoint.zero
    private(set) var slowBlink: Double = 0

    static func direction(_ delta: CGPoint, radius: CGFloat) -> CGPoint {
        guard delta.x.isFinite, delta.y.isFinite else { return .zero }
        let d = hypot(radius, hypot(delta.x, delta.y))
        guard d > 0 else { return .zero }
        return CGPoint(x: delta.x / d, y: delta.y / d)
    }

    mutating func follow(_ delta: CGPoint, radius: CGFloat, at time: Date, reduced: Bool = false) {
        let target = Self.direction(delta, radius: radius)
        let dt = time.timeIntervalSince(last ?? .distantPast)
        last = time
        let snap = reduced || dt < 0 || dt > 0.35
        if snap { metAt = nil }
        var requestedBlink = 0.0
        if !reduced && hypot(delta.x, delta.y) < radius * 0.56 {
            let met = metAt ?? time
            metAt = met
            let elapsed = time.timeIntervalSince(met)
            requestedBlink = ease((elapsed - 0.70) / 0.28) * (1 - ease((elapsed - 1.12) / 0.42))
        } else {
            metAt = nil
        }
        // Continue opening after interrupted eye contact. The eyes can
        // acquire the next target behind the lids without a visible cut.
        slowBlink = snap ? requestedBlink : max(requestedBlink, slowBlink - 5.8 * dt)
        if snap || hypot(fixation.x - delta.x, fixation.y - delta.y) > 4 {
            restingAt = time
            fixation = delta
        }
        if snap {
            neckSpeed = .zero
            eyes = target
            head = reduced ? .zero : target
            shoulders = head
            return
        }
        let pause = time.timeIntervalSince(restingAt ?? time)
        let rest = ease((pause - 1.55) / 1.67) * ease((hypot(delta.x, delta.y) / radius - 0.7) / 1.6)
        // Eyes acquire the target first. A critically damped neck follows it
        // without jumping in velocity on a reversal, even on a slow display.
        eyes = mix(eyes, mix(target, .zero, 0.10 * rest), 1 - exp(-dt * 34))
        let aim = mix(target, .zero, 0.39 * rest)
        func move(_ p: Double, _ speed: Double, _ end: Double) -> (CGFloat, CGFloat) {
            let w = 17.8
            let a = p - end
            let b = speed + w * a
            let decay = exp(-w * dt)
            return (end + (a + b * dt) * decay, (speed - w * b * dt) * decay)
        }
        (head.x, neckSpeed.x) = move(head.x, neckSpeed.x, aim.x)
        (head.y, neckSpeed.y) = move(head.y, neckSpeed.y, aim.y)
        shoulders = mix(shoulders, head, 1 - exp(-dt * 9.2))
    }
}

private func bound(_ x: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { max(lo, min(hi, x)) }
private func ease(_ u: CGFloat) -> CGFloat {
    let v = bound(u, 0, 1)
    return v * v * (3 - 2 * v)
}
private func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}

/// Separate clocks for breathing, eyelids and ears keep the cat from
/// mechanically repeating one common animation loop.
struct MimiMotion {
    var time: Double
    var reduced = false
    var breath: Double {
        if reduced { return 0 }
        let phase = time * 2.21 + 0.23 * sin(time * 0.91)
        return (sin(phase) + 0.13 * sin(phase * 2 - 0.3)) / 1.13
    }
    private func envelope(_ center: Double, _ attack: Double, _ release: Double, _ cycle: Double) -> Double {
        let local = time.truncatingRemainder(dividingBy: cycle) - center
        return 1 - ease(abs(local) / (local < 0 ? attack : release))
    }
    var lid: Double {
        if reduced { return 1 }
        var open = 1.0
        for (t, length) in [(2.17, 1.0), (5.64, 0.9), (5.98, 0.74), (11.85, 1.5), (16.26, 0.9)] {
            open = min(open, 1 - envelope(t, 0.078 * length, 0.145 * length, 18.73))
        }
        return open
    }
    func ear(_ side: Double) -> Double {
        if reduced { return 0 }
        let cycle = side < 0 ? 7.81 : 10.13
        let start = side < 0 ? 1.38 : 4.74
        let flick = envelope(start, 0.073, 0.16, cycle)
        let returnFlick = envelope(start + 0.20, 0.1, 0.19, cycle)
        return 10 * flick - 3 * returnFlick + 0.72 * sin(1.28 * time + side)
    }
    var sniff: Double {
        if reduced { return 0 }
        return envelope(3.4, 0.11, 0.18, 8.21) + 0.65 * envelope(3.81, 0.12, 0.27, 8.21)
    }
    var flick: Double {
        reduced ? 0 : envelope(3.8, 0.45, 0.81, 6.81) * sin(10.0 * time)
    }
}

enum MimiItem { case cat, yarn, fish }
enum MimiRelease: Equatable { case tap, handled, pet, throwBall, feed, cancel }

/// Transient drawing parameters. Room coordinates have their origin at the upper left.
struct MimiPlayFrame {
    var offset = CGPoint.zero
    var lift: CGFloat = 0
    var tilt: CGFloat = 0
    var holding = false
    var swing = 0.0
    var compression = 0.0
    var rub = CGPoint.zero
    var bat = 0.0
    var ball: CGPoint?
    var angle: CGFloat = 0
    var fish: CGPoint?
    var nearMouth = false
    var servedHere = false
    var reaching = false
    var reach = 0.0
    var lean = 0.0
    var heldItem: CGPoint? { ball ?? fish }
    var active: Bool { holding || heldItem != nil }
    var focus: CGPoint { CGPoint(x: 171 + offset.x, y: 112 + offset.y) }
}

/// A held object follows the pointer until release. The start point is kept
/// fixed so neither a changing pose nor an animation can move the grab point.
struct MimiDrag {
    let item: MimiItem
    let origin: CGPoint
    var point: CGPoint
    var sampled: Date
    var velocity = CGPoint.zero
    var moved = false
    var rubbed = false
    var began: Date?
    private(set) var lifting = false

    var delta: CGPoint { CGPoint(x: point.x - origin.x, y: point.y - origin.y) }
    var inside: Bool { (0...360).contains(point.x) && (0...240).contains(point.y) }
    var toyPoint: CGPoint {
        CGPoint(x: bound(point.x, 18, 342), y: bound(point.y, 18, 211))
    }
    var canFeed: Bool {
        inside && hypot((point.x - 171) / 45, (point.y - 131) / 35) <= 1
    }

    mutating func update(_ newPoint: CGPoint, at time: Date) {
        guard newPoint.x.isFinite && newPoint.y.isFinite else { return }
        if began == nil { began = time }
        let dt = time.timeIntervalSince(sampled)
        let dx = newPoint.x - point.x
        let dy = newPoint.y - point.y
        if dt > 0.095 { velocity = .zero }
        if dx != 0 || dy != 0 {
            let seconds = max(1.0 / 120, dt)
            let instant = CGPoint(x: bound(dx / seconds, -700, 700), y: bound(dy / seconds, -620, 620))
            velocity = mix(velocity, instant, 0.64)
            sampled = time
        }
        point = newPoint
        if hypot(delta.x, delta.y) >= 5 { moved = true }
        if !rubbed && (abs(delta.y) >= 11 || abs(delta.x) >= 26) { lifting = true }
    }
}

struct MimiInteraction {
    private(set) var drag: MimiDrag?
    private var dropped: MimiDrag?
    private var releaseTime: Date?
    private var served = false
    private var petTime: Date?
    private var contact = CGPoint.zero

    private static func touch(_ point: CGPoint) -> CGPoint {
        CGPoint(x: bound((point.x - 171) / 48, -1, 1), y: bound((point.y - 111) / 37, -1, 1))
    }

    mutating func caress(at point: CGPoint, time: Date) {
        guard point.x.isFinite, point.y.isFinite else { return }
        contact = Self.touch(point)
        petTime = time
    }

    static let dish = CGPoint(x: 42, y: 191)
    static func ballHome(game: Bool) -> CGPoint { CGPoint(x: game ? 284 : 307, y: 211) }

    mutating func move(_ item: MimiItem, from origin: CGPoint, to point: CGPoint, at time: Date) {
        if drag?.item != item {
            self = Self()
            drag = MimiDrag(item: item, origin: origin, point: origin, sampled: time)
        }
        drag?.update(point, at: time)
    }

    mutating func recordStroke() { drag?.rubbed = true }

    mutating func end(at point: CGPoint, time: Date, play: Bool, quiet: Bool, reduced: Bool) -> MimiRelease {
        guard var held = drag else { return .cancel }
        held.update(point, at: time)
        drag = nil
        guard held.moved else {
            if held.item == .cat && !quiet && held.inside { caress(at: point, time: time) }
            return .tap
        }
        guard held.item == .cat || play else { return .cancel }
        if !reduced && !quiet && held.inside {
            dropped = held
            releaseTime = time
        }
        guard held.inside else { return .cancel }
        switch held.item {
        case .cat: return held.rubbed ? .handled : .pet
        case .yarn: return .throwBall
        case .fish:
            served = held.canFeed
            if served { releaseTime = time }
            return served ? .feed : .cancel
        }
    }

    func frame(at time: Date, game: Bool, reduced: Bool = false) -> MimiPlayFrame {
        var f = MimiPlayFrame()
        let age = max(0, time.timeIntervalSince(releaseTime ?? .distantPast))
        f.servedHere = served && age < 4.8
        if let petTime, !reduced {
            let dt = time.timeIntervalSince(petTime)
            let strength = ease(dt / 0.12) * (1 - ease((dt - 0.21) / 0.62))
            f.rub = CGPoint(x: contact.x * strength, y: contact.y * strength)
        }
        guard let held = drag ?? dropped, held.moved else { return f }
        let carrying = drag != nil
        if !carrying && reduced { return f }
        switch held.item {
        case .cat:
            guard carrying || age < 0.60 else { break }
            let dx = held.delta.x
            let dy = held.delta.y
            // Touch the cheek first. Take the weight gradually past the
            // lifting threshold, including on a slow diagonal drag.
            let vertical = (abs(dy) - 10) / 18
            let horizontal = (abs(dx) - 25) / 20
            let grip = held.lifting ? ease(max(vertical, horizontal)) : 0
            if !reduced && grip < 1 {
                let elapsed = time.timeIntervalSince(held.began ?? time)
                let release = carrying ? 1 : 1 - ease(age / 0.28)
                let pressure = 0.8 * ease(elapsed / 0.12) * (1 - grip) * release
                f.rub = mix(f.rub, Self.touch(held.point), pressure)
            }
            guard grip > 0 else { break }
            let lift = grip * ease((hypot(dx * 0.87, dy) - 10) / 43)
            let height = bound(dy * grip - 14 * lift, -44, -6 * lift)
            // Complete the arc before weight transfers to the paws. The body
            // follows through above fixed feet instead of skating to the mark.
            let u = carrying ? 0 : min(1, age / 0.368)
            let descent = (1 - u * u) * (1 - 0.18 * u)
            let compression = reduced || carrying ? 0 : ease((age - 0.368) / 0.074) * (1 - ease((age - 0.442) / 0.147))
            f.offset = CGPoint(
                x: bound(dx, -87, 83) * grip * (1 - ease(u)),
                y: height * descent - 2 * sin(.pi * u) * lift)
            f.lift = lift * descent
            let gap = max(0, time.timeIntervalSince(held.sampled))
            let velocity = bound(held.velocity.x / 430, -1, 1)
            let damped = velocity * exp(-gap * 5.35) * cos(gap * 11.3)
            f.swing = reduced ? 0 : damped * f.lift
            f.tilt = reduced ? 0 : bound(7.7 * f.swing + 0.6 * sin(gap * 3.48) * f.lift, -8, 8)
            f.compression = compression * lift
            f.holding = true
        case .yarn:
            guard carrying || age < 1.65 else { break }
            let home = Self.ballHome(game: game)
            let flight = carrying ? (held.toyPoint, 0.0) : Self.flight(held, to: home, elapsed: age)
            let point = flight.0
            f.bat = reduced ? 0 : flight.1
            f.ball = point
            let anticipation = ease(time.timeIntervalSince(held.began ?? time) / 0.16)
            f.reach = anticipation * (carrying ? 1 : 1 - ease((age - 0.91) / 0.31))
            f.reaching = f.reach > 0
            f.angle = reduced ? 0 : (point.x - home.x) * 180 / (14 * .pi)
            // Lean from the shoulder. The supporting paw stays on the carpet.
            f.lean = bound((point.x - 171) * 0.11, -13, 13) * f.reach
        case .fish:
            guard carrying || (!served && age < 0.32) else { break }
            f.fish = carrying ? held.toyPoint : mix(held.toyPoint, Self.dish, ease(age / 0.32))
            f.nearMouth = carrying && held.canFeed
        }
        return f
    }

    /// Ballistic motion in points and seconds, sampled at a fixed step for
    /// consistent bounces across high refresh rates and delayed frames.
    private static func flight(_ drag: MimiDrag, to home: CGPoint, elapsed: Double) -> (CGPoint, Double) {
        var p = drag.toyPoint
        var v = drag.velocity
        var left = elapsed
        var impact: Double?
        while left > 0 {
            let dt = min(left, 1.0 / 120)
            left -= dt
            p.x += v.x * dt
            p.y += v.y * dt + 0.5 * 1150 * dt * dt
            v.y += 1150 * dt
            if p.x < 18 || p.x > 342 {
                p.x = bound(p.x, 18, 342)
                v.x *= -0.68
            }
            if p.y < 18 {
                p.y = 18
                v.y = abs(v.y) * 0.5
            }
            // A falling ball can meet one paw. A second swat would trap a
            // low throw in a perpetual bounce, so each throw has one contact.
            let side = p.x < 171 ? -1.0 : 1.0
            let distance = abs(p.x - 171)
            if impact == nil && elapsed - left < 0.70 && (26...87).contains(distance) && p.y >= 154 && p.y < 178
                && v.y >= 115
            {
                impact = elapsed - left + dt
                v.x = side * (163 + 0.33 * abs(v.x))
                v.y = -min(236, 132 + 0.24 * v.y)
            }
            if p.y >= 211 {
                p.y = 211
                v.y = abs(v.y) > 65 ? -abs(v.y) * 0.51 : 0
                v.x *= exp(-5.4 * dt)
            }
        }
        let age = elapsed - (impact ?? -4)
        let swat = age >= 0 && age < 0.25 ? 1 - ease(age / 0.25) : 0
        let rollStart = min(1.39, max(1.11, (impact ?? 0) + 0.78))
        return (mix(p, home, ease((elapsed - rollStart) / (1.65 - rollStart))), swat)
    }
}
