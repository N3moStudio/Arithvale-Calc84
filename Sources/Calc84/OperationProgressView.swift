#if os(iOS)
import SwiftUI
import CalcCore

/// Real work drives this status. No simulated percentage or premature success.
struct OperationProgressView: View {
    let title: String
    let detail: String
    var progress: Double? = nil
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.calc84Theme) private var theme
    private var fraction: Double? {
        guard let progress, progress.isFinite else { return nil }
        return min(1, max(0, progress))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let layout = size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                #if targetEnvironment(simulator) && CALC84_REVIEW_B
                if let fraction {
                    ProgressView(value: fraction).frame(width: 52)
                } else { ProgressView() }
                #else
                if fraction == nil { ProgressView() }
                #endif
                Text(title).font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let fraction {
                    if !size.isAccessibilitySize { Spacer(minLength: 0) }
                    // Rounding up an unfinished write could look like completion.
                    Text((floor(fraction * 100) / 100).formatted(.percent.precision(.fractionLength(0))))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Calc84Palette.color(.accent, theme: theme))
                        .fixedSize().accessibilityHidden(true)
                }
            }
            #if !targetEnvironment(simulator) || !CALC84_REVIEW_B
            if let fraction { ProgressView(value: fraction) }
            #endif
            if !detail.isEmpty {
                Text(detail).font(.footnote).foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct OperationFailureLabel: View {
    let message: String
    @Environment(\.calc84Theme) private var theme
    var body: some View {
        Label {
            Text(message).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Calc84Palette.warning(theme: theme))
        }.accessibilityElement(children: .combine)
    }
}
#endif
