// Scan code
public struct ScanCode: Hashable, Sendable {
    public let code: UInt8
    public let isExtended: Bool

    public init(_ code: UInt8, extended: Bool = false) {
        self.code = code
        isExtended = extended
    }
}
