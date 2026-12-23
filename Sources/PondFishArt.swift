import SwiftUI

extension MSketch {
    func halo(_ x: Double, _ y: Double, _ r: Double, _ tint: Color) {
        let disk = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        g.fill(
            disk,
            with: .radialGradient(
                Gradient(colors: [tint, .clear]),
                center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }
    func words(
        _ text: String, x: Double, y: Double, size: Double, color: Color,
        weight: Font.Weight = .bold, anchor: UnitPoint = .center
    ) {
        g.draw(
            Text(text).font(.system(size: size, weight: weight, design: .rounded)).foregroundColor(color),
            at: CGPoint(x: x, y: y), anchor: anchor)
    }
}

/// All swimmers are drawn about the centre of their hit region. The spine
/// drives the caudal fin and the two pectoral fins paddle out of phase.
struct PondFishArt {
    var kind: PondSpecies
    var rhythm: Double
    var inflated = false
    let ink = Color(ink: 0x08334C)
    let pearl = Color(ink: 0xFFFADE)

    func draw(_ m: MSketch) {
        if kind == .thorn {
            puffer(m)
            return
        }
        let royal = kind == .moon
        let golden = kind == .gold || royal
        let blue = kind == .blue
        let skin = Color(ink: golden ? 0xFFE34E : (blue ? 0x57E6EE : 0xFFFAE3))
        let spot = Color(ink: golden ? 0xF88422 : (blue ? 0x248BE0 : 0xFC5539))
        let glint = Color(ink: golden ? 0xFFFAB1 : (blue ? 0xBCFAFF : 0xFFEFD0))
        let edge = Color(ink: golden ? 0xB0581B : (blue ? 0x125886 : 0xAF3932))
        let fin = Color(ink: golden ? 0xFFA12C : (blue ? 0x339DDF : 0xFF7853))
        let curve = sin(rhythm)
        let back = m.joint(-3, 0, 14 * curve)
        let caudal = back.joint(-9, 0, 24 * sin(rhythm - 0.82), royal ? 1.27 : 1)
        if golden {
            m.halo(0, 0, royal ? 37 : 28, Color(ink: 0xFFF270, 0.49))
        }
        for side in [-1.0, 1.0] {
            let lobe = caudal.joint(0, 0, 0, 1, yScale: side)
            lobe.shape(2, -1, [[-4, -2, -9, -1, -12, 8], [-7, 5, -3, 7, 2, 1]], fin, glint, 0.95)
            lobe.line(-1, 1, [[-5, 1, -9, 5]], glint.opacity(0.88), 0.8)
            let oar = m.joint(4, 5 * side, side * (16 * sin(rhythm + side * 0.57) - 13), 1, yScale: side)
            oar.shape(1, -2, [[2, 2, -3, 7, -9, 7], [-8, 2, -6, -1, -2, -2]], fin, glint, 0.95)
            oar.line(-1, 0, [[-2, 3, -6, 5]], glint.opacity(0.88), 0.8)
        }
        let spine = m.path(
            15, 0,
            [
                [14, -8, 6, -10, -2, -8],
                [-7, -7, -12, -3 - 2 * curve, -15, -2 - 3 * curve],
                [-17, 1 - 3 * curve, -14, 2 - 3 * curve],
                [-10, 3 - 2 * curve, -6, 7, -1, 8], [7, 10, 15, 7, 15, 0],
            ], close: true)
        m.blend(spine, -8, 8, [glint, skin, skin, skin, fin])
        m.paint(spine, nil, glint, 1.1)
        m.shape(5, -7, [[12, -7, 13, -2, 10, 1], [7, 4, 4, 1, 3, -2], [2, -4, 2, -6, 5, -7]], spot)
        m.shape(-2, -8, [[2, -6, 0, -3, -3, -2], [-7, -2, -9, -4, -7, -6]], spot)
        m.shape(-4, 7, [[-9, 4, -8, 1, -5, 1], [-1, 1, 3, 4, 0, 8]], spot.opacity(0.96))
        m.line(-9, -1, [[-5, -0.3, -1, -1, 1, -0.25]], glint, 1.7)
        m.line(-8, 0, [[-4, 1, 0, 0]], edge.opacity(0.58), 0.65)
        for side in [-1.0, 1.0] {
            let eye = m.joint(9, 5.45 * side)
            eye.dot(0, 0, 2.25, 2.25, pearl, edge, 0.55)
            eye.dot(0.55, 0, 1.44, 1.56, ink)
            eye.dot(0.9, -0.65, 0.53, 0.53, .white)
        }
        m.dot(5, -4.5, 1.9, 1.1, .white.opacity(0.8))
        m.line(14, -1.5, [[15.5, 0, 14, 1.5]], edge, 0.76)
        if royal {
            let jewel = m.joint(-1.5, 0)
            jewel.shine(0, 0, 6, edge)
            jewel.shine(0, 0, 4.8, .white)
            m.line(-8, 5, [[-17, 16, -19, 9, -28, 17]], pearl, 1.2)
            m.line(-8, -5, [[-17, -16, -19, -9, -28, -17]], pearl, 1.2)
        }
    }

    private func puffer(_ b: MSketch) {
        let swell = inflated ? 1.23 : 1 + 0.037 * sin(rhythm)
        let m = b.joint(0, 0, 3 * sin(rhythm * 0.6), swell)
        let plum = Color(ink: 0x4D286F)
        let light = Color(ink: 0xF7D7FF)
        let gum = Color(ink: inflated ? 0xFF6590 : 0xC285F6)
        for i in 0..<10 {
            let spine = m.joint(0, 0, Double(i) * 36)
            spine.shape(-3.8, -10, [[-1, -17, 0, -18], [2, -16, 3.8, -10]], gum, light, 0.85)
        }
        let body = Path(ellipseIn: CGRect(x: -13.2, y: -13.2, width: 26.4, height: 26.4))
        m.blend(body, -13.2, 13.2, [light, gum, gum, Color(ink: 0x8B58D9)])
        m.paint(body, nil, plum, 1.3)
        m.dot(0, 6.8, 10, 5.2, light.opacity(0.8))
        for side in [-1.0, 1.0] {
            let eye = m.joint(0, -1, 0, side, yScale: 1)
            eye.dot(5.4, 0.5, 3.55, 3.68, .white)
            eye.dot(4.45, 0.65, 2, 2.16, plum)
            eye.line(1.7, -1.5, [[6.7, -4.8, 9, -4.5]], plum, 1.95)
            eye.dot(10.3, 3.6, 1.6, 1.15, Color(ink: 0xFF829C))
        }
        m.dot(0, 5.9, 3.4, 2.4, Color(ink: 0xFFB390), plum, 1)
        m.dot(0, 5.7, 1.75, 0.98, plum)
        m.dot(-4.2, -8.4, 2.7, 1.4, .white.opacity(0.75))
        m.dot(0.6, -9.4, 1, 1, light)
    }
}

extension MimiRoomArt {
    func pondBowl(_ b: MSketch, time: Double) {
        b.dot(0, 18, 20, 4, shade)
        let glass = b.path(
            -11, -12, [[-24, -3, -20, 10, -12, 16], [12, 16], [21, 10, 24, -3, 11, -12]], close: true)
        b.blend(glass, -12, 15, [Color(ink: 0xFBFBED), Color(ink: 0x92E8EF), Color(ink: 0x32A6BD)])
        b.paint(glass, nil, Color(ink: 0x23687B), 1.7)
        b.dot(0, -4, 16, 3.3, Color(ink: 0x59CAD7), Color(ink: 0xF3FFF2), 1.1)
        b.rect(-14, -14, 28, 5.4, 2.7, Color(ink: 0xEFFDED), Color(ink: 0x45788A), 1.5)
        let current = sin(time * 1.65)
        let swimmer = PondFishArt(kind: .koi, rhythm: time * 4.1)
        swimmer.draw(
            b.joint(1 + 2 * current, (keepsake ? 1 : 4) + 0.6 * current, -11 + current * 5, keepsake ? 0.46 : 0.58))
        if keepsake {
            PondFishArt(kind: .gold, rhythm: time * 5).draw(b.joint(-1 - current * 1.8, 8.5, 174 + current * 6, 0.45))
        }
        b.line(-15, -3, [[-17, 2, -14, 6]], .white.opacity(0.87), 2.5)
        b.dot(11, -5, 1.35, 1.35, .white)
        b.dot(13.4, -8, 0.7, 0.7, .white)
        if ticket {
            b.shine(12, -20, 5.6 + current, trim)
            b.shine(-6, -25, 3.2, trim)
        }
    }
}
