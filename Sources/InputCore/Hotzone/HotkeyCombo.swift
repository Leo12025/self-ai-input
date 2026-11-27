import Foundation

public enum HotkeyModifier: String, Sendable, Hashable {
    case control
    case shift
    case option
    case command
}

public struct HotkeyCombo: Sendable, Hashable {
    public let modifiers: Set<HotkeyModifier>
    public let key: String

    public init(modifiers: Set<HotkeyModifier>, key: String) {
        self.modifiers = modifiers
        self.key = key.lowercased()
    }

    public static func parse(_ string: String) -> HotkeyCombo? {
        let parts = string
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        guard var key = parts.last else { return nil }
        var modifiers: Set<HotkeyModifier> = []

        for part in parts.dropLast() {
            switch part {
            case "ctrl", "control": modifiers.insert(.control)
            case "shift": modifiers.insert(.shift)
            case "alt", "option": modifiers.insert(.option)
            case "cmd", "command": modifiers.insert(.command)
            default: key = part
            }
        }

        guard !key.isEmpty else { return nil }
        return HotkeyCombo(modifiers: modifiers, key: key)
    }
}
