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

        var key: String?
        var modifiers: Set<HotkeyModifier> = []

        for part in parts {
            if let modifier = modifier(for: part) {
                modifiers.insert(modifier)
            } else if key == nil {
                key = part
            } else {
                // 出现多个非修饰键时组合含义不明确，拒绝解析。
                return nil
            }
        }

        guard let key, !key.isEmpty else { return nil }
        return HotkeyCombo(modifiers: modifiers, key: key)
    }

    private static func modifier(for token: String) -> HotkeyModifier? {
        switch token {
        case "ctrl", "control": return .control
        case "shift": return .shift
        case "alt", "option": return .option
        case "cmd", "command": return .command
        default: return nil
        }
    }

    /// 将 macOS 虚拟键码（Carbon Events 键码）转换为热键绑定使用的键名。
    /// 未收录的键码沿用 `keyN`，避免映射表外的键无差别冲突。
    public static func keyName(for macOSKeyCode: UInt16) -> String {
        switch macOSKeyCode {
        // 字母区
        case 0: return "a"
        case 1: return "s"
        case 2: return "d"
        case 3: return "f"
        case 4: return "h"
        case 5: return "g"
        case 6: return "z"
        case 7: return "x"
        case 8: return "c"
        case 9: return "v"
        case 10: return "section"
        case 11: return "b"
        case 12: return "q"
        case 13: return "w"
        case 14: return "e"
        case 15: return "r"
        case 16: return "y"
        case 17: return "t"
        case 31: return "o"
        case 32: return "u"
        case 34: return "i"
        case 35: return "p"
        case 37: return "l"
        case 38: return "j"
        case 40: return "k"
        case 45: return "n"
        case 46: return "m"
        // 数字与标点
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 33: return "["
        case 39: return "'"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 47: return "."
        case 50: return "grave"
        // 编辑与导航
        case 36: return "return"
        case 48: return "tab"
        case 49: return "space"
        case 51: return "delete"
        case 53: return "escape"
        case 115: return "home"
        case 116: return "pageup"
        case 117: return "forwarddelete"
        case 119: return "end"
        case 121: return "pagedown"
        // 方向键
        case 123: return "left"
        case 124: return "right"
        case 125: return "down"
        case 126: return "up"
        // 功能键
        case 96: return "f5"
        case 97: return "f6"
        case 98: return "f7"
        case 99: return "f3"
        case 100: return "f8"
        case 101: return "f9"
        case 103: return "f11"
        case 105: return "f13"
        case 106: return "f16"
        case 107: return "f14"
        case 109: return "f10"
        case 111: return "f12"
        case 113: return "f15"
        case 114: return "help"
        case 118: return "f4"
        case 120: return "f2"
        case 122: return "f1"
        case 64: return "f17"
        case 79: return "f18"
        case 80: return "f19"
        case 90: return "f20"
        // 小键盘
        case 65: return "keypad."
        case 67: return "keypad*"
        case 69: return "keypad+"
        case 71: return "keypadclear"
        case 75: return "keypad/"
        case 76: return "enter"
        case 78: return "keypad-"
        case 81: return "keypad="
        case 82: return "keypad0"
        case 83: return "keypad1"
        case 84: return "keypad2"
        case 85: return "keypad3"
        case 86: return "keypad4"
        case 87: return "keypad5"
        case 88: return "keypad6"
        case 89: return "keypad7"
        case 91: return "keypad8"
        case 92: return "keypad9"
        default: return "key\(macOSKeyCode)"
        }
    }
}
