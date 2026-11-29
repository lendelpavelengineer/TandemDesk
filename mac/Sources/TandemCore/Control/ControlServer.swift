import Darwin
import Foundation
import os

// Control server
public final class ControlServer: @unchecked Sendable {
    private static let handshakeTimeout = 3.0
    private static let silenceTimeout = 1.2
    private static let pingInterval = 0.3
    private static let maximumPending = 16
    private static let maximumPendingPerHost = 2

    private final class Session {
        let socket: Socket
        let peer: String
        var outgoing: SecureChannel

        init(socket: Socket, peer: String, outgoing: SecureChannel) {
            self.socket = socket
            self.peer = peer
            self.outgoing = outgoing
        }
    }

    private let queue = DispatchQueue(label: "tandemdesk.control", qos: .userInteractive)
    private let lock = OSAllocatedUnfairLock()
    private var code: PairingCode
    private var session: Session?
    private var pending: [String: Int] = [:]
    private var rejectedAt: Date?
    private var heartbeat: DispatchSourceTimer?

    public var onSessionChange: @Sendable (_ peer: String?) -> Void = { _ in }

    public init(code: PairingCode) {
        self.code = code
    }

    public var peer: String? {
        lock.withLockUnchecked { session?.peer }
    }

    public var recentlyRejected: Bool {
        lock.withLockUnchecked { rejectedAt.map { Date().timeIntervalSince($0) < 10 } ?? false }
    }

    public func replaceCode(_ newCode: PairingCode) {
        let current = lock.withLockUnchecked {
            code = newCode
            return session
        }
        current?.socket.disconnect()
    }

    public func start(port: UInt16 = Wire.port) throws {
        let listener = try Socket(type: SOCK_STREAM)
        listener.setOption(SOL_SOCKET, SO_REUSEADDR, 1)
        try listener.bind(port: port)
        try listener.listen()
        Thread { [weak self] in self?.accept(on: listener) }.start()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.pingInterval, repeating: Self.pingInterval)
        timer.setEventHandler { [weak self] in self?.transmit(.ping) }
        timer.resume()
        heartbeat = timer
    }

    public func send(_ message: ControlMessage) {
        queue.async { [weak self] in self?.transmit(message) }
    }

    private func transmit(_ message: ControlMessage) {
        guard let current = lock.withLockUnchecked({ session }) else { return }
        guard let frame = current.outgoing.seal(message.bytes), current.socket.write(frame) else {
            current.socket.disconnect()
            return
        }
    }

    private func accept(on listener: Socket) {
        while true {
            guard let (socket, endpoint) = listener.accept() else {
                Thread.sleep(forTimeInterval: 0.1)
                continue
            }
            if reserveHandshake(for: endpoint.host) {
                Thread { [weak self] in self?.serve(socket, peer: endpoint.host) }.start()
            }
        }
    }

    private func reserveHandshake(for host: String) -> Bool {
        lock.withLockUnchecked {
            let fromHost = pending[host, default: 0]
            guard fromHost < Self.maximumPendingPerHost, pending.values.reduce(0, +) < Self.maximumPending else { return false }
            pending[host] = fromHost + 1
            return true
        }
    }

    private func authenticate(_ socket: Socket, key: [UInt8]) -> Handshake.Outcome {
        let deadline = DispatchWorkItem { [weak socket] in socket?.disconnect() }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.handshakeTimeout, execute: deadline)
        defer { deadline.cancel() }
        return Handshake.perform(over: socket, key: key)
    }

    private func notifySessionChange() {
        queue.async { [weak self] in
            guard let self else { return }
            onSessionChange(peer)
        }
    }

    private func serve(_ socket: Socket, peer: String) {
        socket.setOption(IPPROTO_TCP, TCP_NODELAY, 1)
        socket.setOption(SOL_SOCKET, SO_NOSIGPIPE, 1)
        socket.setTimeout(SO_RCVTIMEO, seconds: Self.handshakeTimeout)
        socket.setTimeout(SO_SNDTIMEO, seconds: 1)
        let key = lock.withLockUnchecked { code.key }
        let outcome = authenticate(socket, key: key)
        let accepted: (current: Session, previous: Session?, incoming: SecureChannel)? = lock.withLockUnchecked {
            pending[peer] = pending[peer, default: 1] > 1 ? pending[peer, default: 1] - 1 : nil
            if case .wrongCode = outcome { rejectedAt = Date() }
            guard case let .accepted(channels) = outcome, key == code.key else { return nil }
            let previous = session
            let current = Session(socket: socket, peer: peer, outgoing: channels.outgoing)
            session = current
            return (current, previous, channels.incoming)
        }
        guard let (current, previous, incoming) = accepted else {
            socket.disconnect()
            return
        }
        previous?.socket.disconnect()
        socket.setTimeout(SO_RCVTIMEO, seconds: Self.silenceTimeout)
        notifySessionChange()
        listen(to: current.socket, incoming: incoming)
        let wasActive = lock.withLockUnchecked {
            if session !== current { return false }
            session = nil
            return true
        }
        current.socket.disconnect()
        if wasActive { notifySessionChange() }
    }

    private func listen(to socket: Socket, incoming: SecureChannel) {
        var channel = incoming
        while let header = socket.read(count: 2) {
            let length = Int(header.littleEndian(at: 0, as: UInt16.self))
            guard length <= SecureChannel.maximumFrame, let data = socket.read(count: length),
                  channel.open(data) == ControlMessage.pong.bytes else { return }
        }
    }
}
