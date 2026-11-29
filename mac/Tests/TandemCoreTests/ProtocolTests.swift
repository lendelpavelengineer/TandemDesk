import Testing
@testable import TandemCore

struct AudioPacketTests {
    private let packet = AudioPacket(frames: 180, rate: 48_000, sequence: 7, stream: 99)

    private var datagram: [UInt8] {
        packet.header + [UInt8](repeating: 0, count: 180 * AudioPacket.bytesPerFrame)
    }

    @Test func parsesItsOwnHeader() {
        #expect(AudioPacket(datagram, count: datagram.count) == packet)
        #expect(packet.position == 7 * 180)
    }

    @Test func rejectsMalformedDatagrams() {
        var wrongVersion = datagram
        wrongVersion[4] = 2
        #expect(AudioPacket(wrongVersion, count: wrongVersion.count) == nil)
        #expect(AudioPacket(datagram, count: datagram.count - 1) == nil)
        #expect(AudioPacket(Array(datagram.prefix(10)), count: 10) == nil)
        #expect(AudioPacket([], count: 0) == nil)
    }
}

struct StreamTrackerTests {
    @Test func requestsMissingPacketsAndCountsRecoveries() {
        var tracker = StreamTracker()
        tracker.begin(with: 0)
        tracker.accept(3, time: 1)
        #expect(tracker.requests(time: 1.001, framesPerPacket: 180, playbackPosition: 0) == [])
        #expect(tracker.requests(time: 1.01, framesPerPacket: 180, playbackPosition: 0) == [1, 2])
        tracker.accept(1, time: 1.02)
        #expect(tracker.recovered == 1)
        #expect(tracker.requests(time: 1.05, framesPerPacket: 180, playbackPosition: 3 * 180) == [])
        #expect(tracker.lost == 1)
    }

    @Test func ignoresDuplicates() {
        var tracker = StreamTracker()
        tracker.begin(with: 0)
        tracker.accept(1, time: 0)
        tracker.accept(1, time: 0)
        #expect(tracker.received == 2)
    }
}

struct SecurityTests {
    @Test func pairingCodeIgnoresFormatting() {
        let code = PairingCode("abcd-efgh-jklm-npqr")
        #expect(code?.value == "ABCDEFGHJKLMNPQR")
        #expect(code?.formatted == "ABCD-EFGH-JKLM-NPQR")
        #expect(PairingCode("short") == nil)
        #expect(PairingCode("OBCDEFGHJKLMNPQR") == nil)
        #expect(PairingCode("ABCDEFGH.JKLMNPQR") == nil)
        #expect(PairingCode.random() != PairingCode.random())
    }

    @Test func channelOpensOnlyAuthenticFramesInOrder() throws {
        let key = SecureRandom.bytes(32), authentication = SecureRandom.bytes(32)
        var sender = SecureChannel(cipherKey: key, authenticationKey: authentication)
        var receiver = SecureChannel(cipherKey: key, authenticationKey: authentication)
        let sealedEnter = sender.seal(ControlMessage.enter.bytes)
        let sealedLeave = sender.seal(ControlMessage.leave.bytes)
        let first = try #require(sealedEnter)
        let second = try #require(sealedLeave)
        var tampered = Array(first.dropFirst(2))
        tampered[20] ^= 1
        #expect(receiver.open(tampered) == nil)
        #expect(receiver.open(Array(second.dropFirst(2))) == nil)
        #expect(receiver.open(Array(first.dropFirst(2))) == ControlMessage.enter.bytes)
        #expect(receiver.open(Array(first.dropFirst(2))) == nil)
        #expect(receiver.open(Array(second.dropFirst(2))) == ControlMessage.leave.bytes)
    }
}
