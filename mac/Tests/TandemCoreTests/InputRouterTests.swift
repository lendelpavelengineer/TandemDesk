import Testing
@testable import TandemCore

private let rightCommandDown: UInt64 = 0x100010
private let leftCommandDown: UInt64 = 0x100008

private final class Harness {
    var sent: [ControlMessage] = []
    var isConnected = true
    var warnings = 0
    private var clock = 100.0
    private(set) lazy var router: InputRouter = {
        let router = InputRouter(send: { [unowned self] in sent.append($0) }, isAvailable: { [unowned self] in isConnected })
        router.onUnavailable = { [unowned self] in warnings += 1 }
        return router
    }()

    @discardableResult
    func feed(_ event: InputEvent, after delay: Double = 0.05) -> Bool {
        clock += delay
        return router.handle(event, time: clock)
    }

    func doubleTap(pause: Double = 0.15, hold: Double = 0.08, flags: UInt64 = 0) {
        clock += 1
        for delay in [0.05, pause] {
            feed(.modifier(MacKey.rightCommand, flags: rightCommandDown | flags), after: delay)
            feed(.modifier(MacKey.rightCommand, flags: flags), after: hold)
        }
    }

    func longPress(seconds: Double = 1.5) {
        feed(.modifier(MacKey.rightCommand, flags: rightCommandDown), after: 1)
        feed(.modifier(MacKey.rightCommand, flags: 0), after: seconds)
    }

    var keys: [String] {
        sent.compactMap {
            guard case let .key(scan, isDown) = $0 else { return nil }
            return String(scan.code, radix: 16, uppercase: true) + (scan.isExtended ? "e" : "") + (isDown ? "+" : "-")
        }
    }

    func connectRemote() {
        doubleTap()
        sent = []
    }
}

private func key(_ code: Int, _ isDown: Bool, command: Bool = false) -> InputEvent {
    .key(code, isDown: isDown, isCommandHeld: command)
}

struct ModeSwitchingTests {
    @Test func inputStaysOnTheMacByDefault() {
        let harness = Harness()
        #expect(!harness.feed(key(0, true)))
        #expect(!harness.feed(.move(x: 5, y: 5)))
        #expect(harness.sent.isEmpty)
    }

    @Test func doubleTapSwitchesBothWays() {
        let harness = Harness()
        harness.doubleTap()
        #expect(harness.router.isRemote)
        #expect(harness.sent == [.enter])
        harness.sent = []
        harness.doubleTap()
        #expect(!harness.router.isRemote)
        #expect(harness.sent == [.leave])
    }

    @Test func ordinaryUseOfTheKeyDoesNotSwitch() {
        let harness = Harness()
        harness.feed(.modifier(MacKey.rightCommand, flags: rightCommandDown))
        harness.feed(.modifier(MacKey.rightCommand, flags: 0))
        harness.doubleTap(pause: 0.7)
        harness.doubleTap(hold: 0.6)
        harness.doubleTap(flags: 0x20002)
        harness.feed(.modifier(MacKey.rightCommand, flags: rightCommandDown), after: 1)
        harness.feed(key(8, true, command: true))
        harness.feed(.modifier(MacKey.rightCommand, flags: 0))
        harness.feed(.modifier(MacKey.rightCommand, flags: rightCommandDown))
        harness.feed(.modifier(MacKey.rightCommand, flags: 0))
        #expect(!harness.router.isRemote)
    }

    @Test func staysOnTheMacWithoutAPC() {
        let harness = Harness()
        harness.isConnected = false
        harness.doubleTap()
        #expect(!harness.router.isRemote)
        #expect(harness.warnings == 1)
        #expect(harness.sent.isEmpty)
    }
}

struct EnablingTests {
    @Test func longPressTurnsTheAppOffAndOn() {
        let harness = Harness()
        var changes: [Bool] = []
        harness.router.onEnabledChange = { changes.append($0) }
        harness.longPress()
        #expect(!harness.router.isEnabled)
        harness.longPress()
        #expect(changes == [false, true])
    }

    @Test func turningOffReturnsControlToTheMac() {
        let harness = Harness()
        harness.connectRemote()
        harness.longPress()
        #expect(!harness.router.isRemote)
        #expect(harness.sent == [.leave])
    }

    @Test func doubleTapIsIgnoredWhileOff() {
        let harness = Harness()
        harness.longPress()
        harness.doubleTap()
        #expect(!harness.router.isRemote)
        #expect(harness.sent.isEmpty)
        #expect(!harness.feed(key(0, true)))
    }

    @Test func holdingTheKeyForOtherThingsKeepsTheAppOn() {
        let harness = Harness()
        harness.longPress(seconds: 6)
        harness.longPress(seconds: 0.6)
        for event in [key(8, true, command: true), .button(0, isDown: true), .scroll(vertical: 5, horizontal: 0)] {
            harness.feed(.modifier(MacKey.rightCommand, flags: rightCommandDown), after: 1)
            harness.feed(event)
            harness.feed(.modifier(MacKey.rightCommand, flags: 0), after: 1.5)
        }
        #expect(harness.router.isEnabled)
    }
}

struct ForwardingTests {
    @Test func forwardsAndConsumesKeys() {
        let harness = Harness()
        harness.connectRemote()
        #expect(harness.feed(key(0, true)))
        #expect(harness.feed(key(0, false)))
        #expect(harness.keys == ["1E+", "1E-"])
    }

    @Test func releasesOfKeysHeldBeforeSwitchingStayOnTheMac() {
        let harness = Harness()
        harness.connectRemote()
        #expect(!harness.feed(key(1, false)))
        #expect(!harness.feed(.modifier(MacKey.leftShift, flags: 0)))
        #expect(harness.sent.isEmpty)
    }

    @Test func commandTabBecomesAltTab() {
        let harness = Harness()
        harness.connectRemote()
        harness.feed(.modifier(MacKey.leftCommand, flags: leftCommandDown))
        for _ in 0..<2 {
            harness.feed(key(MacKey.tab, true, command: true))
            harness.feed(key(MacKey.tab, false, command: true))
        }
        harness.feed(.modifier(MacKey.leftCommand, flags: 0))
        #expect(harness.keys == ["1D+", "1D-", "38+", "F+", "F-", "F+", "F-", "38-"])
    }

    @Test func commandCanActAsTheWindowsKey() {
        let harness = Harness()
        harness.connectRemote()
        harness.router.keyMap.commandActsAsControl = false
        harness.feed(.modifier(MacKey.leftCommand, flags: leftCommandDown))
        harness.feed(.modifier(MacKey.leftCommand, flags: 0))
        #expect(harness.keys == ["5Be+", "5Be-"])
    }

    @Test func rightCommandShortcutsStillWork() {
        let harness = Harness()
        harness.connectRemote()
        harness.feed(.modifier(MacKey.rightCommand, flags: rightCommandDown))
        harness.feed(key(8, true, command: true))
        harness.feed(key(8, false, command: true))
        harness.feed(.modifier(MacKey.rightCommand, flags: 0))
        #expect(harness.keys == ["1De+", "2E+", "2E-", "1De-"])
    }

    @Test func accumulatesFractionalPointerMovement() {
        let harness = Harness()
        harness.connectRemote()
        harness.router.pointerSpeed = 0.5
        for _ in 0..<10 { harness.feed(.move(x: 1, y: -1)) }
        #expect(harness.sent == Array(repeating: .move(x: 1, y: -1), count: 5))
    }

    @Test func forwardsButtonsAndWheel() {
        let harness = Harness()
        harness.connectRemote()
        harness.feed(.button(2, isDown: true))
        harness.feed(.button(2, isDown: false))
        harness.feed(.button(9, isDown: true))
        harness.feed(.scroll(vertical: 30, horizontal: -12))
        #expect(harness.sent == [.button(.middle, isDown: true), .button(.middle, isDown: false),
                                 .wheel(vertical: 30, horizontal: -12)])
    }
}
