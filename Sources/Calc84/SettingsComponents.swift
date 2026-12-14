#if os(iOS)
import SwiftUI
import CalcCore

// Presentation adapted from Native Settings Kit 0.1.0. See UI/NativeSettingsKit/PROVENANCE.md.
// Host bindings and the existing AppearanceRoot remain the only owners of settings/state.
struct SettingsRow: View {
    let title: String
    let symbol: String
    var value: String? = nil
    var detail: String? = nil
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.calc84Theme) private var theme

    init(_ title: String, symbol: String, value: String? = nil, detail: String? = nil) {
        self.title = title; self.symbol = symbol; self.value = value; self.detail = detail
    }
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.body.weight(.medium))
                // Decorative symbols must stay inside their slot while the
                // adjacent setting text retains full accessibility scaling.
                .dynamicTypeSize(.xSmall ... .xxxLarge)
                .foregroundStyle(Calc84Palette.color(.accent, theme: theme))
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                let layout = size.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                layout {
                    Text(title).font(.body.weight(detail == nil ? .regular : .medium))
                        .foregroundStyle(Calc84Palette.color(.text, theme: theme))
                        .fixedSize(horizontal: false, vertical: true)
                    if !size.isAccessibilitySize { Spacer(minLength: 0) }
                    if let value {
                        Text(value).font(.subheadline).foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let detail {
                    Text(detail).font(.subheadline).foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.frame(minHeight: 44).padding(.vertical, 4).accessibilityElement(children: .combine)
    }
}

struct AppearanceSettingsCard: View {
    @Environment(\.calc84Theme) private var theme
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        NavigationLink { AppearanceSettingsView() } label: {
            let layout = size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 18))
            layout {
                Calc84Artwork().frame(width: 70, height: 70).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(AppBrand.name.uppercased()).font(.caption.weight(.semibold)).tracking(1.2)
                        .foregroundStyle(Calc84Palette.color(.accent, theme: theme))
                    Text("Make it yours").font(.title2.bold()).foregroundStyle(Calc84Palette.color(.text, theme: theme))
                    Text(theme.title + " · " + ThemeSurface.glass.title)
                        .font(.subheadline).foregroundStyle(Calc84Palette.color(.muted, theme: theme))
                }.fixedSize(horizontal: false, vertical: true)
            }.padding(.vertical, 16)
                .overlay(alignment: .leading) {
                    #if targetEnvironment(simulator) && CALC84_REVIEW_B
                    Capsule().fill(Calc84Palette.color(.accent, theme: theme))
                        .frame(width: 3, height: 48).offset(x: -10).accessibilityHidden(true)
                    #endif
                }
                .accessibilityElement(children: .combine)
        }.accessibilityHint("Choose your theme")
    }
}

struct SettingsThemeTile: View {
    let theme: Calc84Theme
    let selected: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    private var ink: Color { Calc84Palette.color(.text, theme: theme) }
    private var accent: Color { Calc84Palette.color(.accent, theme: theme) }
    private var swatch: some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.body.weight(.medium)).foregroundStyle(accent)
            .accessibilityHidden(true)
    }
    @ViewBuilder private var preview: some View {
        #if targetEnvironment(simulator) && CALC84_REVIEW_B
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 4) {
                Circle().fill(accent).frame(width: 16, height: 16)
                Circle().fill(Calc84Palette.color(.secondary, theme: theme)).frame(width: 16, height: 16)
                Circle().fill(ink).frame(width: 16, height: 16)
            }.accessibilityHidden(true)
            Text(theme.title).font(.body.weight(.medium)).foregroundStyle(ink)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            swatch
        }
        #else
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 4) {
                Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                    ForEach(0..<3, id: \.self) { row in
                        GridRow {
                            ForEach(0..<4, id: \.self) { col in
                                Circle()
                                    .fill(col == 3 ? accent : ink.opacity(row == 0 ? 0.38 : 0.18))
                                    .frame(width: 10, height: 10)
                            }
                        }
                    }
                }.accessibilityHidden(true)
                Spacer(minLength: 0)
                swatch
            }
            Text(theme.title).font(.subheadline.weight(.semibold)).foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        #endif
    }
    var body: some View {
        Button(action: action) {
            preview.padding(12).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .background(Calc84Palette.color(.canvas, theme: theme), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(accent.opacity(selected ? 1 : 0.25), lineWidth: selected ? 2 : 1))
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).accessibilityLabel(Text(theme.title))
            .accessibilityValue(Text(theme.detail)).accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
#endif
