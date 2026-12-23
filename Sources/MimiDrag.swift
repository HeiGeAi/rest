import AppKit
import Foundation

struct MimiFloor {
    let id: Int
    let visible: CGRect
    let size: CGSize

    var width: Double { max(0, visible.width - size.width - 24) }
    var height: Double { max(0, visible.height - size.height - 10) }
    var start: CGPoint {
        CGPoint(
            x: visible.minX + min(12, max(0, (visible.width - size.width) / 2)),
            y: visible.minY + min(5, max(0, (visible.height - size.height) / 2)))
    }

    func clamp(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: max(start.x, min(start.x + width, point.x.rounded())),
            y: max(start.y, min(start.y + height, point.y.rounded())))
    }

    /// Move only the overlapping window. Prefer the nearest free side,
    /// then a clear corner when the pointer occupies that side.
    func avoiding(_ obstacle: CGRect, frame: CGRect, cursor: CGPoint? = nil) -> CGRect {
        let blocked = obstacle.insetBy(dx: -10, dy: -10)
        guard blocked.intersects(frame) else { return frame }
        let choices = [
            CGPoint(x: frame.minX, y: blocked.minY - size.height),
            CGPoint(x: frame.minX, y: blocked.maxY),
            CGPoint(x: blocked.minX - size.width, y: frame.minY),
            CGPoint(x: blocked.maxX, y: frame.minY),
            start, CGPoint(x: start.x + width, y: start.y),
            CGPoint(x: start.x, y: start.y + height), CGPoint(x: start.x + width, y: start.y + height),
        ]
        func cost(_ candidate: CGRect) -> CGFloat {
            let overlap = candidate.intersection(blocked)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            let onPointer = cursor.map { candidate.insetBy(dx: -16, dy: -16).contains($0) } ?? false
            let diagonal = hypot(visible.width, visible.height) + 1
            return hypot(frame.minX - candidate.minX, frame.minY - candidate.minY)
                + (onPointer ? diagonal : 0) + area * 2 * diagonal
        }
        return choices.map { CGRect(origin: clamp($0), size: size) }.min { cost($0) < cost($1) } ?? frame
    }

    func remember(_ origin: CGPoint) -> MimiSpot {
        let p = clamp(origin)
        return MimiSpot(display: id, x: (p.x - start.x) / max(1, width), y: (p.y - start.y) / max(1, height))
    }

    func resolve(_ spot: MimiSpot) -> CGPoint {
        clamp(CGPoint(x: start.x + spot.x * width, y: start.y + spot.y * height))
    }

    static func nearest(to point: CGPoint, among screens: [Self]) -> Self? {
        func distance(_ rect: CGRect) -> Double {
            let x = max(0, rect.minX - point.x, point.x - rect.maxX)
            let y = max(0, rect.minY - point.y, point.y - rect.maxY)
            return x * x + y * y
        }
        return screens.min { distance($0.visible) < distance($1.visible) }
    }
}

/// All calculations use an absolute pointer and the original grab offset.
/// Never feed a clamped window coordinate back into the drag trajectory.
struct MimiCarry {
    private var grip = CGPoint.zero
    private var anchor = CGPoint.zero
    private var last = CGPoint.zero
    private var lastTime = 0.0
    private var missingSince: Double?
    private var began = 0.0
    private var released: Double?
    private var velocity = CGPoint.zero
    private var source = CGPoint.zero
    private var destination = CGPoint.zero
    private var throwing = false
    private var swing = 0.0
    private(set) var pressed = false
    private(set) var dragging = false
    var settling: Bool { released != nil }
    var active: Bool { pressed || settling }
    var originBeforePress: CGPoint { CGPoint(x: anchor.x - grip.x, y: anchor.y - grip.y) }

    mutating func start(at p: CGPoint, origin: CGPoint, time: Double) {
        self = Self()
        pressed = true
        anchor = p
        last = p
        lastTime = time
        source = origin
        grip = CGPoint(x: p.x - origin.x, y: p.y - origin.y)
    }

    mutating func move(to p: CGPoint, at time: Double, over floor: MimiFloor) -> CGPoint {
        guard pressed else { return source }
        if !dragging {
            guard hypot(p.x - anchor.x, p.y - anchor.y) >= 4.0 else { return source }
            dragging = true
            began = time
        }
        let delta = time - lastTime
        if delta > 0 && p != last {
            let dt = max(0.009, delta)
            let vx = (p.x - last.x) / dt
            let vy = (p.y - last.y) / dt
            let k = min(1, dt / 0.032)
            velocity = CGPoint(x: velocity.x + (vx - velocity.x) * k, y: velocity.y + (vy - velocity.y) * k)
            swing = min(1, max(-1, velocity.x / 900))
            last = p
            lastTime = time
        }
        source = floor.clamp(CGPoint(x: p.x - grip.x, y: p.y - grip.y))
        return source
    }

    // The physical button can already be up while AppKit is dispatching a
    // perfectly valid tap. Allow its real mouseUp to arrive before recovery.
    mutating func missedRelease(buttonDown: Bool, at time: Double) -> Bool {
        guard pressed && !buttonDown else {
            missingSince = nil
            return false
        }
        if missingSince == nil { missingSince = time }
        return time - (missingSince ?? time) >= 0.18
    }

    mutating func release(at time: Double, over floor: MimiFloor, reduced: Bool) -> CGPoint? {
        guard pressed else { return nil }
        pressed = false
        guard dragging else {
            self = Self()
            return nil
        }
        dragging = false
        released = time
        destination = source
        let speed = hypot(velocity.x, velocity.y)
        if !reduced && time - lastTime < 0.075 && time >= lastTime && speed > 680 {
            let distance = min(68, (speed - 680) * 0.051)
            destination = floor.clamp(
                CGPoint(
                    x: source.x + velocity.x / speed * distance,
                    y: source.y + velocity.y / speed * distance))
            throwing = destination != source
        }
        return destination
    }

    func position(at time: Double) -> CGPoint {
        guard let released, throwing else { return source }
        let remaining = pow(max(0, min(1, 1 - (time - released) / 0.245)), 3)
        return CGPoint(
            x: destination.x + (source.x - destination.x) * remaining,
            y: destination.y + (source.y - destination.y) * remaining)
    }

    func play(at time: Double, reduced: Bool) -> MimiPlayFrame {
        guard !reduced, dragging || settling else { return MimiPlayFrame() }
        let up = min(1, 0.25 + max(0, (released ?? time) - began) * 8)
        let age = released.map { max(0, time - $0) } ?? 0
        let descend = throwing ? 0.25 : 0.14
        let amount = up * (1 - mimiEase(age / descend))
        let landing = max(0, min(1, (age - descend + 0.03) / 0.22))
        let lean = swing * exp(-max(0, time - lastTime) * 5) + 0.13 * sin(6 * (time - began))
        return MimiPlayFrame(
            offset: CGPoint(x: 0, y: -10 * amount), lift: amount, tilt: 7.5 * lean * amount,
            holding: dragging, swing: lean * amount, compression: sin(.pi * landing) * 0.70)
    }
    func landed(at time: Double) -> Bool { released.map { time - $0 >= 0.50 } ?? false }
}

/// Only this small, nonactivating view takes events. AppKit retains the
/// original drag recipient when a quick drag leaves the bounds of the panel.
final class MimiGripView: NSView {
    var receive: ((NSEvent, CGPoint) -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    private func send(_ event: NSEvent) {
        guard let window else { return }
        receive?(event, window.convertPoint(toScreen: event.locationInWindow))
    }
    override func mouseDown(with event: NSEvent) { send(event) }
    override func mouseDragged(with event: NSEvent) { send(event) }
    override func mouseUp(with event: NSEvent) { send(event) }
    override func rightMouseDown(with event: NSEvent) { send(event) }
}
