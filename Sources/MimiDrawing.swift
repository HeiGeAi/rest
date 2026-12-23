import SwiftUI

/// Vector drawing shared by the popover, the desktop and the keepsake album.
/// Each child keeps its own joint transform. All coordinates are in points.
extension Color {
    init(ink hex: Int, _ a: Double = 1) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: a)
    }
}

struct MSketch {
    var g: GraphicsContext
    func joint(
        _ x: CGFloat, _ y: CGFloat, _ angle: Double = 0, _ s: CGFloat = 1,
        yScale: CGFloat? = nil, alpha: Double = 1
    ) -> MSketch {
        var c = g
        c.translateBy(x: x, y: y)
        c.rotate(by: .degrees(angle))
        c.scaleBy(x: s, y: yScale ?? s)
        c.opacity *= alpha
        return MSketch(g: c)
    }

    func paint(_ p: Path, _ fill: Color?, _ edge: Color? = nil, _ w: CGFloat = 1.5) {
        if let fill { g.fill(p, with: .color(fill)) }
        if let edge {
            g.stroke(p, with: .color(edge), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
        }
    }
    func blend(_ path: Path, _ start: CGFloat, _ end: CGFloat, _ colors: [Color]) {
        g.fill(
            path,
            with: .linearGradient(
                Gradient(colors: colors), startPoint: CGPoint(x: 0, y: start),
                endPoint: CGPoint(x: 0, y: end)))
    }
    func dot(
        _ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ fill: Color?, _ edge: Color? = nil,
        _ w: CGFloat = 1.5
    ) {
        paint(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), fill, edge, w)
    }
    func rect(
        _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ fill: Color?, _ edge: Color? = nil,
        _ line: CGFloat = 1.5
    ) {
        paint(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), fill, edge, line)
    }
    func path(_ x: CGFloat, _ y: CGFloat, _ parts: [[CGFloat]], close: Bool = false) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x, y: y))
        for a in parts {
            switch a.count {
            case 2: p.addLine(to: CGPoint(x: a[0], y: a[1]))
            case 4: p.addQuadCurve(to: CGPoint(x: a[2], y: a[3]), control: CGPoint(x: a[0], y: a[1]))
            case 6:
                p.addCurve(
                    to: CGPoint(x: a[4], y: a[5]), control1: CGPoint(x: a[0], y: a[1]),
                    control2: CGPoint(x: a[2], y: a[3]))
            default: break
            }
        }
        if close { p.closeSubpath() }
        return p
    }
    func shape(_ x: CGFloat, _ y: CGFloat, _ pts: [[CGFloat]], _ fill: Color, _ edge: Color? = nil, _ w: CGFloat = 1.5)
    {
        paint(path(x, y, pts, close: true), fill, edge, w)
    }
    func line(_ x: CGFloat, _ y: CGFloat, _ pts: [[CGFloat]], _ ink: Color, _ w: CGFloat = 1.5) {
        paint(path(x, y, pts), nil, ink, w)
    }
    func shine(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        joint(x, y, 0, r).shape(
            0, -1, [[0.08, -0.12, 0.8, 0], [0.08, 0.12, 0, 1.1], [-0.08, 0.12, -0.8, 0], [-0.08, -0.12, 0, -1]], color)
    }
    /// Visible from the very first frame, even if motion is reduced or the pose repeats.
    func petMark(ordinal: Int, age: Double, reduced: Bool) {
        let t = reduced ? 0.0 : max(0, age)
        let side: Double = ordinal.isMultiple(of: 2) ? -1 : 1
        let pop = sin(min(1, t / 0.32) * .pi)
        let lift = 14 * min(1, t / 0.6)
        let stamp = joint(77 * side, -130 - lift, 12 * side, 1 + 0.19 * pop)
        stamp.heart(0, 0, 2.35, Color(ink: 0xFFF9E7))
        stamp.heart(0, 0, 1.89, Color(ink: 0xE83564))
        stamp.dot(-5, -5, 2.7, 1.7, Color.white.opacity(0.92))
        stamp.shine(19 * side, -12, 6, Color(ink: 0xFFFAE5))
        stamp.shine(-15 * side, -18, 4.8, Color(ink: 0xFFFAE5))
    }

    func heart(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ color: Color) {
        joint(x, y, 0, s).shape(0, -2, [[6, -10, 13, 0, 0, 8], [-13, 0, -6, -10, 0, -2]], color)
    }
}

struct MimiDrawing {
    let pose: MimiPose
    let time: Double
    var elapsed: Double = 1.1
    var gaze: CGPoint = .zero
    var reduced = false
    var headDirection: CGPoint? = nil
    var play = MimiPlayFrame()
    var dimLight = false
    var slowBlink = 0.0
    var performance: MimiBlend?
    var shoulderDirection: CGPoint?
    var gait = MimiGait()
    // A walking cat keeps the path ahead in view. She can glance at a
    // pointer over her shoulder without spinning her neck backwards.
    private var sight: CGPoint {
        if gait.amount == 0 { return gaze }
        let lead = mimiEase(gait.amount * 2.05)
        let target = 0.70 * gait.headingX + gaze.x * 0.30
        return CGPoint(x: gaze.x + (target - gaze.x) * lead, y: gaze.y * (1 - 0.60 * lead) - 0.58 * gait.incline * lead)
    }
    private var motion: MimiMotion { MimiMotion(time: time, reduced: reduced) }
    private var near: Double { 1 - min(1, hypot(gaze.x, gaze.y)) }
    private var rub: CGPoint { reduced ? .zero : play.rub }
    var turn: CGPoint {
        if reduced { return .zero }
        let neck = headDirection ?? gaze
        if gait.amount == 0 { return neck }
        let lead = mimiEase(gait.amount * 1.55)
        let target = 0.76 * gait.headingX + 0.24 * neck.x
        return CGPoint(x: neck.x + (target - neck.x) * lead, y: neck.y * (1 - 0.63 * lead) - 0.45 * gait.incline * lead)
    }
    private var looking: Bool { hypot(gaze.x, gaze.y) > 0.14 }

    let fur = Color(ink: 0xFFAB59)
    let border = Color(ink: 0x863F22)
    let brown = Color(ink: 0x522C21)
    let stripe = Color(ink: 0xD96A2F)
    let cream = Color(ink: 0xFFF2D9)
    let berry = Color(ink: 0xED786A)
    var t: Double { reduced ? 0.32 : time }
    var beat: Double { motion.breath }
    var e: Double { reduced ? 1 : max(0, elapsed) }
    private var asleep: Bool { pose == .sleeping || pose == .pillow }
    private var happy: Bool {
        [.purr, .flop, .eating, .wash].contains(pose) || (pose == .stretch && !looking)
    }
    /// Eyelids reveal a fixed round iris. Compressing the entire eye made
    /// both pupils and their catchlights collapse into horizontal smears.
    private func openEye(
        _ eye: MSketch, side: Double, radius r: Double, closed: Double = 0,
        smile: Double = 0, body: Bool = false
    ) {
        let natural = reduced ? 1 : min(motion.lid, 1 - slowBlink)
        let lid = max(0, min(natural, 1 - closed))
        let down = r * 0.36 * (1 - lid)
        let rim = eye.joint(0, down)
        if lid <= 0.10 {
            rim.line(-r * 0.86, 0, [[0, 3.7 - 13.4 * smile, r * 0.86, 0]], brown, 2.55 + smile * 0.68)
            return
        }
        let h = r * lid
        let bend = body ? (3.7 - 13.4 * smile) * mimiEase((0.49 - lid) / 0.39) * 0.68 : 0
        let cover = rim.path(
            -r, 0,
            [
                [-r, bend - 1.34 * h, r, bend - 1.34 * h, r, 0],
                [r, bend + 1.34 * h, -r, bend + 1.34 * h, -r, 0],
            ], close: true)
        rim.paint(cover, Color(ink: 0xFFF6DA))
        var mask = rim
        mask.g.clip(to: cover)
        let ix = sight.x * 3.5 * side
        let iy = sight.y * 3.2 - down
        let iris = mask.joint(ix, iy)
        let disk = Path(ellipseIn: CGRect(x: -r * 0.85, y: -r * 0.86, width: 1.7 * r, height: 1.72 * r))
        iris.blend(disk, -r, r, [Color(ink: 0x241A21), Color(ink: 0x70402D), Color(ink: 0xD8823B)])
        let attention: Double =
            body ? 0.09 * max(play.reach, play.lift, play.nearMouth ? 0.8 : 0) : (play.active ? 0.09 : 0)
        let size = 0.54 + (dimLight ? 0.085 : 0) + attention + 0.04 * near
        iris.dot(0, -0.66, r * size, r * min(0.76, size + 0.10), Color(ink: 0x281B20))
        iris.line(-r * 0.42, r * 0.6, [[0, r * 0.83, r * 0.42, r * 0.59]], Color(ink: 0xFFC263, 0.76), 0.96)
        iris.dot(-side * 2.76, -3.28, 0.255 * r, 0.26 * r, Color(ink: 0xFFFEEE))
        iris.dot(side * 3.2, 0.6, 1.23, 1.23, .white)
        iris.dot(side * 2.4, -5.5, 0.69, 0.69, Color(ink: 0xFFC895))
        rim.paint(cover, nil, brown, 1.56)
        rim.line(
            -r * 0.86, -h * 0.54, [[-r * 0.46, bend - h * 1.18, r * 0.48, bend - h * 1.21, r * 0.89, -h * 0.46]], brown,
            1.15)
    }

    func face(_ m: MSketch, body: MimiBody? = nil) {
        let a = body?.blend ?? MimiBlend(pose, age: e)
        let away = a[.annoyed]
        let swivelWeight = sin(.pi * away)
        let cheekTurn = body == nil ? 0 : turn.x * 1.9
        let profile = mimiEase((away - 0.08) / 0.68)
        let earLook = body == nil ? 1.0 : 1 - 0.82 * away - 0.54 * a[.sleeping]
        for side in [-1.0, 1.0] {
            let touch = max(0, side * rub.x) * max(0, -rub.y)
            let twitch = motion.ear(side) + 3 * slowBlink + a[.purr] * 7 + 17 * away + 5 * (body?.yawn ?? 0)
            let swivel =
                12 * (sight.x - turn.x) + turn.x * 6 + side * (play.lift * 7 + 19 * touch + 7 * play.compression)
            let ear = m.joint(
                39 * side + cheekTurn - 6 * swivelWeight - 4.8 * gait.turn, -18 + 2.8 * touch + gait.sway * side,
                twitch * side + swivel * earLook, side * (1 - 0.12 * swivelWeight), yScale: 1)
            ear.shape(-27, -6, [[-20, -22, 4, -42, 11, -32], [19, -24, 21, -2, 14, 12]], fur, border, 2.6)
            ear.shape(-14, -8, [[-6, -19, 4, -28, 7, -24], [12, -17, 13, -8, 11, 3]], Color(ink: 0xFF9E92))
            ear.shape(-8, -9, [[0, -20, 6, -21, 7, -16], [10, -10, 8, -5, 8, -3]], Color(ink: 0xED7975, 0.68))
            ear.shape(2, 0, [[4, -9, 10, -11], [8, -8, 8, -6], [13, -8], [10, -1, 6, 2]], cream.opacity(0.9))
            ear.line(-14, -22, [[-2, -34, 5, -33]], cream.opacity(0.64), 2.6)
        }
        let head = m.path(
            0, -38,
            [
                [32, -38, 51, -21, 60, 1], [69, 31, 48, 43, 24, 43], [-24, 43], [-48, 43, -69, 31, -60, 1],
                [-51, -21, -32, -38, 0, -38],
            ], close: true)
        m.blend(head, -38, 42, [Color(ink: 0xFFBA68), fur, Color(ink: 0xFD9F50)])
        m.line(-31, -26, [[-25, -31, -20, -32]], cream.opacity(0.57), 2.2)
        m.line(22, -32, [[29, -31, 34, -26]], cream.opacity(0.43), 1.8)
        m.line(-54, -10, [[-72, 21, -57, 43, -24, 43], [24, 43], [57, 43, 72, 21, 54, -10]], border, 2.6)
        m.line(-17, -36, [[0, -40, 17, -36]], border, 2.6)
        m.shape(-4, -36, [[-10, -23, 0, -8], [10, -23, 4, -36]], stripe)
        for s in [-1.0, 1.0] {
            let side = m.joint(0, 0, 0, s, yScale: 1)
            side.shape(11, -35, [[19, -35, 23, -22, 12, -14], [14, -22, 14, -27, 11, -35]], stripe)
            side.line(54, 4, [[48, 0, 41, 3]], stripe, 4.4)
            side.line(53, 14, [[47, 10, 42, 12]], stripe, 4.1)
            if profile < 1 {
                let side = side.joint(cheekTurn * s, 0, alpha: 1 - profile)
                side.dot(37, 21, 8.7, 5.65, Color(ink: 0xFF8883, 0.84))
                side.line(32, 20, [[34, 18, 37, 18]], cream.opacity(0.3), 1.22)
                let away = side.joint(40, 21, 0)
                let rest = a[.sleeping] + a[.pillow]
                let flex =
                    2.8 * rest + (1 - rest) * (1.1 * beat - 1.38 * motion.sniff - 1.6 * play.bat + 0.92 * s * turn.x)
                for k in 0...2 {
                    let i = Double(k)
                    let end = 27 - 2 * i
                    let y = -6 + i * 7 + flex * (1 + i * 0.21)
                    let p: [[CGFloat]] = [[11, -3 + 4.1 * i, 19, y - 1.2, end, y]]
                    away.line(0, -0.9 + 2.8 * i, p, brown.opacity(0.49), 1.15)
                    away.line(0, -1.35 + 2.8 * i, p, cream.opacity(0.82), 0.65)
                }
            }
        }
        if profile >= 1 { return }
        let f = m.joint(
            turn.x * 5.2 + profile * 42 + 9.0 * gait.turn, turn.y * 3.4 - 1.1 * motion.sniff - 1.8 * max(0, rub.y),
            0, 1 - 0.77 * profile - 0.105 * gait.amount, yScale: 1, alpha: 1 - mimiEase((profile - 0.28) / 0.69))
        f.shape(
            -20, 24,
            [
                [-19, 14, -10, 11, 0, 12], [10, 11, 19, 14, 20, 24], [22, 37, 8, 41, 0, 36],
                [-8, 41, -22, 37, -20, 24],
            ], cream)
        for s in [-1.0, 1.0] {
            let cheek = f.joint(0, 0, 0, s, yScale: 1)
            cheek.dot(13.5, 23.8, 0.78, 0.78, Color(ink: 0xBD7951, 0.66))
            cheek.dot(15, 26.5, 0.67, 0.67, Color(ink: 0xBD7951, 0.58))
            cheek.dot(11.7, 26.5, 0.59, 0.59, Color(ink: 0xBD7951, 0.58))
            let eye = f.joint(s * 24, 6, 0, s * (1 - 0.04 * s * turn.x), yScale: 1)
            if let body {
                let wink = s < 0 ? a[.blink] * (1 - mimiEase((a.age(.blink) - 0.59) / 0.47)) : 0
                let smile =
                    a[.purr] + a[.flop] + a[.wash] + a[.eating] + wink
                    + a[.stretch] * (1 - mimiEase(hypot(gaze.x, gaze.y) / 0.44))
                let bat = a[.bat] * (1 - mimiEase((a.age(.bat) - 0.38) / 0.46))
                let closed = max(smile, min(1, body.yawn * 1.8), a[.pillow] + a[.sleeping], bat)
                let alert = max(a[.welcome] + a[.watching], play.lift, play.reach)
                openEye(eye, side: s, radius: 10.8 + 1.2 * alert, closed: closed, smile: max(smile, bat), body: true)
            } else if asleep || pose == .yawn {
                eye.line(-9, 0, [[0, 9, 9, 0]], brown, 3.3)
            } else if happy || (pose == .blink && s < 0) {
                eye.line(-9, 3, [[0, -8, 9, 3]], brown, 3.6)
            } else if pose == .bat {
                eye.line(8, -5, [[-5, 1], [8, 6]], brown, 3.5)
            } else {
                let r: CGFloat = pose == .welcome || pose == .watching || play.active ? 12 : 10.8
                openEye(eye, side: s, radius: r)
            }
        }
        f.shape(-4, 13, [[-4, 10, 4, 10, 4, 13], [0, 20, -4, 13]], berry)
        f.dot(-1.2, 12.8, 1.15, 0.65, Color(ink: 0xFFD5BC))
        if let body {
            let bite = a[.eating] * (4.3 - 3.6 * body.chew) * (1 - mimiEase((a.age(.eating) - 2.63) / 0.57))
            let d = 10.2 * body.yawn + 5 * a[.welcome] + bite + 4.2 * play.lift + (play.nearMouth ? 3.6 : 0)
            if d > 0.18 {
                let half = 5.5 + 1.1 * body.yawn
                f.dot(0, 20 + d, half, d, brown)
                f.dot(0, 20 + 1.42 * d, half * 0.74, d * 0.41, berry)
            }
            if !reduced {
                let lick = a.pulse(.eating, 3.26, 3.64, 4.05)
                let wash = body.wash
                if lick + wash > 0 {
                    let dx = 7 * sin((a.age(.eating) - 3.26) * 7.95) * lick - 8 * wash
                    f.line(0, 22, [[1 + dx * 0.5, 23 + 3 * wash, dx, 22 - 9 * lick + 6 * wash]], berry, 4.2)
                }
            }
        } else if pose == .yawn || pose == .welcome || pose == .eating || play.holding || play.nearMouth {
            let d: CGFloat =
                pose == .yawn
                ? 7 + 4 * sin(e * 2 - 1) : (pose == .welcome ? 5 : (pose == .eating ? 2.6 + 1.8 * cos(e * 9.7) : 4))
            f.dot(0, 20 + d, 6.5, d, brown)
            f.dot(0, 21 + d * 1.4, 4.6, d * 0.45, berry)
        }
        if body == nil && pose == .eating && !reduced && (3.26...4.05).contains(e) {
            let u = (e - 3.26) / 0.79
            let tip = 8 * sin(.pi * u)
            f.line(0, 22, [[6, 23, 10 * sin(2 * u * Double.pi), 22 - tip]], berry, 4.2)
        }
        f.line(-9, 19, [[-8, 24, -3, 25, 0, 20], [3, 25, 8, 24, 9, 19]], brown, 2.2)
    }

    func love(_ b: MSketch) {
        for i in 0...2 {
            let u = (e + Double(i) * 0.45).truncatingRemainder(dividingBy: 1.45) / 1.45
            b.joint(-6 + 8 * sin(5 * u), 8 - 42 * u, 10, alpha: sin(u * Double.pi)).heart(
                0, 0, 1.12 - u * 0.5, Color(ink: 0xF45C69))
        }
    }
    func snores(_ b: MSketch) {
        for i in 0...1 {
            let z = b.joint(10 * CGFloat(i), -3 * beat - 13 * CGFloat(i), -8, 1 + Double(i) * 0.25)
            z.line(0, 0, [[6, 0], [0, 7], [6, 7]], cream.opacity(0.88), 4.3)
            z.line(0, 0, [[6, 0], [0, 7], [6, 7]], Color(ink: 0x4D6572), 2.4)
        }
    }
    static func ball(_ b: MSketch) {
        let outline = Color(ink: 0xAC4653)
        b.dot(0, 0, 14, 14, Color(ink: 0xFA8790), outline, 1.8)
        b.line(-12, -4, [[0, -12, 11, 6]], outline, 1.2)
        b.line(-12, 0, [[-2, -7, 9, 10]], outline, 1.2)
        b.line(-5, -12, [[1, -6, 9, -7]], outline, 1.2)
        b.line(-8, 9, [[0, 7, 7, -12]], outline, 1.2)
        b.line(-10, 6, [[-1, 5, 3, -12]], Color(ink: 0xFFD0C6), 1.5)
    }
    static func fish(_ b: MSketch) {
        b.shape(7, 0, [[16, -6], [16, 6]], Color(ink: 0x61C6C2), Color(ink: 0x386871))
        b.dot(-2, 0, 12, 6.4, Color(ink: 0x7DDBCD), Color(ink: 0x386871))
        b.dot(-8, -0.4, 1.7, 1.7, Color(ink: 0x284A47))
        b.line(-3, -5, [[-6, 0, -3, 5]], Color(ink: 0x386871))
    }
}
