#if os(iOS)
import SwiftUI

struct Calc84Artwork: View {
    private static let image: UIImage? = {
        guard let url = Bundle.module.url(forResource: "Calc84Icon", withExtension: "png", subdirectory: "Resources") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }()
    var body: some View {
        if let image = Self.image {
            Image(uiImage: image).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}
struct Calc84Identity: View {
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 18))
        layout {
            Calc84Artwork().frame(width: 70, height: 70).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(AppBrand.name).font(.title2.bold())
                Text(AppBrand.version).font(.subheadline).foregroundStyle(.secondary)
            }.fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 16).accessibilityElement(children: .combine)
    }
}
#endif

