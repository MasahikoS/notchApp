import Darwin
import Foundation
import MacNoPocketCore
import Observation
import SwiftUI

public enum DevActivityState: String, Codable, Equatable, Sendable {
    case started
    case running
    case idle
    case completed
    case error

    public var localizedLabel: String {
        switch self {
        case .started, .running: return "実行中"
        case .idle: return "待機中"
        case .completed: return "完了"
        case .error: return "エラー"
        }
    }

    public var accentColor: Color {
        switch self {
        case .started, .running: return DesignTokens.devBlue
        case .idle: return DesignTokens.secondaryText
        case .completed: return DesignTokens.shelfMint
        case .error: return DesignTokens.errorRed
        }
    }

    public var isActive: Bool {
        self == .started || self == .running
    }
}

/// Strict local-only payload for AI/IDE status integration (Spec §2.10).
/// Intentionally omits fabricated token/cost/quota fields: only explicit real fields are modeled.
public struct DevStatusEvent: Equatable, Sendable {
    public let state: DevActivityState
    public let source: String?
    public let title: String?
    public let message: String?
    public let progress: Double?
    public let updatedAt: Date

    public init(
        state: DevActivityState,
        source: String? = nil,
        title: String? = nil,
        message: String? = nil,
        progress: Double? = nil,
        updatedAt: Date = Date()
    ) {
        self.state = state
        self.source = source?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.title = title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.message = message?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        if let progress {
            self.progress = min(100, max(0, progress))
        } else {
            self.progress = nil
        }
        self.updatedAt = updatedAt
    }

    public var formattedUpdateTime: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: updatedAt)
    }
}

public enum DevStatusParseError: Error, Equatable, Sendable {
    case payloadTooLarge
    case invalidUTF8
    case invalidJSON
    case unsupportedState
}

public enum DevStatusParser {
    /// Strict 64 KB cap per Spec §2.10.
    public static let maxPayloadBytes = 64 * 1024

    private struct RawPayload: Decodable {
        let state: String
        let source: String?
        let title: String?
        let message: String?
        let progress: Double?
    }

    nonisolated public static func parse(_ data: Data, receivedAt: Date = Date()) throws -> DevStatusEvent {
        guard data.count <= maxPayloadBytes else {
            throw DevStatusParseError.payloadTooLarge
        }
        guard let utf8String = String(data: data, encoding: .utf8) else {
            throw DevStatusParseError.invalidUTF8
        }
        let trimmed = utf8String.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cleanData = trimmed.data(using: .utf8), !cleanData.isEmpty else {
            throw DevStatusParseError.invalidJSON
        }

        let decoded: RawPayload
        do {
            decoded = try JSONDecoder().decode(RawPayload.self, from: cleanData)
        } catch {
            throw DevStatusParseError.invalidJSON
        }

        guard let state = DevActivityState(rawValue: decoded.state.lowercased()) else {
            throw DevStatusParseError.unsupportedState
        }

        return DevStatusEvent(
            state: state,
            source: decoded.source,
            title: decoded.title,
            message: decoded.message,
            progress: decoded.progress,
            updatedAt: receivedAt
        )
    }
}

/// Event-driven Unix Domain Socket server (`0700` parent dir, `0600` socket, 0% idle CPU via DispatchSource).
public final class DevStatusSocketServer: @unchecked Sendable {
    public let socketPath: String
    private let onEvent: @Sendable (DevStatusEvent) -> Void
    private let queue = DispatchQueue(label: "jp.masahikos.MacNoPocket.DevStatusSocket", qos: .utility)

    private var serverFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private let lock = NSLock()

    public init(socketPath: String, onEvent: @escaping @Sendable (DevStatusEvent) -> Void) {
        self.socketPath = socketPath
        self.onEvent = onEvent
    }

    deinit {
        stop()
    }

    @discardableResult
    public func start() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard serverFD == -1 else { return true }

        let parentURL = URL(fileURLWithPath: socketPath).deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: parentURL.path)
        } catch {
            return false
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8CString)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count <= maxLen else {
            return false
        }

        unlink(socketPath)

        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }

        // Set non-blocking for DispatchSource accept
        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }

        withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
            rawBuf.copyBytes(from: pathBytes.map { UInt8(bitPattern: $0) })
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            Darwin.close(fd)
            return false
        }

        // Restrict socket strictly to current user (0600, Spec §2.10).
        chmod(socketPath, mode_t(0o600))

        guard Darwin.listen(fd, 8) == 0 else {
            Darwin.close(fd)
            unlink(socketPath)
            return false
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        let callback = onEvent
        source.setEventHandler { [weak self] in
            self?.drainConnections(fd: fd, callback: callback)
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        source.resume()

        self.serverFD = fd
        self.acceptSource = source
        return true
    }

    public func stop() {
        lock.lock()
        let source = acceptSource
        let fd = serverFD
        acceptSource = nil
        serverFD = -1
        lock.unlock()

        if let source {
            source.cancel()
        } else if fd >= 0 {
            Darwin.close(fd)
        }
        unlink(socketPath)
    }

    private func drainConnections(fd: Int32, callback: @escaping @Sendable (DevStatusEvent) -> Void) {
        while true {
            var clientAddr = sockaddr_un()
            var clientLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    Darwin.accept(fd, sockPtr, &clientLen)
                }
            }
            if clientFD < 0 {
                break
            }

            // Apply short read timeout so a misbehaving sender cannot stall the utility queue.
            var tv = timeval(tv_sec: 1, tv_usec: 0)
            setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            var buffer = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            var exceeded = false
            let maxAllowed = DevStatusParser.maxPayloadBytes

            while true {
                let bytesRead = Darwin.read(clientFD, &chunk, chunk.count)
                if bytesRead > 0 {
                    if buffer.count + bytesRead > maxAllowed {
                        exceeded = true
                        break
                    }
                    buffer.append(contentsOf: chunk[0..<bytesRead])
                } else {
                    break
                }
            }
            Darwin.close(clientFD)

            guard !exceeded, !buffer.isEmpty else { continue }
            if let event = try? DevStatusParser.parse(buffer) {
                callback(event)
            }
        }
    }
}

/// Manages local Unix Domain Socket + JSON file status integration for AI / IDE tools (Spec §2.10).
@Observable
@MainActor
public final class DevStatusStore {
    public private(set) var currentEvent: DevStatusEvent?
    public private(set) var recentEvents: [DevStatusEvent] = []
    public private(set) var isListening: Bool = false
    public let socketPath: String
    public let jsonWatchPath: String

    @ObservationIgnored public var onActiveChanged: ((Bool) -> Void)?
    @ObservationIgnored nonisolated(unsafe) private var socketServer: DevStatusSocketServer?
    @ObservationIgnored private var lastJSONModDate: Date?

    public init(baseDirectory: URL? = nil, autoStartServer: Bool = true) {
        let dir: URL
        if let baseDirectory {
            dir = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            dir = appSupport.appendingPathComponent("MacNoPocket", isDirectory: true)
        }
        self.socketPath = dir.appendingPathComponent("status.sock").path
        self.jsonWatchPath = dir.appendingPathComponent("status.json").path

        if autoStartServer {
            startListening()
            reloadJSONFileIfPresent()
        }
    }

    deinit {
        socketServer?.stop()
    }

    public func startListening() {
        guard socketServer == nil else { return }
        let server = DevStatusSocketServer(socketPath: socketPath) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.ingest(event)
            }
        }
        if server.start() {
            socketServer = server
            isListening = true
        }
    }

    public func stopListening() {
        socketServer?.stop()
        socketServer = nil
        isListening = false
    }

    public func reloadJSONFileIfPresent() {
        let url = URL(fileURLWithPath: jsonWatchPath)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modDate = attrs?[.modificationDate] as? Date
        if let modDate, modDate == lastJSONModDate { return }
        if let data = try? Data(contentsOf: url),
           let event = try? DevStatusParser.parse(data) {
            lastJSONModDate = modDate
            ingest(event)
        }
    }

    public func ingest(_ event: DevStatusEvent) {
        currentEvent = event
        recentEvents.insert(event, at: 0)
        if recentEvents.count > 12 {
            recentEvents = Array(recentEvents.prefix(12))
        }
        onActiveChanged?(event.state.isActive)
    }

    public func clear() {
        currentEvent = nil
        recentEvents.removeAll()
        onActiveChanged?(false)
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
