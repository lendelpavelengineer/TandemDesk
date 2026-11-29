// Toggle key gesture
enum ToggleKeyGesture {
    case doubleTap
    case longPress
}

// Toggle key detector
struct ToggleKeyDetector {
    private static let deviceBit: UInt64 = 0x10
    private static let otherModifiers: UInt64 = 0x206F
    private static let maximumTap = 0.35
    private static let maximumPause = 0.4
    private static let longPress = 1.0...4.0

    private var pressedAt: Double?
    private var previousTap: Double?

    mutating func modifierChanged(flags: UInt64, time: Double) -> ToggleKeyGesture? {
        if flags & Self.deviceBit != 0 {
            pressedAt = flags & Self.otherModifiers == 0 ? time : nil
            return nil
        }
        guard let start = pressedAt else {
            interrupt()
            return nil
        }
        pressedAt = nil
        let held = time - start
        if held >= Self.maximumTap {
            previousTap = nil
            return Self.longPress.contains(held) ? .longPress : nil
        }
        if let previous = previousTap, start - previous < Self.maximumPause {
            previousTap = nil
            return .doubleTap
        }
        previousTap = time
        return nil
    }

    mutating func interrupt() {
        pressedAt = nil
        previousTap = nil
    }
}
