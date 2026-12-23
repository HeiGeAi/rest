import Foundation

@main struct MimiMovementTests {
    static func main() {
        // Leaving eye contact partway through a slow blink must not
        // force the eyes completely open in a single display frame.
        var gaze = MimiSight()
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        for i in 0...31 {
            gaze.follow(.zero, radius: 54, at: now.addingTimeInterval(Double(i) / 30))
        }
        let closed = gaze.slowBlink
        gaze.follow(CGPoint(x: 500, y: 4), radius: 54, at: now.addingTimeInterval(32.0 / 30))
        let moving = gaze.slowBlink
        gaze.follow(CGPoint(x: 490, y: 7), radius: 54, at: now.addingTimeInterval(39.0 / 30))
        print("Interrupted blink closure before, next frame, and after", closed, moving, gaze.slowBlink)
        if closed < 0.95 || moving < 0.65 || gaze.slowBlink > 0.01 { exit(1) }
        let frozen = MimiBody(blend: MimiBlend(.curious), time: 11, play: MimiPlayFrame(), reduced: true)
        let glanced = MimiBody(
            blend: MimiBlend(.curious), time: 12, play: MimiPlayFrame(),
            shoulders: CGPoint(x: 1, y: 0), reduced: true)
        print("Reduced motion shoulder displacement", glanced.chest.x - frozen.chest.x)
        if frozen.chest != glanced.chest || frozen.hip != glanced.hip || frozen.head != glanced.head { exit(1) }
        var cast = MimiMovement()
        var frame = cast.sample(.curious, at: 10, age: 1)
        precondition(frame[.curious] == 1)
        frame = cast.sample(.flop, at: 10.1)
        precondition(frame[.curious] == 1 && frame[.flop] == 0)
        frame = cast.sample(.flop, at: 10.36)
        precondition((0.18...0.82).contains(frame[.flop]))
        let mid = frame[.flop]
        // A second stroke, a new reaction and an immediate drag must each
        // continue from the last rendered body, including halfway through a roll.
        frame = cast.sample(.flop, at: 10.36, age: 0)
        precondition(frame[.flop] == mid && frame.age(.flop) > 0.25)
        frame = cast.sample(.bat, at: 10.36)
        precondition(frame[.flop] == mid && frame[.bat] == 0)
        frame = cast.sample(.watching, at: 10.41)
        precondition(abs(frame[.flop] - mid) < 0.08)
        frame = cast.sample(.watching, at: 10.99)
        precondition(frame[.watching] > 0.99)
        frame = cast.sample(.sleeping, at: 11, reduced: true)
        precondition(frame[.sleeping] == 1 && frame[.watching] == 0)
        frame = cast.sample(.stretch, at: 2)
        precondition(frame[.stretch] == 1)
        print("Roll, repeated pet, interrupted gesture, reduced motion and clock reset passed")

        // The corner view receives pose changes only, separated by long quiet periods.
        var corner = MimiMovement()
        _ = corner.sample(.peek, at: 0)
        let resting = corner.sample(.curious, at: 1.71)
        precondition(resting[.peek] > 0.99 && resting[.curious] < 0.01)
        for fps in [15, 24, 30, 60, 120] {
            var rig = MimiMovement()
            var last = rig.sample(.curious, at: 0)
            var delta = 0.0
            for i in 1...fps * 24 {
                let sec = Double(i) / Double(fps)
                let pose = MimiPose.allCases[Int(sec) % MimiPose.allCases.count]
                let f = rig.sample(pose, at: sec)
                var total = 0.0
                for k in MimiPose.allCases {
                    precondition((0...1.00001).contains(f[k]))
                    total += f[k]
                    delta = max(delta, abs(f[k] - last[k]))
                }
                precondition(abs(total - 1) < 0.0001)
                last = f
            }
            precondition(delta * Double(fps) < 10.1)
            print("Continuous poses at", fps, "fps. Max weight change", delta)
        }
        for pose in [MimiPose.flop, .stretch, .sleeping, .wash, .annoyed, .yawn, .bat] {
            var performer = MimiMovement()
            var last: MimiBody?
            var high = 0.0
            var maximum = 0.0
            var yawns = 0
            var open = false
            for i in 0...180 {
                let time = Double(i) / 30
                let frame = performer.sample((12...141).contains(i) ? pose : .curious, at: time)
                let sample = MimiBody(blend: frame, time: time, play: MimiPlayFrame())
                if let last {
                    maximum = max(maximum, hypot(sample.head.x - last.head.x, sample.head.y - last.head.y))
                }
                if sample.yawn > 0.5 && !open { yawns += 1 }
                open = sample.yawn > 0.5
                high = max(high, sample.head.y + 96)
                last = sample
            }
            print("Head motion", pose, "largest 30fps step", maximum, "drop", high)
            precondition(maximum < 13)
            if [.flop, .stretch, .sleeping].contains(pose) { precondition(high > 34) }
            if pose == .yawn { precondition(yawns == 1) }
        }
        // The tail moves through a chain of joints. Its length is independent
        // of breathing and direction in the plane of the screen.
        var shortest = 1000.0
        var longest = 0.0
        var maxJump = 0.0
        var lastTip: CGPoint?
        for i in 0...720 {
            let t = Double(i) / 30
            let tail = MimiTail(time: t, reduced: false, lean: sin(t), lift: 0, swing: 0, curl: 0, turn: 0)
            let length = zip(tail.joints, tail.joints.dropFirst()).reduce(0.0) { sum, pair in
                sum + hypot(pair.1.x - pair.0.x, pair.1.y - pair.0.y)
            }
            shortest = min(shortest, length)
            longest = max(longest, length)
            let tip = tail.joints.last!
            if let prior = lastTip { maxJump = max(maxJump, hypot(tip.x - prior.x, tip.y - prior.y)) }
            lastTip = tip
            precondition(tail.joints.allSatisfy { $0.x < 108 && $0.y < -7 })
        }
        precondition(shortest > 98 && longest - shortest < 0.01 && maxJump < 6)
        print("Resting tail span", shortest, longest, "max tip travel", maxJump)
        var lowPoint = -1000.0
        var outliers = 0
        for i in 0...80 {
            let u = Double(i) / 80
            for curl in [0.0, u, u * 0.5] {
                let tail = MimiTail(
                    time: 12 * u, reduced: false, lean: sin(20 * u), lift: 0, swing: 0, curl: curl, turn: u - curl)
                for joint in tail.joints {
                    lowPoint = max(lowPoint, joint.y)
                    if joint.y > -3 || joint.x > 111 { outliers += 1 }
                }
            }
        }
        print("Tail outside floor or room during sleep and turn", outliers, "lowest point", lowPoint)
        if outliers != 0 { exit(1) }
    }
}
