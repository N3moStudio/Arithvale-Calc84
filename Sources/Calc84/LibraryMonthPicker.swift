#if os(iOS)
import SwiftUI
import CalcCore

struct LibraryMonthJump {
    let id = UUID()
    let sectionID: String
}

struct LibraryMonthPicker: View {
    let sections: [LibrarySection]
    let source: LibraryDateSource
    let select: (LibraryMonthJump) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedYear: Date?

    static func monthsByYear(_ sections: [LibrarySection], calendar: Calendar = .current) -> [Date: [LibrarySection]] {
        Dictionary(grouping: sections) { section in
            calendar.dateInterval(of: .year, for: section.date)?.start ?? section.date
        }
    }
    var body: some View {
        let grouped = Self.monthsByYear(sections)
        let years = grouped.keys.sorted(by: >)
        NavigationStack {
            ThemedList {
                if let first = years.first {
                    let year = selectedYear.flatMap { grouped[$0] == nil ? nil : $0 } ?? first
                    Section {
                        Picker("Year", selection: Binding(get: { year }, set: { selectedYear = $0 })) {
                            ForEach(years, id: \.self) { date in
                                Text(date, format: .dateTime.year()).tag(date)
                            }
                        }
                    } footer: { Text("Showing months in the current view by \(source.title).") }
                    Section {
                        let columns = typeSize.isAccessibilitySize ? 1 : 3
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: columns), spacing: 10) {
                            ForEach((grouped[year] ?? []).sorted { $0.date < $1.date }) { section in
                                Button {
                                    select(LibraryMonthJump(sectionID: section.id))
                                    dismiss()
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(section.date, format: .dateTime.month(.abbreviated)).font(.headline)
                                        Text(section.items.count.formatted()).font(.subheadline).monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(8).frame(maxWidth: .infinity, minHeight: 58)
                                    .background(ArithenPalette.color(.accent).opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(section.date.formatted(.dateTime.month(.wide).year()))
                                    .accessibilityValue("\(section.items.count.formatted()) items")
                            }
                        }
                    }
                } else {
                    Text("No matching dates.")
                }
            }
            .navigationTitle("Jump to Month").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
#endif
