import AppKit
import Sparkle
import Carbon.HIToolbox
import Observation

@MainActor @Observable
final class My48Shortcuts: NSObject, NSApplicationDelegate {
    static let events = ShortcutEvents()
    static let reminder = UpdateReminder()
    static let updates = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: reminder
    )
    private var keys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.updates.startUpdater()
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard result == noErr, key.signature == 0x4D593438 else { return OSStatus(eventNotHandledErr) }
            let id = key.id
            Task { @MainActor in
                if id == 1 { My48Shortcuts.events.open += 1 }
                if id == 2 { My48Shortcuts.events.refresh += 1 }
            }
            return noErr
        }, 1, &type, nil, &handler)
        guard status == noErr else { return }
        // Register only these combinations. No keyboard monitoring permission is needed.
        for id: UInt32 in [1, 2] {
            var key: EventHotKeyRef?
            let modifiers = cmdKey | optionKey | (id == 2 ? controlKey : 0)
            let identifier = EventHotKeyID(signature: 0x4D593438, id: id)
            let result = RegisterEventHotKey(UInt32(kVK_ANSI_4), UInt32(modifiers), identifier,
                                             GetApplicationEventTarget(), 0, &key)
            if result == noErr, let key {
                keys.append(key)
                Self.events.registered.insert(id)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        for key in keys { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

@MainActor @Observable
final class UpdateReminder: NSObject, SPUStandardUserDriverDelegate {
    private(set) var version: String?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        // Defer background alerts until the user chooses the reminder.
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        version = handleShowingUpdate ? nil : update.displayVersionString
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        version = nil
    }

    func standardUserDriverWillFinishUpdateSession() {
        version = nil
    }
}

@Observable @MainActor
final class ShortcutEvents {
    var open = 0
    var refresh = 0
    var registered = Set<UInt32>()
}
