import SwiftUI

struct SearchStepCard: View {
    let step: String
    let title: String
    let placeholder: String

    @Binding var query: String

    let options: [AddressOption]
    let isLoading: Bool
    let selectedID: Int?
    let onSelect: (AddressOption) -> Void
    let onClear: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(step)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color(red: 0.18, green: 0.52, blue: 0.44), in: Circle())

                Text(title)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                if selectedID != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(placeholder, text: $query)
                    .textInputAutocapitalization(.words)
                    .disableAutocorrection(true)

                if !query.isEmpty {
                    Button {
                        onClear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(inputBackgroundColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if isLoading {
                ProgressView("Daten werden geladen...")
                    .font(.footnote)
            } else if options.isEmpty {
                Text("Keine Treffer")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(options) { option in
                        Button {
                            onSelect(option)
                        } label: {
                            HStack {
                                Text(option.label)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if option.id == selectedID {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.green)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                (option.id == selectedID ? selectedOptionBackgroundColor : optionBackgroundColor),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var inputBackgroundColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.80)
    }

    private var optionBackgroundColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.55)
    }

    private var selectedOptionBackgroundColor: Color {
        colorScheme == .dark ? Color.green.opacity(0.30) : Color.green.opacity(0.15)
    }
}

private struct SearchStepCardPreviewContainer: View {
    @State private var query = "Wol"

    var body: some View {
        SearchStepCard(
            step: "1",
            title: "Ort",
            placeholder: "Ort suchen",
            query: $query,
            options: [
                AddressOption(id: 1, label: "Musterstadt", areaID: 0),
                AddressOption(id: 2, label: "Wanzleben", areaID: 0)
            ],
            isLoading: false,
            selectedID: 1,
            onSelect: { _ in },
            onClear: { query = "" }
        )
        .padding()
    }
}

struct SearchStepCard_Previews: PreviewProvider {
    static var previews: some View {
        SearchStepCardPreviewContainer()
    }
}
