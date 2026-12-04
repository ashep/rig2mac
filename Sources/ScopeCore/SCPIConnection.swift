import Foundation
import Network

public enum SCPIError: Error, LocalizedError, Equatable {
    case timeout
    case closed
    case connectionFailed(String)
    case badResponse(String)

    public var errorDescription: String? {
        switch self {
        case .timeout: return "The scope did not respond in time"
        case .closed: return "The scope closed the connection"
        case .connectionFailed(let why): return "Could not connect: \(why)"
        case .badResponse(let text): return "Unexpected reply from the scope: \(text.prefix(80))"
        }
    }
}

/// Parses an IEEE 488.2 binary block: #<N><length in N digits><data>
public enum TMCBlock {
    public enum Result: Equatable {
        /// The buffer needs this many bytes in total.
        case needMore(Int)
        case complete(payload: [UInt8], consumed: Int)
        case invalid
    }

    public static func parse(_ buffer: [UInt8]) -> Result {
        guard buffer.count >= 2 else { return .needMore(2) }
        guard buffer[0] == UInt8(ascii: "#") else { return .invalid }
        let d = buffer[1]
        guard d >= UInt8(ascii: "1"), d <= UInt8(ascii: "9") else { return .invalid }
        let n = Int(d - UInt8(ascii: "0"))
        guard buffer.count >= 2 + n else { return .needMore(2 + n) }
        guard let length = Int(String(decoding: buffer[2..<(2 + n)], as: UTF8.self)) else { return .invalid }
        let total = 2 + n + length
        guard buffer.count >= total else { return .needMore(total) }
        return .complete(payload: Array(buffer[(2 + n)..<total]), consumed: total)
    }
}

private final class Flag: @unchecked Sendable {
    var value = false
}

/// SCPI over TCP (port 5555 on Rigol DS1000Z). Replies end with '\n'.
public actor SCPIConnection {
    public let host: String
    public let port: UInt16
    public let timeout: TimeInterval

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "rig2mac.scpi")
    private var buffer: [UInt8] = []
    /// After a binary block the scope sends '\n', which must be skipped.
    private var expectTerminator = false

    public init(host: String, port: UInt16 = 5555, timeout: TimeInterval = 4) {
        self.host = host
        self.port = port
        self.timeout = timeout
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = Int(timeout.rounded(.up))
        connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: port) ?? 5555,
            using: NWParameters(tls: nil, tcp: tcp))
    }

    public func open() async throws {
        let conn = connection
        let queue = self.queue
        let timeout = self.timeout
        let done = Flag()
        let timedOut = Flag()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            // All handlers run on `queue`, so the flags need no locks.
            @Sendable func finish(_ result: Result<Void, Error>) {
                guard !done.value else { return }
                done.value = true
                cont.resume(with: result)
            }
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(.success(()))
                case .failed(let error):
                    finish(.failure(SCPIError.connectionFailed(error.localizedDescription)))
                case .waiting(let error):
                    // TCP: host unreachable or port closed — do not wait forever.
                    finish(.failure(SCPIError.connectionFailed(error.localizedDescription)))
                    conn.cancel()
                case .cancelled:
                    finish(.failure(timedOut.value ? SCPIError.timeout : SCPIError.closed))
                default:
                    break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                if !done.value {
                    timedOut.value = true
                    conn.cancel()
                }
            }
        }
    }

    public func close() {
        connection.cancel()
    }

    public func write(_ command: String) async throws {
        var data = Data(command.utf8)
        data.append(0x0A)
        let conn = connection
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: data, completion: .contentProcessed { error in
                if let error {
                    cont.resume(throwing: SCPIError.connectionFailed(error.localizedDescription))
                } else {
                    cont.resume()
                }
            })
        }
    }

    /// Query with a text reply.
    public func query(_ command: String) async throws -> String {
        try await write(command)
        try await skipTerminator()
        return try await readLine()
    }

    /// Query with a binary reply (#9000001200...).
    public func queryBlock(_ command: String) async throws -> [UInt8] {
        try await write(command)
        try await skipTerminator()
        while true {
            switch TMCBlock.parse(buffer) {
            case .needMore:
                try await receiveMore()
            case .complete(let payload, let consumed):
                buffer.removeFirst(consumed)
                expectTerminator = true
                if !buffer.isEmpty { try await skipTerminator() }
                return payload
            case .invalid:
                // The scope most likely replied with text (an error) — read the whole line.
                let line = try await readLine()
                throw SCPIError.badResponse(line)
            }
        }
    }

    // MARK: - Reading

    private func skipTerminator() async throws {
        guard expectTerminator else { return }
        if buffer.isEmpty { try await receiveMore() }
        if buffer.first == 0x0A { buffer.removeFirst() }
        expectTerminator = false
    }

    private func readLine() async throws -> String {
        while true {
            if let end = buffer.firstIndex(of: 0x0A) {
                let line = String(decoding: buffer[..<end], as: UTF8.self)
                buffer.removeFirst(end + 1)
                return line.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            try await receiveMore()
        }
    }

    private func receiveMore() async throws {
        let conn = connection
        let timedOut = Flag()
        // Network.framework has no receive timeout: when time runs out
        // we cancel the connection, and the pending receive fails.
        let timer = DispatchWorkItem {
            timedOut.value = true
            conn.cancel()
        }
        queue.asyncAfter(deadline: .now() + timeout, execute: timer)
        defer { timer.cancel() }
        do {
            let chunk: Data = try await withCheckedThrowingContinuation { cont in
                conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { data, _, isComplete, error in
                    if let data, !data.isEmpty {
                        cont.resume(returning: data)
                    } else if let error {
                        cont.resume(throwing: error)
                    } else if isComplete {
                        cont.resume(throwing: SCPIError.closed)
                    } else {
                        cont.resume(returning: Data())
                    }
                }
            }
            buffer.append(contentsOf: chunk)
        } catch {
            if timedOut.value { throw SCPIError.timeout }
            if let e = error as? SCPIError { throw e }
            throw SCPIError.connectionFailed(error.localizedDescription)
        }
    }
}
