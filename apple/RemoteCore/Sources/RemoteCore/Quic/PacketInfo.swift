import Darwin
import Foundation

/// Which local address a datagram arrived at, and sending from a chosen one. A socket bound to `[::]` otherwise lets the kernel pick every source, which on macOS is the newest temporary address: a phone that asked the stable one discards an answer from another, and a router admits the phone only toward the address a knock left from.
enum PacketInfo {
    /// Darwin's `cmsghdr` is 12 bytes and `in6_pktinfo` 20, each padded to 4, as `CMSG_SPACE` would give; the macros are not visible to Swift.
    static let headerLength = 12
    static let controlLength = 32
    /// RFC 3542's numbers, which Darwin's headers expose only to C code that defines `__APPLE_USE_RFC_3542`.
    static let receivePacketInfoOption: Int32 = 61
    static let packetInfoOption: Int32 = 46

    struct Received {
        let count: Int
        let from: QuicAddress
        /// The address the packet was sent to, when it is one a reply can be sent from: IPv6, not v4-mapped, not link-local.
        let to: in6_addr?
    }

    static func enable(on fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, IPPROTO_IPV6, receivePacketInfoOption, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    static func receive(_ fd: Int32, into buffer: inout [UInt8]) -> Received? {
        var storage = sockaddr_storage()
        var nameLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
        var control = [UInt8](repeating: 0, count: 64)
        var controlLength = 0
        let read = buffer.withUnsafeMutableBytes { bytes -> Int in
            var vector = iovec(iov_base: bytes.baseAddress, iov_len: bytes.count)
            return withUnsafeMutablePointer(to: &storage) { name in
                withUnsafeMutablePointer(to: &vector) { vectorPointer in
                    control.withUnsafeMutableBytes { controlBytes in
                        var message = msghdr(
                            msg_name: UnsafeMutableRawPointer(name), msg_namelen: nameLength,
                            msg_iov: vectorPointer, msg_iovlen: 1,
                            msg_control: controlBytes.baseAddress, msg_controllen: socklen_t(controlBytes.count), msg_flags: 0
                        )
                        let read = recvmsg(fd, &message, MSG_DONTWAIT)
                        nameLength = message.msg_namelen
                        controlLength = Int(message.msg_controllen)
                        return read
                    }
                }
            }
        }
        guard read > 0 else { return nil }
        let to = destination(in: control.prefix(controlLength))
        return Received(count: read, from: QuicAddress(storage: storage, length: nameLength), to: to)
    }

    static func destination(in control: ArraySlice<UInt8>) -> in6_addr? {
        let bytes = Array(control)
        var offset = 0
        while offset + headerLength <= bytes.count {
            let length = Int(readUInt32(bytes, at: offset))
            guard length >= headerLength, offset + length <= bytes.count else { return nil }
            let level = Int32(bitPattern: readUInt32(bytes, at: offset + 4))
            let type = Int32(bitPattern: readUInt32(bytes, at: offset + 8))
            if level == IPPROTO_IPV6, type == packetInfoOption, length >= headerLength + 16 {
                var address = in6_addr()
                withUnsafeMutableBytes(of: &address) { $0.copyBytes(from: bytes[(offset + headerLength)..<(offset + headerLength + 16)]) }
                return isUsableSource(address) ? address : nil
            }
            offset += (length + 3) & ~3
        }
        return nil
    }

    /// v4-mapped needs IPv4's own option, link-local an interface index: both are left to the kernel.
    static func isUsableSource(_ address: in6_addr) -> Bool {
        let bytes = withUnsafeBytes(of: address) { Array($0) }
        if bytes.allSatisfy({ $0 == 0 }) { return false }
        if bytes[0..<10].allSatisfy({ $0 == 0 }), bytes[10] == 0xff, bytes[11] == 0xff { return false }
        if bytes[0] == 0xfe, bytes[1] & 0xc0 == 0x80 { return false }
        return true
    }

    /// False when the kernel refused, as for an address this Mac no longer has; the caller sends without one.
    @discardableResult
    static func send(_ bytes: Data, to destination: QuicAddress, from source: in6_addr, through fd: Int32) -> Bool {
        var control = [UInt8](repeating: 0, count: controlLength)
        control.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: UInt32(headerLength + 20), toByteOffset: 0, as: UInt32.self)
            raw.storeBytes(of: IPPROTO_IPV6, toByteOffset: 4, as: Int32.self)
            raw.storeBytes(of: packetInfoOption, toByteOffset: 8, as: Int32.self)
            withUnsafeBytes(of: source) { address in
                for index in 0..<16 { raw[headerLength + index] = address[index] }
            }
        }
        var payload = bytes
        let sent = payload.withUnsafeMutableBytes { payloadBytes -> Int in
            var vector = iovec(iov_base: payloadBytes.baseAddress, iov_len: payloadBytes.count)
            return destination.withSockaddr { name, nameLength in
                withUnsafeMutablePointer(to: &vector) { vectorPointer in
                    control.withUnsafeMutableBytes { controlBytes in
                        var message = msghdr(
                            msg_name: UnsafeMutableRawPointer(mutating: name), msg_namelen: nameLength,
                            msg_iov: vectorPointer, msg_iovlen: 1,
                            msg_control: controlBytes.baseAddress, msg_controllen: socklen_t(controlBytes.count), msg_flags: 0
                        )
                        return sendmsg(fd, &message, 0)
                    }
                }
            }
        }
        return sent >= 0
    }

    private static func readUInt32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes[offset..<(offset + 4)].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
    }
}
