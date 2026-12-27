import SwiftUI

struct WatchScheduleListView: View {
    @ObservedObject var store: WatchScheduleStore


    var body: some View {
        NavigationStack {
            List {
                if listSections.isEmpty {
                    Section {
                        Text(store.hasAddress ? "Noch keine Termine. Bitte in der iPhone-App aktualisieren." : "Keine Adresse eingerichtet.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(listSections) { section in
                        Section(section.title) {
                            ForEach(section.pickups) { pickup in
                                HStack(spacing: 8) {
                                    Image(systemName: pickup.type.symbolName)
                                        .font(.caption.weight(.bold))
                                        .frame(width: 18, height: 18)
                                        .foregroundStyle(.white)
                                        .background(
                                            pickup.type.tintColor,
                                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        )

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(pickup.type.title)
                                            .font(.caption.weight(.semibold))
                                        Text(store.daysUntilText(for: pickup.date))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer(minLength: 6)

                                    Text(pickup.date.formatted(.dateTime.day().month()))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }

#if DEBUG
                if let lastUpdated = store.lastUpdated {
                    Text("Stand: \(lastUpdated.formatted(.dateTime.day().month().hour().minute()))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
#endif
            }
            .navigationTitle("Abfallkalender")
        }
    }

    private var listSections: [ScheduleListSection] {
        PickupCalendar.sections(store.pickups)
    }
}

#if DEBUG
struct WatchScheduleListView_Previews: PreviewProvider {
    static var previews: some View {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: Date())
        let thisWeekPickup = today
        let nextWeekPickup = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        let laterPickup = calendar.date(byAdding: .day, value: 16, to: today) ?? today

        Group {
            WatchScheduleListView(
                store: WatchScheduleStore(
                    previewAddressText: "Musterstadt, Musterweg 2",
                    previewPickups: [
                        WatchWastePickup(date: thisWeekPickup, type: .bioabfall, iconURL: nil),
                        WatchWastePickup(date: nextWeekPickup, type: .papier, iconURL: nil),
                        WatchWastePickup(date: laterPickup, type: .restabfall, iconURL: nil)
                    ],
                    previewLastUpdated: Date()
                )
            )
            .previewDisplayName("Watch · Mit Terminen")

            WatchScheduleListView(
                store: WatchScheduleStore(
                    previewAddressText: nil,
                    previewPickups: [],
                    previewLastUpdated: nil
                )
            )
            .previewDisplayName("Watch · Keine Adresse")
        }
    }
}
#endif
