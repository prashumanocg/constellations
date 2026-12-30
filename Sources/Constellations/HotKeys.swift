import Carbon.HIToolbox

/// Shortcuts that work from any app. Carbon hot keys need no accessibility permission.
@MainActor
enum HotKeys {
    private static var actions: [() -> Void] = []

    /// Each key is pressed with Control, Option and Command.
    static func register(_ keys: [(code: Int, action: () -> Void)]) {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let n = Int(id.id)
            MainActor.assumeIsolated { if HotKeys.actions.indices.contains(n) { HotKeys.actions[n]() } }
            return noErr
        }, 1, &spec, nil, nil)
        for key in keys {
            var ref: EventHotKeyRef?
            // A key another app already holds is left to it.
            RegisterEventHotKey(UInt32(key.code), UInt32(controlKey | optionKey | cmdKey),
                                EventHotKeyID(signature: 0x434E_5354, id: UInt32(actions.count)),
                                GetApplicationEventTarget(), 0, &ref)
            actions.append(key.action)
        }
    }
}
