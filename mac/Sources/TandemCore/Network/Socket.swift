import Darwin
import Foundation

// Socket error
public struct SocketError: LocalizedError {
    let operation: String
    let code: Int32

    public var errorDescription: String? {
        "\(operation): \(String(cString: strerror(code)))"
    }
}

// Endpoint
public struct Endpoint {
    var raw: sockaddr_in

    public var host: String {
        var address = raw.sin_addr
        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        inet_ntop(AF_INET, &address, &text, socklen_t(INET_ADDRSTRLEN))
        return String(cString: text)
    }

    static func any(port: UInt16) -> Endpoint {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_ANY
        return Endpoint(raw: address)
    }

    func withPointer<T>(_ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var copy = raw
        return withUnsafePointer(to: &copy) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
    }
}

// Socket
final class Socket {
    let descriptor: Int32

    init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    convenience init(type: Int32) throws {
        let descriptor = socket(AF_INET, type, 0)
        if descriptor < 0 { throw SocketError(operation: "socket", code: errno) }
        self.init(descriptor: descriptor)
    }

    deinit {
        close(descriptor)
    }

    func bind(port: UInt16) throws {
        let status = Endpoint.any(port: port).withPointer { Darwin.bind(descriptor, $0, $1) }
        if status != 0 { throw SocketError(operation: "port \(port)", code: errno) }
    }

    func listen() throws {
        if Darwin.listen(descriptor, 8) != 0 { throw SocketError(operation: "listen", code: errno) }
    }

    func accept() -> (Socket, Endpoint)? {
        var endpoint = Endpoint.any(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let client = withUnsafeMutablePointer(to: &endpoint.raw) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.accept(descriptor, $0, &length) }
        }
        return client < 0 ? nil : (Socket(descriptor: client), endpoint)
    }

    func setOption(_ level: Int32, _ name: Int32, _ value: Int32) {
        var value = value
        setsockopt(descriptor, level, name, &value, socklen_t(MemoryLayout<Int32>.size))
    }

    func setTimeout(_ name: Int32, seconds: Double) {
        var value = timeval(tv_sec: Int(seconds), tv_usec: Int32((seconds - seconds.rounded(.down)) * 1_000_000))
        setsockopt(descriptor, SOL_SOCKET, name, &value, socklen_t(MemoryLayout<timeval>.size))
    }

    func receive(into buffer: inout [UInt8]) -> (count: Int, from: Endpoint)? {
        var endpoint = Endpoint.any(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let count = buffer.withUnsafeMutableBytes { bytes in
            withUnsafeMutablePointer(to: &endpoint.raw) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    recvfrom(descriptor, bytes.baseAddress, bytes.count, 0, $0, &length)
                }
            }
        }
        return count < 0 ? nil : (count, endpoint)
    }

    func send(_ data: [UInt8], to endpoint: Endpoint) {
        _ = endpoint.withPointer { sendto(descriptor, data, data.count, 0, $0, $1) }
    }

    func read(count: Int) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: count)
        var done = 0
        while done < count {
            let received = data.withUnsafeMutableBytes { recv(descriptor, $0.baseAddress! + done, count - done, 0) }
            if received <= 0 { return nil }
            done += received
        }
        return data
    }

    func write(_ data: [UInt8]) -> Bool {
        var done = 0
        while done < data.count {
            let sent = data.withUnsafeBytes { Darwin.send(descriptor, $0.baseAddress! + done, data.count - done, 0) }
            if sent <= 0 { return false }
            done += sent
        }
        return true
    }

    func disconnect() {
        Darwin.shutdown(descriptor, SHUT_RDWR)
    }
}
