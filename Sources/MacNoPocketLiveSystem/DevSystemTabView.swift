import MacNoPocketCore
import SwiftUI

public enum DevSystemSubTab: String, CaseIterable, Identifiable, Sendable {
    case devStatus
    case system
    case voice

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .devStatus: return "AI / IDE"
        case .system: return "システム"
        case .voice: return "音声・翻訳"
        }
    }

    public var systemImage: String {
        switch self {
        case .devStatus: return "terminal"
        case .system: return "speaker.wave.2"
        case .voice: return "mic"
        }
    }
}

/// Tab 5 (`開発`) container switching between local AI/IDE DevStatus, System (Battery/Audio), and Voice/Translation.
public struct DevSystemTabView: View {
    @Bindable public var coordinator: LiveSystemCoordinator
    public let shellState: PocketShellState
    public let increaseContrast: Bool

    public init(
        coordinator: LiveSystemCoordinator,
        shellState: PocketShellState,
        increaseContrast: Bool
    ) {
        self.coordinator = coordinator
        self.shellState = shellState
        self.increaseContrast = increaseContrast
    }

    public var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: DesignTokens.s4) {
                ForEach(DevSystemSubTab.allCases) { sub in
                    let isSelected = coordinator.activeDevSubTab == sub
                    Button {
                        coordinator.activeDevSubTab = sub
                        coordinator.triggerFeedback()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: sub.systemImage)
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            Text(sub.title)
                                .font(DesignTokens.microFont)
                        }
                        .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(isSelected ? DesignTokens.devBlue.opacity(0.28) : Color.white.opacity(0.05))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? DesignTokens.devBlue.opacity(0.45) : Color.clear,
                                    lineWidth: 0.6
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            Group {
                switch coordinator.activeDevSubTab {
                case .devStatus:
                    DevStatusModuleView(
                        store: coordinator.devStatus,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                case .system:
                    SystemStatusModuleView(
                        store: coordinator.systemStatus,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                case .voice:
                    VoiceModuleView(
                        store: coordinator.voice,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .concentricCardSurface(increaseContrast: increaseContrast)
        }
    }
}
