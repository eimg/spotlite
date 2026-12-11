import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    let code: UInt32
    let modifiers: UInt32
    let key: String

    static let standard = Shortcut(code: UInt32(kVK_Space), modifiers: UInt32(optionKey), key: "Space")
    private static let modifierKeys: [(NSEvent.ModifierFlags, Int, String)] = [
        (.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
        (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")
    ]

    var label: String {
        Self.modifierKeys.filter { modifiers & UInt32($0.1) != 0 }.map { $0.2 }.joined() + " " + key
    }

    static func capture(_ event: NSEvent) -> Shortcut? {
        guard event.type == .keyDown, event.keyCode != kVK_Escape,
              !event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return nil }
        let modifiers = modifierKeys.reduce(UInt32(0)) { bits, item in
            event.modifierFlags.contains(item.0) ? bits | UInt32(item.1) : bits
        }
        let code = Int(event.keyCode)
        let special = [kVK_Space: "Space", kVK_Tab: "Tab", kVK_Return: "Return", kVK_ANSI_KeypadEnter: "Enter",
                       kVK_Delete: "Delete", kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←", kVK_RightArrow: "→",
                       kVK_DownArrow: "↓", kVK_UpArrow: "↑", kVK_Home: "Home", kVK_End: "End",
                       kVK_PageUp: "Page Up", kVK_PageDown: "Page Down"]
        let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                         kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        let key: String
        if let name = special[code] { key = name }
        else if let i = functions.firstIndex(of: code) { key = "F\(i + 1)" }
        else {
            guard let text = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers,
                  text.count == 1, text.first?.isWhitespace == false,
                  !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .privateUse || $0.properties.generalCategory == .control })
            else { return nil }
            key = text.uppercased()
        }
        return Shortcut(code: UInt32(code), modifiers: modifiers, key: key)
    }

    var reserved: Bool {
        // A global binding must not swallow the palette's editing and action shortcuts.
        let commands = [kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_Comma, kVK_ANSI_A, kVK_ANSI_C,
                        kVK_ANSI_X, kVK_ANSI_V, kVK_ANSI_Z, kVK_ANSI_R, kVK_Return, kVK_ANSI_KeypadEnter]
        if modifiers == cmdKey && commands.contains(Int(code)) { return true }
        var raw: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&raw) == noErr,
              let entries = raw?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true &&
            $0[kHISymbolicHotKeyCode] as? UInt32 == code &&
            $0[kHISymbolicHotKeyModifiers] as? UInt32 == modifiers
        }
    }
}

@MainActor
final class ShortcutManager: ObservableObject {
    private static let defaultsKey = "PaletteShortcut"
    private let defaults: UserDefaults
    private var registration: EventHotKeyRef?
    private var serial: UInt32 = 0
    @Published private(set) var shortcut: Shortcut
    @Published private(set) var recording = false
    @Published private(set) var warning: String?
    var active: Bool { registration != nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        shortcut = defaults.data(forKey: Self.defaultsKey).flatMap {
            try? JSONDecoder().decode(Shortcut.self, from: $0)
        } ?? .standard
    }

    func start() { assign(shortcut) }

    func stop() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
    }

    func toggleRecording() {
        recording.toggle()
        if active { warning = nil }
    }

    func cancelRecording() {
        recording = false
        if active { warning = nil }
    }

    func record(_ event: NSEvent) {
        guard recording, !event.isARepeat else { return }
        if event.keyCode == kVK_Escape { cancelRecording(); return }
        guard let candidate = Shortcut.capture(event) else {
            warning = "Include ⌘, ⌥ or ⌃ with another key."
            return
        }
        assign(candidate)
    }

    func assign(_ candidate: Shortcut) {
        cancelRecording()
        if active, shortcut.code == candidate.code, shortcut.modifiers == candidate.modifiers { return }

        // Reserve the new combination first so a conflict never disables the current shortcut.
        var next: EventHotKeyRef?
        serial &+= 1
        let id = EventHotKeyID(signature: 0x53504C54, id: serial)
        guard !candidate.reserved,
              RegisterEventHotKey(candidate.code, candidate.modifiers, id, GetApplicationEventTarget(),
                                  UInt32(kEventHotKeyExclusive), &next) == noErr, let next else {
            warning = "\(candidate.label) is unavailable. Choose another shortcut."
            return
        }
        stop()
        registration = next
        shortcut = candidate
        warning = nil
        defaults.set(try? JSONEncoder().encode(candidate), forKey: Self.defaultsKey)
    }
}
