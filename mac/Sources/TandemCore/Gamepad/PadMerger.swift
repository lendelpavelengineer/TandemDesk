// Pad merger
public enum PadMerger {
    static let stickDeadZone: Float = 0.12
    static let triggerDeadZone: Float = 0.04

    public static func merge(_ pads: [PadState]) -> PadState {
        var result = PadState()
        for pad in pads {
            result.buttons.formUnion(pad.buttons)
            result.leftTrigger = max(result.leftTrigger, trigger(pad.leftTrigger))
            result.rightTrigger = max(result.rightTrigger, trigger(pad.rightTrigger))
            result.leftStick += stick(pad.leftStick)
            result.rightStick += stick(pad.rightStick)
        }
        result.leftStick = limit(result.leftStick)
        result.rightStick = limit(result.rightStick)
        cancelOpposites(&result.buttons, [.up, .down])
        cancelOpposites(&result.buttons, [.left, .right])
        return result
    }

    private static func stick(_ value: SIMD2<Float>) -> SIMD2<Float> {
        let length = magnitude(value)
        guard length > stickDeadZone else { return .zero }
        return value / length * min(1, (length - stickDeadZone) / (1 - stickDeadZone))
    }

    private static func trigger(_ value: Float) -> Float {
        guard value > triggerDeadZone else { return 0 }
        return min(1, (value - triggerDeadZone) / (1 - triggerDeadZone))
    }

    private static func limit(_ value: SIMD2<Float>) -> SIMD2<Float> {
        let length = magnitude(value)
        return length > 1 ? value / length : value
    }

    private static func magnitude(_ value: SIMD2<Float>) -> Float {
        (value * value).sum().squareRoot()
    }

    private static func cancelOpposites(_ buttons: inout PadButtons, _ pair: PadButtons) {
        if buttons.isSuperset(of: pair) { buttons.subtract(pair) }
    }
}
