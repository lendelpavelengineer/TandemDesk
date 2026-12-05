// Pad buttons
public struct PadButtons: OptionSet, Equatable, Sendable {
    public let rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    public static let a = PadButtons(rawValue: 1 << 0)
    public static let b = PadButtons(rawValue: 1 << 1)
    public static let x = PadButtons(rawValue: 1 << 2)
    public static let y = PadButtons(rawValue: 1 << 3)
    public static let leftShoulder = PadButtons(rawValue: 1 << 4)
    public static let rightShoulder = PadButtons(rawValue: 1 << 5)
    public static let view = PadButtons(rawValue: 1 << 6)
    public static let menu = PadButtons(rawValue: 1 << 7)
    public static let guide = PadButtons(rawValue: 1 << 8)
    public static let leftStick = PadButtons(rawValue: 1 << 9)
    public static let rightStick = PadButtons(rawValue: 1 << 10)
    public static let up = PadButtons(rawValue: 1 << 11)
    public static let down = PadButtons(rawValue: 1 << 12)
    public static let left = PadButtons(rawValue: 1 << 13)
    public static let right = PadButtons(rawValue: 1 << 14)
}

// Pad state
public struct PadState: Equatable, Sendable {
    public var buttons: PadButtons
    public var leftTrigger: Float
    public var rightTrigger: Float
    public var leftStick: SIMD2<Float>
    public var rightStick: SIMD2<Float>

    public init(buttons: PadButtons = [], leftTrigger: Float = 0, rightTrigger: Float = 0,
                leftStick: SIMD2<Float> = .zero, rightStick: SIMD2<Float> = .zero) {
        self.buttons = buttons
        self.leftTrigger = leftTrigger
        self.rightTrigger = rightTrigger
        self.leftStick = leftStick
        self.rightStick = rightStick
    }
}
