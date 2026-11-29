// Audio packet
public struct AudioPacket: Equatable {
    public static let headerSize = 20
    public static let bytesPerFrame = 8
    static let magic = Array("TDSK".utf8)
    static let version: UInt8 = 1
    static let floatFormat: UInt8 = 3
    static let maximumFrames = 180
    static let rates: ClosedRange<UInt32> = 8_000...384_000

    public let frames: Int
    public let rate: UInt32
    public let sequence: UInt32
    public let stream: UInt32

    public init(frames: Int, rate: UInt32, sequence: UInt32, stream: UInt32) {
        self.frames = frames
        self.rate = rate
        self.sequence = sequence
        self.stream = stream
    }

    public init?(_ data: [UInt8], count: Int) {
        guard count >= Self.headerSize, count <= data.count, data.starts(with: Self.magic),
              data[4] == Self.version, data[5] == Self.floatFormat else { return nil }
        frames = Int(data.littleEndian(at: 6, as: UInt16.self))
        rate = data.littleEndian(at: 8)
        sequence = data.littleEndian(at: 12)
        stream = data.littleEndian(at: 16)
        guard (1...Self.maximumFrames).contains(frames), Self.rates.contains(rate),
              count == Self.headerSize + frames * Self.bytesPerFrame else { return nil }
    }

    public var position: Int { Int(sequence) * frames }

    public var header: [UInt8] {
        var data = Self.magic + [Self.version, Self.floatFormat]
        data.appendLittleEndian(UInt16(frames))
        data.appendLittleEndian(rate)
        data.appendLittleEndian(sequence)
        data.appendLittleEndian(stream)
        return data
    }
}
