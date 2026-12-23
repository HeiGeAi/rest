import Foundation

/// A reminder owns one trip in screen points. The user's saved location
/// and the ordinary stroll remain untouched while she approaches.
struct MimiCenterWalk {
    let start: CGPoint
    let destination: CGPoint
    let length: Double
    let departure: Double
    let duration: Double
    private let ramp: Double
    private let speed: Double
    private let heading: CGPoint

    init(from start: CGPoint, to destination: CGPoint, turning: Bool) {
        self.start = start
        self.destination = destination
        let dx = destination.x - start.x
        let dy = destination.y - start.y
        length = hypot(dx, dy)
        heading = CGPoint(x: dx / max(1, length), y: dy / max(1, length))
        guard length > 1 else {
            departure = 0
            duration = 0
            ramp = 0
            speed = 0
            return
        }
        // Let a moving cat plant her paws and turn before setting off.
        departure = turning ? 0.84 : 0.48
        let travel = min(4.2, max(0.45, 0.20 + sqrt(length) * 0.101))
        duration = departure + travel
        ramp = min(0.32, travel * 0.28)
        speed = length / (travel - ramp)
    }

    private func distance(_ elapsed: Double) -> Double {
        if elapsed >= duration { return length }
        if elapsed <= departure { return 0 }
        let t = elapsed - departure
        let left = duration - elapsed
        if t < ramp { return 0.5 * speed * t * t / ramp }
        if left < ramp { return length - 0.5 * speed * left * left / ramp }
        return speed * (t - 0.5 * ramp)
    }

    func point(at elapsed: Double) -> CGPoint {
        if elapsed >= duration { return destination }
        let d = distance(elapsed)
        return CGPoint(x: start.x + heading.x * d, y: start.y + heading.y * d)
    }

    func gait(at elapsed: Double) -> MimiGait {
        guard duration > 0 else { return MimiGait() }
        let rise = mimiEase((elapsed - (departure - 0.34)) / 0.34)
        let seated = mimiEase((elapsed - duration) / 0.48)
        let pace = min(1, max(0, min(elapsed - departure, duration - elapsed) / ramp))
        return MimiGait(
            amount: rise * (1 - seated), direction: heading.x < 0 ? -1 : 1,
            travel: distance(elapsed), motion: pace, incline: heading.y,
            stepSpan: min(148, max(MimiGait.stride, speed / (3.9 * MimiGait.scale))))
    }
}

extension MimiFloor {
    var center: CGPoint {
        clamp(CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2))
    }

    /// Snapshot the work screen at the start of a reminder. Follow a newly
    /// opened cabin, or recover on a remaining display after a disconnect.
    static func invitationFloor(
        among screens: [MimiFloor], previous: Int?, pointer: CGPoint, cabin: CGRect?
    ) -> MimiFloor? {
        if let cabin, let owner = screens.first(where: {
            $0.visible.contains(CGPoint(x: cabin.midX, y: cabin.midY))
        }) { return owner }
        return screens.first(where: { $0.id == previous }) ?? nearest(to: pointer, among: screens)
    }

    /// Both endpoints must be on the same free side of the cabin. A segment
    /// between them then cannot pass through any part of its controls.
    func invitationSpot(from origin: CGPoint, avoiding card: CGRect?) -> CGPoint {
        guard let card, card.intersects(visible) else { return center }
        let startFrame = CGRect(origin: clamp(origin), size: size)
        let candidates = [
            CGPoint(x: center.x, y: card.maxY + 12),
            CGPoint(x: center.x, y: card.minY - size.height - 12),
            CGPoint(x: card.minX - size.width - 12, y: center.y),
            CGPoint(x: card.maxX + 12, y: center.y),
        ].map(clamp)
        let free = candidates.filter { !CGRect(origin: $0, size: size).intersects(card) }
        return free.first { !startFrame.union(CGRect(origin: $0, size: size)).intersects(card) }
            ?? free.first ?? avoiding(card, frame: CGRect(origin: center, size: size)).origin
    }
}
