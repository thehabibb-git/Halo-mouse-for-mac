import Cocoa

/// Marks events Halo posts so its own event tap lets them pass.
let haloEventMarker: Int64 = 0x48414C4F

struct KeyCombo: Equatable {
    var code: CGKeyCode
    var flags: CGEventFlags
}

enum Keys {
    static let codes: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
        "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
        "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36,
        "enter": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43,
        "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
        "delete": 51, "backspace": 51, "esc": 53, "escape": 53,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "home": 115, "pageup": 116, "forwarddelete": 117, "end": 119, "pagedown": 121,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    static func parse(_ s: String) -> KeyCombo? {
        var flags: CGEventFlags = []
        var code: CGKeyCode?
        for raw in s.lowercased().split(separator: "+") {
            switch raw.trimmingCharacters(in: .whitespaces) {
            case "cmd", "command": flags.insert(.maskCommand)
            case "shift": flags.insert(.maskShift)
            case "ctrl", "control": flags.insert(.maskControl)
            case "opt", "option", "alt": flags.insert(.maskAlternate)
            case "fn": flags.insert(.maskSecondaryFn)
            case let key: code = codes[key]
            }
        }
        guard let c = code else { return nil }
        return KeyCombo(code: c, flags: flags)
    }

    static func post(_ combo: KeyCombo) {
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: combo.code, keyDown: down) else { continue }
            var f = combo.flags
            if (123...126).contains(Int(combo.code)) { f.insert(.maskNumericPad) }
            e.flags = f
            e.setIntegerValueField(.eventSourceUserData, value: haloEventMarker)
            e.post(tap: .cghidEventTap)
        }
    }

    static let modifierMask: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]

    static func matches(_ combo: KeyCombo, _ e: CGEvent) -> Bool {
        CGKeyCode(e.getIntegerValueField(.keyboardEventKeycode)) == combo.code
            && e.flags.intersection(modifierMask) == combo.flags.intersection(modifierMask)
    }

    /// Media keys (work with Music, Spotify, browsers, anything that listens to them).
    static func postMedia(_ name: String) {
        let key: Int32
        switch name {
        case "play": key = 16
        case "next": key = 17
        case "previous": key = 18
        case "volumeUp": key = 0
        case "volumeDown": key = 1
        case "mute": key = 7
        default: return
        }
        for down in [true, false] {
            let state: Int32 = down ? 0xa : 0xb
            let ev = NSEvent.otherEvent(
                with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                data1: Int((key << 16) | (state << 8)), data2: -1)
            if let cg = ev?.cgEvent {
                cg.setIntegerValueField(.eventSourceUserData, value: haloEventMarker)
                cg.post(tap: .cghidEventTap)
            }
        }
    }
}
