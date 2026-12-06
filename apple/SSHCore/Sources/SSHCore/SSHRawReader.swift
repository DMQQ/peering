import Foundation

/// `uint32 length` then that many bytes; every read past the end throws rather than trapping, with bounds checked before slicing.
struct SSHRawReader {
    private let bytes: [UInt8]
    private var offset = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func readBytes(_ count: Int) throws -> [UInt8] {
        guard count >= 0, offset + count <= bytes.count else {
            throw SSHKeyError.malformed("it ends earlier than its own lengths say")
        }
        defer { offset += count }
        return Array(bytes[offset..<(offset + count)])
    }

    mutating func readByte() throws -> UInt8 {
        guard offset < bytes.count else {
            throw SSHKeyError.malformed("it ends earlier than its own lengths say")
        }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func readUInt32() throws -> UInt32 {
        guard offset + 4 <= bytes.count else {
            throw SSHKeyError.malformed("it ends earlier than its own lengths say")
        }
        let value = UInt32(bytes[offset]) << 24
            | UInt32(bytes[offset + 1]) << 16
            | UInt32(bytes[offset + 2]) << 8
            | UInt32(bytes[offset + 3])
        offset += 4
        return value
    }

    mutating func readString() throws -> [UInt8] {
        let length = Int(try readUInt32())
        guard length >= 0, offset + length <= bytes.count else {
            throw SSHKeyError.malformed("it ends earlier than its own lengths say")
        }
        defer { offset += length }
        return Array(bytes[offset..<(offset + length)])
    }
}
