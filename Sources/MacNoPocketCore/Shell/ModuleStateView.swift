import AppKit
import SwiftUI

/// Explicit 4-state model required across all Macのポケット modules (Spec §1.5).
public enum ModuleViewState: Equatable, Sendable {
    case empty
    case loading
    case error
    case permissionDenied
}

/// Reusable state panel supporting Empty / Loading / Error / Permission Denied.
public struct ModuleStateView: View {
    public let state: ModuleViewState
    public let title: String
    public let message: String
    public let systemImage: String
    public let accentColor: Color
    public let actionTitle: String?
    public let settingsURL: URL?
    public let action: (() -> Void)?

    public init(
        state: ModuleViewState,
        title: String,
        message: String,
        systemImage: String,
        accentColor: Color,
        actionTitle: String? = nil,
        settingsURL: URL? = nil,
        action: (() -> Void)? = nil
    ) {
        self.state = state
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.accentColor = accentColor
        self.actionTitle = actionTitle
        self.settingsURL = settingsURL
        self.action = action
    }

    public var body: some View {
        VStack(spacing: DesignTokens.s12) {
            stateIcon
            VStack(spacing: DesignTokens.s4) {
                Text(title)
                    .font(DesignTokens.titleFont)
                    .foregroundStyle(DesignTokens.primaryText)
                Text(message)
                    .font(DesignTokens.bodyFont)
                    .lineSpacing(DesignTokens.bodyLineSpacing)
                    .foregroundStyle(DesignTokens.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            if let settingsURL, state == .permissionDenied {
                Button {
                    NSWorkspace.shared.open(settingsURL)
                } label: {
                    Label("システム設定を開く", systemImage: "gearshape")
                        .font(DesignTokens.captionFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("システム設定を開く")
                .accessibilityHint("この機能に必要な権限を許可するための設定画面を開きます")
            } else if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(accentColor)
            }
        }
        .padding(DesignTokens.s24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)。\(message)")
    }

    @ViewBuilder
    private var stateIcon: some View {
        switch state {
        case .loading:
            ProgressView()
                .controlSize(.regular)
                .tint(accentColor)
        case .error:
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(DesignTokens.errorRed)
        case .permissionDenied:
            Image(systemName: "lock.shield")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(DesignTokens.errorRed)
        case .empty:
            Image(systemName: systemImage)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(accentColor)
        }
    }
}
