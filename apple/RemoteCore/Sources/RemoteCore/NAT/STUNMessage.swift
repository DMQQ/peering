import Foundation

/// The one STUN exchange this app needs (RFC 5389): a Binding request, and the address its answer says the request came from.
enum STUNMessage {
    static let magicCookie: UInt32 = 0x2112_A442
    private static let bindingRequest: UInt16 = 0x0001
    private static let bindingSuccess: UInt16 = 0x0101
    private static let mappedAddress: UInt16 = 0x0001
    private static let xorMappedAddress: UInt16 = 0x0020

    static func request(transactionID: Data) -> Data {
        var bytes = Data()
        bytes.append(bigEndian: bindingRequest)
        bytes.append(bigEndian: UInt16(0))
        bytes.append(bigEndian: magicCookie)
        bytes.append(transactionID.prefix(12))
        return bytes
    }

    /// The IPv4 `host:port` an answer to `transactionID` reports, or nil for anything else. XOR-MAPPED-ADDRESS is preferred; MAPPED-ADDRESS is what an old server sends instead.
    static func mappedAddress(in packet: Data, transactionID: Data) -> (host: String, port: UInt16)? {
        let bytes = [UInt8](packet)
        guard bytes.count >= 20, read16(bytes, 0) == bindingSuccess, read32(bytes, 4) == magicCookie,
              Array(bytes[8..<20]) == [UInt8](transactionID.prefix(12)) else { return nil }
        let end = min(bytes.count, 20 + Int(read16(bytes, 2)))
        var plain: (String, UInt16)?
        var offset = 20
        while offset + 4 <= end {
            let type = read16(bytes, offset)
            let length = Int(read16(bytes, offset + 2))
            let value = offset + 4
            guard value + length <= end else { break }
            // Family 0x01 is IPv4: an 8-byte value of reserved, family, port, address.
            if length >= 8, bytes[value + 1] == 0x01 {
                let port = read16(bytes, value + 2)
                let address = read32(bytes, value + 4)
                if type == xorMappedAddress {
                    return (dotted(address ^ magicCookie), port ^ UInt16(magicCookie >> 16))
                }
                if type == mappedAddress { plain = (dotted(address), port) }
            }
            offset = value + (length + 3) / 4 * 4
        }
        return plain
    }

    private static func read16(_ bytes: [UInt8], _ at: Int) -> UInt16 {
        UInt16(bytes[at]) << 8 | UInt16(bytes[at + 1])
    }

    private static func read32(_ bytes: [UInt8], _ at: Int) -> UInt32 {
        UInt32(read16(bytes, at)) << 16 | UInt32(read16(bytes, at + 2))
    }

    private static func dotted(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String((address >> UInt32($0)) & 0xff) }.joined(separator: ".")
    }
}

private extension Data {
    mutating func append<T: FixedWidthInteger>(bigEndian value: T) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }
}
