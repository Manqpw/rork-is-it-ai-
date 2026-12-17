import SwiftUI

enum AppTab: Hashable {
    case home, history, setup
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .home
    @State private var needsConsent = false

    var body: some View {
        @Bindable var model = model
        TabView(selection: $selectedTab) {
            Tab("Scan", systemImage: "viewfinder", value: AppTab.home) {
                HomeView(selectedTab: $selectedTab)
            }
            Tab("History", systemImage: "clock", value: AppTab.history) {
                HistoryView()
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.setup) {
                SetupView()
            }
        }
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
        .overlay(alignment: .top) {
            if let banner = model.banner {
                VerdictBannerView(banner: banner, style: model.islandStyle, onTap: { model.openBanner() }, onDismiss: { model.dismissBanner() })
                    .id(banner.id)
                    .padding(.top, 2)
                    .transition(.move(edge: .top).combined(with: .scale(scale: 0.6, anchor: .top)).combined(with: .opacity))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.reload()
                Task {
                    await model.refreshPermissions()
                    await LiveActivityController.ensureReadyPresence()
                }
            }
        }
        .sheet(item: $model.latestResult) { record in
            NavigationStack {
                CheckDetailView(record: record)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { model.latestResult = nil }
                        }
                    }
            }
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: $model.isOnboardingPresented) {
            OnboardingView()
                .environment(model)
        }
        // Returning users who never saw the consent screen (pre-consent installs).
        .background {
            Color.clear
                .fullScreenCover(isPresented: $needsConsent) {
                    ConsentView(onAccepted: { needsConsent = false })
                }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if !UploadConsent.accepted, !model.isOnboardingPresented { needsConsent = true }
        }
        .task {
            if !UploadConsent.accepted, !model.isOnboardingPresented { needsConsent = true }
            await model.requestPendingPermissionsOnLaunch()
            await LiveActivityController.ensureReadyPresence()
        }
    }
}
