import SwiftUI
import MediaCore
import Combine

@main @MainActor struct RedditMediaPocketApp: App {
    @UIApplicationDelegateAdaptor(PocketAppDelegate.self) private var appDelegate
    @AppStorage(AppLanguage.defaultsKey) private var language = AppLanguage.current
    init() {
        AppLanguage.initialize()
        LegacyBackgroundCleanup.shared.runIfNeeded()
        SecretVault.shared.prechauffer()
        // MediaCore publie ses messages, l'app décide où ils vont.
        CoreLog.sink = { niveau, message in
            switch niveau {
            case .info: LogCenter.info(message)
            case .network: LogCenter.net(message)
            case .error: LogCenter.err(message)
            }
        }
    }
    var body: some Scene { WindowGroup { ContentView().environment(\.locale, Locale(identifier: language)) } }
}

/// Coquille de navigation de la refonte « Console d'archive » (direction A) :
/// un `TabView` de 4 onglets — **Nouveau** (la commande + console de transfert,
/// écran-matrice), **Bibliothèque** (galerie), **Activité** (journaux),
/// **Réglages** — avec la bannière d'upload kDrive et l'alerte d'erreur
/// globales. La synchronisation Cloudflare se règle en bas des Réglages.
struct ContentView: View {
    @State private var model = Downloader()
    @State private var tab = 0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            NewDownloadView(model: model)
                .tabItem { Label(L("Nouveau", "New"), systemImage: "arrow.down.circle") }
                .tag(0)
            LibraryView(model: model, goToDownload: { tab = 0 })
                .tabItem { Label(L("Bibliothèque", "Library"), systemImage: "square.grid.3x3") }
                .tag(1)
            ActivityView(model: model, goToDownload: { tab = 0 })
                .tabItem { Label(L("Activité", "Activity"), systemImage: "bolt.horizontal") }
                .tag(2)
            SettingsTabView(model: model)
                .tabItem { Label(L("Réglages", "Settings"), systemImage: "gearshape") }
                .tag(3)
        }
        .tint(DS.accentEmphasis)
        .task {
            IdleTimerGuard.shared.surveiller(model)
            await SyncService.shared.demarrer()
            await SessionCookieSyncService.shared.demarrer()
            model.appliquerDonneesDuServeur()
        }
        .onReceive(NotificationCenter.default.publisher(for: .pocketDonneesRestaurees)) { _ in
            model.appliquerDonneesDuServeur()
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            KDriveUploadBanner()
                .padding(.top, DS.space(1))
        }
        .onChange(of: scenePhase) { _, phase in
            IdleTimerGuard.shared.scenePhaseDidChange(phase)
            if phase == .active { model.reloadIfFolderChanged() }
            if phase == .background {
                // Le parcours s'arrête proprement : iOS laisse le temps aux
                // écritures en cours et au nettoyage des `.part` avant de
                // suspendre l'app.
                if model.running { BackgroundTransferGrace.shared.begin() }
                if KDriveBatchController.shared.isRunning {
                    KDriveBatchController.shared.stop(model: model)
                } else {
                    model.stop()
                }
            }
        }
        .onChange(of: model.running) { _, running in
            if !running { BackgroundTransferGrace.shared.end() }
        }
        .alert("Pocket", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
    }
}
