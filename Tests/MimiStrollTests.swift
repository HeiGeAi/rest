import Foundation

@main struct MimiStrollTests {
    static func main() {
        for fps in [15, 30, 60, 120] {
            for left in [true, false] {
                var walk = MimiStroll(seed: 376, width: 1040, left: left)
                var previous = walk.frame
                precondition(previous.x == (left ? 0 : 1040))
                var span = 0.0
                var peak = 0.0
                var sleep = 0.0
                var firstStep = 999.0
                var firstNap = 999.0
                var wakes = 0
                var visits = 0
                var towardLeft = false
                var towardRight = false
                var slipped = 0.0
                var contacts = 0
                for i in 0...fps * 420 {
                    let t = Double(i) / Double(fps)
                    let f = walk.advance(at: t)
                    let d = f.x - previous.x
                    peak = max(peak, abs(d) * Double(fps))
                    precondition((0...1040).contains(f.x))
                    if f.pose == .sleeping {
                        precondition(f.gait.amount == 0 && d == 0)
                        firstNap = min(firstNap, t)
                        sleep += 1 / Double(fps)
                        if previous.pose != .sleeping { visits += 1 }
                    } else if previous.pose == .sleeping {
                        precondition(f.pose == .stretch)
                        wakes += 1
                    }
                    if abs(d) > 0.0001 {
                        towardLeft = towardLeft || d < 0
                        towardRight = towardRight || d > 0
                        firstStep = min(firstStep, t)
                        precondition(f.gait.direction * d > 0 && f.gait.amount > 0.96)
                        span = max(span, left ? f.x : 1040 - f.x)
                    }
                    if f.gait.amount == 1 && previous.gait.amount == 1 {
                        for fore in [true, false] {
                            for near in [true, false] {
                                let a = previous.gait.foot(fore: fore, near: near)
                                let b = f.gait.foot(fore: fore, near: near)
                                if a.lift == 0 && b.lift == 0 {
                                    contacts += 1
                                    slipped = max(slipped, abs(d + (b.x - a.x) * 0.55))
                                }
                            }
                        }
                    }
                    previous = f
                }
                print(
                    "Route", fps, left, "span", span, "peak", peak, "steps / nap at", firstStep, firstNap, "naps",
                    visits, "asleep", sleep, "slip", slipped)
                precondition(firstStep < 5 && firstNap > 10 && firstNap < 55)
                precondition(towardLeft && towardRight && span > 660 && peak < 85)
                precondition(sleep > 25 && sleep < 180 && wakes >= 2 && visits <= 6)
                precondition(contacts > 300 && slipped < 0.005)
            }
        }
        var intent = MimiPointerIntent()
        let cursor = CGPoint(x: 130, y: 61)
        for i in 0...120 {
            let inside = abs(60 - i) < 27
            precondition(!intent.update(point: cursor, inside: inside, at: Double(i) / 30))
        }
        precondition(intent.update(point: CGPoint(x: 183, y: 58), inside: true, at: 4.1))
        precondition(intent.update(point: CGPoint(x: 183, y: 58), inside: true, at: 4.55))
        precondition(!intent.update(point: CGPoint(x: 183, y: 58), inside: true, at: 6.2))
        precondition(!intent.update(point: cursor, inside: false, at: 6.4))
        print("A parked cursor is never a pet. Real entry arms the dwell and exit disarms it.")
        var pet = MimiStroll(seed: 1, width: 880, left: false)
        for i in 0...180 { _ = pet.advance(at: Double(i) / 30) }
        let start = pet.frame.x
        precondition(start < 840)
        for i in 181...240 { _ = pet.advance(at: Double(i) / 30, engaged: true) }
        precondition(abs(pet.frame.x - start) < 10 && pet.frame.gait.amount == 0)
        let stop = pet.frame.x
        _ = pet.advance(at: 5700)
        _ = pet.advance(at: 1)
        precondition(abs(pet.frame.x - stop) < 0.01)
        for i in 1...4800 {
            let f = pet.advance(at: 1 + Double(i) / 30, reduced: true)
            precondition(f.x == stop && f.gait.amount == 0)
        }
        for i in 0...1000 { _ = pet.advance(at: 170 + Double(i) / 30) }
        precondition(abs(pet.frame.x - stop) > 40)
        for _ in 0..<12000 {
            if pet.frame.pose == .sleeping { break }
            _ = pet.advance(at: pet.lastTick + 0.05)
        }
        precondition(pet.frame.pose == .sleeping)
        let before = pet.frame.x
        _ = pet.advance(at: pet.lastTick + 0.03, engaged: true)
        precondition(pet.frame.x == before && pet.frame.pose != .sleeping)
        print("Stop to greet, wake on touch, zero drift in reduced motion and no gap teleport passed")
        for width in [0.0, 12, 66, 168, 320, 1299, 3400] {
            var cat = MimiStroll(seed: 8, width: width, left: true)
            for i in 0..<3500 {
                let f = cat.advance(at: Double(i) / 15)
                precondition(f.x.isFinite && (0...width).contains(f.x))
                if width < 66 { precondition(f.x == 0) }
                if i == 500 { cat.resize(width: width / 3) }
                if i > 500 { precondition(f.x <= width / 3) }
            }
        }
        print("Narrow displays and changes to the usable desktop area passed")
    }
}
