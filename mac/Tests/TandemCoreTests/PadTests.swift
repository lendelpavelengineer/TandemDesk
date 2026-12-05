import Testing
@testable import TandemCore

// Pad tests
@Suite struct PadTests {
    @Test func oneStickWalksWhileTheOtherTurns() {
        let merged = PadMerger.merge([PadState(leftStick: SIMD2(0, 1)), PadState(rightStick: SIMD2(-1, 0))])
        #expect(merged.leftStick == SIMD2(0, 1))
        #expect(merged.rightStick == SIMD2(-1, 0))
    }

    @Test func sameStickAddsAndStaysInRange() {
        let merged = PadMerger.merge([PadState(leftStick: SIMD2(0, 1)), PadState(leftStick: SIMD2(1, 0))])
        #expect(abs(merged.leftStick.x - 0.7071) < 0.001)
        #expect(abs(merged.leftStick.y - 0.7071) < 0.001)
    }

    @Test func oppositeInputsCancel() {
        let merged = PadMerger.merge([PadState(buttons: [.up, .left], leftStick: SIMD2(0, 1)),
                                      PadState(buttons: [.down], leftStick: SIMD2(0, -1))])
        #expect(merged.leftStick == .zero)
        #expect(merged.buttons == [.left])
    }

    @Test func buttonsJoinAndTheStrongerTriggerWins() {
        let merged = PadMerger.merge([PadState(buttons: .a, leftTrigger: 1, rightTrigger: 0.2),
                                      PadState(buttons: .b, leftTrigger: 0.5, rightTrigger: 0.8)])
        #expect(merged.buttons == [.a, .b])
        #expect(merged.leftTrigger == 1)
        #expect(merged.rightTrigger > 0.7 && merged.rightTrigger < 0.8)
    }

    @Test func driftOfAnIdlePadIsIgnored() {
        let drifting = PadState(leftTrigger: 0.03, leftStick: SIMD2(0.08, -0.06))
        #expect(PadMerger.merge([drifting, drifting, drifting]) == PadState())
    }

    @Test func messagesCarryTheMergedState() {
        let state = PadState(buttons: .right, leftTrigger: 1, rightTrigger: 0, leftStick: SIMD2(-1, 1))
        #expect(PadForwarder.messages(for: state).map(\.bytes) == [
            [9, 0x00, 0x40, 0xFF, 0x00],
            [10, 0x01, 0x80, 0xFF, 0x7F],
            [11, 0, 0, 0, 0],
        ])
        #expect(ControlMessage.padDetach.bytes == [12, 0, 0, 0, 0])
    }

    @Test func sendsChangesAtOnceAndRepeatsAnUnchangedState() {
        var forwarder = PadForwarder()
        let idle = [PadState()]
        #expect(forwarder.update(pads: idle, isActive: true, time: 1).count == 3)
        #expect(forwarder.update(pads: idle, isActive: true, time: 1.008).isEmpty)
        #expect(forwarder.update(pads: [PadState(buttons: .a)], isActive: true, time: 1.016).count == 3)
        #expect(forwarder.update(pads: [PadState(buttons: .a)], isActive: true, time: 1.2).count == 3)
    }

    @Test func detachesOnceWhenSharingStops() {
        var forwarder = PadForwarder()
        #expect(forwarder.update(pads: [], isActive: true, time: 1).isEmpty)
        _ = forwarder.update(pads: [PadState()], isActive: true, time: 2)
        #expect(forwarder.update(pads: [PadState()], isActive: false, time: 3) == [.padDetach])
        #expect(forwarder.update(pads: [PadState()], isActive: false, time: 4).isEmpty)
        _ = forwarder.update(pads: [PadState()], isActive: true, time: 5)
        #expect(forwarder.update(pads: [], isActive: true, time: 6) == [.padDetach])
    }

    @Test func aNewSessionGetsTheWholeState() {
        var forwarder = PadForwarder()
        _ = forwarder.update(pads: [PadState()], isActive: true, time: 1)
        forwarder.reset()
        #expect(forwarder.update(pads: [PadState()], isActive: true, time: 1.001).count == 3)
    }
}
