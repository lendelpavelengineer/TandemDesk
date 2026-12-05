// Control message
public enum ControlMessage: Equatable, Sendable {
    case move(x: Int16, y: Int16)
    case button(MouseButton, isDown: Bool)
    case wheel(vertical: Int16, horizontal: Int16)
    case key(ScanCode, isDown: Bool)
    case enter
    case leave
    case ping
    case pong
    case padButtons(PadButtons, leftTrigger: UInt8, rightTrigger: UInt8)
    case padLeftStick(x: Int16, y: Int16)
    case padRightStick(x: Int16, y: Int16)
    case padDetach

    static let size = 5

    var bytes: [UInt8] {
        let (type, first, second): (UInt8, Int16, Int16) = switch self {
        case let .move(x, y): (1, x, y)
        case let .button(button, isDown): (2, Int16(button.rawValue), isDown ? 1 : 0)
        case let .wheel(vertical, horizontal): (3, vertical, horizontal)
        case let .key(scan, isDown): (4, Int16(scan.code), (scan.isExtended ? 1 : 0) | (isDown ? 2 : 0))
        case .enter: (5, 0, 0)
        case .leave: (6, 0, 0)
        case .ping: (7, 0, 0)
        case .pong: (8, 0, 0)
        case let .padButtons(buttons, leftTrigger, rightTrigger):
            (9, Int16(bitPattern: buttons.rawValue), Int16(bitPattern: UInt16(leftTrigger) | UInt16(rightTrigger) << 8))
        case let .padLeftStick(x, y): (10, x, y)
        case let .padRightStick(x, y): (11, x, y)
        case .padDetach: (12, 0, 0)
        }
        var data = [type]
        data.appendLittleEndian(first)
        data.appendLittleEndian(second)
        return data
    }
}

public enum MouseButton: Int, Sendable {
    case left, right, middle, back, forward
}
