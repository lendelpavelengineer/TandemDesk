import Darwin
import Foundation
import os

// Receiver status
public struct ReceiverStatus {
    public var sender: String?
    public var rate: UInt32 = 0
    public var recovered = 0
    public var lost = 0
    public var received = 0
}

// Audio receiver
public final class AudioReceiver: @unchecked Sendable {
    private static let activeWindow = 2.0
    private static let serviceInterval = 0.004

    private struct Stream {
        var endpoint: Endpoint
        var packet: AudioPacket
        var lastPacket: Double
    }

    private let buffer: JitterBuffer
    private let name: String
    private let onRate: @Sendable (Double) -> Void
    private let lock = OSAllocatedUnfairLock()
    private var stream: Stream?
    private var tracker = StreamTracker()

    public init(buffer: JitterBuffer, name: String, onRate: @escaping @Sendable (Double) -> Void) {
        self.buffer = buffer
        self.name = name
        self.onRate = onRate
    }

    public func start(port: UInt16 = Wire.port) throws {
        let socket = try Socket(type: SOCK_DGRAM)
        socket.setOption(SOL_SOCKET, SO_RCVBUF, 1 << 22)
        socket.setTimeout(SO_RCVTIMEO, seconds: 0.003)
        try socket.bind(port: port)
        let thread = Thread { [weak self] in self?.run(socket) }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    public var status: ReceiverStatus {
        lock.withLockUnchecked {
            let active = stream.flatMap { Self.now() - $0.lastPacket < Self.activeWindow ? $0 : nil }
            return ReceiverStatus(sender: active?.endpoint.host, rate: stream?.packet.rate ?? 0,
                                  recovered: tracker.recovered, lost: tracker.lost, received: tracker.received)
        }
    }

    private static func now() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000
    }

    private func run(_ socket: Socket) {
        var data = [UInt8](repeating: 0, count: 2048)
        var lastService = 0.0
        while true {
            if let message = socket.receive(into: &data) {
                if message.count == Wire.discoveryRequest.count && data.starts(with: Wire.discoveryRequest) {
                    socket.send(Wire.discoveryReply + Array(name.utf8), to: message.from)
                } else if let packet = AudioPacket(data, count: message.count) {
                    handle(packet, data, from: message.from)
                }
            }
            let time = Self.now()
            if time - lastService >= Self.serviceInterval {
                lastService = time
                requestMissing(socket, time: time)
            }
        }
    }

    private func handle(_ packet: AudioPacket, _ data: [UInt8], from endpoint: Endpoint) {
        let time = Self.now()
        let change: (isNew: Bool, rateChanged: Bool)? = lock.withLockUnchecked {
            let previous = stream
            if let previous, previous.endpoint.host != endpoint.host, time - previous.lastPacket < Self.activeWindow { return nil }
            let isNew = previous.map {
                $0.endpoint.host != endpoint.host || $0.packet.stream != packet.stream
                    || $0.packet.rate != packet.rate || $0.packet.frames != packet.frames
            } ?? true
            stream = Stream(endpoint: endpoint, packet: packet, lastPacket: time)
            if isNew {
                tracker.begin(with: packet.sequence)
            } else {
                tracker.accept(packet.sequence, time: time)
            }
            return (isNew, previous?.packet.rate != packet.rate)
        }
        guard let change else { return }
        if change.isNew {
            buffer.reset(rate: Double(packet.rate))
            if change.rateChanged { onRate(Double(packet.rate)) }
        }
        data.withUnsafeBytes { bytes in
            buffer.write(at: packet.position, frames: packet.frames) { index in
                let offset = AudioPacket.headerSize + index * AudioPacket.bytesPerFrame
                return StereoFrame(left: Self.sample(bytes, offset), right: Self.sample(bytes, offset + 4))
            }
        }
    }

    private static func sample(_ bytes: UnsafeRawBufferPointer, _ offset: Int) -> Float {
        let value = Float(bitPattern: UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
        return value.isFinite ? min(8, max(-8, value)) : 0
    }

    private func requestMissing(_ socket: Socket, time: Double) {
        let position = buffer.playbackPosition
        let request: (Endpoint, [UInt8])? = lock.withLockUnchecked {
            guard let stream else { return nil }
            let numbers = tracker.requests(time: time, framesPerPacket: stream.packet.frames, playbackPosition: position)
            if numbers.isEmpty { return nil }
            var message = Wire.resendRequest
            message.appendLittleEndian(stream.packet.stream)
            message.append(UInt8(numbers.count))
            for number in numbers { message.appendLittleEndian(number) }
            return (stream.endpoint, message)
        }
        if let request { socket.send(request.1, to: request.0) }
    }
}
