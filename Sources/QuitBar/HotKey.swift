import Carbon.HIToolbox
import Foundation

/// Registers a single global hotkey (⌃⌥⌘Q) that triggers "Quit All".
/// Uses the Carbon hotkey API, which needs no Accessibility permission.
final class HotKeyManager {
    static let shared = HotKeyManager()

    var onTrigger: (() -> Void)?
    static let displayString = "⌃⌥⌘Q"

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    private init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKeyManager.shared.onTrigger?() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
    }

    func setEnabled(_ enabled: Bool) {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        guard enabled else { return }
        let id = EventHotKeyID(signature: OSType(0x5142_4152) /* 'QBAR' */, id: 1)
        let mods = UInt32(controlKey | optionKey | cmdKey)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_Q), mods, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr { NSLog("QuitBar: failed to register hotkey (\(status))") }
    }
}
