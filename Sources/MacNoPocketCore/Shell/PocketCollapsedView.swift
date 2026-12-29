import SwiftUI

/// Resting state inside the collapsed trigger zone.
/// - Physical notched displays: completely invisible (zero dots, waveform, timer, or chrome).
/// - Non-notched displays: optional minimal 56x4pt handle inside the OS menu bar, or completely hidden.
public struct PocketCollapsedView: View {
    public let geometry: NotchDisplayGeometry
    public let nonNotchedStyle: NonNotchedCollapsedStyle

    public init(
        geometry: NotchDisplayGeometry,
        nonNotchedStyle: NonNotchedCollapsedStyle = .minimalHandle
    ) {
        self.geometry = geometry
        self.nonNotchedStyle = nonNotchedStyle
    }

    public var body: some View {
        if geometry.isNotched {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
        } else {
            switch nonNotchedStyle {
            case .minimalHandle:
                Capsule()
                    .fill(Color.white.opacity(0.46))
                    .frame(
                        width: DesignTokens.nonNotchedHandleSize.width,
                        height: DesignTokens.nonNotchedHandleSize.height
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .accessibilityLabel("Macのポケット")
                    .accessibilityHint("カーソルを合わせるとステータスバー中央から展開します")
            case .hidden:
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
    }
}
