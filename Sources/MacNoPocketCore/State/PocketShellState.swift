import Observation
import SwiftUI

/// First-class customizable tab destinations for the Macのポケット Dynamic Island shell.
/// Defaults strictly to the 5 core tabs (`defaultVisibleTabs`); all other features are opt-in in Settings.
public enum PocketTab: String, CaseIterable, Codable, Identifiable, Sendable {
    case shelf
    case media
    case pdfMerger
    case imageConverter
    case clipboard
    case snippets
    case ocr
    case focus
    case calendar
    case devStatus
    case system
    case voice
    case weather
    case cacheWatch

    /// Default 5 tabs displayed on first launch.
    public static let defaultVisibleTabs: [PocketTab] = [
        .shelf,
        .media,
        .pdfMerger,
        .imageConverter,
        .clipboard
    ]

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .shelf: return "一時置き場"
        case .media: return "音楽"
        case .pdfMerger: return "PDF 結合"
        case .imageConverter: return "画像変換"
        case .clipboard: return "クリップボード履歴"
        case .snippets: return "定型文"
        case .ocr: return "OCR"
        case .focus: return "集中（ポモドーロ）"
        case .calendar: return "カレンダー"
        case .devStatus: return "開発連携（AI / IDE）"
        case .system: return "システム"
        case .voice: return "音声・翻訳"
        case .weather: return "天気"
        case .cacheWatch: return "キャッシュ見張り番"
        }
    }

    /// Compact label used inside the single-row Dynamic Island tab bar.
    public var shortTitle: String {
        switch self {
        case .shelf: return "一時置き場"
        case .media: return "音楽"
        case .pdfMerger: return "PDF結合"
        case .imageConverter: return "画像変換"
        case .clipboard: return "履歴"
        case .snippets: return "定型文"
        case .ocr: return "OCR"
        case .focus: return "集中"
        case .calendar: return "予定"
        case .devStatus: return "開発"
        case .system: return "システム"
        case .voice: return "音声"
        case .weather: return "天気"
        case .cacheWatch: return "容量"
        }
    }

    public var systemImage: String {
        switch self {
        case .shelf: return "tray.and.arrow.down"
        case .media: return "music.note"
        case .pdfMerger: return "doc.on.doc"
        case .imageConverter: return "photo"
        case .clipboard: return "clipboard"
        case .snippets: return "doc.text"
        case .ocr: return "text.viewfinder"
        case .focus: return "timer"
        case .calendar: return "calendar"
        case .devStatus: return "terminal"
        case .system: return "speaker.wave.2"
        case .voice: return "mic"
        case .weather: return "cloud.sun"
        case .cacheWatch: return "internaldrive"
        }
    }

    public var selectedSystemImage: String {
        switch self {
        case .shelf: return "tray.and.arrow.down.fill"
        case .media: return "music.note"
        case .pdfMerger: return "doc.on.doc.fill"
        case .imageConverter: return "photo.fill"
        case .clipboard: return "clipboard.fill"
        case .snippets: return "doc.text.fill"
        case .ocr: return "text.viewfinder"
        case .focus: return "timer"
        case .calendar: return "calendar"
        case .devStatus: return "terminal.fill"
        case .system: return "speaker.wave.2.fill"
        case .voice: return "mic.fill"
        case .weather: return "cloud.sun.fill"
        case .cacheWatch: return "internaldrive.fill"
        }
    }

    public var subtitle: String {
        switch self {
        case .shelf: return "参照専用のファイル一時置き場"
        case .media: return "Apple Music / Spotify 公開 API 制御"
        case .pdfMerger: return "PDF・画像を結合して別名保存"
        case .imageConverter: return "PNG / JPEG / HEIC / TIFF 一括変換"
        case .clipboard: return "ローカル履歴検索・ピン留め（初期 OFF）"
        case .snippets: return "定型文・プレースホルダ展開"
        case .ocr: return "Vision 端末内文字認識"
        case .focus: return "スリープ耐性ポモドーロタイマー"
        case .calendar: return "EventKit 次の予定・会議リンク"
        case .devStatus: return "ローカル Unix Socket / JSON 連携"
        case .system: return "バッテリー・音声出力デバイス"
        case .voice: return "端末内文字起こし・ローカル翻訳"
        case .weather: return "Open-Meteo 天気表示（初期 OFF）"
        case .cacheWatch: return "ストレージ空き容量と安全なキャッシュ掃除"
        }
    }

    public var accentColor: Color {
        switch self {
        case .shelf: return DesignTokens.shelfMint
        case .media: return DesignTokens.mediaPurple
        case .pdfMerger, .imageConverter, .clipboard, .snippets, .ocr, .weather, .cacheWatch:
            return DesignTokens.toolsCyan
        case .focus: return DesignTokens.focusAmber
        case .calendar, .devStatus, .system, .voice:
            return DesignTokens.devBlue
        }
    }
}

/// Shared observable UI state for the single-instance overlay panel and staggered shell transitions.
@Observable
@MainActor
public final class PocketShellState {
    /// Logical expansion state (used for hit-testing, polling, and lifecycle callbacks).
    public var isExpanded: Bool = false

    /// Keeps the opaque black shell visible throughout the entire expand & collapse morph,
    /// hiding it cleanly only after retraction settles into the physical notch.
    public var isShellVisible: Bool = false

    /// Staggered outer black silhouette morph state (expands first, retracts after content dissolves).
    public var isShellExpanded: Bool = false

    /// Tracks transition direction so inner content applies opening (scale 0.94/blur 5/y -6)
    /// vs closing (scale 0.97/blur 4/y -2) styling cleanly.
    public var isExpandingMotion: Bool = true

    /// Staggered inner content visibility state (reveals after `contentRevealDelay`, dissolves first on collapse).
    public var isContentVisible: Bool = false

    public var visibleTabs: [PocketTab] = PocketTab.defaultVisibleTabs {
        didSet {
            if !visibleTabs.isEmpty && !visibleTabs.contains(selectedTab) {
                selectedTab = visibleTabs[0]
            }
        }
    }

    public var selectedTab: PocketTab = .shelf {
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
    public var isInlinePreviewPresented: Bool = false
    public var isSuspendedForModalPanel: Bool = false
    public var geometry: NotchDisplayGeometry
    @ObservationIgnored public var onTabChanged: ((PocketTab) -> Void)?
    @ObservationIgnored public var onBeginModalPanelSuspension: (() -> Bool)?
    @ObservationIgnored public var onEndModalPanelSuspension: ((Bool, PocketTab?) -> Void)?
    @ObservationIgnored public var onSpaceKeyPressed: (() -> Bool)?
    @ObservationIgnored public var onEscapeKeyPressed: (() -> Bool)?

    public init(
        geometry: NotchDisplayGeometry,
        visibleTabs: [PocketTab] = PocketTab.defaultVisibleTabs
    ) {
        self.geometry = geometry
        let effectiveTabs = visibleTabs.isEmpty ? PocketTab.defaultVisibleTabs : visibleTabs
        self.visibleTabs = effectiveTabs
        self.selectedTab = effectiveTabs[0]
    }

    /// Sets logical, shell, and content states synchronously for deterministic preview rendering.
    public func setExpandedImmediatelyForPreview(_ expanded: Bool) {
        isExpanded = expanded
        isShellVisible = expanded
        isShellExpanded = expanded
        isExpandingMotion = expanded
        isContentVisible = expanded
    }

    /// Spec §1.4: Never auto-collapse while pinned, editing text, presenting menus/popovers, dragging files, or previewing inline.
    public var shouldPreventAutoCollapse: Bool {
        isPinned || isTextInputActive || isPopoverOrMenuPresented || isDraggingOverPanel || isInlinePreviewPresented
    }

    public func selectNextTab() {
        let tabs = visibleTabs
        guard !tabs.isEmpty, let idx = tabs.firstIndex(of: selectedTab) else { return }
        selectedTab = tabs[(idx + 1) % tabs.count]
    }

    public func selectPreviousTab() {
        let tabs = visibleTabs
        guard !tabs.isEmpty, let idx = tabs.firstIndex(of: selectedTab) else { return }
        selectedTab = tabs[(idx - 1 + tabs.count) % tabs.count]
    }

    /// Selects the 1-based tab index within `visibleTabs` (`⌘1`…`⌘9`).
    public func selectTab(shortcutDigit digit: Int) {
        let tabs = visibleTabs
        let index = digit - 1
        guard index >= 0, index < tabs.count else { return }
        selectedTab = tabs[index]
    }
}
