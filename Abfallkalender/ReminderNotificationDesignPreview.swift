import SwiftUI

// Design-only SwiftUI mock for local reminder notification content.
struct ReminderNotificationDesignPreview: View {
    let title: String
    let subtitle: String
    let bodyText: String
    let sentAt: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.black.opacity(0.78), Color.black.opacity(0.58)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack {
                HStack(spacing: 8) {
                    Image(systemName: "app.badge.fill")
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Color(red: 0.18, green: 0.56, blue: 0.42), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Text("Abfallkalender")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))

                    Spacer()

                    Text(sentAt)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.86))
                    Text(bodyText)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.78))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(20)
        }
    }
}

struct ReminderNotificationDesignPreview_Previews: PreviewProvider {
    static var previews: some View {
        ReminderNotificationDesignPreview(
            title: "Abholung morgen",
            subtitle: "Musterweg 2, 12345 Musterstadt",
            bodyText: "9. März 2026: 🟢 Bioabfall · 🔵 Papier",
            sentAt: "18:00"
        )
        .frame(height: 220)
        .previewLayout(.sizeThatFits)
    }
}
