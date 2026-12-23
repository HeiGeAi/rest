import AppKit
import SwiftUI

@MainActor @main struct MimiDragTests {
    static func main() throws {
        let primary = MimiFloor(
            id: 0, visible: CGRect(x: 0, y: 40, width: 1512, height: 920), size: CGSize(width: 136, height: 112))
        let side = MimiFloor(
            id: 1, visible: CGRect(x: -1880, y: -60, width: 1880, height: 1070), size: CGSize(width: 136, height: 112))
        for floor in [primary, side] {
            let target = floor.clamp(CGPoint(x: floor.visible.midX + 66, y: floor.visible.maxY + 500))
            let place = floor.remember(target)
            precondition(floor.resolve(place) == target)
            precondition(floor.visible.contains(CGRect(origin: target, size: CGSize(width: 136, height: 112))))
            precondition(floor.id == MimiFloor.nearest(to: target, among: [primary, side])?.id)
        }
        var drag = MimiCarry()
        drag.start(at: CGPoint(x: 600, y: 600), origin: CGPoint(x: 550, y: 555), time: 90)
        precondition(!drag.missedRelease(buttonDown: false, at: 90.033))
        precondition(!drag.missedRelease(buttonDown: true, at: 90.044))
        precondition(!drag.missedRelease(buttonDown: false, at: 90.055))
        precondition(drag.missedRelease(buttonDown: false, at: 90.31))
        drag.start(at: CGPoint(x: 600, y: 600), origin: CGPoint(x: 550, y: 555), time: 90)
        _ = drag.move(to: CGPoint(x: 603, y: 601), at: 90.01, over: primary)
        precondition(!drag.dragging)
        _ = drag.move(to: CGPoint(x: 642, y: 621), at: 90.032, over: primary)
        let end = drag.release(at: 90.041, over: primary, reduced: false)!
        precondition(end.x > 592 && end.x < 675 && end.y > 576)
        precondition(drag.position(at: 91) == end && drag.play(at: 91, reduced: false).lift == 0)
        drag.start(at: CGPoint(x: 600, y: 600), origin: CGPoint(x: 550, y: 555), time: 92)
        _ = drag.move(to: CGPoint(x: 690, y: 686), at: 92.06, over: primary)
        precondition(drag.release(at: 92.07, over: primary, reduced: true) == CGPoint(x: 640, y: 641))
        precondition(drag.play(at: 92.1, reduced: true).lift == 0)
        print("Bounded throw, precise drop, two display geometries, grip threshold and reduced motion passed")
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let store = DeskStore(folder: temp, now: noon)
        store.updateConfig {
            $0.watchOrca = true
            $0.quotaMode = .desktop
        }
        let desk = DesktopMimiController()
        store.onUpdateUI = { [weak store] in if let store { desk.sync(store, covered: false) } }
        store.sample(now: noon, idle: 0)
        desk.sync(store, covered: false)
        let panel = desk.panel!
        let screen = (NSScreen.main ?? NSScreen.screens.first!).visibleFrame
        var time = ProcessInfo.processInfo.systemUptime
        func tick(_ point: CGPoint, _ duration: Double = 0.04) {
            time += duration
            desk.tick(mouse: point, at: Date(), uptime: time, store: store, reduced: false)
        }
        func event(_ kind: NSEvent.EventType, _ point: CGPoint, after dt: Double = 0.015) {
            time += dt
            let local = CGPoint(x: point.x - panel.frame.minX, y: point.y - panel.frame.minY)
            let e = NSEvent.mouseEvent(
                with: kind, location: local, modifierFlags: [], timestamp: time, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            panel.sendEvent(e)
            precondition(!app.isActive && !panel.isKeyWindow && !panel.isMainWindow)
        }
        let grab = CGPoint(x: panel.frame.midX - 8, y: panel.frame.minY + 55)
        var mark = CGPoint(x: panel.frame.minX + 1, y: panel.frame.maxY - 3)
        tick(mark)
        precondition(panel.ignoresMouseEvents)
        tick(grab)
        precondition(!panel.ignoresMouseEvents, "Mimi ignores the entire desktop, even a direct press on her body")
        event(.leftMouseDown, grab)
        let target = CGPoint(x: screen.midX + 89, y: screen.midY + 97)
        let delta = CGPoint(x: target.x - grab.x, y: target.y - grab.y)
        let before = panel.frame
        for i in 1...18 {
            let p = CGPoint(x: grab.x + delta.x * CGFloat(i) / 18, y: grab.y + delta.y * CGFloat(i) / 18)
            event(.leftMouseDragged, p, after: 0.024)
            tick(p, 0.013)
            if i % 3 == 0 { desk.sync(store, covered: false) }
            precondition(
                abs(panel.frame.minX - (p.x - 60)) <= 1 && abs(panel.frame.minY - (p.y - 55)) <= 1,
                "Grab offset changed")
        }
        event(.leftMouseUp, target, after: 0.26)
        precondition(store.state.petCountToday == 0)
        let drop = panel.frame
        precondition(abs(drop.minY - before.minY) > 90)
        for _ in 0..<38 { tick(target) }
        desk.sync(store, covered: false)
        precondition(panel.frame == drop)
        print("Native event stream: offset retained, no bottom snap, no accidental stroke or activation")
        let previousSpot = store.config.desktopSpot
        let interrupted = CGPoint(x: target.x - 87, y: target.y - 62)
        event(.leftMouseDown, target)
        event(.leftMouseDragged, interrupted, after: 0.09)
        precondition(desk.gaze.play.holding)
        store.updateConfig { $0.passThrough = true }
        event(.leftMouseUp, interrupted)
        tick(interrupted, 0.6)
        precondition(!desk.gaze.play.holding && panel.ignoresMouseEvents,
                     "Switching to click-through left a drag active")
        precondition(store.config.desktopSpot == previousSpot && panel.frame == drop && store.state.petCountToday == 0)
        store.updateConfig { $0.passThrough = false }
        tick(target)
        precondition(!panel.ignoresMouseEvents)
        print("Interrupted drag cancelled without a synthetic click or recording a new location")
        event(.leftMouseDown, target)
        event(.leftMouseUp, target)
        precondition(store.state.petCountToday == 1)
        for _ in 0..<28 { tick(target) }
        precondition(store.state.petCountToday == 1)
        mark = CGPoint(x: panel.frame.minX + 1, y: panel.frame.maxY - 3)
        tick(mark)
        precondition(panel.ignoresMouseEvents)
        desk.hide()
        let reopened = DeskStore(folder: temp, now: noon)
        let second = DesktopMimiController()
        second.sync(reopened, covered: false)
        precondition(abs(second.panel!.frame.minY - drop.minY) <= 1 && abs(second.panel!.frame.minX - drop.minX) <= 1)
        let quota = MimiQuota(source:.codex,updated:noon,meters:[
            MimiMeter(kind:.window("周"),value:44,until:noon.addingTimeInterval(1200)),
            MimiMeter(kind:.credits,value:345.72)])
        reopened.wallet = MimiWallet(status:.ready,rows:[quota],checked:noon)
        let home = second.panel!.frame
        let capsule = CGPoint(x:home.midX,y:home.maxY-9)
        func look(_ point:CGPoint,_ time:Double) {
            second.tick(mouse:point,at:noon.addingTimeInterval(time),uptime:time,store:reopened,reduced:false)
        }
        look(capsule,0)
        look(capsule,0.5)
        precondition(second.quotaHover.panel == nil, "Mimi wandered under an idle pointer")
        look(.zero,0.55)
        look(capsule,0.60)
        look(.zero,0.66)
        precondition(second.quotaHover.panel == nil)
        look(capsule,0.70)
        look(capsule,1.19)
        guard let info = second.quotaHover.panel else { preconditionFailure("no balance on hover") }
        precondition(!info.canBecomeKey && !info.canBecomeMain && !info.isKeyWindow && !info.isMainWindow)
        precondition(info.alphaValue == 0 && info.isVisible && info.ignoresMouseEvents && second.panel!.ignoresMouseEvents)
        precondition(!info.frame.intersects(home) && screen.contains(info.frame))
        precondition(reopened.state.petCountToday == 1 && !app.isActive)
        for i in 0...60 { look(capsule,1.2+Double(i)*0.1) }
        precondition(second.panel!.frame == home && second.quotaHover.panel === info)
        look(.zero,7.3)
        look(.zero,7.6)
        precondition(second.quotaHover.panel == nil && !info.isVisible)
        look(capsule,7.7)
        look(capsule,8.21)
        precondition(second.quotaHover.panel != nil)
        reopened.updateConfig { $0.quotaMode = .menu }
        second.sync(reopened,covered:false)
        precondition(second.quotaHover.panel == nil && reopened.state.petCountToday == 1)
        reopened.updateConfig { $0.quotaMode = .desktop }
        for floor in [primary,side] {
            for x in [floor.visible.minX, floor.visible.midX, floor.visible.maxX-136] {
                for y in [floor.visible.minY, floor.visible.midY, floor.visible.maxY-112] {
                    let pet = CGRect(x:x,y:y,width:136,height:112)
                    let card = MimiQuotaHover.frame(for:pet,in:floor.visible,size:CGSize(width:284,height:288))
                    precondition(!pet.intersects(card) && floor.visible.contains(card))
                }
            }
        }
        print("Hover intent, nonactivating click-through quota, stationary pet, exit, privacy and 18 screen placements passed")
        for i in 0...290 {
            second.tick(mouse: .zero, at: Date(), uptime: Double(i) / 30, store: reopened, reduced: false)
            if i % 30 == 0 { second.sync(reopened, covered: false) }
        }
        let after = second.panel!.frame
        precondition(abs(after.minY - drop.minY) <= 1 && abs(after.minX - drop.minX) > 60)
        let menu = second.contextMenu(reopened)
        precondition(menu.items.contains { $0.title.contains("AI 进度") && $0.submenu != nil })
        func command(_ tag: Int) {
            let menu = second.contextMenu(reopened)
            guard let choice = menu.item(withTag: tag) else { preconditionFailure("menu command missing") }
            second.choose(choice)
        }
        command(1)
        precondition(second.gaze.asleep)
        second.sync(reopened, covered: true)
        precondition(!second.visible)
        second.sync(reopened, covered: false)
        precondition(second.gaze.asleep && second.panel!.frame == after, "Opening the panel moved the sleeping cat")
        command(1)
        second.sync(reopened, covered: false)
        precondition(!second.gaze.asleep && second.panel!.frame == after, "Wake jumped back to the previous drop")
        print("Bed follows the actual stop after walking through hide, reopen and wake")
        let record = reopened.state
        let games = menu.items.first(where: { $0.title == "陪咪咪玩" })?.submenu
        precondition(games?.items.count == 5, "No desktop tricks")
        for item in games!.items {
            second.choose(item)
            precondition(reopened.moment != nil && reopened.state.petCountToday == record.petCountToday)
            let moves: [MimiPose] = [.yarn, .flop, .wash, .stretch, .typing]
            precondition(
                reopened.moment?.pose == moves[item.tag - 20] && reopened.state.rewardCredits == record.rewardCredits)
        }
        print("All five desktop tricks preserve credits and touch counts")
        let pin = second.panel!.frame
        command(2)
        precondition(reopened.config.desktopMode == .always)
        for i in 0...400 {
            second.tick(mouse: .zero, at: Date(), uptime: 10 + Double(i) / 30, store: reopened, reduced: false)
        }
        precondition(second.panel!.frame == pin)
        command(2)
        precondition(reopened.config.desktopMode == .stroll)
        command(1)
        let bed = second.panel!.frame
        for i in 0..<2000 {
            second.tick(mouse: .zero, at: Date(), uptime: 11 + Double(i) / 25, store: reopened, reduced: false)
        }
        precondition(second.gaze.asleep && second.panel!.frame == bed)
        second.sync(reopened, covered: false, summon: true)
        precondition(!second.gaze.asleep)
        command(4)
        precondition(reopened.config.passThrough)
        print("Desktop context menu: progress, pin, release, sleep, wake and click-through passed")
        second.sync(reopened, covered: false)
        second.tick(mouse: CGPoint(x: bed.midX, y: bed.midY), at: Date(), uptime: 92, store: reopened, reduced: false)
        precondition(second.panel!.ignoresMouseEvents)
        command(3)
        second.sync(reopened, covered: false)
        precondition(reopened.config.desktopSpot == nil && second.panel!.frame.minY == before.minY)
        second.hide()
        reopened.updateConfig {
            $0.passThrough = false
            $0.sitTargetMinutes = 20
            $0.maxEscalation = 1
        }
        for minute in 0...22 { reopened.sample(now: noon.addingTimeInterval(Double(minute) * 60), idle: 0) }
        reopened.sample(now: reopened.now.addingTimeInterval(15), idle: 15)
        precondition(reopened.isOverTarget && reopened.awaitingStand && !reopened.canPlayWithMimi)
        second.sync(reopened, covered: false)
        precondition(second.visible, "Mimi disappeared at the stand reminder until explicitly summoned")
        second.sync(reopened, covered: false, summon: true)
        precondition(second.visible, "User needs manual placement even when sitting too long")
        let beforePlacement = (
            reopened.sitSeconds, reopened.awaitingStand, reopened.activeNudge, reopened.state.rewardCredits,
            reopened.state.petCountToday
        )
        let quiet = second.panel!
        let q = CGPoint(x: quiet.frame.midX, y: quiet.frame.midY)
        second.tick(mouse: q, at: Date(), uptime: 94, store: reopened, reduced: false)
        precondition(!quiet.ignoresMouseEvents)
        for (type, p, dt) in [
            (NSEvent.EventType.leftMouseDown, q, 0.0), (.leftMouseDragged, target, 0.9), (.leftMouseUp, target, 1.1),
        ] {
            let pt = NSPoint(x: p.x - quiet.frame.minX, y: p.y - quiet.frame.minY)
            quiet.sendEvent(
                NSEvent.mouseEvent(
                    with: type, location: pt, modifierFlags: [], timestamp: 95 + dt,
                    windowNumber: quiet.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
        }
        second.tick(mouse: target, at: Date(), uptime: 98, store: reopened, reduced: false)
        precondition(reopened.config.desktopSpot != nil && abs(quiet.frame.midY - target.y) < 2)
        precondition(
            beforePlacement == (
                reopened.sitSeconds, reopened.awaitingStand, reopened.activeNudge, reopened.state.rewardCredits,
                reopened.state.petCountToday
            ))
        let manuallyPlaced = quiet.frame
        reopened.sample(now: reopened.now.addingTimeInterval(32), idle: 0)
        second.sync(reopened, covered: false)
        second.tick(mouse: .zero, at: Date().addingTimeInterval(32), uptime: 130, store: reopened, reduced: false)
        precondition(quiet.frame == manuallyPlaced && second.gaze.walkClock == nil,
                     "Dragging Mimi away cancels this approach until the next reminder")
        precondition(second.visible && second.panel === quiet && reopened.awaitingStand,
                     "A stand reminder must outlive both the 12s visit and the former 30s placement timeout")
        let initialCue = second.gaze.cue!.began
        reopened.panelVisible = true
        second.sync(reopened, covered: false)
        precondition(!second.visible && !second.tracking)
        reopened.panelVisible = false
        second.sync(reopened, covered: false)
        second.tick(mouse: .zero, at: initialCue.addingTimeInterval(65), uptime: 170, store: reopened, reduced: false)
        precondition(second.panel?.frame == manuallyPlaced && second.gaze.cue?.began == initialCue,
                     "Opening the settings panel must not undo the user's drop or replay the walk")
        print("Center walk: kept manual placement across panel close without restarting the reminder")
        reopened.setFocus(minutes: 30)
        second.sync(reopened, covered: false, summon: true)
        precondition(!second.visible)
        reopened.setFocus(minutes: 0)
        reopened.startRest()
        second.sync(reopened, covered: false, summon: true)
        precondition(!second.visible)
        second.hide()
        print(
            "Explicit placement while overdue: automatic appearance, same reminder beyond 30s, no rewards, focus and rest protection passed")
        print("Tap once, transparent corner, reopen at remembered spot and roam at the chosen height passed")
        precondition(!app.isActive)
        print(
            "Non-activating drag: frontmost unchanged",
            front == NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
}
