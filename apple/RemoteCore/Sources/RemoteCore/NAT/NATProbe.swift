import Darwin
import Foundation

/// Asks two public STUN servers, run by different companies so their addresses differ, where one UDP socket appears to come from, and classifies the NAT from the answers. Costs two small packets each way; nothing about the session is sent.
public enum NATProbe {
    static let servers: [(host: String, port: UInt16)] = [("stun.l.google.com", 19302), ("stun.cloudflare.com", 3478)]

    public static func run(timeout: TimeInterval = 1.5) async -> NATMapping {
        await Task.detached(priority: .utility) { runBlocking(timeout: timeout) }.value
    }

    static func runBlocking(timeout: TimeInterval) -> NATMapping {
        ask(servers.compactMap { resolveIPv4(host: $0.host, port: $0.port) }, timeout: timeout)
    }

    /// One socket asks each of `destinations` in turn.
    static func ask(_ destinations: [sockaddr_in], timeout: TimeInterval) -> NATMapping {
        guard !destinations.isEmpty else { return .unknown }
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return .unknown }
        defer { close(fd) }
        var wait = timeval(tv_sec: Int(timeout), tv_usec: Int32((timeout - Double(Int(timeout))) * 1_000_000))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))

        var answers: [(host: String, port: UInt16)?] = []
        for destination in destinations {
            let transactionID = Data((0..<12).map { _ in UInt8.random(in: 0...255) })
            let request = STUNMessage.request(transactionID: transactionID)
            var target = destination
            let sent = request.withUnsafeBytes { buffer in
                withUnsafePointer(to: &target) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(fd, buffer.baseAddress, buffer.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            if sent < 0, errno == ENETUNREACH || errno == EHOSTUNREACH || errno == EADDRNOTAVAIL { return .noIPv4 }
            answers.append(receiveAnswer(on: fd, transactionID: transactionID))
        }
        let own = Set(HostCandidates.interfaceAddresses().map(\.host))
        return NATMapping.classify(answers: answers, ownAddresses: own)
    }

    /// Reads until the matching answer or the socket's timeout; a stray packet does not end the wait.
    private static func receiveAnswer(on fd: Int32, transactionID: Data) -> (host: String, port: UInt16)? {
        var buffer = [UInt8](repeating: 0, count: 576)
        for _ in 0..<4 {
            let read = recv(fd, &buffer, buffer.count, 0)
            guard read > 0 else { return nil }
            if let answer = STUNMessage.mappedAddress(in: Data(buffer[0..<read]), transactionID: transactionID) { return answer }
        }
        return nil
    }

    private static func resolveIPv4(host: String, port: UInt16) -> sockaddr_in? {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_DGRAM
        var info: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &info) == 0, let first = info, let address = first.pointee.ai_addr else { return nil }
        defer { freeaddrinfo(info) }
        var result = sockaddr_in()
        memcpy(&result, address, MemoryLayout<sockaddr_in>.size)
        return result
    }
}
