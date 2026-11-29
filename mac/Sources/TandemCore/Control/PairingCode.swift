import CryptoKit
import Foundation

// Pairing code
public struct PairingCode: Equatable, Sendable {
    public static let length = 16
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    public let value: String

    public init?(_ text: String) {
        let cleaned = text.uppercased().filter { $0 != "-" && !$0.isWhitespace }
        guard cleaned.count == Self.length, cleaned.allSatisfy(Self.alphabet.contains) else { return nil }
        value = cleaned
    }

    private init(characters: [Character]) {
        value = String(characters)
    }

    public static func random() -> PairingCode {
        PairingCode(characters: SecureRandom.bytes(length).map { alphabet[Int($0) % alphabet.count] })
    }

    public var formatted: String {
        let characters = Array(value)
        return stride(from: 0, to: characters.count, by: 4)
            .map { String(characters[$0..<min($0 + 4, characters.count)]) }
            .joined(separator: "-")
    }

    var key: [UInt8] {
        Array(SHA256.hash(data: Data(("tandemdesk:" + value).utf8)))
    }
}
