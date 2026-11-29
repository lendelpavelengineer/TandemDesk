import CommonCrypto
import CryptoKit
import Security

// Secure random
enum SecureRandom {
    static func bytes(_ count: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: count)
        precondition(SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess, "secure random is unavailable")
        return bytes
    }
}

// Authentication
enum Authentication {
    static let tagSize = 32

    static func tag(_ key: [UInt8], _ parts: [UInt8]...) -> [UInt8] {
        var code = HMAC<SHA256>(key: SymmetricKey(data: key))
        for part in parts { code.update(data: part) }
        return Array(code.finalize())
    }

    static func matches(_ left: [UInt8], _ right: [UInt8]) -> Bool {
        left.count == right.count && zip(left, right).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

// Block cipher
enum BlockCipher {
    static let blockSize = kCCBlockSizeAES128

    enum Operation {
        case encrypt, decrypt
    }

    static func apply(_ operation: Operation, key: [UInt8], vector: [UInt8], _ input: [UInt8]) -> [UInt8]? {
        var output = [UInt8](repeating: 0, count: input.count + blockSize)
        var length = 0
        let status = CCCrypt(CCOperation(operation == .encrypt ? kCCEncrypt : kCCDecrypt),
                             CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                             key, key.count, vector, input, input.count, &output, output.count, &length)
        return status == kCCSuccess ? Array(output[0..<length]) : nil
    }
}
