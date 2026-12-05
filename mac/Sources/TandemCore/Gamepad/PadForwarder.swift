// Pad forwarder
public struct PadForwarder {
    static let refreshInterval = 0.1

    private var sent: [ControlMessage]?
    private var sentAt = 0.0

    public init() {}

    public mutating func reset() {
        sent = nil
    }

    public mutating func update(pads: [PadState], isActive: Bool, time: Double) -> [ControlMessage] {
        guard isActive, !pads.isEmpty else {
            defer { sent = nil }
            return sent == nil ? [] : [.padDetach]
        }
        let messages = Self.messages(for: PadMerger.merge(pads))
        guard messages != sent || time - sentAt >= Self.refreshInterval else { return [] }
        sent = messages
        sentAt = time
        return messages
    }

    static func messages(for state: PadState) -> [ControlMessage] {
        [
            .padButtons(state.buttons, leftTrigger: byte(state.leftTrigger), rightTrigger: byte(state.rightTrigger)),
            .padLeftStick(x: axis(state.leftStick.x), y: axis(state.leftStick.y)),
            .padRightStick(x: axis(state.rightStick.x), y: axis(state.rightStick.y)),
        ]
    }

    private static func byte(_ value: Float) -> UInt8 {
        UInt8((max(0, min(1, value)) * 255).rounded())
    }

    private static func axis(_ value: Float) -> Int16 {
        Int16((max(-1, min(1, value)) * 32_767).rounded())
    }
}
