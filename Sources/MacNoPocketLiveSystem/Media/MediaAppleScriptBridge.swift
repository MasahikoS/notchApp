import AppKit
import Foundation

public enum MediaBridgeError: Error, Equatable, Sendable {
    case automationPermissionDenied
    case scriptExecutionFailed(String)
}

/// Public-API-only media controller for Apple Music and Spotify via `/usr/bin/osascript` (Spec §2.7).
/// Strictly avoids private `MediaRemote.framework` (blocked by entitlement checks on macOS 15.4+).
/// Never launches Apple Music or Spotify automatically — only talks to already-running instances.
public enum MediaAppleScriptBridge {
    private static let fieldSeparator = "\u{001F}"

    @MainActor
    public static func runningSources() -> [MediaSourceApp] {
        MediaSourceApp.allCases.filter { source in
            !NSRunningApplication.runningApplications(withBundleIdentifier: source.rawValue).isEmpty
        }
    }

    nonisolated public static func fetchSnapshot(for source: MediaSourceApp) async throws -> MediaTrackSnapshot? {
        let script: String
        switch source {
        case .appleMusic:
            script = """
            tell application "Music"
                set pState to (player state as string)
                if pState is "stopped" then
                    return "STOPPED"
                end if
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                set sep to ASCII character 31
                return pState & sep & tName & sep & tArtist & sep & tAlbum & sep & (tDur as string) & sep & (tPos as string)
            end tell
            """
        case .spotify:
            script = """
            tell application "Spotify"
                set pState to (player state as string)
                if pState is "stopped" then
                    return "STOPPED"
                end if
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to (duration of current track) / 1000.0
                set tPos to player position
                set sep to ASCII character 31
                return pState & sep & tName & sep & tArtist & sep & tAlbum & sep & (tDur as string) & sep & (tPos as string)
            end tell
            """
        }

        let output = try await runOsascript(script)
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "STOPPED" {
            return nil
        }

        let parts = trimmed.components(separatedBy: fieldSeparator)
        guard parts.count >= 6 else { return nil }

        let stateStr = parts[0].lowercased()
        let isPlaying = stateStr == "playing"
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = parseLocaleDouble(parts[4]) ?? 0
        let position = parseLocaleDouble(parts[5]) ?? 0

        guard !title.isEmpty else { return nil }

        return MediaTrackSnapshot(
            source: source,
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            position: position,
            isPlaying: isPlaying,
            artworkPNGData: nil,
            sampledAt: Date()
        )
    }

    /// Best-effort local artwork fetch for Apple Music via raw artwork bytes (never makes external network requests).
    nonisolated public static func fetchAppleMusicArtworkData() async -> Data? {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("macnopocket-art-\(UUID().uuidString).dat")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let script = """
        tell application "Music"
            if (count of artworks of current track) > 0 then
                set artData to raw data of artwork 1 of current track
                set fileRef to open for access POSIX file "\(tempURL.path)" with write permission
                set eof fileRef to 0
                write artData to fileRef
                close access fileRef
                return "OK"
            end if
            return "NONE"
        end tell
        """
        guard let result = try? await runOsascript(script),
              result.trimmingCharacters(in: .whitespacesAndNewlines) == "OK",
              let data = try? Data(contentsOf: tempURL),
              !data.isEmpty else {
            return nil
        }
        return data
    }

    nonisolated public static func togglePlayPause(for source: MediaSourceApp) async throws {
        let script = """
        tell application "\(source.appleScriptAppName)"
            playpause
        end tell
        """
        _ = try await runOsascript(script)
    }

    nonisolated public static func nextTrack(for source: MediaSourceApp) async throws {
        let script = """
        tell application "\(source.appleScriptAppName)"
            next track
        end tell
        """
        _ = try await runOsascript(script)
    }

    nonisolated public static func previousTrack(for source: MediaSourceApp) async throws {
        let script = """
        tell application "\(source.appleScriptAppName)"
            previous track
        end tell
        """
        _ = try await runOsascript(script)
    }

    nonisolated public static func seek(to seconds: TimeInterval, for source: MediaSourceApp) async throws {
        let clamped = max(0, seconds)
        let formatted = String(format: "%.2f", clamped)
        let script = """
        tell application "\(source.appleScriptAppName)"
            set player position to \(formatted)
        end tell
        """
        _ = try await runOsascript(script)
    }

    nonisolated private static func runOsascript(_ script: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            try process.run()
            process.waitUntilExit()

            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let stdoutText = String(data: stdoutData, encoding: .utf8) ?? ""
            let stderrText = String(data: stderrData, encoding: .utf8) ?? ""

            if process.terminationStatus != 0 {
                if stderrText.contains("-1743")
                    || stderrText.localizedCaseInsensitiveContains("not authorized to send Apple events") {
                    throw MediaBridgeError.automationPermissionDenied
                }
                throw MediaBridgeError.scriptExecutionFailed(
                    stderrText.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
            return stdoutText
        }.value
    }

    nonisolated private static func parseLocaleDouble(_ raw: String) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }
}
