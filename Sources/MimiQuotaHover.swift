import AppKit
import SwiftUI

/// A deliberate pause over the small, transparent label opens a separate
/// click-through card. A strolling pet crossing a parked pointer never does.
@MainActor final class MimiQuotaHover {
    private(set) var panel: NSPanel?
    private var previous: CGPoint?
    private var anchor: CGPoint?
    private var began = 0.0
    private var leave: Double?
    private var lastWallet: MimiWallet?
    private var lastPin: MimiSource?
    private var lastDraw: Date?
    private var hostView: NSHostingView<MimiQuotaCard>?

    static func frame(for pet: CGRect, in visible: CGRect, size: CGSize) -> CGRect {
        let bounds = visible.insetBy(dx: 4, dy: 4)
        let width = size.width
        let height = size.height
        let x = min(max(bounds.minX, pet.midX - width / 2), bounds.maxX - width)
        let y = min(max(bounds.minY, pet.maxY - height), bounds.maxY - height)
        let gap = 4.0
        let origins = [
            CGPoint(x: x, y: pet.maxY + gap),
            CGPoint(x: pet.maxX + gap, y: y), CGPoint(x: pet.minX - gap - width, y: y),
            CGPoint(x: x, y: pet.minY - height - gap),
        ]
        return origins.map { CGRect(origin: CGPoint(x: $0.x.rounded(), y: $0.y.rounded()), size: size) }
            .first(where: { bounds.contains($0) }) ?? .zero
    }

    func close() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        hostView = nil
        lastWallet = nil
        lastPin = nil
        lastDraw = nil
        anchor = nil
        previous = nil
        leave = nil
    }

    func check(_ mouse: CGPoint, time: Double, pet: NSPanel, store: DeskStore) -> Bool {
        let box = pet.frame
        let tag = CGRect(x: box.midX - 55, y: box.maxY - 19, width: 110, height: 19)
        let inside = tag.contains(mouse)
        defer { previous = mouse }
        if !inside {
            if let panel {
                if panel.frame.insetBy(dx: -5, dy: -5).contains(mouse) {
                    leave = nil
                } else {
                    if leave == nil { leave = time }
                    if time - (leave ?? time) > 0.16 {
                        close()
                        return false
                    }
                }
            } else {
                anchor = nil
                return false
            }
        } else {
            leave = nil
            if panel == nil {
                if let anchor, hypot(mouse.x - anchor.x, mouse.y - anchor.y) > 5 {
                    self.anchor = mouse
                    began = time
                } else if anchor == nil, let previous, hypot(mouse.x - previous.x, mouse.y - previous.y) > 0.6 {
                    anchor = mouse
                    began = time
                }
                guard anchor != nil else { return false }
                if time - began < 0.38 { return true }
            }
        }
        guard let screen = pet.screen?.visibleFrame else {
            close()
            return false
        }
        let count = min(5, store.wallet.rows.count)
        let size = MimiQuotaCard.size(for: count)
        let frame = Self.frame(for: box, in: screen, size: size)
        guard !frame.isEmpty else {
            close()
            return false
        }
        if panel == nil {
            let p = CornerPanel(
                contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isFloatingPanel = true
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.isMovable = false
            p.hidesOnDeactivate = false
            p.ignoresMouseEvents = true
            p.animationBehavior = .none
            p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient, .fullScreenNone]
            #if INTEGRATION
                p.alphaValue = 0
            #endif
            panel = p
        }
        if lastWallet != store.wallet || lastPin != store.config.quotaPin || store.now != lastDraw {
            let content = MimiQuotaCard(wallet: store.wallet, pin: store.config.quotaPin, now: store.now)
            if let hostView {
                hostView.rootView = content
            } else {
                let view = NSHostingView(rootView: content)
                panel?.contentView = view
                hostView = view
            }
            lastWallet = store.wallet
            lastPin = store.config.quotaPin
            lastDraw = store.now
        }
        if panel?.frame != frame { panel?.setFrame(frame, display: true) }
        if panel?.isVisible != true { panel?.orderFrontRegardless() }
        return true
    }
}
