import SwiftUI

/// One canvas in the panel and in the deterministic demo. Pool coordinates
/// exclude the pier, so drawing a net cannot cover up the clock or the score.
struct PondScene {
    let pond: MoonPond
    var pointer: CGPoint?
    var best: Int
    var closed = false
    static let rim = 70.0
    static let height = 386.0
    private let mint = Color(ink: 0x9DFBE1)
    private let ivory = Color(ink: 0xFFFBDF)
    private let butter = Color(ink: 0xFFDB75)
    private let navy = Color(ink: 0x102B49)
    private let rose = Color(ink: 0xFF7894)
    private var gold: Bool { pond.tide > 0 }
    private var t: Double { pond.reduced ? 0.83 : pond.time }
    private var result: Bool { pond.stage == .finished || closed }
    private var shownScore: Int { pond.stage == .ready ? best : pond.score }

    func draw(_ b: MSketch) {
        var scene = b
        scene.g.clip(to: Path(roundedRect: CGRect(x: 0, y: 0, width: 360, height: Self.height), cornerRadius: 18))
        let water = scene.joint(0, Self.rim)
        lake(water)
        if !result {
            life(water)
        }
        pier(scene)
        if result { postcard(water) }
    }

    private func lake(_ b: MSketch) {
        let colors =
            gold
            ? [Color(ink: 0x20395B), Color(ink: 0x22628A), Color(ink: 0x515B92), Color(ink: 0x242F58)]
            : [Color(ink: 0x123857), Color(ink: 0x116684), Color(ink: 0x168591), Color(ink: 0x104661)]
        b.blend(Path(CGRect(x: 0, y: -70, width: 360, height: 386)), -2, 321, colors)
        b.halo(122, 139, 191, Color(ink: gold ? 0x968AFF : 0x26DED4, 0.30))
        b.halo(253, 91, 135, gold ? butter.opacity(0.29) : mint.opacity(0.12))
        // Distant rocks below the surface and dapples reflected from the bank.
        for k in 0..<23 {
            let j = Double(k)
            let rock = b.joint(184 + 187 * cos(j * 2.4), 167 + 161 * sin(j * 2.4), sin(j * 3.17) * 40)
            let w = 15 + 7 * sin(j * 1.3)
            rock.dot(0, 0, w, w * 0.73, navy.opacity(0.24))
            rock.dot(0, -3, w - 2, w * 0.58, Color(ink: 0x34829A, 0.29))
            rock.line(-w * 0.5, -6, [[0, -w * 0.72, w * 0.37, -w * 0.5]], mint.opacity(0.12), 1.8)
        }
        let light = gold ? butter : mint
        for i in 0..<26 {
            let n = Double(i)
            let x = (n * 137.52).truncatingRemainder(dividingBy: 352) + 5 * sin(t * 0.84 + n)
            let y = (n * 59).truncatingRemainder(dividingBy: 304) + 6 + 4 * cos(t * 0.56 + n)
            let w = 6 + 4 * cos(3.7 * n + t)
            let alpha = 0.085 + 0.05 * sin(t * 1.34 + n * 2)
            b.line(x, y, [[x + w, y - 1.4, x + 1.7 * w, y + 0.3, x + w * 2.6, y]], light.opacity(alpha), 1.63)
            b.dot(x - 5, y + 0.2, 1.3, 0.9, light.opacity(alpha * 1.7))
        }
        for i in 0..<17 {
            let j = Double(i)
            let p = (j * 0.373 + t * 0.086).truncatingRemainder(dividingBy: 1)
            let cx = 11 + (j * 152).truncatingRemainder(dividingBy: 330) + 6 * sin(j + t)
            let cy = 323 - 320 * p
            let r = 0.7 + 0.4 * cos(t * 2.4 + j)
            b.dot(cx, cy, r, r, light.opacity(0.66 * sin(.pi * p)))
            if i % 4 == 1 {
                b.shine(cx + 2, cy - 3, r * 5, ivory.opacity(0.67 * sin(.pi * p)))
            }
        }
        for i in 0..<3 {
            let x = [32.0, 327.0, 188.0][i]
            let y = [171.0, 80.0, 289.0][i]
            let k = (t * 0.35 + Double(i) * 0.325).truncatingRemainder(dividingBy: 1)
            let r = 4 + 28 * k
            b.dot(x, y, r, r * 0.44, nil, light.opacity(0.26 * (1 - k)), 0.85)
        }
        let floating = sin(t * 1.3)
        pad(b.joint(2, 26 + floating, 31, 0.84))
        pad(b.joint(32, 8 - floating, 110, 0.61))
        pad(b.joint(350, 291 - floating, -15, 0.98))
        pad(b.joint(313, 313 + floating, -98, 0.87))
        pad(b.joint(3, 286 + floating, -46, 0.72))
        pad(b.joint(29, 315 - floating, 23, 0.83))
        lotus(b.joint(334, 296 - floating, 17 + floating * 2, 0.87))
        lotus(b.joint(17, 16 + floating, -10, 0.61))
        // Lamp reflections have independent phase, length and opacity.
        for x in [102.0, 258.0] {
            b.halo(x, 10, 55, butter.opacity(0.24))
            for n in 0..<7 {
                let j = Double(n)
                let q = x + 3 * cos(t * 1.3 + j * 3 + x)
                let w = 11 - j + 3 * sin(t * 2 + j * 2)
                b.dot(q, 3 + j * 4.3, w, 0.88, butter.opacity(0.53 - j * 0.073))
            }
        }
        if gold {
            for i in 0..<13 {
                let step = Double(i)
                let u = (t * 0.52 + step * 0.28).truncatingRemainder(dividingBy: 1)
                let x = (step * 53 + 15).truncatingRemainder(dividingBy: 340) + 8
                b.shine(x, 315 - u * 315, 3 + 5 * sin(.pi * u), butter.opacity(0.84 * sin(u * .pi)))
            }
        }
    }

    private func pad(_ b: MSketch) {
        b.dot(2, 4, 29, 25, Color(ink: 0x032A40, 0.47))
        let leaf = b.path(
            0, -1,
            [
                [19, -20], [37, -9, 30, 17, 10, 22], [-18, 30, -40, 3, -24, -15],
                [-15, -26, -1, -25, 8, -24], [0, -1],
            ], close: true)
        b.blend(leaf, -25, 25, [Color(ink: 0x72D5A3), Color(ink: 0x38A58D), Color(ink: 0x227477)])
        b.paint(leaf, nil, Color(ink: 0x175265), 1.35)
        for i in 0...4 {
            let a = Double(i) * 1.06
            b.line(0, 0, [[18 * cos(a), 17 * sin(a)]], navy.opacity(0.25), 1.3)
        }
        b.dot(-12, -7, 3.6, 3.3, Color(ink: 0xBADFCA, 0.68))
        b.dot(-13, -8, 1.4, 1.3, .white)
        b.dot(-5, -13, 1.5, 1.5, .white.opacity(0.57))
    }
    private func lotus(_ b: MSketch) {
        b.dot(0, 5, 22, 14, Color(ink: 0x063650, 0.38))
        for n in 0..<13 {
            let outer = n < 8
            let petal = b.joint(0, 0, Double(n) * (outer ? 45 : 72), outer ? 1 : 0.68)
            let shape = petal.path(0, -22, [[9, -14, 10, -5, 0, 1], [-10, -5, -9, -14, 0, -22]], close: true)
            petal.blend(shape, -22, 1, [ivory, Color(ink: outer ? 0xFB8FB1 : 0xFFC7D4), Color(ink: 0xC94B89)])
            petal.paint(shape, nil, Color(ink: 0xC85889), 0.62)
        }
        b.dot(0, 0, 6, 5, butter, Color(ink: 0xE68C4D), 1)
        b.dot(0, -1, 3, 1.8, ivory)
    }

    private func pier(_ b: MSketch) {
        b.blend(Path(CGRect(x: 0, y: 0, width: 360, height: 59)), 0, 57, [Color(ink: 0x0D243F), Color(ink: 0x285576)])
        b.halo(182, 37, 73, Color(ink: 0x62CECC, 0.29))
        for i in 0..<17 {
            let x = Double(i) * 19 + 31
            let y = 8.7 + 10 * sin(Double(i) * 1.2) + Double(i % 3) * 9
            b.dot(x, y, 0.92, 0.92, .white.opacity(0.32 + 0.22 * cos(x + t)))
        }
        b.rect(0, 55, 360, 21, 1, navy.opacity(0.42))
        for i in 0..<6 {
            let plank = b.joint(Double(i) * 61 - 3, 55)
            plank.rect(0, 0, 61, 15, 1, Color(ink: 0x7D4350), navy, 1.4)
            plank.rect(0, 0, 61, 10, 2, Color(ink: i % 2 == 0 ? 0xDA8766 : 0xE59766), Color(ink: 0x6C3B46), 1)
            plank.line(3, 1.9, [[58, 1.9]], Color(ink: 0xFFD28F), 1.3)
            plank.line(14, 6, [[23, 4, 35, 9, 47, 5]], Color(ink: 0xAA5B50), 1.1)
            for x in [5.0, 56.0] { plank.dot(x, 6, 1.5, 1.2, Color(ink: 0x7D4650)) }
        }
        for x in [102.0, 258.0] {
            let lantern = b.joint(x, 39 + sin(t * 1.9 + x) * 1.3, sin(t * 1.25 + x) * 3)
            lantern.line(0, -44, [[0, 0]], Color(ink: 0xF6B670), 1)
            lantern.halo(0, 1, 32, Color(ink: 0xFFD360, 0.43))
            lantern.rect(-5, -13, 10, 5, 1, Color(ink: 0x713845), butter, 0.8)
            lantern.rect(-5, 8, 10, 5, 1, Color(ink: 0x713845), butter, 0.8)
            lantern.line(0, 12, [[0, 19]], Color(ink: 0xE95954), 2)
            lantern.dot(0, 0, 9.5, 11, Color(ink: 0xF47643), butter, 1.3)
            lantern.dot(0, 0, 6.3, 10, Color(ink: 0xFFC550), Color(ink: 0xFF9959), 1.2)
            lantern.dot(0, 0, 3.4, 9, Color(ink: 0xFFF5AC))
        }

        let last = pond.splashes.last
        let age = pond.time - (last?.time ?? -50)
        let joy = !result && pond.net == nil && age < 0.52 && (last?.points ?? 0) > 0
        let oops = !result && (pond.danger || (age < 0.57 && last?.blocked == true))
        let dazzling = result || (joy && last?.jackpot == true)
        let gazeAt =
            pond.net?.tip ?? pointer ?? (age < 0.7 ? last?.center : nil)
            ?? pond.fish.first(where: { $0.visible && $0.kind == (gold ? .moon : .gold) })?.point
            ?? CGPoint(x: 180, y: 150)
        let gaze =
            result
            ? CGPoint.zero
            : MimiSight.direction(
                CGPoint(x: gazeAt.x - 180, y: 33 + gazeAt.y * 0.35), radius: 75)
        let spring = pond.reduced ? 0 : sin(min(1, age / 0.47) * .pi)
        let cat = MimiDrawing(
            pose: dazzling ? .welcome : (joy ? .purr : (oops ? .bat : .curious)),
            time: t, elapsed: age, gaze: gaze, reduced: pond.reduced)
        let x = 180 + gaze.x * 5.5
        b.dot(x, 59, 39, 5, navy.opacity(0.5))
        cat.face(b.joint(x, 35.8 + (joy ? -6 : 3) * spring + sin(t * 2) * 0.65, gaze.x * 7, 0.535))
        for side in [-1.0, 1.0] {
            let lift = joy && side * gaze.x >= 0 ? spring : 0
            let paw = b.joint(x + side * 24, 58 - 11 * lift, side * lift * 25, 0.68)
            if lift > 0.07 {
                paw.line(0, 7, [[0, 18 * lift]], Color(ink: 0x863F22), 15)
                paw.line(0, 7, [[0, 18 * lift]], Color(ink: 0xFFAB59), 11)
            }
            paw.dot(0, 0, 12, 10, ivory, Color(ink: 0x984729), 2.1)
            for p in [-3.5, 3.5] {
                paw.line(p, 5, [[p, 9]], Color(ink: 0xDC945C), 1.4)
            }
        }
        if joy || dazzling {
            b.shine(139, 18, 6 + spring * 2, butter)
            b.shine(218, 34, 5.3, ivory)
        }
        if oops { b.words("!", x: 220, y: 23, size: 23, color: rose, weight: .black) }
        let leftLabel = result ? (closed ? "玩过" : "捞到月亮鱼") : (pond.stage == .ready ? "最高分" : "得分")
        let leftValue = result ? (closed ? "\(book.rounds) 局" : "\(pond.moons) 条") : String(shownScore)
        b.words(leftLabel, x: 17, y: 15, size: 11.2, color: mint, anchor: .leading)
        b.words(
            leftValue, x: 16, y: 36, size: result ? 18 : (shownScore > 9999 ? 20 : 24), color: ivory,
            weight: .heavy, anchor: .leading)
        if result {
            b.words(closed ? "共捞到" : "最好成绩", x: 341, y: 16, size: 11.2, color: mint, anchor: .trailing)
            let rightValue = closed ? "\(book.total) 条" : "\(max(best,pond.score)) 分"
            b.words(rightValue, x: 342, y: 36, size: 18, color: ivory, anchor: .trailing)
        } else {
            let left = pond.remaining
            let color = left <= 5 ? rose : butter
            let ring = b.joint(318, 28)
            ring.dot(0, 0, 19.5, 19.5, navy, .white.opacity(0.13), 3.2)
            var arc = Path()
            arc.addArc(
                center: .zero, radius: 19.5, startAngle: .degrees(-90),
                endAngle: .degrees(270 - 360 * (1 - left / MoonPond.duration)), clockwise: false)
            ring.paint(arc, nil, color, 3.2)
            ring.words(String(Int(ceil(left))), x: 0, y: 0.4, size: 18.5, color: color, weight: .heavy)
        }
    }

    private func life(_ b: MSketch) {
        let selected = pond.selection
        let danger = selected.contains { $0.kind == .thorn }
        let hue = danger ? rose : butter
        let trace = pond.net
        let aimed = pointer.flatMap { pond.hoverTarget($0) }
        if let trace {
            web(b, trace: trace, hue: hue, filled: !selected.isEmpty)
        } else if pond.stage == .ready && pond.splashes.isEmpty {
            let level = (t * 0.35).truncatingRemainder(dividingBy: 1)
            let from = -0.24 * Double.pi
            let angle = from + 2.0 * Double.pi * (pond.reduced ? 0.92 : min(0.97, level * 1.36))
            let center = CGPoint(x: 111, y: 133)
            let hint = b.joint(center.x, center.y)
            hint.dot(0, 0, 62, 62, butter.opacity(0.04))
            let guide = Path(ellipseIn: CGRect(x: -62, y: -62, width: 124, height: 124))
            hint.g.stroke(
                guide, with: .color(ivory.opacity(0.39)),
                style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [4, 6]))
            var path = Path()
            path.addArc(
                center: .zero, radius: 62, startAngle: .radians(from), endAngle: .radians(angle), clockwise: false)
            hint.g.stroke(
                path, with: .color(ivory.opacity(0.87)),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 6]))
            handle(hint.joint(62 * cos(angle), 62 * sin(angle)), color: butter)
        }
        for f in pond.fish where f.visible {
            let thorn = f.kind == .thorn
            let glowing = selected.contains { $0.id == f.id }
            let prize = f.kind == .moon
            let scale = (prize ? 1.42 : (f.kind == .gold ? 1.13 : 1)) * (glowing ? 1.065 : 1)
            let m = b.joint(f.point.x, f.point.y)
            if aimed?.id == f.id {
                let r = prize ? 29.0 : 21.0
                for j in 0..<4 {
                    let a = (Double(j) * 90 - 19) + 3 * cos(t * 2)
                    var arc = Path()
                    arc.addArc(
                        center: .zero, radius: r, startAngle: .degrees(a),
                        endAngle: .degrees(a + 39), clockwise: false)
                    m.paint(arc, nil, navy.opacity(0.5), 3.6)
                    m.paint(arc, nil, thorn ? rose : ivory, 2.15)
                }
            }
            if glowing {
                let r = prize ? 28.0 : 21.0
                m.halo(0, 0, r * 1.6, hue.opacity(0.74))
                m.dot(0, 0, r, r, hue.opacity(0.08), hue, 1.65)
            }
            if prize {
                m.halo(0, 0, 49, butter.opacity(0.82))
                m.dot(0, 0, 29, 29, nil, butter.opacity(0.56), 1.3)
                for i in 0..<5 {
                    let a = t * 1.8 + Double(i) * 2 * Double.pi / 5
                    m.shine(30 * cos(a), 30 * sin(a), 4 + 2 * cos(t * 5 + a), ivory)
                }
            }
            let angle = f.heading * 180 / Double.pi
            let shadow = m.joint(2.4, 5.4, thorn ? 0 : angle, scale)
            shadow.dot(-1, 1, 15, thorn ? 13 : 8, navy.opacity(0.36))
            let school = m.joint(0, 0, angle)
            if !thorn {
                for side in [-1.0, 1.0] {
                    let wake = school.joint(0, 0, 0, 1, yScale: side)
                    wake.line(11, 7, [[4, 14, -8, 14 + sin(f.rhythm), -18, 15]], mint.opacity(0.28), 0.86)
                }
            }
            let u = (f.rhythm * 0.13).truncatingRemainder(dividingBy: 1)
            school.dot(-23 - 10 * u, 4 * sin(f.rhythm), 1.2 + u, 1.2 + u, nil, ivory.opacity(0.63 * (1 - u)), 0.85)
            PondFishArt(kind: f.kind, rhythm: f.rhythm, inflated: glowing)
                .draw(m.joint(0, 0, thorn ? 0 : angle, scale))
            if f.kind == .gold { m.shine(12, -14, 4.5 + 1.4 * cos(t * 3), ivory) }
        }
        for splash in pond.splashes { effects(b, splash) }
        if let trace { handle(b.joint(trace.tip.x, trace.tip.y), color: hue) }
    }

    private func handle(_ b: MSketch, color: Color) {
        b.halo(0, 0, 12, color.opacity(0.88))
        b.dot(0, 0, 5.6, 5.6, color, navy, 1.1)
        b.dot(-1, -1, 2.65, 2.65, ivory)
    }
    private func web(_ b: MSketch, trace: PondNet, hue: Color, filled: Bool) {
        var path = Path()
        let a = trace.points[0]
        if trace.isTap {
            let r = PondNet.tapRadius
            path = Path(ellipseIn: CGRect(x: trace.tip.x - r, y: trace.tip.y - r, width: 2 * r, height: 2 * r))
        } else {
            path.move(to: a)
            for p in trace.points.dropFirst() { path.addLine(to: p) }
            var gap = Path()
            gap.move(to: a)
            gap.addLine(to: trace.tip)
            b.g.stroke(gap, with: .color(hue), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
            b.dot(a.x, a.y, 4, 4, hue, ivory, 1)
        }
        b.g.fill(path, with: .color(hue.opacity(filled ? 0.2 : 0.095)), style: FillStyle(eoFill: true))
        b.paint(path, nil, navy.opacity(0.36), 6)
        b.paint(path, nil, hue, 3.3)
        b.paint(path, nil, ivory.opacity(0.92), 1)
        var mesh = b
        mesh.g.clip(to: path, style: FillStyle(eoFill: true))
        for angle in [-38.0, 38.0] {
            let layer = mesh.joint(180, 158, angle)
            for j in -17...17 {
                let x = Double(j) * 14
                layer.line(x, -240, [[x, 240]], ivory.opacity(0.24), 0.8)
            }
        }
    }

    private func effects(_ b: MSketch, _ splash: PondSplash) {
        let age = min(1, (pond.time - splash.time) / 0.95)
        let u = pond.reduced ? 0.43 : age
        let fade = 1 - min(1, max(0, (age - 0.55) / 0.45))
        let x = splash.center.x
        let y = splash.center.y
        let color = splash.blocked ? rose : (splash.points == 0 ? mint : butter)
        let burst = b.joint(x, y, alpha: fade)
        let size = min(72, 26 + Double(splash.fish.count) * 6)
        let ring = (0.42 + 0.95 * sqrt(u)) * size
        burst.dot(0, 0, ring, ring * 0.67, nil, color.opacity(0.9 * (1 - u)), 1.8)
        burst.dot(0, 2, ring * 0.8, ring * 0.54, nil, ivory.opacity(0.71 * (1 - u)), 1.3)
        if !pond.reduced {
            let leap = min(1, age * 1.82)
            for (i, f) in splash.fish.enumerated() where leap < 1 {
                let j = Double(i)
                let dx = (f.point.x - x) * (1 - leap)
                let dy = (f.point.y - y) * (1 - leap) - 39 * sin(leap * Double.pi)
                let take = burst.joint(
                    dx, dy, -71 + leap * 96 + j * 56, (1 - pow(leap, 2)) * (1 + 0.36 * sin(leap * .pi)))
                PondFishArt(kind: f.kind, rhythm: f.rhythm + leap * 7.5).draw(take)
            }
            for i in 0..<15 {
                let k = Double(i)
                let r = (0.9 + sin(k * 1.2) * 0.44) * size
                let v = min(1, u * 1.66)
                let dx = r * cos(k * 3.87) * v
                let dy = r * sin(k * 3.87) * v * 0.52 - 32 * sin(.pi * v)
                let r0 = 3.1 * (1 - v)
                if i % 4 == 0 {
                    burst.shine(dx, dy, 3 * r0, color)
                } else {
                    burst.dot(dx, dy, r0, r0 * 1.3, ivory.opacity(0.9))
                }
            }
        }
        let group = splash.fish.count > 1
        let positive = group ? "\(splash.fish.count) 条  +\(splash.points)" : "+\(splash.points)"
        let story =
            splash.blocked
            ? "破网啦" : (splash.points == 0 ? "差一点" : (splash.jackpot ? "月亮鱼  +\(splash.points)" : positive))
        let w: Double = splash.jackpot ? 130 : (group ? 115 : 69)
        let label = b.joint(
            min(354 - w / 2, max(w / 2 + 6, x)), max(19, y - 11 - 31 * u), 0, 1 + 0.11 * sin(min(1, u * 3) * .pi),
            alpha: fade)
        label.rect(-w / 2, -13, w, 26, 13, navy.opacity(0.93), color.opacity(0.83), 1)
        label.words(story, x: 0, y: 0, size: splash.points == 0 ? 13 : 16, color: color, weight: .heavy)
    }

    var book = PondBook()

    private func postcard(_ b: MSketch) {
        let caughtMoon = closed ? book.moons > 0 : pond.moons > 0
        let record = !closed && pond.score > best
        let headline = closed ? "池塘小记" : (caughtMoon ? "捞到月亮了！" : (pond.largest >= 3 ? "好大一网！" : "收网回家喽"))
        let disc = b.joint(180, 123)
        disc.halo(0, 0, 155, butter.opacity(0.56))
        disc.dot(0, 0, 95, 95, nil, butter.opacity(0.42), 0.9)
        disc.dot(0, 0, 89, 89, butter, ivory, 2.4)
        disc.blend(
            Path(ellipseIn: CGRect(x: -84, y: -84, width: 168, height: 168)), -84, 84,
            [Color(ink: 0xFFF9C9), Color(ink: 0xFFECAB), Color(ink: 0xFFCB79)])
        disc.dot(-59, -31, 10, 10, Color(ink: 0xEAB36E, 0.22))
        disc.dot(49, 40, 15, 14, Color(ink: 0xEAB36E, 0.23))
        for side in [-1.0, 1.0] {
            let wing = b.joint(180, 133, 0, side, yScale: 1)
            wing.shine(116, -45, 8, ivory)
            wing.shine(134, 20, 4.7, butter)
            wing.dot(125, 32, 2.3, 2.3, nil, ivory.opacity(0.87), 1.3)
            wing.line(80, 61, [[112, 59, 132, 45, 136, 37]], mint.opacity(0.6), 1.7)
            wing.line(78, 67, [[114, 66, 136, 46, 140, 43]], mint.opacity(0.45), 1.2)
            let kind: PondSpecies = side < 0 ? .koi : (caughtMoon ? .moon : .gold)
            PondFishArt(kind: kind, rhythm: 2.1 + side * 0.6).draw(wing.joint(103, 4, -108, 1.75))
        }
        disc.words(headline, x: 0, y: -41, size: 17, color: Color(ink: 0x8D4C25))
        disc.words(String(closed ? book.best : pond.score), x: 0, y: 0, size: 42, color: navy, weight: .heavy)
        let tag = closed ? "个人最高分" : (record ? "新纪录" : "最高 \(best) 分")
        disc.rect(-47, 30, 94, 25, 12.5, Color(ink: 0xA54C31))
        disc.words(tag, x: 0, y: 42.1, size: 12.5, color: ivory)
        let items: [(String, String)] =
            closed
            ? [("一网最多", "\(book.biggestNet) 条"), ("最长连捞", "\(book.bestChain) 次"), ("月亮鱼", "\(book.moons) 条")]
            : [("捞到", "\(pond.caught) 条"), ("一网最多", "\(pond.largest) 条"), ("最长连捞", "\(pond.longestChain) 次")]
        let panel = b.joint(180, 255)
        panel.rect(-149, -28, 298, 58, 17, navy.opacity(0.91), mint.opacity(0.3), 1)
        for (i, row) in items.enumerated() {
            let x = 96.0 * (Double(i) - 1)
            panel.words(row.0, x: x, y: -10, size: 11.6, color: mint, weight: .medium)
            panel.words(row.1, x: x, y: 10.6, size: 16, color: ivory)
        }
        for x in [-48.0, 48] { panel.line(x, -12, [[x, 15]], mint.opacity(0.23), 0.9) }
    }
}
