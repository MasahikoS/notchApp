import AppKit
import SwiftUI

/// Explicit 4-state model required across all Macのポケット modules.
public enum ModuleViewState: Equatable, Sendable {
    case empty
    case loading
    case error
    case permissionDenied
}

/// Reusable state panel supporting Empty / Loading / Error / Permission Denied.
/// Fixed icon dimensions and compact spacing guarantee identical vertical alignment across all tabs.
public struct ModuleStateView: View {
    public let state: ModuleViewState
    public let title: String
    public let message: String
    public let systemImage: String
    public let accentColor: Color
    public let actionTitle: String?
    public let settingsURL: URL?
    public let isDragHighlighted: Bool
    public let action: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        state: ModuleViewState,
        title: String,
        message: String,
        systemImage: String,
        accentColor: Color,
        actionTitle: String? = nil,
        settingsURL: URL? = nil,
        isDragHighlighted: Bool = false,
        action: (() -> Void)? = nil
    ) {
        self.state = state
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.accentColor = accentColor
        self.actionTitle = actionTitle
        self.settingsURL = settingsURL
        self.isDragHighlighted = isDragHighlighted
        self.action = action
    }

    public var body: some View {
        VStack(spacing: DesignTokens.s8) {
            stateIcon
                .frame(width: 24, height: 24)

            VStack(spacing: DesignTokens.s4) {
                Text(title)
                    .font(DesignTokens.titleFont)
                    .foregroundStyle(isDragHighlighted ? accentColor : DesignTokens.primaryText)
                    .lineLimit(1)
                Text(message)
                    .font(DesignTokens.captionFont)
                    .lineSpacing(2)
                    .foregroundStyle(DesignTokens.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 420)
            }

            if let settingsURL, state == .permissionDenied {
                Button {
                    NSWorkspace.shared.open(settingsURL)
                } label: {
                    Label("システム設定を開く", systemImage: "gearshape")
                }
                .buttonStyle(PocketToolbarButtonStyle())
                .accessibilityLabel("システム設定を開く")
                .accessibilityHint("この機能に必要な権限を許可するための設定画面を開きます")
            } else if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PocketAccentButtonStyle(accent: accentColor, compact: true))
            }
        }
        .padding(.horizontal, DesignTokens.s16)
        .padding(.vertical, DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isDragHighlighted)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)。\(message)")
    }

    @ViewBuilder
    private var stateIcon: some View {
        switch state {
        case .loading:
            ProgressView()
                .controlSize(.small)
                .tint(accentColor)
        case .error:
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(DesignTokens.errorRed)
        case .permissionDenied:
            Image(systemName: "lock.shield")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(DesignTokens.errorRed)
        case .empty:
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(isDragHighlighted ? accentColor : DesignTokens.secondaryText)
                .scaleEffect(isDragHighlighted && !reduceMotion ? 1.06 : 1.0)
        }
    }
}
