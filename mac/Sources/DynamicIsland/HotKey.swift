import Carbon
import AppKit

/// A shortcut that works from any app (Windows: RegisterHotKey). ⌃⌥N opens a quick note.
enum HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var installed = false
    private static var refs: [EventHotKeyRef?] = []

    static func register(keyCode: UInt32, control: Bool = false, option: Bool = false, command: Bool = false, shift: Bool = false,
                         action: @escaping () -> Void) {
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
                let run = HotKey.actions[id.id]
                DispatchQueue.main.async { run?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        let n = UInt32(actions.count + 1)
        actions[n] = action
        var mods: UInt32 = 0
        if control { mods |= UInt32(controlKey) }
        if option { mods |= UInt32(optionKey) }
        if command { mods |= UInt32(cmdKey) }
        if shift { mods |= UInt32(shiftKey) }
        var ref: EventHotKeyRef?
        RegisterEventHotKey(keyCode, mods, EventHotKeyID(signature: OSType(0x4449_534C), id: n), GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }
}
