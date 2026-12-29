import Observation
import SwiftUI

/// Primary tab destinations for the Macのポケット shell.
public enum PocketTab: String, CaseIterable, Identifiable, Sendable {
    case pocket
    case tools
    case media
    case focus
    case dev

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pocket: return "ポケット"
        case .tools: return "ツール"
        case .media: return "音楽"
        case .focus: return "集中"
        case .dev: return "開発"
        }
    }

    public var systemImage: String {
        switch self {
        case .pocket: return "tray"
        case .tools: return "doc.on.clipboard"
        case .media: return "music.note"
        case .focus: return "timer"
        case .dev: return "cpu"
        }
    }

    public var subtitle: String {
        switch self {
        case .pocket: return "一時置き場・概要"
        case .tools: return "クリップボード・定型文・OCR・画像変換・PDF結合"
        case .media: return "Apple Music / Spotify"
        case .focus: return "ポモドーロ・カレンダー"
        case .dev: return "AI / IDE 連携・システム・音声"
        }
    }

    public var accentColor: Color {
        switch self {
        case .pocket: return DesignTokens.shelfMint
        case .tools: return DesignTokens.toolsCyan
        case .media: return DesignTokens.mediaPurple
        case .focus: return DesignTokens.focusAmber
        case .dev: return DesignTokens.devBlue
        }
    }

    public var shortcutDigit: Int {
        switch self {
        case .pocket: return 1
        case .tools: return 2
        case .media: return 3
        case .focus: return 4
        case .dev: return 5
        }
    }
}

/// Lightweight live snapshot shown on the resting collapsed notch bar or floating pill.
/// Strictly static at rest (no continuous animations when collapsed, Spec §1.4 & §2.8).
public struct PocketCollapsedStatus: Equatable, Sendable {
    public var focusRemainingText: String?
    public var focusProgress: Double?
    public var isFocusRunning: Bool
    public var isMediaPlaying: Bool
    public var mediaShortTitle: String?
    public var isDevRunning: Bool

    public init(
        focusRemainingText: String? = nil,
        focusProgress: Double? = nil,
        isFocusRunning: Bool = false,
        isMediaPlaying: Bool = false,
        mediaShortTitle: String? = nil,
        isDevRunning: Bool = false
    ) {
        self.focusRemainingText = focusRemainingText
        self.focusProgress = focusProgress
        self.isFocusRunning = isFocusRunning
        self.isMediaPlaying = isMediaPlaying
        self.mediaShortTitle = mediaShortTitle
        self.isDevRunning = isDevRunning
    }
}

/// Shared observable UI state for the overlay panel and tab shell.
@Observable
@MainActor
public final class PocketShellState {
    public var isExpanded: Bool = false
    public var selectedTab: PocketTab = .pocket {
        didSet {
            if selectedTab != oldValue {
                onTabChanged?(selectedTab)
            }
        }
    }
    public var isPinned: Bool = false
    public var isTextInputActive: Bool = false
    public var isPopoverOrMenuPresented: Bool = false
    public var isDraggingOverPanel: Bool = false
    public var collapsedStatus: PocketCollapsedStatus = PocketCollapsedStatus()
    public var geometry: NotchDisplayGeometry
    @ObservationIgnored public var onTabChanged: ((PocketTab) -> Void)?

    public init(geometry: NotchDisplayGeometry) {
        self.geometry = geometry
    }

    /// Spec §1.4: Never auto-collapse while pinned, editing text, presenting menus/popovers, or dragging files.
    public var shouldPreventAutoCollapse: Bool {
        isPinned || isTextInputActive || isPopoverOrMenuPresented || isDraggingOverPanel
    }

    public func selectNextTab() {
        let tabs = PocketTab.allCases
        guard let idx = tabs.firstIndex(of: selectedTab) else { return }
        selectedTab = tabs[(idx + 1) % tabs.count]
    }

    public func selectPreviousTab() {
        let tabs = PocketTab.allCases
        guard let idx = tabs.firstIndex(of: selectedTab) else { return }
        selectedTab = tabs[(idx - 1 + tabs.count) % tabs.count]
    }

    public func selectTab(shortcutDigit digit: Int) {
        if let tab = PocketTab.allCases.first(where: { $0.shortcutDigit == digit }) {
            selectedTab = tab
        }
    }
}
