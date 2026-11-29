// Stream tracker
struct StreamTracker {
    private static let maximumGap: UInt32 = 600
    private static let reorderDelay = 0.004
    private static let retryDelay = 0.015
    private static let batchSize = 200

    private struct Missing {
        var found: Double
        var requested = -Double.infinity
    }

    private(set) var received = 0
    private(set) var recovered = 0
    private(set) var lost = 0
    private var expected: UInt32 = 0
    private var missing: [UInt32: Missing] = [:]

    mutating func begin(with sequence: UInt32) {
        missing.removeAll()
        expected = sequence &+ 1
        received += 1
    }

    mutating func accept(_ sequence: UInt32, time: Double) {
        if sequence >= expected {
            let gap = sequence - expected
            if gap > Self.maximumGap {
                lost += Int(gap)
                missing.removeAll()
            } else {
                for number in expected..<sequence { missing[number] = Missing(found: time) }
            }
            expected = sequence &+ 1
            received += 1
        } else if missing.removeValue(forKey: sequence) != nil {
            received += 1
            recovered += 1
        }
    }

    mutating func requests(time: Double, framesPerPacket: Int, playbackPosition: Int) -> [UInt32] {
        for number in missing.keys where (Int(number) + 1) * framesPerPacket <= playbackPosition {
            missing[number] = nil
            lost += 1
        }
        let due = missing
            .filter { time - $0.value.found >= Self.reorderDelay && time - $0.value.requested >= Self.retryDelay }
            .keys.sorted().prefix(Self.batchSize)
        for number in due { missing[number]?.requested = time }
        return Array(due)
    }
}
