import Foundation

/// Only dates and milestones survive a relaunch. No cursor, application or session history.
struct MimiLife: Codable, Equatable {
    private(set) var goalDays: [String] = []
    private(set) var mealDay = ""
    private(set) var bowlsServed = 0
    private(set) var postponed: [String: [Int]] = [:]

    var hasBox: Bool { !goalDays.isEmpty }
    var hasBed: Bool { goalDays.count >= 3 }
    var hasTree: Bool { goalDays.count >= 5 }
    var photoDays: [String] {
        goalDays.enumerated().compactMap { ($0.offset + 1).isMultiple(of: 7) ? $0.element : nil }
    }
    var nextFurniture: (Int, String) {
        if !hasBox { return (1, "纸箱") }
        if !hasBed { return (3, "软垫猫窝") }
        if !hasTree { return (5, "猫爬架") }
        return ((goalDays.count / 7 + 1) * 7, "纪念照")
    }

    mutating func markGoal(_ day: String) {
        if !goalDays.contains(day) { goalDays.append(day) }
    }

    func available(on day: String, breaks: Int) -> Int {
        let earned = (breaks >= 3 ? 2 : (breaks >= 1 ? 1 : 0))
        return max(0, earned - (mealDay == day ? bowlsServed : 0))
    }

    @discardableResult
    mutating func offer(on day: String, breaks: Int) -> Bool {
        guard available(on: day, breaks: breaks) > 0 else { return false }
        if mealDay != day {
            mealDay = day
            bowlsServed = 0
        }
        bowlsServed += 1
        return true
    }

    // One vote per hour and day. Only an early Agent suggestion can be held.
    mutating func postpone(at date: Date) {
        let (day, hour) = (dayKey(date), Calendar.current.component(.hour, from: date))
        if postponed[day]?.contains(hour) != true { postponed[day, default: []].append(hour) }
        expire(before: date)
    }

    private func window(_ date: Date) -> String {
        dayKey(Calendar.current.date(byAdding: .day, value: -6, to: date) ?? date)
    }

    mutating func expire(before date: Date) {
        let first = window(date)
        let end = dayKey(date)
        postponed = postponed.filter { $0.key >= first && $0.key <= end }
    }

    mutating func clearPreferences() { postponed.removeAll() }

    func quietHour(at date: Date) -> Bool {
        let first = window(date)
        let end = dayKey(date)
        let hour = Calendar.current.component(.hour, from: date)
        return postponed.filter { $0.key >= first && $0.key <= end && $0.value.contains(hour) }.count >= 2
    }
}

enum MimiPose: String, CaseIterable {
    case curious, typing, blink, purr, flop, bat, annoyed, stretch, sleeping, pillow
    case welcome, eating, box, climb, yarn, waiting, watching, wash, yawn, peek

    var duration: Double {
        switch self {
        case .purr, .blink: return 2.2
        case .bat, .wash, .yawn: return 2.7
        case .flop, .annoyed, .stretch: return 3.6
        case .welcome: return 8
        case .climb, .box: return 7
        case .yarn, .eating: return 4.8
        default: return 5
        }
    }
}

struct MimiMoment: Equatable {
    var pose: MimiPose
    var began: Date
    var words: String
    var touchIndex = 0
    var isPet: Bool { touchIndex > 0 }
    func active(at date: Date) -> Bool {
        let seconds = date.timeIntervalSince(began)
        return seconds >= 0 && seconds < pose.duration
    }
}

struct MimiReactions {
    private var lastPet: Date?
    private var streak = 0

    mutating func pet(at date: Date) -> MimiMoment {
        let pause = date.timeIntervalSince(lastPet ?? .distantPast)
        if pause < 0 || pause > 2.4 { streak = 0 }
        lastPet = date
        streak += 1
        let response: (MimiPose, String)
        switch streak {
        case 1: response = (.blink, "嗯？是你呀。")
        case 2: response = (.purr, "这里这里，耳朵后面。")
        case 3, 4: response = (.flop, "肚皮借你摸一下。")
        case 5, 6: response = (.bat, "啪！这回我摸你。")
        default: response = (.annoyed, "哼。只给你看背影。")
        }
        return MimiMoment(pose: response.0, began: date, words: response.1, touchIndex: streak)
    }
}

/// A single sweep past the cat is not a stroke. Require a deliberate reversal
/// or, on the click-through desktop, one short dwell. Keep only two points in RAM.
struct MimiStroke {
    private var entry: Date?
    private var first = CGPoint.zero
    private var farthest = CGPoint.zero
    private var lastPet: Date?

    mutating func sample(_ point: CGPoint?, at date: Date, desktop: Bool = false) -> Bool {
        guard let point else {
            self = Self()
            return false
        }
        guard let began = entry, date >= began, date >= (lastPet ?? .distantPast) else {
            entry = date
            first = point
            farthest = point
            lastPet = nil
            return false
        }
        if let lastPet, date.timeIntervalSince(lastPet) < 0.28 {
            first = point
            farthest = point
            return false
        }
        let dx = farthest.x - first.x, dy = farthest.y - first.y
        let distance = hypot(dx, dy)
        let threshold: CGFloat = desktop ? 11 : 17
        let reverse = (farthest.x - point.x) * dx + (farthest.y - point.y) * dy
        let stroke = distance >= threshold && reverse >= threshold * 0.72 * distance
        let held = desktop && lastPet == nil && date.timeIntervalSince(began) >= 0.32
        if stroke || held {
            first = point
            farthest = point
            lastPet = date
            return true
        }
        if hypot(point.x - first.x, point.y - first.y) > distance { farthest = point }
        return false
    }
}
