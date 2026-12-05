import GameController
import TandemCore

// Gamepad monitor
@MainActor
final class GamepadMonitor {
    private static let pollInterval = 0.008

    private var timer: Timer?
    var onPoll: ([PadState]) -> Void = { _ in }

    var names: [String] {
        controllers.map { $0.vendorName ?? "Controller" }
    }

    private var controllers: [GCController] {
        GCController.controllers().filter { $0.extendedGamepad != nil }
    }

    func start() {
        GCController.shouldMonitorBackgroundEvents = true
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        onPoll(controllers.compactMap { $0.extendedGamepad.map(Self.state) })
    }

    private static func state(of pad: GCExtendedGamepad) -> PadState {
        for element in [pad.buttonMenu, pad.buttonOptions, pad.buttonHome] {
            element?.preferredSystemGestureState = .disabled
        }
        let mapping: [(GCControllerButtonInput?, PadButtons)] = [
            (pad.buttonA, .a), (pad.buttonB, .b), (pad.buttonX, .x), (pad.buttonY, .y),
            (pad.leftShoulder, .leftShoulder), (pad.rightShoulder, .rightShoulder),
            (pad.buttonOptions, .view), (pad.buttonMenu, .menu), (pad.buttonHome, .guide),
            (pad.leftThumbstickButton, .leftStick), (pad.rightThumbstickButton, .rightStick),
            (pad.dpad.up, .up), (pad.dpad.down, .down), (pad.dpad.left, .left), (pad.dpad.right, .right),
        ]
        var buttons: PadButtons = []
        for (input, button) in mapping where input?.isPressed == true {
            buttons.insert(button)
        }
        return PadState(buttons: buttons,
                        leftTrigger: pad.leftTrigger.value, rightTrigger: pad.rightTrigger.value,
                        leftStick: SIMD2(pad.leftThumbstick.xAxis.value, pad.leftThumbstick.yAxis.value),
                        rightStick: SIMD2(pad.rightThumbstick.xAxis.value, pad.rightThumbstick.yAxis.value))
    }
}
