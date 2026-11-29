import Foundation

// Wire
public enum Wire {
    public static let port: UInt16 = 47800
    public static let discoveryRequest = Array("TDSK?".utf8)
    public static let discoveryReply = Array("TDSK!".utf8)
    public static let resendRequest = Array("TDSKN".utf8)
}

extension Array where Element == UInt8 {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    func littleEndian<T: FixedWidthInteger>(at offset: Int, as type: T.Type = T.self) -> T {
        withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: T.self)) }
    }
}
