// Input router
public final class InputRouter {
    private static let modifierBits: [Int: UInt64] = [
        MacKey.leftControl: 0x1, MacKey.leftShift: 0x2, MacKey.rightShift: 0x4, MacKey.leftCommand: 0x8,
        MacKey.rightCommand: 0x10, MacKey.leftOption: 0x20, MacKey.rightOption: 0x40, MacKey.rightControl: 0x2000,
    ]
    private static let toggleKey = MacKey.rightCommand

    private let send: (ControlMessage) -> Void
    private let isAvailable: () -> Bool
    private var detector = ToggleKeyDetector()
    private var held: [Int: ScanCode] = [:]
    private var isSwitchingWindows = false
    private var isToggleKeyDeferred = false
    private var pointerX = Accumulator()
    private var pointerY = Accumulator()
    private var wheelVertical = Accumulator()
    private var wheelHorizontal = Accumulator()

    public private(set) var isRemote = false
    public private(set) var isEnabled = true
    public var keyMap = KeyMap()
    public var pointerSpeed = 1.0
    public var onModeChange: (Bool) -> Void = { _ in }
    public var onUnavailable: () -> Void = {}
    public var onEnabledChange: (Bool) -> Void = { _ in }

    public init(send: @escaping (ControlMessage) -> Void, isAvailable: @escaping () -> Bool) {
        self.send = send
        self.isAvailable = isAvailable
    }

    public func setEnabled(_ enabled: Bool) {
        if enabled == isEnabled { return }
        if !enabled { setRemote(false) }
        isEnabled = enabled
        onEnabledChange(enabled)
    }

    public func setRemote(_ remote: Bool) {
        if remote == isRemote || (remote && !isEnabled) { return }
        if remote && !isAvailable() {
            onUnavailable()
            return
        }
        isRemote = remote
        held = [:]
        isSwitchingWindows = false
        isToggleKeyDeferred = false
        pointerX = Accumulator()
        pointerY = Accumulator()
        wheelVertical = Accumulator()
        wheelHorizontal = Accumulator()
        send(remote ? .enter : .leave)
        onModeChange(remote)
    }

    public func handle(_ event: InputEvent, time: Double) -> Bool {
        if case let .modifier(Self.toggleKey, flags) = event,
           let gesture = detector.modifierChanged(flags: flags, time: time) {
            perform(gesture)
            return false
        }
        if event.usesModifiers { detector.interrupt() }
        guard isRemote else { return false }
        if isToggleKeyDeferred && event.usesModifiers {
            isToggleKeyDeferred = false
            press(Self.toggleKey)
        }
        return forward(event)
    }

    private func perform(_ gesture: ToggleKeyGesture) {
        switch gesture {
        case .doubleTap: setRemote(!isRemote)
        case .longPress: setEnabled(!isEnabled)
        }
    }

    private func forward(_ event: InputEvent) -> Bool {
        switch event {
        case let .key(key, isDown, isCommandHeld):
            if isDown && key == MacKey.tab && isCommandHeld { beginWindowSwitch() }
            if isDown { press(key) } else { return release(key) }
        case let .modifier(key, flags):
            return modifier(key, flags: flags)
        case let .move(x, y):
            let step = (x: pointerX.add(x * pointerSpeed), y: pointerY.add(y * pointerSpeed))
            if step.x != 0 || step.y != 0 { send(.move(x: step.x, y: step.y)) }
        case let .button(number, isDown):
            if let button = MouseButton(rawValue: number) { send(.button(button, isDown: isDown)) }
        case let .scroll(vertical, horizontal):
            let step = (vertical: wheelVertical.add(vertical), horizontal: wheelHorizontal.add(horizontal))
            if step.vertical != 0 || step.horizontal != 0 {
                send(.wheel(vertical: step.vertical, horizontal: step.horizontal))
            }
        }
        return true
    }

    private func press(_ key: Int) {
        guard let scan = keyMap.scanCode(for: key) else { return }
        held[key] = scan
        send(.key(scan, isDown: true))
    }

    @discardableResult
    private func release(_ key: Int) -> Bool {
        guard let scan = held.removeValue(forKey: key) else { return false }
        send(.key(scan, isDown: false))
        return true
    }

    private func modifier(_ key: Int, flags: UInt64) -> Bool {
        if key == MacKey.capsLock {
            send(.key(KeyMap.capsLock, isDown: true))
            send(.key(KeyMap.capsLock, isDown: false))
            return true
        }
        guard let bit = Self.modifierBits[key] else { return true }
        let isDown = flags & bit != 0
        if key == Self.toggleKey {
            isToggleKeyDeferred = isDown
            if isDown { return true }
            if held[key] == nil && !isSwitchingWindows { return true }
        }
        if isSwitchingWindows && !isDown && (key == MacKey.leftCommand || key == MacKey.rightCommand) {
            isSwitchingWindows = false
            send(.key(KeyMap.leftAlt, isDown: false))
            return true
        }
        if !isDown { return release(key) }
        press(key)
        return true
    }

    private func beginWindowSwitch() {
        guard keyMap.commandActsAsControl, !isSwitchingWindows else { return }
        release(MacKey.leftCommand)
        release(MacKey.rightCommand)
        send(.key(KeyMap.leftAlt, isDown: true))
        isSwitchingWindows = true
    }
}

// Accumulator
private struct Accumulator {
    private var value = 0.0

    mutating func add(_ delta: Double) -> Int16 {
        value += delta
        let whole = max(-32_000, min(32_000, value.rounded(.towardZero)))
        value -= whole
        return Int16(whole)
    }
}

private extension InputEvent {
    var usesModifiers: Bool {
        switch self {
        case .scroll: true
        case let .key(_, isDown, _), let .button(_, isDown): isDown
        default: false
        }
    }
}
