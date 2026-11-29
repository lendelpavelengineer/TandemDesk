import CoreGraphics

// Input event
public enum InputEvent: Equatable, Sendable {
    case key(Int, isDown: Bool, isCommandHeld: Bool)
    case modifier(Int, flags: UInt64)
    case move(x: Double, y: Double)
    case button(Int, isDown: Bool)
    case scroll(vertical: Double, horizontal: Double)

    private static let pointsToWheel = 3.0
    private static let notchToWheel = 120.0

    public init?(_ type: CGEventType, _ event: CGEvent) {
        let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let number = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        switch type {
        case .keyDown, .keyUp:
            self = .key(key, isDown: type == .keyDown, isCommandHeld: event.flags.contains(.maskCommand))
        case .flagsChanged:
            self = .modifier(key, flags: event.flags.rawValue)
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            self = .move(x: event.getDoubleValueField(.mouseEventDeltaX), y: event.getDoubleValueField(.mouseEventDeltaY))
        case .leftMouseDown, .leftMouseUp:
            self = .button(0, isDown: type == .leftMouseDown)
        case .rightMouseDown, .rightMouseUp:
            self = .button(1, isDown: type == .rightMouseDown)
        case .otherMouseDown, .otherMouseUp:
            self = .button(number, isDown: type == .otherMouseDown)
        case .scrollWheel:
            let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            let vertical = isContinuous
                ? event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) * Self.pointsToWheel
                : Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1)) * Self.notchToWheel
            let horizontal = isContinuous
                ? event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2) * Self.pointsToWheel
                : Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis2)) * Self.notchToWheel
            self = .scroll(vertical: vertical, horizontal: -horizontal)
        default:
            return nil
        }
    }
}
