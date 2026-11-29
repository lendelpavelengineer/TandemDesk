import Darwin

// Network interfaces
public enum NetworkInterfaces {
    public static func localAddresses() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&list) != 0 { return [] }
        defer { freeifaddrs(list) }
        return sequence(first: list, next: { $0?.pointee.ifa_next }).compactMap { item in
            guard let entry = item?.pointee, let address = entry.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET), String(cString: entry.ifa_name).hasPrefix("en") else { return nil }
            return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { Endpoint(raw: $0.pointee).host }
        }
    }
}
