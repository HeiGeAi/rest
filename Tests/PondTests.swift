import CoreGraphics
import Foundation

@main enum PondTests {
    static func main() {
        testCasting()
        testRound()
        testTide()
        testSwimming()
        testRoutes()
        print("Pond geometry and casting passed")
    }

    static func testCasting() {
        let a = CGPoint(x: 48, y: 52)
        var net = PondNet(a)
        precondition(net.isTap && net.includes(CGPoint(x: 58, y: 48)))
        precondition(!net.includes(CGPoint(x: 88, y: 44)))
        for pt in [CGPoint(x: 150, y: 52), CGPoint(x: 150, y: 188), CGPoint(x: 50, y: 186)] {
            net.append(pt)
        }
        precondition(!net.isTap && net.includes(CGPoint(x: 110, y: 115)))
        precondition(!net.includes(CGPoint(x: 210, y: 115)))
        precondition(net.includes(CGPoint(x: 152, y: 85)), "Give the fish a little edge forgiveness")
        precondition(!net.includes(CGPoint(x: 152, y: 85), danger: true))
        for i in 0..<5000 { net.append(CGPoint(x: CGFloat(i % 308), y: CGFloat((i * 51) % 235))) }
        precondition(net.points.count <= 240 && net.points.first == a)
        let valid = net
        net.append(CGPoint(x: CGFloat.nan, y: 4))
        precondition(net.points == valid.points)
    }

    static func circle(_ engine: inout MoonPond, x: Double, y: Double, radius: Double, samples: Int = 32) {
        for i in 0...samples {
            let angle = Double(i) * 2 * .pi / Double(samples)
            let p = CGPoint(x: x + radius * cos(angle), y: y + radius * sin(angle))
            if i == 0 { engine.press(p) } else { engine.drag(p) }
        }
    }

    static func testRound() {
        var pond = MoonPond(seed: 1)
        let now = pond.fish
        for fish in now {
            precondition(pond.hoverTarget(fish.point)?.id == fish.id)
        }
        precondition(pond.hoverTarget(CGPoint(x: 7, y: 278)) == nil && pond.net == nil)
        precondition(pond.hoverTarget(CGPoint(x: 80, y: 124))?.kind == .koi && pond.score == 0)

        var claims = 0
        func claim() -> Bool {
            claims += 1
            return true
        }
        pond.advance(7)
        precondition(pond.stage == .ready && pond.remaining == 24 && pond.score == 0)
        precondition(pond.fish.first!.id == now.first!.id)
        pond.press(CGPoint(x: 3, y: 3))
        pond.release(at: CGPoint(x: 3, y: 3), claim: claim)
        precondition(pond.stage == .ready && claims == 0)
        circle(&pond, x: 111, y: 135, radius: 60)
        precondition(pond.selection.count >= 3 && !pond.danger)
        pond.release(at: pond.net!.tip) { false }
        precondition(pond.stage == .ready && pond.score == 0 && pond.net == nil)
        circle(&pond, x: 111, y: 135, radius: 60)
        pond.release(at: CGPoint(x: -1, y: 135), claim: claim)
        precondition(pond.net == nil && claims == 0)
        circle(&pond, x: 111, y: 135, radius: 60)
        let count = pond.selection.count
        pond.release(at: pond.net!.tip, claim: claim)
        precondition(pond.stage == .playing && pond.score > count * 10 && claims == 1)
        precondition(pond.caught == count && pond.largest == count && pond.chain == 1)
        let saved = pond.score
        pond.advance(0.5)
        let thorn = pond.fish.first { $0.kind == .thorn }!.point
        pond.press(thorn)
        precondition(pond.danger)
        pond.release(at: thorn, claim: claim)
        precondition(pond.chain == 0 && claims == 1 && pond.score == saved)
        pond.advance(0.4)
        let one = pond.fish.first { $0.visible && $0.kind != .thorn }!.point
        pond.press(one)
        pond.release(at: one, claim: claim)
        precondition(pond.score > saved && claims == 1)
        pond.press(one)
        pond.advance(23.11)
        precondition(pond.stage == .finished && pond.remaining == 0 && pond.net == nil)
        let final = pond.score
        pond.press(one)
        pond.release(at: one, claim: claim)
        precondition(pond.score == final && pond.stage == .finished && claims == 1)
        print("First success, missed and cancelled casts, locked round, puffer, expiry and one claim passed")
    }

    static func testTide() {
        var pond = MoonPond(seed: 31)
        var claims = 0
        for _ in 0..<7 {
            let f = pond.fish.first { $0.visible && $0.kind != .thorn }!
            pond.press(f.point)
            pond.release(at: f.point) {
                claims += 1
                return true
            }
            pond.advance(0.32)
        }
        precondition(claims == 1 && pond.longestChain == 7 && pond.caught == 7)
        precondition(pond.tide > 4 && pond.tide <= 5 && !pond.fish.contains { $0.kind == .thorn })
        let moon = pond.fish.first { $0.visible && $0.kind == .moon }!
        pond.press(moon.point)
        let splash = pond.release(at: moon.point) { false }
        precondition(pond.moons == 1 && splash?.jackpot == true && splash!.points >= 100)
        pond.advance(5.1)
        precondition(pond.tide == 0 && pond.chain == 0 && pond.charge == 0)
        precondition(pond.fish.filter { $0.kind == .thorn && $0.visible }.count == 2)
        precondition(!pond.fish.contains { $0.kind == .moon })
        print("Seven catches, moon tide, prize fish and recovery passed")
    }

    static func testSwimming() {
        var a = MoonPond(seed: 3)
        var b = MoonPond(seed: 4)
        a.advance(3)
        b.advance(3)
        precondition(a.fish[0].point != CGPoint(x: 80, y: 124))
        for i in 0..<2 {
            var sample = i == 0 ? a : b
            circle(&sample, x: 111, y: 135, radius: 60)
            precondition(!sample.danger && sample.selection.count == 3)
            sample.release(at: sample.net!.tip) { true }
            if i == 0 { a = sample } else { b = sample }
        }
        var held = a
        held.press(CGPoint(x: 22, y: 18))
        let from = a.fish[5].point
        a.advance(0.2)
        b.advance(0.2)
        held.advance(0.2)
        func dist(_ p: CGPoint) -> Double { hypot(from.x - p.x, from.y - p.y) }
        precondition(dist(held.fish[5].point) < dist(a.fish[5].point) * 0.55)
        precondition(abs(held.remaining - a.remaining) < 0.0001)
        precondition(a.fish[3].point != b.fish[3].point)
        var movement = 0.0
        for _ in 0..<1350 {
            let p = a.fish[5].point
            a.advance(1.0 / 60.0)
            for fish in a.fish {
                precondition(MoonPond.pool.insetBy(dx: 14, dy: 14).contains(fish.point))
                precondition(fish.heading.isFinite && fish.rhythm.isFinite)
            }
            movement += hypot(p.x - a.fish[5].point.x, p.y - a.fish[5].point.y)
        }
        precondition(movement > 540 && a.fish.allSatisfy { $0.visible })
        print("School drift, fresh routes, bounded swimming, net slowdown and respawn passed")
    }

    /// Three repeatable play styles: small single taps, careful loops, and a
    /// sweep around the entire perimeter. No access to scoring internals.
    static func testRoutes() {
        var pairs = 0
        var overlaps = 0
        var crowded = 0
        var frames = 0
        for mode in 0...2 {
            var total = 0
            var prizes = 0
            var high = 0
            for seed in 0..<40 {
                var run = MoonPond(seed: UInt64(seed * 73 + 5))
                var debits = 0
                for attempt in 0..<32 {
                    guard run.stage != .finished else { break }
                    let options = run.fish.filter { $0.visible && $0.kind != .thorn }
                    let best = options.max { $0.kind.points < $1.kind.points }
                    let choice = best?.kind == .moon ? best : options.first
                    guard let target = choice else {
                        run.advance(0.5)
                        continue
                    }
                    let p = target.point
                    if mode == 0 {
                        run.press(p)
                    } else if mode == 2 && attempt > 0 {
                        run.press(CGPoint(x: 4, y: 4))
                        for v in [CGPoint(x: 354, y: 4), CGPoint(x: 354, y: 312), CGPoint(x: 5, y: 312)] { run.drag(v) }
                    } else {
                        let radius = 61.0
                        let x = min(296.0, max(64.0, p.x))
                        let y = min(252.0, max(64.0, p.y))
                        circle(&run, x: x, y: y, radius: radius)
                        if run.danger {
                            run.cancel()
                            run.press(p)
                        }
                    }
                    let tip = run.net!.tip
                    run.advance(0.19)
                    run.release(at: tip) {
                        debits += 1
                        return true
                    }
                    for _ in 0..<6 {
                        run.advance(0.15)
                        let show = run.fish.filter { $0.visible }
                        for a in show {
                            for b in show where b.id > a.id {
                                pairs += 1
                                if hypot(a.point.x - b.point.x, a.point.y - b.point.y) < 23 { overlaps += 1 }
                            }
                        }
                        frames += 1
                        if show.filter({ $0.point.x < 65 || $0.point.x > 295 || $0.point.y < 65 || $0.point.y > 251 })
                            .count > 7
                        {
                            crowded += 1
                        }
                    }
                }
                precondition(debits == 1 && run.stage == .finished)
                precondition(run.moons <= run.caught / 8)
                total += run.score
                high = max(high, run.score)
                if run.moons > 0 { prizes += 1 }
            }
            print(
                "40 runs", ["tap", "loop", "perimeter"][mode], "average", total / 40, "high", high, "prize runs", prizes
            )
            if mode < 2 { precondition(prizes > 30) } else { precondition(high < 150) }
        }
        print("Overlapping pairs", overlaps, "of", pairs, "crowded frames", crowded, "of", frames)
        precondition(overlaps * 120 < pairs && crowded * 4 < frames)
    }
}
