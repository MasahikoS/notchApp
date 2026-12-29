import Foundation

public enum ClipboardItemKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case text
    case image
    case file

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .text: return "テキスト"
        case .image: return "画像"
        case .file: return "ファイル"
        }
    }

    public var systemImage: String {
        switch self {
        case .text: return "doc.text"
        case .image: return "photo"
        case .file: return "doc"
        }
    }
}

public enum ClipboardAccessState: Equatable, Sendable {
    case disabledByUser
    case available
    case ask
    case denied

    public var localizedLabel: String {
        switch self {
        case .disabledByUser: return "記録 OFF（ユーザー未有効化）"
        case .available: return "許可済み（または macOS 15.3 以前）"
        case .ask: return "毎回確認（システム設定で制御）"
        case .denied: return "アクセス拒否（常に拒否）"
        }
    }
}

public struct ClipboardEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let kind: ClipboardItemKind
    public let textContent: String?
    public let imageFilename: String?
    public let imagePixelWidth: Int?
    public let imagePixelHeight: Int?
    public let filePaths: [String]
    public let sourceAppBundleID: String?
    public let createdAt: Date
    public var isPinned: Bool

    public init(
        id: UUID = UUID(),
        kind: ClipboardItemKind,
        textContent: String? = nil,
        imageFilename: String? = nil,
        imagePixelWidth: Int? = nil,
        imagePixelHeight: Int? = nil,
        filePaths: [String] = [],
        sourceAppBundleID: String? = nil,
        createdAt: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.textContent = textContent
        self.imageFilename = imageFilename
        self.imagePixelWidth = imagePixelWidth
        self.imagePixelHeight = imagePixelHeight
        self.filePaths = filePaths
        self.sourceAppBundleID = sourceAppBundleID
        self.createdAt = createdAt
        self.isPinned = isPinned
    }

    public var formattedImageDimensions: String? {
        guard let w = imagePixelWidth, let h = imagePixelHeight, w > 0, h > 0 else {
            return nil
        }
        return "\(w)×\(h)"
    }

    public var formattedCaptureTime: String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: createdAt)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        return String(format: "%02d:%02d", hour, minute)
    }

    public var summaryText: String {
        switch kind {
        case .text:
            return (textContent ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
        case .image:
            return "画像"
        case .file:
            if filePaths.count == 1, let first = filePaths.first {
                return URL(fileURLWithPath: first).lastPathComponent
            }
            return "\(filePaths.count) 件のファイル参照"
        }
    }
}

public struct ClipboardSettings: Codable, Equatable, Sendable {
    /// Strictly opt-in: ZERO clipboard reads or polling on launch until the user enables this.
    public var isRecordingEnabled: Bool
    public var maxItemCount: Int
    public var retentionDays: Int
    public var excludedBundleIDs: [String]

    public static let defaultExcludedBundleIDs: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.apple.keychainaccess",
        "com.apple.Passwords",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc"
    ]

    public init(
        isRecordingEnabled: Bool = false,
        maxItemCount: Int = 100,
        retentionDays: Int = 14,
        excludedBundleIDs: [String] = ClipboardSettings.defaultExcludedBundleIDs
    ) {
        self.isRecordingEnabled = isRecordingEnabled
        self.maxItemCount = maxItemCount
        self.retentionDays = retentionDays
        self.excludedBundleIDs = excludedBundleIDs
    }
}
