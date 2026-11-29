// Secure channel
struct SecureChannel {
    static let maximumFrame = 256
    private static let minimumFrame = BlockCipher.blockSize * 2 + Authentication.tagSize

    private let cipherKey: [UInt8]
    private let authenticationKey: [UInt8]
    private var counter: UInt64 = 0

    init(cipherKey: [UInt8], authenticationKey: [UInt8]) {
        self.cipherKey = cipherKey
        self.authenticationKey = authenticationKey
    }

    mutating func seal(_ message: [UInt8]) -> [UInt8]? {
        let vector = SecureRandom.bytes(BlockCipher.blockSize)
        guard let encrypted = BlockCipher.apply(.encrypt, key: cipherKey, vector: vector, message) else { return nil }
        let body = vector + encrypted
        let tag = Authentication.tag(authenticationKey, counterBytes, body)
        counter += 1
        var frame: [UInt8] = []
        frame.appendLittleEndian(UInt16(body.count + tag.count))
        return frame + body + tag
    }

    mutating func open(_ data: [UInt8]) -> [UInt8]? {
        guard data.count >= Self.minimumFrame else { return nil }
        let body = Array(data.dropLast(Authentication.tagSize))
        let tag = Array(data.suffix(Authentication.tagSize))
        guard Authentication.matches(tag, Authentication.tag(authenticationKey, counterBytes, body)) else { return nil }
        counter += 1
        let vector = Array(body.prefix(BlockCipher.blockSize))
        return BlockCipher.apply(.decrypt, key: cipherKey, vector: vector, Array(body.dropFirst(BlockCipher.blockSize)))
    }

    private var counterBytes: [UInt8] {
        var bytes: [UInt8] = []
        bytes.appendLittleEndian(counter)
        return bytes
    }
}
