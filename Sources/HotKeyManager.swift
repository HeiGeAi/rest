import AppKit
import Carbon.HIToolbox

private func xiaoXieCarbonHotKeyCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == HotKeyManager.signature else {
        return OSStatus(eventNotHandledErr)
    }
    let id = hotKeyID.id
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            HotKeyManager.dispatchActive(id: id)
        }
    }
    return noErr
}

@MainActor
final class HotKeyManager {
    nonisolated static let signature: OSType = 0x5858_484B // XXHK
    static let restToggleID: UInt32 = 1
    static let focusToggleID: UInt32 = 2

    private static weak var activeInstance: HotKeyManager?

    private weak var store: DeskStore?
    private var eventHandlerRef: EventHandlerRef?
    private var restHotKeyRef: EventHotKeyRef?
    private var focusHotKeyRef: EventHotKeyRef?

    private(set) var isRegistered: Bool = false
    private(set) var wantsEnabled: Bool = false

    init(store: DeskStore) {
        self.store = store
        HotKeyManager.activeInstance = self
    }

    static func dispatchActive(id: UInt32) {
        activeInstance?.triggerAction(id: id)
    }

    func sync(enabled: Bool) {
        wantsEnabled = enabled
        #if INTEGRATION
        if !enabled {
            isRegistered = false
        }
        return
        #else
        if enabled {
            registerIfNeeded()
        } else {
            unregister()
        }
        #endif
    }

    func registerIfNeeded() {
        #if INTEGRATION
        return
        #else
        guard !isRegistered else { return }
        HotKeyManager.activeInstance = self

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var handler: EventHandlerRef?
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            xiaoXieCarbonHotKeyCallback,
            1,
            &spec,
            nil,
            &handler
        )
        guard installStatus == noErr, let installedHandler = handler else {
            return
        }
        eventHandlerRef = installedHandler

        let modifiers = UInt32(controlKey | optionKey)
        let restID = EventHotKeyID(signature: Self.signature, id: Self.restToggleID)
        var restRef: EventHotKeyRef?
        let restStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_R),
            modifiers,
            restID,
            GetApplicationEventTarget(),
            0,
            &restRef
        )
        if restStatus == noErr {
            restHotKeyRef = restRef
        }

        let focusID = EventHotKeyID(signature: Self.signature, id: Self.focusToggleID)
        var focusRef: EventHotKeyRef?
        let focusStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_F),
            modifiers,
            focusID,
            GetApplicationEventTarget(),
            0,
            &focusRef
        )
        if focusStatus == noErr {
            focusHotKeyRef = focusRef
        }

        isRegistered = (restHotKeyRef != nil || focusHotKeyRef != nil)
        if !isRegistered {
            RemoveEventHandler(installedHandler)
            eventHandlerRef = nil
        }
        #endif
    }

    func unregister() {
        if let ref = restHotKeyRef {
            UnregisterEventHotKey(ref)
            restHotKeyRef = nil
        }
        if let ref = focusHotKeyRef {
            UnregisterEventHotKey(ref)
            focusHotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        isRegistered = false
    }

    func triggerAction(id: UInt32) {
        guard let store else { return }
        switch id {
        case Self.restToggleID:
            if store.isResting {
                _ = store.completeOrEndRest()
            } else {
                store.startRest()
            }
        case Self.focusToggleID:
            if store.focusing {
                store.setFocus(minutes: 0)
            } else {
                store.setFocus(minutes: 60)
            }
        default:
            break
        }
    }
}
