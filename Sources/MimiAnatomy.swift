import SwiftUI

extension MimiDrawing {
    var stance: MimiBlend { performance ?? MimiBlend(pose, age: e) }

    func drawDesktop(_ anchor: MSketch) {
        let floor = gait.floorInset == 0 ? anchor : anchor.joint(0, -gait.floorInset)
        floor.dot(0, 0, 68, 8, Color.black.opacity(0.16 - 0.04 * gait.amount))
        if gait.amount > 0 {
            for fore in [false, true] {
                for near in [false, true] {
                    let toe = gait.foot(fore: fore, near: near)
                    let contact = gait.amount * (1 - mimiEase(toe.lift / 14))
                    floor.dot(toe.x, (near ? 0 : -4) + toe.depth, 14, 3.3, Color.black.opacity(0.14 * contact))
                }
            }
        }
        if play.lift > 0 {
            draw(floor.joint(0, play.offset.y, play.tilt))
        } else {
            draw(floor)
        }
    }

    func draw(_ b: MSketch, inRoom: Bool = false) {
        let a = stance
        var rig = MimiBody(
            blend: a, time: t, play: play, gaze: turn, shoulders: shoulderDirection ?? turn,
            blink: slowBlink, reduced: reduced)
        if gait.amount > 0 {
            let d = gait.headingX
            let sway = gait.sway
            let bob = gait.bob
            let w = gait.amount
            // The hindquarters rise first. On the way down, the forelegs
            // gather beneath the chest before the hips take the weight.
            let hoist = sin(w * .pi)
            rig.hip.x = gait.mix(rig.hip.x, -31 * d - 1.4 * d * sway)
            rig.hip.y = gait.mix(rig.hip.y, -50 + 1.65 * bob) - 6 * hoist
            rig.chest.x = gait.mix(rig.chest.x, 28 * d + 1.7 * d * sway)
            rig.chest.y = gait.mix(rig.chest.y, -54 - 2 * bob + 0.78 * beat) + 3 * hoist
            rig.head.x = gait.mix(rig.head.x, 43 * d + turn.x * 3 + d * sway) + d * hoist * 4
            rig.head.y = gait.mix(rig.head.y, -82 - 1.3 * bob + 0.9 * beat + turn.y * 3) + 4 * hoist
            rig.tilt = gait.mix(rig.tilt, 1.5 * d + 1.35 * sway + 1.8 * d * turn.y)
        }
        let headSize = 1 - 0.07 * rig.low - 0.045 * rig.backTurn - 0.094 * gait.amount
        let head = b.joint(rig.head.x, rig.head.y, rig.tilt, headSize)
        let tailModel = MimiTail(
            time: t, reduced: reduced, lean: turn.x, lift: play.lift,
            swing: play.swing, curl: rig.sleep, turn: rig.back)
        let edge = mimiEase((play.offset.x - 43) / 36)
        let tailRoot = b.joint(
            rig.hip.x * 0.7 * (1 - gait.amount), (rig.hip.y + 28) * (1 - gait.amount),
            -12 * rig.stretch - 8 * rig.roll - play.tilt - 17 * edge, 1 - 0.12 * rig.low)
        tail(tailRoot, tailModel)
        // Plant the back feet below the haunches. The toes rotate towards us
        // only when the hips roll off the ground.
        for side in [-1.0, 1] { hindLeg(b, side: side, rig: rig) }
        trunk(b, rig)
        // The two hind feet pass around the flank. Each toe has one path
        // and surfaces on the near side while hidden by the body.
        if rig.roll >= 0.45 {
            for side in [-1.0, 1] { rearPaw(b, side: side, rig: rig) }
        }
        let pawsOverFace =
            (play.reach > 0.01 || a[.wash] > 0.02 || a[.pillow] > 0.02 || rig.wave > 0.01 || a[.typing] > 0.01
                || a[.yarn] > 0.01)
        if !pawsOverFace { for side in [-1.0, 1] { arm(b, side: side, rig: rig) } }
        face(head, body: rig)
        accessories(b, rig)
        if pawsOverFace { for side in [-1.0, 1] { arm(b, side: side, rig: rig) } }
        // Cross the near hip only once the projected tail has folded in.
        let inFront = mimiEase((max(rig.sleep, rig.back) - 0.48) / 0.52)
        if inFront > 0 { tail(tailRoot.joint(0, 0, alpha: inFront), tailModel) }
        if a[.eating] > 0 { snack(b, rig: rig) }
        if !inRoom, let ball = a.toy(game: true) {
            // The desktop companion has no room layer or floor toys.
            let x = min(83, ball.x - 171)
            Self.ball(b.joint(x, ball.y - 205, x * 3.5, 1, alpha: a[.yarn]))
        }
        let affection = a[.blink] + a[.purr] + rig.roll
        if affection > 0 { love(b.joint(-57 - 13 * rig.roll, -115 + 11 * rig.roll, alpha: affection)) }
        let joy = a[.bat] + a[.yarn] + a[.welcome] + a[.climb] + rig.roll
        if joy > 0 {
            let light = b.joint(0, 0, alpha: joy)
            light.shine(73, -85, 7 + 2 * beat, Color(ink: 0xF99C2E))
            light.shine(58, -104, 5 - beat, Color(ink: 0xFFF8C4))
        }
    }

    private func trunk(_ b: MSketch, _ r: MimiBody) {
        let dx = r.chest.x - r.hip.x
        let dy = r.chest.y - r.hip.y
        let h = hypot(dx, dy)
        let width = 1 - 0.012 * beat + 0.022 * play.compression - 0.14 * r.low - 0.04 * play.lift - 0.30 * gait.amount
        let m = b.joint(r.hip.x, r.hip.y, atan2(dx, -dy) * 180 / .pi, width, yScale: 1)
        let base = 26.8 - 1.5 * play.compression
        let back = m.path(
            0, -h - 28,
            [
                [29, -h - 32, 41, -h - 6, 42, -h * 0.35],
                [46, 9, 35, base, 0, base], [-35, base, -46, 9, -42, -h * 0.35],
                [-41, -h - 6, -29, -h - 32, 0, -h - 28],
            ], close: true)
        m.blend(back, -h, base, [Color(ink: 0xF59A45), fur, Color(ink: 0xF58A43)])
        m.paint(back, nil, border, 2.5)
        let belly = m.joint(13 * gait.turn, 0, alpha: 1 - max(r.back, r.stretch * 0.86, r.sleep * 0.82))
        belly.dot(
            0, -h * (0.28 + 0.14 * gait.amount), 29.6 - 8.8 * gait.amount, h * 0.4 + 18.2 - 9.2 * gait.amount, cream)
        belly.dot(0, -h + 1, 34, 11, Color(ink: 0xB76442, 0.14))
        if gait.amount > 0 {
            let marks = m.joint(0, 0, 0, gait.direction, yScale: 1, alpha: gait.amount)
            for i in 0..<3 {
                let q = Double(i)
                let x = -40 + 1.8 * abs(q - 1)
                let y = -h * (0.18 + 0.17 * q)
                marks.shape(x, y - 4, [[x + 15, y - 3, x + 21, y + 1], [x + 12, y + 4, x, y + 3]], stripe)
            }
        }
        if r.stretch > 0.1 || r.sleep > 0.1 {
            let stripes = b.joint(0, 0, alpha: mimiEase(r.stretch + r.sleep))
            let backY = r.hip.y - 19
            for n in 0..<3 {
                let j = Double(n)
                stripes.joint(r.hip.x - 16 + j * 11, backY + 2 * j, -18 - 3 * j)
                    .shape(-3, -4, [[-1, 11, 2, 14], [4, 5, 3, -4]], stripe)
            }
        }
        if r.stretch > 0.1 {
            let flank = b.joint(42, -33, alpha: mimiEase(r.stretch))
            flank.line(-4, -15, [[8, -14, 16, -1, 12, 15]], border, 2.4)
            flank.line(-2, -13, [[4, -13, 10, -6, 10, 0]], cream.opacity(0.36), 2.3)
            flank.line(1, -1, [[6, 2, 11, 1]], stripe, 3.0)
            paw(flank.joint(6, 23, 0, 1.15, yScale: 0.77), pads: 0)
        }
        if r.back > 0 {
            let dark = m.joint(0, 0, alpha: r.back)
            for i in [-1.0, 0, 1] {
                let y = -h * 0.45 + i * 11
                dark.shape(-15, y, [[0, y - 4, 15, y], [0, y + 8, -15, y]], stripe)
            }
        }
        if gait.amount > 0 {
            let haunch = b.joint(r.hip.x, r.hip.y + 8, 0, gait.direction, yScale: 1, alpha: gait.amount)
            let reach = 0.18 * (gait.foot(fore: false, near: true).x * gait.direction + 31)
            haunch.shape(
                -20, -7,
                [
                    [-12, -22, 9, -19, 14 + reach, -6], [22 + reach, 4, 12 + reach, 17, 1, 19],
                    [-14, 18, -22, 8, -20, -7],
                ], fur)
            haunch.line(7 + reach, -12, [[19 + reach, -4, 20 + reach, 7, 12 + reach, 14]], border.opacity(0.76), 2.1)
            haunch.line(-16, -6, [[-10, -3, -5, -6]], stripe, 3.6)
            haunch.line(-17, 1, [[-11, 3, -8, 1]], stripe, 2.8)
        }
        // The collar is attached to the chest; the weight of the bell keeps
        // it hanging below the joint even when the shoulders move sideways.
        let band = b.joint(
            r.chest.x + 15 * gait.turn, r.chest.y + 9 * gait.amount, 3 * turn.x - 19 * r.roll + 9 * gait.turn,
            1 - 0.28 * gait.amount, yScale: 1, alpha: 1 - max(r.back, r.low))
        band.line(-24, -2, [[0, 15, 24, -2]], Color(ink: 0x236553), 8.5)
        band.line(-23, -3, [[0, 13, 23, -3]], Color(ink: 0x31AD94), 4.4)
        let lag = (shoulderDirection?.x ?? turn.x) - turn.x
        let sway = 18 * play.swing + 0.9 * beat + 11 * play.compression + 6 * play.bat + lag * 15
        let bell = band.joint(
            1.5 * gait.turn, 4, sway + 13 * gait.sway - 12 * gait.turn, 1 + 0.33 * gait.amount, yScale: 1)
        bell.dot(0, 1, 2.45, 3.7, nil, border, 1.5)
        bell.dot(0, 8.7, 7.2, 7.1, Color(ink: 0xE89331), border, 1.6)
        bell.dot(-0.5, 7.2, 6.2, 5.1, Color(ink: 0xFFDB62))
        bell.line(-6, 8.7, [[0, 9.4, 6, 8.7]], Color(ink: 0xBC6B2A), 0.85)
        bell.dot(-2.2, 5.4, 2, 1.3, Color(ink: 0xFFFBD1))
        bell.line(0, 11, [[0, 15]], border, 1.25)
        bell.dot(0, 11.3, 1.6, 1.65, border)
    }

    private func hindLeg(_ b: MSketch, side s: Double, rig r: MimiBody) {
        let lift = r.lift
        let x = 33 * s * (1 - r.low) + 48 * r.stretch + 34 * r.sleep + (53 - 7 * s) * r.roll
        let y = -9 - (29 - 16 * s) * r.roll + lift * (3 + 3 * s * play.swing)
        let foot = gait.foot(fore: false, near: s > 0)
        let ground = -9.0 - (s > 0 ? 0.0 : 4.0)
        let hip = gait.mix(x, r.hip.x + gait.headingX * 3 + gait.sway * s * 3)
        let rise = gait.mix(y, -29 - foot.lift * 0.38 + gait.bob * 1.45)
        if gait.amount > 0 {
            let knee = hip + gait.turn * (7 + foot.lift * 0.4)
            let hock = gait.mix(x, foot.x - 8 * gait.headingX)
            let toes = gait.mix(x, foot.x)
            let floor = gait.mix(y, ground + foot.depth - foot.lift)
            let shin: [[CGFloat]] = [
                [knee, rise, hock, floor - 10],
                [hock, floor - 4, toes, floor],
            ]
            b.line(hip, rise - 10, shin, border, 21)
            b.line(hip, rise - 10, shin, fur, 16.6)
            if s < 0 { b.line(hip, rise - 10, shin, brown.opacity(0.23 * gait.amount), 16.6) }
        }
        let leg = b.joint(hip, rise, 0, s, yScale: 1, alpha: 1 - r.stretch)
        let haunch = leg.joint(-1, -12 - 6 * r.stretch, 0, 1 - 0.13 * r.low)
        haunch.dot(0, 0, 17, 19, fur, border, 2.3)
        haunch.line(6, -13, [[12, -10, 14, -6]], cream.opacity(0.44), 2.4)
        haunch.shape(14, -7, [[6, -11, 2, -8], [11, -4, 16, -1]], stripe)
        if r.roll < 0.45 { rearPaw(b, side: s, rig: r) }
    }

    private func rearPaw(_ b: MSketch, side s: Double, rig r: MimiBody) {
        let toe = reduced ? 0.0 : sin(t * 3.5 + 1.8 * s) * r.roll
        let x = 33 * s * (1 - r.low) + 48 * r.stretch + 34 * r.sleep + (58 - 5 * s) * r.roll
        let y = -9 - (29 - 17 * s) * r.roll + 3 * toe + r.lift * (3 + 3 * s * play.swing)
        let foot = gait.foot(fore: false, near: s > 0)
        let floor = -9.0 - (s > 0 ? 0.0 : 4.0) + foot.depth - foot.lift
        let pad = b.joint(
            gait.mix(x, foot.x), gait.mix(y, floor), (33 + s * 13) * r.roll + 2 * toe + foot.pitch * gait.amount,
            1 + 0.07 * r.roll - 0.18 * gait.amount, yScale: 0.77 + 0.30 * r.roll,
            alpha: 1 - r.stretch)
        paw(pad, pads: mimiEase((r.roll - 0.26) / 0.68))
    }

    private func arm(_ b: MSketch, side s: Double, rig r: MimiBody) {
        let a = r.blend
        let toy = a[.yarn]
        let wash = s < 0 ? a[.wash] : 0
        let pillow = a[.pillow]
        let tap = a[.typing]
        let wave = s > 0 ? r.wave : 0
        let beatTime = a.age(.bat)
        let high = (s < 0 ? toy : 0)
        let pat = cos(a.age(.yarn) * 4.6 - 0.25)
        let bounce = reduced ? 0 : sin(t * 3.1 + s * 1.2) * 0.26 + play.swing * s
        let stretch = r.stretch
        let raised = wave + high + wash
        // Spread the load across the two paws. A stretch advances one foot
        // slightly ahead of the other, and a purr alternates a tiny knead.
        let reaching = s < 0 ? -57.0 : -21.0
        let step = reduced ? 0 : sin(.pi * stretch) * (s < 0 ? 7 : 3)
        let finger = reduced ? 0 : r.knead * (1 + sin(t * 7.25 + s * 1.51)) * 1.65
        let typing = reduced ? 11 : (12 + 4.2 * sin(t * 12.7 + s * 1.49))
        let why = a[.bat] * sin(beatTime * 9.8) + a[.welcome] * sin(a.age(.welcome) * 7.5)
        let x0 = s * (15 + r.lift * (10 - 7 * bounce)) * (1 - r.low)
        let y0 = -12 + r.lift * (13 + 4 * bounce) + finger * (-1) - step - typing * tap
        var x = x0 + reaching * stretch + (15 - 3 * s) * r.roll - (31 - 13 * s) * r.sleep
        var y = y0 + 3 * stretch - (27 + 15 * s) * r.roll + 1 * r.sleep
        x += s * (13 * pillow + 36 * wave + 5 * wash + (35 - 14 * pat) * high + 4 * why * wave)
        y += -23 * pillow - 47 * wave + 5 * why * wave - 52 * wash - 12 * r.wash * wash - (17 + 7 * pat) * high
        let rollToe = reduced ? 0 : sin(t * 3.5 + 1.8 * s) * r.roll
        x += 3.2 * rollToe
        y += 2.8 * rollToe
        var catchAmount = 0.0
        if let ball = play.ball {
            let match = s * (ball.x - 171)
            let near = mimiEase((match + 16) / 39)
            catchAmount = play.reach * near
            let rx = (ball.x - 171) - (r.chest.x + s * 19)
            let ry = (ball.y - 205) - (r.chest.y + 22)
            let length = hypot(rx, ry)
            let factor = min(1, (45 + 4 * play.bat) / max(1, length))
            x += (r.chest.x + s * 19 + rx * factor - x) * catchAmount
            y += (min(-12, r.chest.y + 22 + ry * factor - 5 * play.bat) - y) * catchAmount
        }
        let foot = gait.foot(fore: true, near: s > 0)
        x = gait.mix(x, foot.x)
        y = gait.mix(y, -10 - (s > 0 ? 0 : 4) + foot.depth - foot.lift)
        let front = b.joint(0, 0, alpha: 1 - mimiEase((r.back - 0.1) / 0.55))
        let stay = 1 - r.low
        let shoulderX = gait.mix(r.chest.x * 0.73 + s * 19 * stay + 15 * r.roll, r.chest.x + s * 2.4 * gait.sway)
        let shoulderY = r.chest.y + gait.mix(21 * stay + 7 * r.low, 10)
        let bend = 6 * stay + 16 * (raised + pillow) + 5 * catchAmount
        let elbowX = (shoulderX + x) / 2 + gait.mix(s * bend, -gait.headingX * (5 + foot.lift * 0.55))
        let elbowY = (shoulderY + y) / 2 + 17 * (raised + pillow) + 10 * catchAmount + 2.6 * play.compression
        let curve: [[CGFloat]] = [[elbowX, elbowY, x, y]]
        if r.sleep < 1 {
            let limb = front.joint(0, 0, alpha: (1 - r.sleep) * (1 - pillow))
            let thickness = 19.1 - 2.7 * gait.amount
            limb.line(shoulderX, shoulderY, curve, border, thickness + 4.4)
            limb.line(shoulderX, shoulderY, curve, fur, thickness)
            if s < 0 && gait.amount > 0 {
                limb.line(shoulderX, shoulderY, curve, brown.opacity(0.22 * gait.amount), thickness)
            }
            let join = 1 - max(raised, catchAmount, r.low)
            if join > 0.001 {
                limb.dot(shoulderX, shoulderY - 4, 12.2, 11.1, fur.opacity(join))
            }
            // Attach the stripe to the tangent of the forearm instead of the toes.
            let p = limb.joint(
                0.25 * shoulderX + 0.5 * elbowX + 0.25 * x, 0.25 * shoulderY + 0.5 * elbowY + 0.25 * y,
                atan2(shoulderX - x, y - shoulderY) * 180 / .pi)
            p.line(-6, -1, [[0, 2, 6, -1]], stripe, 3.1)
        }
        let pads = max(mimiEase((r.lift - 0.15) / 0.62), wave + high + r.roll, mimiEase(catchAmount))
        let angle = s * (18 * bounce * r.lift + 32 * pillow + 13 * wave + 10 * why * wave + 23 * r.roll - 14 * wash)
        let swat = s * (min(40, abs(x) * 0.65) * catchAmount + 13 * play.bat * catchAmount)
        let pawSize = 1 + 0.07 * wave + 0.08 * catchAmount - 0.09 * r.roll
        paw(front.joint(x, y, angle + swat + foot.pitch * gait.amount, pawSize - 0.155 * gait.amount), pads: pads)
    }

    /// Rotate the pads gradually into view. The contour and toe seams use the
    /// same local coordinates right up to lift-off.
    private func paw(_ b: MSketch, pads value: Double) {
        let k = max(0, min(1, value))
        let toe = b.joint(0, 0, 0, 1 + 0.14 * k, yScale: 1 + 0.12 * k)
        toe.shape(
            -12, 4,
            [
                [-12 - 1 * k, -5 - 4 * k, -8, -8 - 5 * k, -4, -8 - 2 * k],
                [-2, -9 - 6 * k, 3, -9 - 6 * k, 6, -7 - 3 * k],
                [10, -5 - 7 * k, 12, -3 - 5 * k, 12, 3],
                [13, 13, 5, 12, 1, 11], [-6, 13, -13, 11, -12, 4],
            ], cream, border, 2.1)
        let seams = toe.joint(0, 0, alpha: 1 - k)
        seams.line(-4, 6, [[-5, 8, -4, 11]], Color(ink: 0xD99D74))
        seams.line(3, 6, [[4, 8, 3, 11]], Color(ink: 0xD99D74))
        guard k > 0.001 else { return }
        let beans = toe.joint(0, 6 * (1 - k), 0, 1, yScale: 0.3 + 0.7 * k, alpha: mimiEase(k))
        beans.dot(0, 3.7, 6.6, 5.1, berry)
        beans.line(-4, 3, [[-3, 1, 0, 2]], Color(ink: 0xFFB8AB), 1.5)
        for p in [(-7.0, -4.1), (0, -7), (7, -4.1)] { beans.dot(p.0, p.1, 2.6, 3.0, berry) }
    }

    private func tail(_ b: MSketch, _ model: MimiTail) {
        var nodes = model.joints
        if gait.amount > 0 {
            // The root follows the hips. Each joint lags a little farther
            // behind, finishing in a hook that sways independently.
            let lifted: [(Double, Double)] = [
                (29, -51), (39, -54), (49, -59), (57, -66), (63, -76), (65, -86), (64, -96),
                (64, -107), (67, -116), (74, -123), (84, -124), (92, -119), (95, -111),
            ]
            for i in nodes.indices {
                let u = Double(i) / 12
                let wave = sin(2 * .pi * (gait.phase - 0.30 * u)) * gait.motion
                let flex = sin(t * 2.4 - 2.4 * u)
                let x = lifted[i].0 + u * (4 * wave + 5 * flex)
                let y = lifted[i].1 + 1.6 * gait.bob + u * (3 * flex + wave)
                nodes[i].x = gait.mix(nodes[i].x, -gait.direction * x)
                nodes[i].y = gait.mix(nodes[i].y, y)
            }
        }
        guard let start = nodes.first, let tip = nodes.last else { return }
        var curve: [[CGFloat]] = []
        for i in 1..<nodes.count - 1 {
            let p = nodes[i]
            let q = nodes[i + 1]
            curve.append([p.x, p.y, (p.x + q.x) * 0.5, (p.y + q.y) * 0.5])
        }
        curve.append([tip.x, tip.y])
        b.line(start.x, start.y, curve, border, 21.4)
        b.line(start.x, start.y, curve, fur, 16.8)
        for i in [3, 5, 7, 9, 10] {
            let v = nodes[i + 1]
            let p = nodes[i - 1]
            let angle = atan2(v.y - p.y, v.x - p.x) * 180 / .pi
            let axis = b.joint(nodes[i].x, nodes[i].y, angle)
            axis.line(1, -5.7, [[-2, 0, 1, 5.7]], stripe, 4.35)
        }
        let cap = nodes[nodes.count - 2]
        b.line(cap.x, cap.y, [[tip.x, tip.y]], cream, 15.7)
        b.dot(tip.x - 1.7, tip.y - 3, 3.1, 1.5, .white.opacity(0.57))
    }

    private func accessories(_ b: MSketch, _ r: MimiBody) {
        let a = r.blend
        if a[.pillow] > 0 {
            let p = a[.pillow]
            let pillow = b.joint(0, -26 + 20 * (1 - p), 8 * p, 0.74 + 0.26 * p, alpha: p)
            pillow.shape(
                -37, -27,
                [
                    [-29, -22, 26, -25, 38, -28], [35, -16, 36, 14, 39, 22], [13, 27, -10, 19, -37, 23],
                    [-33, 8, -36, -16, -37, -27],
                ], Color(ink: 0x8CCDC2), Color(ink: 0x316961), 2.4)
            pillow.dot(0, -3, 12, 12, Color(ink: 0xFFF0B5))
            pillow.dot(5, -6, 11, 11, Color(ink: 0x8CCDC2))
            snores(b.joint(62, -112, alpha: p))
        }
        if r.sleep > 0 { snores(b.joint(23, -80, alpha: r.sleep)) }
        if r.back > 0.56 {
            for i in 0..<3 {
                let k = mimiEase((r.back - 0.56) * 3.5 - Double(i) * 0.22)
                b.dot(65 + Double(i) * 8, -123, 2.3, 2.3, border.opacity(k))
            }
        }
        if a[.typing] > 0 {
            let m = b.joint(0, 9 * (1 - a[.typing]), alpha: a[.typing])
            m.rect(-47, -17, 94, 16, 5, Color(ink: 0xA0765F), border, 2)
            m.rect(-47, -20, 94, 15, 5, cream, border, 2)
            for x in stride(from: -40.0, through: 40.0, by: 9) { m.rect(x - 3, -16, 6, 6, 1.4, Color(ink: 0xDEB693)) }
        }
    }

    private func snack(_ b: MSketch, rig r: MimiBody) {
        let age = r.blend.age(.eating)
        let pickup = play.servedHere ? 0.0 : 0.44
        let u = play.servedHere ? 1.0 : mimiEase(age / 0.44)
        let bite = 1 - mimiEase((age - pickup - 0.36) / 2.38)
        let amount = min(1, bite + 0.07 * bite * r.chew)
        if amount > 0.01 {
            let angle = r.tilt * .pi / 180
            let x = turn.x * 5.2 + 4 * (1 - bite)
            let y = 25 + turn.y * 3.4
            let tx = r.head.x + x * cos(angle) - y * sin(angle)
            let ty = r.head.y + x * sin(angle) + y * cos(angle)
            let here = b.joint(
                -129 * (1 - u) + tx * u, -14 * (1 - u) + ty * u - 28 * sin(.pi * u), 6 * beat - 8 * r.chew,
                amount, alpha: play.servedHere ? 1 : min(1, 2 * r.blend[.eating] + 0.2))
            Self.fish(here)
        }
    }
}
