import SwiftUI
import OSLog

@MainActor
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var viewModel: HomeViewModel
    private enum SettingsTarget: String, Identifiable {
        case menu, address
        var id: String { rawValue }
    }
    @State private var settingsTarget: SettingsTarget?
    @State private var displayMode: ScheduleDisplayMode = .list
    @State private var pullDistance: CGFloat = 0
    @State private var didApplyDefaultDisplayMode = false

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.Abfallkalender", category: "ContentView")

    var body: some View {
        ZStack {
            background
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pullDistanceTracker
                    header

                    if viewModel.hasSavedAddress {
                        addressHint
                    } else {
                        setupAddressCard
                    }

                    ScheduleCardView(viewModel: viewModel, displayMode: $displayMode)
                }
                .frame(maxWidth: 1100, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .coordinateSpace(name: "mainScroll")
            .scrollIndicators(.hidden)
            .refreshable {
                if viewModel.hasSavedAddress {
                    logger.info("Pull-to-refresh triggered.")
                    print("[PullToRefresh] triggered")
                    await viewModel.refreshScheduleFromPullToRefresh()
                    logger.info("Pull-to-refresh finished. lastUpdated=\(viewModel.lastUpdated?.ISO8601Format() ?? "nil", privacy: .public)")
                    print("[PullToRefresh] finished lastUpdated=\(viewModel.lastUpdated?.ISO8601Format() ?? "nil")")
                }
            }
            .overlay(alignment: .top) {
                if viewModel.hasSavedAddress, pullDistance > 8 {
                    pullToRefreshHint
                        .padding(.top, 6)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .sheet(item: $settingsTarget) { target in
            AddressSettingsSheet(viewModel: viewModel, addressOnly: target == .address)
        }
        .onAppear {
            WatchSyncManager.shared.activateIfNeeded()
            WatchSyncManager.shared.syncFromSharedDefaults()
            applyDefaultDisplayModeIfNeeded()
        }
        .onChange(of: scenePhase) { _, newValue in
            guard newValue == .active else { return }
            WatchSyncManager.shared.syncFromSharedDefaults()
        }
        .onChange(of: displayMode) { _, newValue in
            viewModel.setDefaultDisplayModeRawValue(newValue.rawValue)
        }
        .onChange(of: viewModel.defaultDisplayModeRawValue) { _, newValue in
            guard let mode = ScheduleDisplayMode(rawValue: newValue), mode != displayMode else { return }
            displayMode = mode
        }
        .onChange(of: viewModel.savedAddress, initial: true) { _, _ in
            AbfallkalenderApp.schedule(for: viewModel)
            WatchSyncManager.shared.syncFromSharedDefaults()
        }
        .onChange(of: viewModel.pickups) { _, _ in
            WatchSyncManager.shared.syncFromSharedDefaults()
        }
        .onChange(of: viewModel.lastUpdated) { _, _ in
            WatchSyncManager.shared.syncFromSharedDefaults()
        }
        .onPreferenceChange(PullDistancePreferenceKey.self) { pullDistance = $0 }
        .task {
            if viewModel.hasSavedAddress, !viewModel.isLoading {
                await viewModel.refreshSchedule()
            }
            WatchSyncManager.shared.syncFromSharedDefaults()
        }
    }

    // Track how far the list is pulled down to show a dynamic pull hint.
    private var pullDistanceTracker: some View {
        Color.clear
            .frame(height: 0)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: PullDistancePreferenceKey.self,
                        value: max(0, proxy.frame(in: .named("mainScroll")).minY)
                    )
                }
            )
    }

    private var pullToRefreshHint: some View {
        Text(pullDistance > 70 ? "Loslassen zum Aktualisieren" : "Zum Aktualisieren herunterziehen")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.22), in: Capsule())
    }

    private var background: some View {
        LinearGradient(
            colors: [Color(red: 0.06, green: 0.10, blue: 0.15), Color(red: 0.15, green: 0.28, blue: 0.31)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            Circle()
                .fill(Color.white.opacity(0.05))
                .frame(width: 280)
                .blur(radius: 18)
                .offset(x: 150, y: -250)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Abfallkalender Börde")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .foregroundStyle(.white)
                Text("Nächste Entsorgungstermine")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.8))
            }

            Spacer()

            Button {
                settingsTarget = .menu
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .accessibilityLabel("Einstellungen")
        }
    }

    private var addressHint: some View {
        HStack(spacing: 8) {
            Image(systemName: "mappin.circle.fill")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.8))
            Text(viewModel.savedAddressDisplayText)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)

            Spacer()

            Button("Ändern") {
                settingsTarget = .address
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var setupAddressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Adresse fehlt")
                .font(.headline)
            Text("Lege einmalig deine Adresse fest, um Termine zu laden.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button {
                settingsTarget = .address
            } label: {
                Label("Adresse einrichten", systemImage: "location.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.31, green: 0.68, blue: 0.39))
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func applyDefaultDisplayModeIfNeeded() {
        guard !didApplyDefaultDisplayMode else { return }
        didApplyDefaultDisplayMode = true
        if let mode = ScheduleDisplayMode(rawValue: viewModel.defaultDisplayModeRawValue) {
            displayMode = mode
        }
    }
}

private struct ContentPreviewContainer: View {
    @StateObject private var previewViewModel = PreviewFactory.makeHomeViewModel()
    @State private var hasLoaded = false

    var body: some View {
        ContentView(viewModel: previewViewModel)
            .task {
                guard !hasLoaded else { return }
                hasLoaded = true
                await previewViewModel.refreshSchedule()
            }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentPreviewContainer()
    }
}
