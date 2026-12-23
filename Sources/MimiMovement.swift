import Foundation

/// A single skeleton is animated by these weights. An interrupted movement
/// preserves the existing joint targets, never two overlaid cat images.
struct MimiBlend {
    fileprivate var weights: [MimiPose: Double]
    fileprivate var ages: [MimiPose: Double]
    init(_ pose: MimiPose, age: Double = 1.15) {
        weights = [pose: 1]
        ages = [pose: max(0, age)]
    }
    subscript(_ pose: MimiPose) -> Double { weights[pose] ?? 0 }
    func age(_ pose: MimiPose) -> Double { ages[pose] ?? 0 }
    /// One trajectory owns the toy from the resting spot to the batting paw
    /// and back. A real drag can take over without drawing a second ball.
    func toy(game: Bool) -> CGPoint? {
        let amount = self[.yarn]
        guard amount > 0 else { return nil }
        let home = MimiInteraction.ballHome(game: game)
        let phase = age(.yarn) * 4.6
        let u = min(amount, mimiEase(age(.yarn) / 0.47))
        let x = 116.0 + 25 * cos(phase)
        let y = 193.0 - 9 * abs(sin(phase))
        return CGPoint(x: home.x + (x - home.x) * u, y: home.y + (y - home.y) * u - 50 * sin(.pi * u))
    }

    func pulse(_ pose: MimiPose, _ start: Double, _ peak: Double, _ stop: Double) -> Double {
        let t = age(pose)
        return self[pose] * mimiEase((t - start) / (peak - start)) * (1 - mimiEase((t - peak) / (stop - peak)))
    }
}

func mimiEase(_ value: Double) -> Double {
    let u = min(1, max(0, value))
    return u * u * (3 - 2 * u)
}

/// Maintained only while the cat is on screen. Repeated head strokes can
/// renew a heart without winding the cat back to the start of a roll.
struct MimiMovement {
    private var from = MimiBlend(.curious)
    private var current: MimiPose?
    private var since = 0.0
    private var duration = 0.0
    private var lastTime: Double?
    private var entered = 0.0

    private func value(at time: Double) -> MimiBlend {
        guard let current else { return from }
        let dt = max(0, time - since)
        let age = dt + entered
        guard dt < duration else { return MimiBlend(current, age: age) }
        let step = mimiEase(dt / duration)
        var frame = MimiBlend(current, age: age)
        frame.weights[current] = step
        for (p, w) in from.weights where w > 0.000001 {
            frame.weights[p, default: 0] += w * (1 - step)
            if p != current { frame.ages[p] = from.age(p) + dt }
        }
        return frame
    }

    // Desktop clocks advance without a pointer timer when reduced motion is active.
    func view(_ pose: MimiPose, at time: Double, age: Double, reduced: Bool) -> MimiBlend {
        if reduced || current == nil { return MimiBlend(pose, age: reduced ? 1.15 : age) }
        return value(at: time)
    }

    mutating func sample(_ pose: MimiPose, at time: Double, age: Double = 0, reduced: Bool = false) -> MimiBlend {
        let dt = time - (lastTime ?? time)
        lastTime = time
        if reduced || current == nil || dt < 0 || (dt > 1.25 && current == pose) {
            current = pose
            since = time
            duration = 0
            entered = reduced ? 1.15 : max(0, age)
            from = MimiBlend(pose, age: entered)
        } else if current != pose {
            from = value(at: time)
            let low: Set<MimiPose> = [.flop, .stretch, .sleeping, .climb, .annoyed, .box]
            let leaving = current.map(low.contains) ?? false
            switch pose {
            case .sleeping: duration = 0.75
            case .flop: duration = 0.54
            case .stretch: duration = 0.64
            case .annoyed: duration = 0.52
            case .climb, .box: duration = 0.56
            case .typing, .wash, .pillow, .yarn: duration = 0.32
            default: duration = 0.20
            }
            if leaving { duration = max(0.46, duration) }
            if current == .yarn { duration = max(0.42, duration) }
            // Resume an interrupted action still present in the blend.
            entered = from[pose] > 0.05 ? from.age(pose) : 0
            current = pose
            since = time
        }
        return value(at: time)
    }
}

/// In profile the tail has twelve fixed-length links. When the tip wraps
/// in depth around the flank, blend projected joints instead of rotating
/// through 180 degrees in the floor plane. The moving tip trails the base.
struct MimiTail {
    let joints: [CGPoint]
    init(time: Double, reduced: Bool, lean: Double, lift: Double, swing: Double, curl: Double, turn: Double) {
        let angles = [13.0, 6, 0, -14, -43, -71, -89, -104, -110, -96, -72, -42]
        let resting: [(Double, Double)] = [
            (20, -29), (27, -32), (36, -34), (45, -32), (51, -26), (53, -18),
            (49, -12), (41, -8), (31, -6), (21, -5), (11, -5), (1, -5), (-9, -6),
        ]
        let reversed: [(Double, Double)] = [
            (23, -25), (26, -18), (24, -13), (16, -11), (8, -11), (-1, -14),
            (-9, -21), (-12, -31), (-10, -40), (-4, -49), (4, -55), (11, -61), (14, -68),
        ]
        let upright = max(0, 1 - curl - turn)
        func project(_ point: CGPoint, _ i: Int, _ flick: Double) -> CGPoint {
            let x = point.x * upright + resting[i].0 * curl + (reversed[i].0 + flick) * turn
            let y = point.y * upright + resting[i].1 * curl + reversed[i].1 * turn
            return CGPoint(x: x, y: y)
        }
        var pt = CGPoint(x: 29, y: -20)
        var chain = [project(pt, 0, 0)]
        let t = reduced ? 0 : time
        for i in angles.indices {
            let u = Double(i) / 11
            let delay = t - 0.41 * u
            let cycle = (delay + 15.7).truncatingRemainder(dividingBy: 15.7)
            func beat(_ when: Double, _ width: Double) -> Double {
                mimiEase(1 - abs(cycle - when) / width)
            }
            let wave =
                1.25 * sin(delay * 1.7) + 1.4 * sin(delay * 0.62)
                + 8.3 * beat(2.7, 1.21) - 6.5 * beat(4.5, 1.3) + 7 * beat(10.1, 1.9)
            let tip = 19 * beat(6.54, 0.31) - 11 * beat(6.9, 0.36) + 15 * beat(11.42, 0.45) - 8 * beat(12.06, 0.3)
            let weight = mimiEase((u - 0.12) / 0.7)
            let reaction = 3.3 * lean + 3 * lift - 10 * swing
            let follow = (wave + reaction) * weight + tip * mimiEase((u - 0.59) / 0.36)
            let base = angles[i] + (reduced ? 0 : follow)
            let radians = base * .pi / 180
            pt.x += 10.25 * cos(radians)
            pt.y += 10.25 * sin(radians)
            chain.append(project(pt, i + 1, reduced ? 0 : 0.38 * follow * u))
        }
        joints = chain
    }
}

/// Joint targets relative to the floor. The limbs are solved from the chest
/// towards the carpet so looking around does not translate the entire cat.
struct MimiBody {
    var hip, chest, head: CGPoint
    var tilt, roll, stretch, sleep, back, yawn, wash, chew, wave, lift, knead: Double
    var blend: MimiBlend
    var low: Double { roll + stretch + sleep }
    var backTurn: Double { sin(back * .pi) }

    init(
        blend a: MimiBlend, time: Double, play: MimiPlayFrame,
        gaze: CGPoint = .zero, shoulders: CGPoint = .zero, blink: Double = 0, reduced: Bool = false
    ) {
        blend = a
        let shoulders = reduced ? CGPoint.zero : shoulders
        let clock = MimiMotion(time: time, reduced: reduced)
        let breath = clock.breath
        let delayed = MimiMotion(time: time - 0.21, reduced: reduced).breath
        roll = a[.flop]
        stretch = a[.stretch]
        sleep = a[.sleeping]
        back = a[.annoyed]
        let weight = roll + stretch + sleep
        let upright = 1 - weight
        let attention = upright * (1 - back)
        let shift = sin(.pi * roll)
        let tic = reduced ? 0.0 : time
        let settling = play.compression
        lift = play.lift
        let rub = reduced ? CGPoint.zero : play.rub
        let h = a.age(.yawn)
        yawn = a[.yawn] * mimiEase((h - 0.28) / 0.84) * (1 - mimiEase((h - 1.49) / 0.65))
        wash = a.pulse(.wash, 0.10, 0.47, 1.06) + a.pulse(.wash, 1.12, 1.48, 2.10) + a.pulse(.wash, 2.18, 2.52, 3.13)
        let e = a.age(.eating)
        chew = a[.eating] * (1 - cos(max(0, e - 0.41) * 9.4)) * 0.5 * (1 - mimiEase((e - 2.55) / 0.6))
        wave =
            a.pulse(.bat, 0, 0.27, 0.80) + 0.86 * a.pulse(.bat, 0.82, 1.10, 1.61)
            + a[.welcome] * (1 - mimiEase((a.age(.welcome) - 1.48) / 0.62)) + a[.peek] + a[.climb] * 0.94
        knead = a[.purr] * mimiEase(a.age(.purr) / 0.17) * (1 - mimiEase((a.age(.purr) - 1.23) / 0.58))
        let turn = sin(.pi * back)
        let tuck = a[.box] * 7 + 2.6 * a[.typing] + 4 * shift
        let playLean = play.lean - 8 * a[.yarn] - 5 * a[.eating]
        let chestX = (shoulders.x * 4.9 + rub.x * 2.7 + playLean - 4 * wave) * attention
        let shY = 1.56 * breath + 5.1 * settling + 2.0 * blink - 3.2 * yawn
        hip = CGPoint(
            x: 30 * roll + 34 * stretch + 30 * sleep + 1.45 * shoulders.x * attention,
            y: -28 - 11 * roll - 24 * stretch - 6 * sleep + 1.3 * settling)
        chest = CGPoint(
            x: chestX - 18 * roll - 20 * stretch - 8 * sleep - 7 * shift + 5.3 * turn,
            y: -59 + 18 * roll + 27 * stretch + 24 * sleep + shY + tuck * 0.54)
        let tiltDown = 4 * a[.typing] + 6 * chew + 5 * a[.eating] + 5 * a[.wash] - 4 * wash
        let look = 1 - 0.93 * sleep - back - 0.58 * roll - 0.52 * a[.eating]
        let turnX = 11.5 * gaze.x * look + 6.4 * rub.x + chestX * 0.65
        let turnY = 7.7 * gaze.y * look - rub.y * 7.6 + clock.sniff * 0.74
        let nuzzle = -4.1 * a.pulse(.purr, 0.03, 0.48, 1.4) + 2.2 * a.pulse(.blink, 0, 0.19, 0.65)
        let brace = 4 * shift + 2.8 * sin(.pi * stretch) + 8.2 * settling - 2.6 * play.bat
        let headX = turnX - 46 * roll - 36 * stretch - 30 * sleep - shift * 8 + turn * 10
        let headY = -97 + 41 * roll + 41 * stretch + 49 * sleep + (1.12 * delayed + turnY)
        head = CGPoint(
            x: headX - 7 * wash - 2 * lift * play.swing,
            y: headY + tiltDown + tuck + brace + nuzzle - 9.6 * yawn + 3 * blink - 3.5 * wave)
        let cock = -7 * a[.blink] - 8 * a[.purr] + 6.5 * a[.peek] + 3.2 * a[.watching] - 11 * a[.pillow]
        let idle = 1.1 * delayed + (reduced ? 0 : (0.72 * sin(0.91 * tic) + 0.49 * sin(1.79 * tic)))
        let reaction = -11 * rub.x + 4.0 * gaze.x * look + 3 * play.swing - 3 * settling
        tilt = cock + idle + reaction - 34 * roll - 9 * stretch - 10 * sleep - 11 * wash + 9 * turn - 8 * shift
    }
}
