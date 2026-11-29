// Mac key
public enum MacKey {
    public static let tab = 48
    public static let rightCommand = 54
    public static let leftCommand = 55
    public static let leftShift = 56
    public static let capsLock = 57
    public static let leftOption = 58
    public static let leftControl = 59
    public static let rightShift = 60
    public static let rightOption = 61
    public static let rightControl = 62
}

// Key map
public struct KeyMap: Sendable {
    public var commandActsAsControl: Bool

    public init(commandActsAsControl: Bool = true) {
        self.commandActsAsControl = commandActsAsControl
    }

    static let leftAlt = ScanCode(0x38)
    static let capsLock = ScanCode(0x3A)

    public func scanCode(for key: Int) -> ScanCode? {
        let control = (left: ScanCode(0x1D), right: ScanCode(0x1D, extended: true))
        let windows = (left: ScanCode(0x5B, extended: true), right: ScanCode(0x5C, extended: true))
        let command = commandActsAsControl ? control : windows
        let secondary = commandActsAsControl ? windows : control
        switch key {
        case MacKey.leftCommand: return command.left
        case MacKey.rightCommand: return command.right
        case MacKey.leftControl: return secondary.left
        case MacKey.rightControl: return secondary.right
        case MacKey.leftOption: return Self.leftAlt
        case MacKey.rightOption: return ScanCode(0x38, extended: true)
        default: return Self.plain[key].map { ScanCode($0) } ?? Self.extended[key].map { ScanCode($0, extended: true) }
        }
    }

    private static let plain: [Int: UInt8] = [
        0: 0x1E, 1: 0x1F, 2: 0x20, 3: 0x21, 4: 0x23, 5: 0x22, 6: 0x2C, 7: 0x2D, 8: 0x2E, 9: 0x2F,
        10: 0x56, 11: 0x30, 12: 0x10, 13: 0x11, 14: 0x12, 15: 0x13, 16: 0x15, 17: 0x14, 18: 0x02, 19: 0x03,
        20: 0x04, 21: 0x05, 22: 0x07, 23: 0x06, 24: 0x0D, 25: 0x0A, 26: 0x08, 27: 0x0C, 28: 0x09, 29: 0x0B,
        30: 0x1B, 31: 0x18, 32: 0x16, 33: 0x1A, 34: 0x17, 35: 0x19, 36: 0x1C, 37: 0x26, 38: 0x24, 39: 0x28,
        40: 0x25, 41: 0x27, 42: 0x2B, 43: 0x33, 44: 0x35, 45: 0x31, 46: 0x32, 47: 0x34, 48: 0x0F, 49: 0x39,
        50: 0x29, 51: 0x0E, 53: 0x01, 56: 0x2A, 60: 0x36, 65: 0x53, 67: 0x37, 69: 0x4E, 71: 0x45, 78: 0x4A,
        82: 0x52, 83: 0x4F, 84: 0x50, 85: 0x51, 86: 0x4B, 87: 0x4C, 88: 0x4D, 89: 0x47, 91: 0x48, 92: 0x49,
        96: 0x3F, 97: 0x40, 98: 0x41, 99: 0x3D, 100: 0x42, 101: 0x43, 103: 0x57, 109: 0x44, 111: 0x58,
        118: 0x3E, 120: 0x3C, 122: 0x3B,
    ]

    private static let extended: [Int: UInt8] = [
        75: 0x35, 76: 0x1C, 105: 0x37, 114: 0x52, 115: 0x47, 116: 0x49, 117: 0x53, 119: 0x4F, 121: 0x51,
        123: 0x4B, 124: 0x4D, 125: 0x50, 126: 0x48,
    ]
}
