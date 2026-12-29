import AppKit
import Foundation
import SwiftUI

public enum MediaSourceApp: String, CaseIterable, Identifiable, Sendable {
    case appleMusic = "com.apple.Music"
    case spotify = "com.spotify.client"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        }
    }

    public var shortName: String {
        switch self {
        case .appleMusic: return "Music"
        case .spotify: return "Spotify"
        }
    }

    public var appleScriptAppName: String {
        switch self {
        case .appleMusic: return "Music"
        case .spotify: return "Spotify"
        }
    }

    public var systemImage: String {
        switch self {
        case .appleMusic: return "music.note"
        case .spotify: return "dot.radiowaves.left.and.right"
        }
    }

    public var badgeAccent: Color {
        switch self {
        case .appleMusic: return Color(red: 0.98, green: 0.34, blue: 0.45)
        case .spotify: return Color(red: 0.18, green: 0.84, blue: 0.45)
        }
    }
}

public enum MediaConnectionState: Equatable, Sendable {
    case idle
    case connected
    case noRunningPlayer
    case automationDenied
    case error(String)
}

public struct MediaTrackSnapshot: Equatable, Sendable {
    public let source: MediaSourceApp
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let position: TimeInterval
    public let isPlaying: Bool
    public let artworkPNGData: Data?
    public let sampledAt: Date

    public init(
        source: MediaSourceApp,
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval,
        position: TimeInterval,
        isPlaying: Bool,
        artworkPNGData: Data? = nil,
        sampledAt: Date = Date()
    ) {
        self.source = source
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration)
        self.position = min(max(0, position), max(0, duration))
        self.isPlaying = isPlaying
        self.artworkPNGData = artworkPNGData
        self.sampledAt = sampledAt
    }

    /// Interpolates current playback position from `sampledAt` while playing so the scrubber moves smoothly without tight polling.
    public func estimatedPosition(at now: Date = Date()) -> TimeInterval {
        guard isPlaying, duration > 0 else { return position }
        let elapsed = max(0, now.timeIntervalSince(sampledAt))
        return min(duration, position + elapsed)
    }

    public func progressFraction(at now: Date = Date()) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, estimatedPosition(at: now) / duration))
    }

    public static func formatTimestamp(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

/// Derives harmonious ambient glow & fallback vinyl sleeve colors deterministically from track metadata or artwork bytes.
public struct MediaPalette: Equatable, Sendable {
    public let primary: Color
    public let secondary: Color
    public let glow: Color

    public init(primary: Color, secondary: Color, glow: Color) {
        self.primary = primary
        self.secondary = secondary
        self.glow = glow
    }

    public static let defaultPurple = MediaPalette(
        primary: Color(red: 0.64, green: 0.44, blue: 0.96),
        secondary: Color(red: 0.34, green: 0.62, blue: 0.96),
        glow: Color(red: 0.58, green: 0.36, blue: 0.94)
    )

    public static func forTrack(_ track: MediaTrackSnapshot?) -> MediaPalette {
        guard let track else { return .defaultPurple }
        if let data = track.artworkPNGData, let extracted = extractDominantPalette(from: data) {
            return extracted
        }
        let seedString = "\(track.title)|\(track.artist)|\(track.album)"
        var hash: UInt64 = 5381
        for byte in seedString.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        let palettes: [MediaPalette] = [
            MediaPalette(
                primary: Color(red: 0.72, green: 0.45, blue: 0.98),
                secondary: Color(red: 0.36, green: 0.66, blue: 0.98),
                glow: Color(red: 0.64, green: 0.38, blue: 0.96)
            ),
            MediaPalette(
                primary: Color(red: 0.96, green: 0.42, blue: 0.58),
                secondary: Color(red: 0.56, green: 0.42, blue: 0.96),
                glow: Color(red: 0.92, green: 0.36, blue: 0.54)
            ),
            MediaPalette(
                primary: Color(red: 0.28, green: 0.80, blue: 0.78),
                secondary: Color(red: 0.36, green: 0.54, blue: 0.98),
                glow: Color(red: 0.24, green: 0.76, blue: 0.82)
            ),
            MediaPalette(
                primary: Color(red: 0.96, green: 0.64, blue: 0.30),
                secondary: Color(red: 0.88, green: 0.36, blue: 0.56),
                glow: Color(red: 0.94, green: 0.56, blue: 0.32)
            ),
            MediaPalette(
                primary: Color(red: 0.44, green: 0.58, blue: 0.98),
                secondary: Color(red: 0.72, green: 0.42, blue: 0.94),
                glow: Color(red: 0.44, green: 0.52, blue: 0.96)
            )
        ]
        return palettes[Int(hash % UInt64(palettes.count))]
    }

    private static func extractDominantPalette(from data: Data) -> MediaPalette? {
        guard let image = NSImage(data: data),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            return nil
        }
        let w = max(1, rep.pixelsWide)
        let h = max(1, rep.pixelsHigh)
        let stepX = max(1, w / 8)
        let stepY = max(1, h / 8)

        var rSum: Double = 0
        var gSum: Double = 0
        var bSum: Double = 0
        var count: Double = 0

        for y in stride(from: 0, to: h, by: stepY) {
            for x in stride(from: 0, to: w, by: stepX) {
                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    rSum += Double(c.redComponent)
                    gSum += Double(c.greenComponent)
                    bSum += Double(c.blueComponent)
                    count += 1
                }
            }
        }
        guard count > 0 else { return nil }
        let r = min(1.0, max(0.22, (rSum / count) * 1.15))
        let g = min(1.0, max(0.22, (gSum / count) * 1.15))
        let b = min(1.0, max(0.28, (bSum / count) * 1.15))
        let primary = Color(red: r, green: g, blue: b)
        let secondary = Color(red: min(1, r * 0.75 + 0.18), green: min(1, g * 0.8 + 0.16), blue: min(1, b * 0.9 + 0.22))
        return MediaPalette(primary: primary, secondary: secondary, glow: primary)
    }
}
