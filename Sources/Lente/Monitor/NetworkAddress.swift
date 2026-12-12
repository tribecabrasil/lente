import Foundation

/// Descobre o endereço do Mac na rede local, para montar o link do monitor.
enum NetworkAddress {
    /// Endereços IPv4 das interfaces ativas, com os de rede doméstica primeiro.
    static func localIPv4Addresses() -> [String] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var found: [(name: String, address: String)] = []
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            let flags = Int32(interface.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let socketAddress = interface.ifa_addr,
                  socketAddress.pointee.sa_family == UInt8(AF_INET) else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                socketAddress, socklen_t(socketAddress.pointee.sa_len),
                &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            found.append((String(cString: interface.ifa_name), String(cString: host)))
        }

        return found
            .filter { !$0.address.hasPrefix("169.254.") } // sem rede de verdade
            .sorted { rank($0) < rank($1) }
            .map(\.address)
    }

    /// Faixas reservadas a redes particulares (casa, escritório).
    static func isPrivate(_ address: String) -> Bool {
        let parts = address.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        switch (parts[0], parts[1]) {
        case (10, _), (192, 168): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    /// Wi-Fi e Ethernet ("en…") com endereço particular vêm antes de VPNs e afins.
    private static func rank(_ entry: (name: String, address: String)) -> Int {
        var rank = 0
        if !entry.name.hasPrefix("en") { rank += 2 }
        if !isPrivate(entry.address) { rank += 1 }
        return rank
    }
}
