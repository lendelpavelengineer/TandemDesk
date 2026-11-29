// Handshake
enum Handshake {
    static let greeting = Array("TDSK".utf8) + [1]
    static let nonceSize = 16

    struct Channels {
        var outgoing: SecureChannel
        var incoming: SecureChannel
    }

    enum Outcome {
        case accepted(Channels)
        case wrongCode
        case incomplete
    }

    static func perform(over socket: Socket, key: [UInt8]) -> Outcome {
        let local = SecureRandom.bytes(nonceSize)
        guard socket.write(greeting + local),
              let reply = socket.read(count: nonceSize + Authentication.tagSize) else { return .incomplete }
        let remote = Array(reply.prefix(nonceSize))
        let proof = Array(reply.dropFirst(nonceSize))
        guard Authentication.matches(proof, Authentication.tag(key, Array("pc".utf8), local, remote)) else { return .wrongCode }
        guard socket.write(Authentication.tag(key, Array("mac".utf8), remote, local)) else { return .incomplete }
        func derive(_ label: String) -> [UInt8] { Authentication.tag(key, Array(label.utf8), local, remote) }
        return .accepted(Channels(
            outgoing: SecureChannel(cipherKey: derive("cipher-to-pc"), authenticationKey: derive("auth-to-pc")),
            incoming: SecureChannel(cipherKey: derive("cipher-to-mac"), authenticationKey: derive("auth-to-mac"))))
    }
}
