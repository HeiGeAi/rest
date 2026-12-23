import Foundation

/// The pool uses points in a 360 by 316 rectangle. Only the in-progress
/// cast and the most recent splash need a path. Neither reaches the store.
struct PondNet {
    private(set) var points: [CGPoint]
    static let tapRadius: CGFloat = 24
    init(_ start: CGPoint) { points = [start] }
    var tip: CGPoint { points.last! }

    mutating func append(_ p: CGPoint) {
        guard p.x.isFinite, p.y.isFinite, hypot(p.x - tip.x, p.y - tip.y) >= 2 else { return }
        if points.count >= 240 {
            points = stride(from: 0, to: points.count, by: 2).map { points[$0] }
        }
        points.append(p)
    }
    var isTap: Bool {
        guard points.count >= 3 else { return true }
        let start = points[0]
        var area = 0.0
        for i in 2..<points.count {
            let a = points[i - 1]
            let b = points[i]
            area += abs((a.x - start.x) * (b.y - start.y) - (b.x - start.x) * (a.y - start.y))
            if area > 300 { return false }
        }
        return true
    }
    func includes(_ p: CGPoint, danger: Bool = false) -> Bool {
        if isTap { return hypot(tip.x - p.x, tip.y - p.y) <= (danger ? 16 : Self.tapRadius) }
        var inside = false
        var a = tip
        for b in points {
            if (a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            if !danger {
                let dx = b.x - a.x
                let dy = b.y - a.y
                let k = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / max(0.01, dx * dx + dy * dy)))
                let x = a.x + k * dx - p.x
                let y = a.y + k * dy - p.y
                if x * x + y * y <= 5.5 * 5.5 { return true }
            }
            a = b
        }
        return inside
    }
}

enum PondSpecies: Int {
    case koi, blue, gold, thorn, moon
    var points: Int {
        switch self {
        case .koi, .blue: return 10
        case .gold: return 30
        case .thorn: return 0
        case .moon: return 100
        }
    }
}

struct PondFish {
    let id: Int
    var kind: PondSpecies
    var point: CGPoint
    var heading: Double
    var rhythm: Double
    var delay: Double = 0
    var visible: Bool { delay <= 0 }
    var speed: Double {
        switch kind {
        case .moon: return 99
        case .gold: return 68
        case .thorn: return 29
        default: return 39 + Double(id % 4) * 5
        }
    }
}

struct PondSplash {
    let time: Double
    let center: CGPoint
    let fish: [PondFish]
    let points: Int
    let blocked: Bool
    let litMoon: Bool
    var jackpot: Bool { fish.contains { $0.kind == .moon } }
}

struct MoonPond {
    enum Stage { case ready, playing, finished }
    static let pool = CGRect(x: 0, y: 0, width: 360, height: 316)
    static let duration: TimeInterval = 24
    let seed: UInt64
    var reduced = false
    private(set) var stage = Stage.ready
    private(set) var time = 0.0
    private(set) var remaining = duration
    private(set) var score = 0
    private(set) var caught = 0
    private(set) var largest = 0
    private(set) var chain = 0
    private(set) var longestChain = 0
    private(set) var moons = 0
    static let goal = 7
    static let tideDuration = 5.0
    private(set) var charge = 0
    private(set) var tide = 0.0
    private var waterTime = 0.0
    private var formation: [PondFish] = []
    private(set) var fish: [PondFish] = []
    private(set) var net: PondNet?
    private(set) var splashes: [PondSplash] = []
    private var lastCatch = -10.0
    private var lastCast = -10.0
    var chainLeft: Double { chain > 0 ? max(0, 1 - (time - lastCatch) / 2.6) : 0 }

    init(seed: UInt64) {
        self.seed = seed
        // The first three koi are an inviting, always safe first cast.
        let layout: [(PondSpecies, Double, Double, Double)] = [
            (.koi, 80, 124, -0.66), (.blue, 119, 105, -0.20), (.koi, 127, 160, 2.57),
            (.gold, 268, 70, 2.3), (.blue, 299, 191, 1.76), (.koi, 246, 233, -0.31),
            (.koi, 75, 250, -0.54), (.blue, 135, 258, 0.34), (.blue, 146, 41, 0.23),
            (.koi, 290, 139, 2.8), (.thorn, 200, 172, -2.52), (.thorn, 218, 54, 1.05),
        ]
        for (i, item) in layout.enumerated() {
            fish.append(
                PondFish(
                    id: i, kind: item.0, point: CGPoint(x: item.1, y: item.2),
                    heading: item.3, rhythm: Double(i) * 1.78))
        }
        formation = fish
    }

    private func selected(_ net: PondNet) -> [PondFish] {
        let all = fish.filter { $0.visible && net.includes($0.point, danger: $0.kind == .thorn) }
        if net.isTap {
            func distance(_ f: PondFish) -> Double { hypot(f.point.x - net.tip.x, f.point.y - net.tip.y) }
            if let closest = all.min(by: { distance($0) < distance($1) }) { return [closest] }
        }
        return all
    }
    func hoverTarget(_ point: CGPoint) -> PondFish? {
        guard stage != .finished, net == nil, Self.pool.contains(point) else { return nil }
        return selected(PondNet(point)).first
    }
    var selection: [PondFish] { net.map(selected) ?? [] }
    var danger: Bool { selection.contains { $0.kind == .thorn } }
    mutating func press(_ p: CGPoint) {
        guard stage != .finished, Self.pool.contains(p) else { return }
        net = PondNet(p)
    }
    mutating func drag(_ p: CGPoint) {
        guard p.x.isFinite, p.y.isFinite else { return }
        net?.append(CGPoint(x: min(360, max(0, p.x)), y: min(316, max(0, p.y))))
    }
    mutating func cancel() { net = nil }

    @discardableResult
    mutating func release(at p: CGPoint, claim: () -> Bool) -> PondSplash? {
        defer { net = nil }
        guard var trace = net, Self.pool.contains(p), stage != .finished else { return nil }
        trace.append(p)
        let targets = selected(trace)
        let blocked = targets.contains { $0.kind == .thorn }
        let catchable = !targets.isEmpty && !blocked
        if stage == .ready && catchable {
            guard claim() else { return nil }
            stage = .playing
        }
        if stage == .playing && time - lastCast < 0.12 { return nil }
        var center = p
        if let danger = targets.first(where: { $0.kind == .thorn }) {
            center = danger.point
        } else if !targets.isEmpty {
            center = CGPoint(
                x: targets.reduce(0) { $0 + $1.point.x } / CGFloat(targets.count),
                y: targets.reduce(0) { $0 + $1.point.y } / CGFloat(targets.count))
        }
        let before = score
        var litMoon = false
        if catchable {
            let n = targets.count
            chain = chainLeft > 0 ? chain + 1 : 1
            lastCatch = time
            longestChain = max(chain, longestChain)
            caught += n
            largest = max(largest, n)
            let value = targets.reduce(0) { $0 + $1.kind.points } + 5 * n * (n - 1)
            score += value * (4 + min(4, chain - 1)) / 4
            for f in targets {
                if f.kind == .moon { moons += 1 }
                fish[f.id].delay = (f.kind == .moon ? tide + 0.01 : 0.72 + 0.055 * Double(f.id % 5))
            }
            if tide <= 0 {
                charge += n
                if charge >= Self.goal {
                    charge = 0
                    tide = Self.tideDuration
                    litMoon = true
                    // The two puffers dive for five seconds. The moon fish is unique per tide.
                    for i in fish.indices where fish[i].kind == .thorn {
                        fish[i].kind = i == fish.count - 1 ? .moon : .gold
                    }
                }
            }
        } else {
            chain = 0
        }
        if stage == .playing { lastCast = time }
        let splash = PondSplash(
            time: time, center: center, fish: catchable ? targets : [],
            points: score - before, blocked: blocked, litMoon: litMoon)
        splashes.append(splash)
        if splashes.count > 8 { splashes.removeFirst() }
        return splash
    }

    mutating func advance(_ dt: TimeInterval) {
        guard dt.isFinite && dt > 0 && stage != .finished else { return }
        time += dt
        splashes.removeAll { time - $0.time >= 0.95 }
        if stage == .ready {
            // Leave a gentle current in the shallows. The tutorial shoal stays together.
            waterTime += min(dt, 10) * (net == nil ? 1 : 0.27) * (reduced ? 0.35 : 1)
            for i in fish.indices {
                let f = formation[i]
                let k = waterTime * 0.74 + f.rhythm
                fish[i].point = CGPoint(x: f.point.x + 6 * sin(k), y: f.point.y + 5 * cos(k * 1.25))
                fish[i].heading = f.heading + 0.24 * sin(k * 1.1)
                fish[i].rhythm = f.rhythm + waterTime * 4.5
            }
            return
        }
        remaining = max(0, remaining - dt)
        if chainLeft == 0 { chain = 0 }
        if remaining < 0.000001 {
            finish()
            return
        }
        if tide > 0 {
            tide = max(0, tide - dt)
            if tide == 0 {
                for i in fish.indices where formation[i].kind == .thorn {
                    fish[i].kind = .thorn
                    fish[i].delay = 0
                }
            }
        }
        // Real time controls the deadline, never the number of rendered frames.
        // Skip long stalls instead of replaying thousands of catch-up steps.
        for i in fish.indices where !fish[i].visible {
            fish[i].delay -= dt
            if fish[i].visible { resurface(i) }
        }
        var left = min(dt, 0.4) * (net == nil ? 1 : 0.28) * (reduced ? 0.57 : 1)
        while left > 0 {
            let step = min(1.0 / 60.0, left)
            swim(step)
            left -= step
        }
    }

    private var variation: Double { Double(seed % 991) * 0.373 }

    /// Search several shallows and choose a clear spot. A new fish cannot
    /// materialise directly under an existing one in a dense school.
    private mutating func resurface(_ index: Int) {
        let phase = variation + Double(index) * 2.31 + Double(caught) * 0.714
        var best = CGPoint.zero
        var clearance = -1.0
        for n in 0..<14 {
            let k = phase + Double(n) * 1.76
            let pt = CGPoint(x: 180 + 139 * sin(k), y: 158 + 119 * cos(k * 1.65))
            var gap = 400.0
            for f in fish where f.visible && f.id != index {
                gap = min(gap, hypot(pt.x - f.point.x, pt.y - f.point.y))
            }
            if gap > clearance {
                best = pt
                clearance = gap
            }
            if gap > 64 { break }
        }
        fish[index].point = best
        fish[index].heading = atan2(158 - best.y, 180 - best.x)
    }

    /// Steer toward a moving school leader, with a passing current, separation
    /// and a shallow-water turn. Rotation is bounded, including at a shoreline.
    private mutating func swim(_ dt: Double) {
        waterTime += dt
        let school = fish
        for f in school where f.visible {
            let i = f.id
            let x = f.point.x
            let y = f.point.y
            let phase = variation + Double(i / 3) * 1.74
            let u = waterTime * 0.6 + phase
            let leaderX = 180 + 108 * sin(u) + 26 * sin(f.rhythm * 0.14)
            let leaderY = 155 + 91 * cos(1.31 * u) + 22 * cos(f.rhythm * 0.12)
            var dx = (leaderX - x) * 0.009 + cos(f.heading) * 0.49
            var dy = (leaderY - y) * 0.009 + sin(f.heading) * 0.49
            for other in school where other.visible && other.id != i {
                let a = x - other.point.x
                let b = y - other.point.y
                let d2 = a * a + b * b
                let radius = (other.kind == .thorn || f.kind == .thorn) ? 52.0 : 41.0
                if d2 < radius * radius {
                    let d = max(0.1, sqrt(d2))
                    let force = min(2.5, (radius - d) * 0.115) / d
                    dx += force * a
                    dy += force * b
                }
            }
            dx += max(0, 57 - x) * 0.092 - max(0, x - 303) * 0.092
            dy += max(0, 57 - y) * 0.092 - max(0, y - 259) * 0.092
            let diff = atan2(dy, dx) - f.heading + sin(f.rhythm * 0.81) * 0.19
            let turn = atan2(sin(diff), cos(diff))
            let maxTurn = (f.kind == .moon ? 5.0 : 3.6) * dt
            let angle = f.heading + max(-maxTurn, min(maxTurn, turn))
            let speed = f.speed * (1 + 0.15 * sin(f.rhythm) + (24 - remaining) * 0.009)
            let stride = dt * speed * (1 - 0.64 * min(1, abs(turn) / 2.8))
            fish[i].point = CGPoint(
                x: min(337, max(23, x + cos(angle) * stride)), y: min(292, max(24, y + sin(angle) * stride)))
            fish[i].heading = angle
            fish[i].rhythm += dt * (4 + speed * 0.061)
        }
    }

    mutating func finish() {
        guard stage == .playing else { return }
        stage = .finished
        net = nil
        remaining = 0
    }
}
