import SwiftUI
import MediaCore
import Combine
import UIKit
import ImageIO


struct FollowingView: View {
    var model: Downloader
    let onDownloadAll: (String) -> Void

    @State private var session = RedditSession.shared
    @State private var kDriveFreshness = KDriveFreshnessCenter.shared
    @State private var batch = KDriveBatchController.shared
    @State private var kDriveUploader = KDriveContinuousUploadController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var plateforme: PlateformeSuivi = .reddit
    @State private var friends: [String]?
    @State private var xFriends: [String] = []
    @State private var tikTokFriends: [String] = []
    @State private var errorMessage: String?
    @State private var loading = false
    @State private var retryCount = 0
    @State private var kDriveLoading = false
    @State private var ajoutPresente = false
    @State private var suiviManuelEnEdition: String?
    @State private var pseudoManuelEdite = ""
    @State private var erreurEditionManuelle: String?
    @State private var recherche = ""
    @State private var filtreSuivis: FollowingFilter = .all
    @State private var selection = Set<String>()
    @State private var editMode: EditMode = .inactive
    @State private var confirmBatchChain = false
    @AppStorage("following.downloadedUsernames") private var downloadedUsernamesData = Data()
    @AppStorage("following.x.downloadedUsernames") private var xDownloadedUsernamesData = Data()
    @AppStorage("following.tiktok.downloadedUsernames") private var tikTokDownloadedUsernamesData = Data()
    /// Dates de téléchargement et d'upload, synchronisées avec le serveur.
    @State private var etats: [String: CompteSuiviEtat] = [:]
    @State private var xEtats: [String: CompteSuiviEtat] = [:]
    @State private var tikTokEtats: [String: CompteSuiviEtat] = [:]
    @AppStorage(FollowingSortOrder.defaultsKey) private var sortOrderRaw = FollowingSortOrder.defaultOrder.rawValue
    @SecretStorage("kDriveApiToken") private var kDriveToken = ""
    @AppStorage("kDriveId") private var kDriveId = ""
    @AppStorage("kDriveDirectoryId") private var kDriveDirectoryId = "1"

    private var sortOrder: FollowingSortOrder {
        FollowingSortOrder(rawValue: sortOrderRaw) ?? .defaultOrder
    }

    private var kDriveConfigured: Bool {
        !kDriveToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !kDriveId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func downloadedUsernames(pour plateforme: PlateformeSuivi) -> Set<String> {
        let data: Data
        switch plateforme {
        case .reddit: data = downloadedUsernamesData
        case .x: data = xDownloadedUsernamesData
        case .tiktok: data = tikTokDownloadedUsernamesData
        }
        return Set((try? JSONDecoder().decode([String].self, from: data)) ?? [])
    }

    private func toggleDownloaded(_ username: String, plateforme: PlateformeSuivi) {
        let key = username.lowercased()
        var names = downloadedUsernames(pour: plateforme)
        if names.contains(key) {
            names.remove(key)
        } else {
            names.insert(key)
        }
        enregistrerMarques(names, plateforme: plateforme)
    }

    /// La coche fait partie de l'état synchronisé : on enregistre via SuiviStore
    /// pour horodater la modification dans le journal de synchro et notifier Cloudflare.
    private func enregistrerMarques(_ noms: Set<String>, plateforme: PlateformeSuivi) {
        SuiviStore.enregistrerMarques(noms, plateforme: plateforme)
    }

    private func etatsDe(_ plateforme: PlateformeSuivi) -> [String: CompteSuiviEtat] {
        switch plateforme {
        case .reddit: return etats
        case .x: return xEtats
        case .tiktok: return tikTokEtats
        }
    }

    private var hasSyncKey: Bool {
        KeychainStore.get() != nil
    }

    private var nomPlateforme: String {
        switch plateforme {
        case .reddit: return "Reddit"
        case .x: return "X"
        case .tiktok: return "TikTok"
        }
    }

    private var nomsPlateforme: [String] {
        switch plateforme {
        case .reddit: return friends ?? []
        case .x: return xFriends
        case .tiktok: return tikTokFriends
        }
    }

    /// Cible de collection kDrive : les comptes Reddit n'ont pas de préfixe,
    /// ceux ajoutés à la main portent `tw/` ou `tt/`.
    private func cibleCollection(_ nom: String, plateforme: PlateformeSuivi) -> String {
        switch plateforme {
        case .reddit: return nom
        case .x: return "tw/\(nom)"
        case .tiktok: return "tt/\(nom)"
        }
    }

    /// Recherche, filtre puis tri : ce que la liste affiche, dans l'ordre actif.
    private func nomsAffiches(_ noms: [String], plateforme: PlateformeSuivi) -> [String] {
        let marques = downloadedUsernames(pour: plateforme)
        let etatsPlateforme = etatsDe(plateforme)
        let surKDrive: ((String) -> Bool)?
        if kDriveConfigured, kDriveFreshness.hasLoadedIndex {
            surKDrive = { (nom: String) -> Bool in
                kDriveFolder(pour: cibleCollection(nom, plateforme: plateforme)) != nil
            }
        } else {
            surKDrive = nil
        }
        let retenus = FollowingQuery(text: recherche, filter: filtreSuivis).apply(
            noms,
            isMarked: { marques.contains($0.lowercased()) },
            hasRun: { etatsPlateforme[$0.lowercased()]?.dernierTelechargement != nil },
            isOnKDrive: surKDrive
        )
        return sortOrder.sorted(
            retenus,
            isOnKDrive: { kDriveFolder(pour: cibleCollection($0, plateforme: plateforme)) != nil },
            lastDownload: { etatsPlateforme[$0.lowercased()]?.dernierTelechargement }
        )
    }

    private var compteurListes: String? {
        if plateforme == .reddit, friends == nil { return nil }
        let total = nomsPlateforme.count
        guard total > 0 else { return nil }
        let affiches = nomsAffiches(nomsPlateforme, plateforme: plateforme).count
        let base = total == 1 ? L("1 compte", "1 account") : L("\(total) comptes", "\(total) accounts")
        guard affiches != total else { return base }
        return L("\(affiches) affichés sur \(total)", "\(affiches) shown of \(total)")
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DSSegmentedControl(
                    L("Plateforme", "Platform"),
                    selection: $plateforme,
                    options: [
                        (.reddit, "Reddit"),
                        (.x, "X"),
                        (.tiktok, "TikTok")
                    ]
                )
                .padding(.horizontal, DS.space(4))
                .padding(.vertical, DS.space(2))

                HStack(spacing: DS.space(2)) {
                    if let compteur = compteurListes {
                        Text(compteur)
                            .font(.caption2)
                            .foregroundStyle(DS.onSurfaceMuted)
                    }
                    Spacer(minLength: 0)
                    if FollowingQuery(text: recherche, filter: filtreSuivis).isActive {
                        Button(L("Effacer", "Clear")) {
                            recherche = ""
                            filtreSuivis = .all
                        }
                        .font(.caption2)
                        .accessibilityLabel(L("Effacer la recherche et le filtre", "Clear search and filter"))
                    }
                }
                .padding(.horizontal, DS.space(4))
                .padding(.bottom, DS.space(1))

                switch plateforme {
                case .reddit:
                    redditContent
                case .x:
                    manualPlatformContent(plateforme: .x)
                case .tiktok:
                    manualPlatformContent(plateforme: .tiktok)
                }
            }
            .navigationTitle(L("Suivis", "Following"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $recherche, prompt: L("Rechercher un compte", "Search an account"))
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .bottom) {
                if editMode.isEditing {
                    barreSelection
                } else if batch.isRunning {
                    barreProgressionChaine
                }
            }
            .onChange(of: plateforme) { _, _ in
                selection.removeAll()
                editMode = .inactive
                suiviManuelEnEdition = nil
            }
            .onChange(of: recherche) { _, _ in
                selection.formIntersection(Set(nomsAffiches(nomsPlateforme, plateforme: plateforme)))
            }
            .onChange(of: filtreSuivis) { _, _ in
                selection.formIntersection(Set(nomsAffiches(nomsPlateforme, plateforme: plateforme)))
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker(
                            L("Ordre d'affichage", "Sort order"),
                            selection: Binding(
                                get: { sortOrder },
                                set: { sortOrderRaw = $0.rawValue }
                            )
                        ) {
                            ForEach(FollowingSortOrder.allCases) { option in
                                Label(option.label, systemImage: option.systemImage).tag(option)
                            }
                        }
                        Picker(
                            L("Filtrer", "Filter"),
                            selection: Binding(
                                get: { filtreSuivis },
                                set: { filtreSuivis = $0 }
                            )
                        ) {
                            ForEach(FollowingFilter.allCases) { option in
                                Label(option.label, systemImage: option.systemImage).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel(L("Ordre d'affichage et filtre", "Sort order and filter"))
                    .accessibilityValue("\(sortOrder.label) · \(filtreSuivis.label)")

                    Button {
                        editMode = editMode.isEditing ? .inactive : .active
                        if !editMode.isEditing { selection.removeAll() }
                    } label: {
                        Image(systemName: editMode.isEditing ? "checkmark.circle.fill" : "checklist")
                    }
                    .disabled(nomsPlateforme.isEmpty && !editMode.isEditing)
                    .accessibilityLabel(L("Sélectionner des comptes", "Select accounts"))

                    Button {
                        ajoutPresente = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(L("Ajouter un compte \(nomPlateforme)", "Add \(nomPlateforme) account"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(L("Fermer", "Close"))
                }
            }
            .confirmationDialog(
                L("Lancer la chaîne automatique ?", "Start automatic chain?"),
                isPresented: $confirmBatchChain,
                titleVisibility: .visible
            ) {
                Button(L("Lancer (\(selectionVisible.count))", "Start (\(selectionVisible.count))")) {
                    lancerChaineSelection()
                }
                Button(L("Annuler", "Cancel"), role: .cancel) { }
            } message: {
                Text(L("Pour chaque compte sélectionné : téléchargement des nouveaux médias, envoi automatique sur kDrive puis suppression locale, l’un après l’autre.",
                       "For each selected account: downloads new media, uploads to kDrive, then deletes locally, one after another."))
            }
            .alert(
                L("Modifier le suivi \(nomPlateforme)", "Edit \(nomPlateforme) follow"),
                isPresented: Binding(
                    get: { suiviManuelEnEdition != nil },
                    set: { presentee in
                        if !presentee {
                            suiviManuelEnEdition = nil
                            pseudoManuelEdite = ""
                        }
                    }
                )
            ) {
                TextField(
                    plateforme == .tiktok
                        ? L("@pseudo ou lien tiktok.com/@…", "@username or tiktok.com/@… link")
                        : L("@pseudo ou lien x.com/…", "@username or x.com/… link"),
                    text: $pseudoManuelEdite
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                Button(L("Enregistrer", "Save")) { enregistrerEditionManuelle() }
                Button(L("Annuler", "Cancel"), role: .cancel) {
                    suiviManuelEnEdition = nil
                    pseudoManuelEdite = ""
                }
            } message: {
                Text(L("Corrige le pseudo de ce compte \(nomPlateforme) suivi, son historique est conservé.",
                       "Edit the username of this followed \(nomPlateforme) account; its history is kept."))
            }
        }
        .tint(DS.accentEmphasis)
        .errorAlert(erreurEditionManuelle ?? (plateforme == .reddit ? errorMessage : nil)) {
            if erreurEditionManuelle != nil {
                erreurEditionManuelle = nil
            } else if let friends, !friends.isEmpty {
                errorMessage = nil
            }
        }
        .sheet(isPresented: $ajoutPresente) {
            AjoutSuiviView(model: model, plateforme: plateforme) {
                rechargerStockageLocal()
                rechargerSuivisManuels(plateforme: plateforme)
            }
        }
        .task {
            if kDriveConfigured, !model.running, !kDriveFreshness.hasLoadedIndex {
                await checkKDrive()
            }
        }
        .task(id: "\(session.hasSession)-\(retryCount)") {
            rechargerStockageLocal()
            let connus = SuiviStore.pseudosConnus(plateforme: .reddit)
            if session.hasSession {
                await load()
            } else {
                errorMessage = nil
                if ((connus.isEmpty && xFriends.isEmpty && tikTokFriends.isEmpty) || retryCount > 0), hasSyncKey {
                    await restaurerDepuisServeur()
                } else {
                    friends = connus
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pocketDonneesRestaurees)) { _ in
            // Une restauration vient d'écrire les suivis et leurs états : on relit tout.
            etats = SuiviStore.charger(plateforme: .reddit)
            xEtats = SuiviStore.charger(plateforme: .x)
            tikTokEtats = SuiviStore.charger(plateforme: .tiktok)
            xFriends = SuiviStore.pseudosConnus(plateforme: .x)
            tikTokFriends = SuiviStore.pseudosConnus(plateforme: .tiktok)
            let connusReddit = SuiviStore.pseudosConnus(plateforme: .reddit)
            if !(friends == nil && session.hasSession && connusReddit.isEmpty) {
                friends = connusReddit
            }
            selection.formIntersection(Set(nomsAffiches(nomsPlateforme, plateforme: plateforme)))
        }
        .onReceive(NotificationCenter.default.publisher(for: .pocketDonneesDidChange)) { _ in
            // Un téléchargement ou un upload kDrive vient de mettre à jour les dates.
            etats = SuiviStore.charger(plateforme: .reddit)
            xEtats = SuiviStore.charger(plateforme: .x)
            tikTokEtats = SuiviStore.charger(plateforme: .tiktok)
        }
    }

    @ViewBuilder
    private var redditContent: some View {
        let markedNames = downloadedUsernames(pour: .reddit)
        let noms = nomsAffiches(friends ?? [], plateforme: .reddit)
        if let friends, !friends.isEmpty {
            List(selection: $selection) {
                if !session.hasSession {
                    Section {
                        Label(
                            L("Non connecté à Reddit — liste synchronisée affichée.",
                              "Not signed in to Reddit — showing synced list."),
                            systemImage: "icloud"
                        )
                        .font(.footnote)
                        .foregroundStyle(DS.onSurfaceMuted)
                    }
                }
                if noms.isEmpty {
                    sectionAucunResultat
                } else if sortOrder == .kDriveFirst {
                    let groups = FollowingSortOrder.partition(noms) { kDriveFolder(pour: $0) != nil }
                    if !groups.onKDrive.isEmpty && !groups.others.isEmpty {
                        Section {
                            ForEach(groups.onKDrive, id: \.self) { name in
                                redditRow(name: name, markedNames: markedNames).tag(name)
                            }
                        } header: {
                            Text(L("Dans kDrive (\(groups.onKDrive.count))", "On kDrive (\(groups.onKDrive.count))"))
                        }
                        Section {
                            ForEach(groups.others, id: \.self) { name in
                                redditRow(name: name, markedNames: markedNames).tag(name)
                            }
                        } header: {
                            Text(L("Autres comptes (\(groups.others.count))", "Other accounts (\(groups.others.count))"))
                        }
                    } else {
                        Section {
                            ForEach(groups.onKDrive + groups.others, id: \.self) { name in
                                redditRow(name: name, markedNames: markedNames).tag(name)
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(noms, id: \.self) { name in
                            redditRow(name: name, markedNames: markedNames).tag(name)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await rafraichir() }
        } else if loading || (session.hasSession && friends == nil && errorMessage == nil) {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("Chargement des suivis…", "Loading followed accounts…"))
                    .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: DS.space(3)) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle).foregroundStyle(DS.error)
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(DS.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                Button(L("Réessayer", "Retry")) { retryCount += 1 }
                    .buttonStyle(DSPrimaryButtonStyle())
            }
            .padding(DS.space(6))
        } else if !session.hasSession {
            VStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.largeTitle).foregroundStyle(DS.onSurfaceMuted)
                Text(L("Connecte-toi à Reddit dans les Réglages ou restaure tes suivis via la synchronisation Cloudflare.",
                       "Sign in to Reddit in Settings or restore your followed accounts via Cloudflare sync."))
                    .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                Button(L("Ajouter un compte Reddit", "Add a Reddit account")) { ajoutPresente = true }
                    .buttonStyle(DSPrimaryButtonStyle())
                if hasSyncKey {
                    Button(L("Synchroniser depuis le serveur", "Sync from server")) {
                        retryCount += 1
                    }
                    .buttonStyle(DSPrimaryButtonStyle())
                }
            }
            .padding(DS.space(6))
        } else {
            VStack(spacing: 10) {
                Image(systemName: "person.2")
                    .font(.largeTitle).foregroundStyle(DS.onSurfaceMuted)
                Text(L("Aucun compte suivi (ou liste privée indisponible).",
                       "No followed accounts (or the list is unavailable)."))
                    .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                Button(L("Ajouter un compte Reddit", "Add a Reddit account")) { ajoutPresente = true }
                    .buttonStyle(DSPrimaryButtonStyle())
            }
            .padding(DS.space(6))
        }
    }

    @ViewBuilder
    private func manualPlatformContent(plateforme: PlateformeSuivi) -> some View {
        let markedNames = downloadedUsernames(pour: plateforme)
        let liste = plateforme == .tiktok ? tikTokFriends : xFriends
        let etatsPlateforme = etatsDe(plateforme)
        let nom = plateforme == .tiktok ? "TikTok" : "X"
        let marque: SourceMark = plateforme == .tiktok ? .tiktok : .x
        let prefixe = plateforme == .tiktok ? "tt" : "tw"
        let noms = nomsAffiches(liste, plateforme: plateforme)

        if liste.isEmpty {
            VStack(spacing: 12) {
                SourceMarkView(mark: marque, tint: DS.onSurfaceMuted, size: 36)
                Text(L("Aucun compte \(nom) suivi. Ajoute un nom d'utilisateur manuellement pour suivre son statut et le synchroniser.",
                       "No followed \(nom) accounts. Add a username manually to track its status and sync it."))
                    .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                Button(L("Ajouter un compte \(nom)", "Add \(nom) account")) {
                    ajoutPresente = true
                }
                .buttonStyle(DSPrimaryButtonStyle())
                if hasSyncKey {
                    Button(L("Synchroniser depuis le serveur", "Sync from server")) {
                        Task { await restaurerDepuisServeur() }
                    }
                    .font(.footnote)
                }
            }
            .padding(DS.space(6))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(selection: $selection) {
                if noms.isEmpty {
                    sectionAucunResultat
                } else if sortOrder == .kDriveFirst {
                    let groups = FollowingSortOrder.partition(noms) { kDriveFolder(pour: "\(prefixe)/\($0)") != nil }
                    if !groups.onKDrive.isEmpty && !groups.others.isEmpty {
                        Section {
                            ForEach(groups.onKDrive, id: \.self) { name in
                                manualRow(
                                    name: name,
                                    plateforme: plateforme,
                                    prefixe: prefixe,
                                    marque: marque,
                                    markedNames: markedNames,
                                    etatsPlateforme: etatsPlateforme
                                )
                                .tag(name)
                            }
                        } header: {
                            Text(L("Dans kDrive (\(groups.onKDrive.count))", "On kDrive (\(groups.onKDrive.count))"))
                        }
                        Section {
                            ForEach(groups.others, id: \.self) { name in
                                manualRow(
                                    name: name,
                                    plateforme: plateforme,
                                    prefixe: prefixe,
                                    marque: marque,
                                    markedNames: markedNames,
                                    etatsPlateforme: etatsPlateforme
                                )
                                .tag(name)
                            }
                        } header: {
                            Text(L("Autres comptes (\(groups.others.count))", "Other accounts (\(groups.others.count))"))
                        }
                    } else {
                        Section {
                            ForEach(groups.onKDrive + groups.others, id: \.self) { name in
                                manualRow(
                                    name: name,
                                    plateforme: plateforme,
                                    prefixe: prefixe,
                                    marque: marque,
                                    markedNames: markedNames,
                                    etatsPlateforme: etatsPlateforme
                                )
                                .tag(name)
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(noms, id: \.self) { name in
                            manualRow(
                                name: name,
                                plateforme: plateforme,
                                prefixe: prefixe,
                                marque: marque,
                                markedNames: markedNames,
                                etatsPlateforme: etatsPlateforme
                            )
                            .tag(name)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await rafraichir() }
        }
    }

    @ViewBuilder
    private var sectionAucunResultat: some View {
        Section {
            Label(L("Aucun compte ne correspond à la recherche ni au filtre.",
                    "No account matches the search or the filter."),
                  systemImage: "magnifyingglass")
                .font(.footnote)
                .foregroundStyle(DS.onSurfaceMuted)
        }
    }

    private var selectionVisible: Set<String> {
        selection.intersection(Set(nomsAffiches(nomsPlateforme, plateforme: plateforme)))
    }

    private var barreSelection: some View {
        let visibles = nomsAffiches(nomsPlateforme, plateforme: plateforme)
        let actifs = selectionVisible
        let allSelected = !visibles.isEmpty && actifs.count == visibles.count

        return VStack(spacing: DS.space(3)) {
            HStack(spacing: DS.space(2)) {
                Text(actifs.isEmpty
                     ? L("Sélectionner des comptes", "Select accounts")
                     : L("\(actifs.count) sélectionné(s)", "\(actifs.count) selected"))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(actifs.isEmpty ? DS.onSurfaceMuted : DS.accentEmphasis)

                Spacer(minLength: 4)

                if !visibles.isEmpty {
                    Button(allSelected ? L("Aucun", "None") : L("Tout", "All")) {
                        if allSelected {
                            selection.subtract(visibles)
                        } else {
                            selection.formUnion(visibles)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.onSurface)
                    .padding(.horizontal, DS.space(2))
                    .padding(.vertical, 6)
                    .background(DS.surface, in: Capsule())
                    .buttonStyle(.plain)
                }

                Button(L("Terminé", "Done")) {
                    editMode = .inactive
                    selection.removeAll()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.accentEmphasis)
                .buttonStyle(.plain)
            }

            if batch.isRunning {
                HStack(spacing: DS.space(2)) {
                    ProgressView().controlSize(.small)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(batch.progressLabel.isEmpty ? L("En cours…", "Running…") : batch.progressLabel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(DS.onSurface)
                            .lineLimit(1)
                        Text("\(batch.completedCount)/\(max(1, batch.totalCount))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(DS.onSurfaceMuted)
                    }
                    Spacer(minLength: 4)
                    Button(role: .destructive) {
                        batch.stop(model: model)
                    } label: {
                        Text(L("Arrêter", "Stop"))
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, DS.space(3))
                            .padding(.vertical, 6)
                            .background(DS.error.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, DS.space(3))
                .padding(.vertical, DS.space(2))
                .background(DS.surface, in: RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
            } else if kDriveConfigured {
                Button {
                    confirmBatchChain = true
                } label: {
                    HStack(spacing: DS.space(2)) {
                        Image(systemName: "arrow.triangle.2.circlepath.icloud")
                        Text(actifs.isEmpty
                             ? L("Télécharger → kDrive (auto)", "Download → kDrive (auto)")
                             : L("Télécharger → kDrive (\(actifs.count))", "Download → kDrive (\(actifs.count))"))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DSPrimaryButtonStyle())
                .disabled(actifs.isEmpty || model.running || batch.isRunning || kDriveUploader.isUploading)
            }

            HStack(spacing: DS.space(2)) {
                selectionActionTile(
                    title: L("Marquer", "Mark"),
                    systemImage: "checkmark.circle",
                    tint: DS.onSurface,
                    disabled: actifs.isEmpty
                ) {
                    marquerSelection(true)
                }

                selectionActionTile(
                    title: L("Retirer", "Unmark"),
                    systemImage: "circle",
                    tint: DS.onSurface,
                    disabled: actifs.isEmpty
                ) {
                    marquerSelection(false)
                }

                selectionActionTile(
                    title: L("Supprimer", "Delete"),
                    systemImage: "trash",
                    tint: DS.error,
                    disabled: actifs.isEmpty
                ) {
                    supprimerSelection()
                }
            }
        }
        .padding(DS.space(3))
        .background(DS.surfaceElevated, in: RoundedRectangle(cornerRadius: DS.radiusL, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusL, style: .continuous)
                .stroke(DS.separator.opacity(0.6), lineWidth: 0.75)
        )
        .shadow(color: DS.shadowColor.opacity(DS.shadowOpacity), radius: DS.shadowRadius, y: DS.shadowY)
        .padding(.horizontal, DS.space(3))
        .padding(.bottom, DS.space(2))
    }

    private func selectionActionTile(
        title: String,
        systemImage: String,
        tint: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(disabled ? DS.onSurfaceMuted : tint)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
        }
        .buttonStyle(DSPressableButtonStyle())
        .disabled(disabled)
    }

    private var barreProgressionChaine: some View {
        HStack(spacing: DS.space(2)) {
            ProgressView().controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(batch.progressLabel.isEmpty ? L("Chaîne automatique en cours…", "Auto chain running…") : batch.progressLabel)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DS.onSurface)
                    .lineLimit(1)
                Text(L("\(batch.completedCount) / \(max(1, batch.totalCount)) compte(s)",
                       "\(batch.completedCount) / \(max(1, batch.totalCount)) account(s)"))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(DS.onSurfaceMuted)
            }
            Spacer(minLength: 4)
            Button(role: .destructive) {
                batch.stop(model: model)
            } label: {
                Text(L("Arrêter", "Stop"))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, DS.space(3))
                    .padding(.vertical, 6)
                    .background(DS.error.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DS.space(4))
        .padding(.vertical, DS.space(3))
        .background(DS.surfaceElevated, in: RoundedRectangle(cornerRadius: DS.radiusL, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusL, style: .continuous)
                .stroke(DS.separator.opacity(0.6), lineWidth: 0.75)
        )
        .shadow(color: DS.shadowColor.opacity(DS.shadowOpacity), radius: DS.shadowRadius, y: DS.shadowY)
        .padding(.horizontal, DS.space(3))
        .padding(.bottom, DS.space(2))
    }

    private func lancerChaineSelection() {
        let visibles = nomsAffiches(nomsPlateforme, plateforme: plateforme)
        let actifs = selectionVisible
        let ordonnes = visibles.filter { actifs.contains($0) }
        let collections = ordonnes.map { collectionPourSuivi($0, plateforme: plateforme) }
        guard !collections.isEmpty, kDriveConfigured, !batch.isRunning, !model.running, !kDriveUploader.isUploading else { return }
        editMode = .inactive
        selection.removeAll()
        batch.startDownloadUploadAndDelete(
            collections: collections,
            model: model,
            token: kDriveToken,
            driveId: kDriveId,
            parentDirectoryId: kDriveDirectoryId
        )
    }

    /// Marque ou retire la coche des comptes visibles sélectionnés sans les lancer.
    private func marquerSelection(_ marque: Bool) {
        let actifs = selectionVisible
        guard !actifs.isEmpty else { return }
        let cles = actifs.map { $0.lowercased() }
        var noms = downloadedUsernames(pour: plateforme)
        if marque { noms.formUnion(cles) } else { noms.subtract(cles) }
        enregistrerMarques(noms, plateforme: plateforme)
    }

    private func supprimerSelection() {
        let noms = selectionVisible
        selection.removeAll()
        guard !noms.isEmpty else { return }
        for nom in noms {
            SuiviStore.supprimerSuiviManuel(nom, plateforme: plateforme)
        }
        rechargerSuivisManuels(plateforme: plateforme)
        if nomsPlateforme.isEmpty {
            editMode = .inactive
        }
    }

    @ViewBuilder
    private func redditRow(name: String, markedNames: Set<String>) -> some View {
        let isDownloaded = markedNames.contains(name.lowercased())
        let redditTarget = "u/\(name)"
        HStack(spacing: 10) {
            NavigationLink {
                FollowingUserPosts(username: name, model: model, onDownloadAll: onDownloadAll)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title3).foregroundStyle(DS.accentEmphasis)
                    statusDetails(
                        displayName: name,
                        etat: etats[name.lowercased()],
                        kDriveFolder: kDriveFolder(pour: name),
                        freshness: kDriveFreshness.status(for: redditTarget)
                    )
                }
            }
            if !editMode.isEditing {
                rowActions(
                    username: name,
                    isDownloaded: isDownloaded,
                    plateforme: .reddit,
                    downloadTarget: redditTarget
                )
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if kDriveConfigured {
                Button {
                    verifierCompte(name, plateforme: .reddit)
                } label: {
                    Label(L("Vérifier kDrive", "Check kDrive"),
                          systemImage: "arrow.clockwise.icloud")
                }
                .tint(DS.accentEmphasis)
            }
        }
    }

    @ViewBuilder
    private func manualRow(
        name: String,
        plateforme: PlateformeSuivi,
        prefixe: String,
        marque: SourceMark,
        markedNames: Set<String>,
        etatsPlateforme: [String: CompteSuiviEtat]
    ) -> some View {
        let isDownloaded = markedNames.contains(name.lowercased())
        let target = "\(prefixe)/\(name)"
        HStack(spacing: 10) {
            NavigationLink {
                FollowingPostsPreview(
                    pseudo: name,
                    plateforme: plateforme,
                    model: model,
                    onDownloadAll: onDownloadAll
                )
            } label: {
                HStack(spacing: 10) {
                    SourceMarkView(mark: marque, tint: DS.accentEmphasis, size: 18)
                        .frame(width: 24, height: 24)
                    statusDetails(
                        displayName: "@\(name)",
                        etat: etatsPlateforme[name.lowercased()],
                        kDriveFolder: kDriveFolder(pour: target),
                        freshness: kDriveFreshness.status(for: target)
                    )
                    Spacer(minLength: 8)
                }
            }
            if !editMode.isEditing {
                rowActions(
                    username: name,
                    isDownloaded: isDownloaded,
                    plateforme: plateforme,
                    downloadTarget: target
                )
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if kDriveConfigured {
                Button {
                    verifierCompte(name, plateforme: plateforme)
                } label: {
                    Label(L("Vérifier kDrive", "Check kDrive"),
                          systemImage: "arrow.clockwise.icloud")
                }
                .tint(DS.accentEmphasis)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                suiviManuelEnEdition = name
                pseudoManuelEdite = "@\(name)"
                erreurEditionManuelle = nil
            } label: {
                Label(L("Modifier", "Edit"), systemImage: "pencil")
            }
            .tint(DS.accentEmphasis)
            Button(role: .destructive) {
                supprimerSuiviManuel(name, plateforme: plateforme)
            } label: {
                Label(L("Supprimer", "Delete"), systemImage: "trash")
            }
            .tint(DS.error)
        }
    }

    @ViewBuilder
    private func statusDetails(
        displayName: String,
        etat: CompteSuiviEtat?,
        kDriveFolder: KDriveFolderItem?,
        freshness: KDriveFreshnessStatus? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(displayName)
                .fontWeight(.medium)
                .lineLimit(1)

            if let dateLine = ligneDatesSobres(etat) {
                Text(dateLine)
                    .font(.caption2)
                    .foregroundStyle(DS.onSurfaceMuted)
                    .lineLimit(1)
            }

            if let freshness {
                HStack(spacing: 5) {
                    if freshness.isChecking {
                        ProgressView()
                            .controlSize(.mini)
                    } else if freshness.isUpToDate {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(DS.calmSage)
                    } else {
                        Circle()
                            .fill(freshness.tintColor)
                            .frame(width: 6, height: 6)
                    }
                    KDriveBicolorDetail(status: freshness, font: .caption2)
                }
            } else if let folder = kDriveFolder {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DS.calmSage)
                    Text(kDriveBadgeText(folder))
                        .lineLimit(1)
                }
                .font(.caption2)
                .foregroundStyle(DS.onSurfaceMuted)
            } else if kDriveConfigured, kDriveFreshness.hasLoadedIndex {
                HStack(spacing: 5) {
                    Circle()
                        .fill(DS.calmRose)
                        .frame(width: 6, height: 6)
                    Text(L("Absent de kDrive", "Not on kDrive"))
                        .lineLimit(1)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(DS.calmRose)
            }
        }
    }

    private func ligneDatesSobres(_ etat: CompteSuiviEtat?) -> String? {
        guard let etat else { return nil }
        switch (etat.dernierTelechargement, etat.dernierUpload) {
        case let (dl?, up?):
            return L("Téléch. \(dateCourte(dl)) · Uploadé \(dateCourte(up))",
                     "Down. \(dateCourte(dl)) · Uploaded \(dateCourte(up))")
        case let (dl?, nil):
            return L("Téléchargé le \(dateCourte(dl))", "Downloaded \(dateCourte(dl))")
        case let (nil, up?):
            return L("Uploadé le \(dateCourte(up))", "Uploaded \(dateCourte(up))")
        case (nil, nil):
            return nil
        }
    }

    @ViewBuilder
    private func rowActions(username: String, isDownloaded: Bool, plateforme: PlateformeSuivi, downloadTarget: String) -> some View {
        Button {
            toggleDownloaded(username, plateforme: plateforme)
        } label: {
            Image(systemName: isDownloaded ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isDownloaded ? DS.accentEmphasis : DS.onSurfaceMuted)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(L("État de téléchargement de \(username)", "Download status for \(username)"))
        .accessibilityValue(isDownloaded
            ? L("Déjà téléchargé", "Already downloaded")
            : L("Non marqué", "Not marked"))
        .accessibilityHint(isDownloaded
            ? L("Retirer la marque", "Remove the mark")
            : L("Marquer comme déjà téléchargé", "Mark as already downloaded"))
        Button {
            onDownloadAll(downloadTarget)
        } label: {
            Image(systemName: "arrow.down.circle")
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(model.running || batch.isRunning)
        .accessibilityLabel(L("Tout télécharger de \(username)", "Download all from \(username)"))
    }

    private func rechargerStockageLocal() {
        etats = SuiviStore.charger(plateforme: .reddit)
        xEtats = SuiviStore.charger(plateforme: .x)
        tikTokEtats = SuiviStore.charger(plateforme: .tiktok)
        xFriends = SuiviStore.pseudosConnus(plateforme: .x)
        tikTokFriends = SuiviStore.pseudosConnus(plateforme: .tiktok)
        let connusReddit = SuiviStore.pseudosConnus(plateforme: .reddit)
        if !connusReddit.isEmpty {
            friends = connusReddit
        }
    }

    private func enregistrerEditionManuelle() {
        guard let pseudoActuel = suiviManuelEnEdition else { return }
        let saisie = pseudoManuelEdite
        erreurEditionManuelle = nil
        do {
            _ = try SuiviStore.renommerSuiviManuel(
                pseudoActuel,
                saisie: saisie,
                plateforme: plateforme
            )
            rechargerSuivisManuels(plateforme: plateforme)
            suiviManuelEnEdition = nil
            pseudoManuelEdite = ""
        } catch {
            let message = error.localizedDescription
            suiviManuelEnEdition = nil
            pseudoManuelEdite = ""
            // Laisser l'alerte d'édition finir sa fermeture avant d'afficher l'erreur.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                erreurEditionManuelle = message
            }
        }
    }

    private func supprimerSuiviManuel(_ pseudo: String, plateforme: PlateformeSuivi) {
        SuiviStore.supprimerSuiviManuel(pseudo, plateforme: plateforme)
        rechargerSuivisManuels(plateforme: plateforme)
    }

    private func rechargerSuivisManuels(plateforme: PlateformeSuivi) {
        switch plateforme {
        case .tiktok:
            tikTokFriends = SuiviStore.pseudosConnus(plateforme: .tiktok)
            tikTokEtats = SuiviStore.charger(plateforme: .tiktok)
        case .x:
            xFriends = SuiviStore.pseudosConnus(plateforme: .x)
            xEtats = SuiviStore.charger(plateforme: .x)
        case .reddit:
            friends = SuiviStore.pseudosConnus(plateforme: .reddit)
            etats = SuiviStore.charger(plateforme: .reddit)
        }
    }

    @MainActor private func load() async {
        loading = true
        defer { loading = false }
        errorMessage = nil
        do {
            let result = try await model.followedUsers()
            try Task.checkCancellation()
            SuiviStore.enregistrerListeDistante(result, plateforme: .reddit)
            friends = SuiviStore.chargerListe(plateforme: .reddit)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            errorMessage = error.localizedDescription
        }
    }

    @MainActor private func restaurerDepuisServeur() async {
        loading = true
        defer { loading = false }
        errorMessage = nil
        await SyncService.shared.restaurer()
        etats = SuiviStore.charger(plateforme: .reddit)
        xEtats = SuiviStore.charger(plateforme: .x)
        tikTokEtats = SuiviStore.charger(plateforme: .tiktok)
        friends = SuiviStore.pseudosConnus(plateforme: .reddit)
        xFriends = SuiviStore.pseudosConnus(plateforme: .x)
        tikTokFriends = SuiviStore.pseudosConnus(plateforme: .tiktok)
    }

    @MainActor private func rafraichir() async {
        if plateforme == .reddit, session.hasSession {
            await load()
        } else if hasSyncKey {
            await restaurerDepuisServeur()
        } else {
            rechargerSuivisManuels(plateforme: plateforme)
        }
        if kDriveConfigured, !model.running {
            await checkKDrive()
        }
    }

    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    /// Date compacte et lisible (jour, mois, heure) pour les lignes de suivi.
    private func dateCourte(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    private func kDriveBadgeText(_ folder: KDriveFolderItem) -> String {
        let timestamp = folder.lastModifiedAt ?? folder.updatedAt ?? 0
        guard timestamp > 0 else { return L("Dans kDrive", "On kDrive") }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        return L("Importé \(Self.relativeDateFormatter.localizedString(for: date, relativeTo: Date()))",
                 "Imported \(Self.relativeDateFormatter.localizedString(for: date, relativeTo: Date()))")
    }

    private func kDriveFolder(pour target: String) -> KDriveFolderItem? {
        kDriveFreshness.remoteFolder(for: target)
    }

    private func collectionPourSuivi(_ pseudo: String, plateforme: PlateformeSuivi) -> UserCollection {
        switch plateforme {
        case .reddit:
            return UserCollection(name: pseudo)
        case .x:
            return UserCollection(name: pseudo, isTwitter: true)
        case .tiktok:
            return UserCollection(name: pseudo, isTikTok: true)
        }
    }

    private func verifierCompte(_ pseudo: String, plateforme: PlateformeSuivi) {
        let collection = collectionPourSuivi(pseudo, plateforme: plateforme)
        kDriveFreshness.startSingleCheck(
            collection: collection,
            model: model,
            token: kDriveToken,
            driveId: kDriveId,
            directoryId: kDriveDirectoryId
        )
    }

    @MainActor
    private func checkKDrive() async {
        guard kDriveConfigured, !kDriveLoading else { return }
        kDriveLoading = true
        defer { kDriveLoading = false }
        do {
            try await kDriveFreshness.refreshDirectoryIndex(
                token: kDriveToken,
                driveId: kDriveId,
                directoryId: kDriveDirectoryId
            )
        } catch {
            // Vérification silencieuse : les erreurs kDrive sont déjà journalisées par KDriveService.
        }
    }
}

struct FollowingUserPosts: View {
    let username: String
    var model: Downloader
    let onDownloadAll: (String) -> Void

    @State private var posts: [Post]?
    @State private var errorMessage: String?
    @State private var loading = false
    @State private var retryCount = 0

    var body: some View {
        // Keep a concrete container alive while state changes so the loading
        // task and navigation modifiers never depend on an empty Group.
        VStack(spacing: 0) {
            if loading || (posts == nil && errorMessage == nil) {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(L("Lecture des posts…", "Loading posts…"))
                        .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                VStack(spacing: DS.space(3)) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle).foregroundStyle(DS.error)
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(DS.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                    Button(L("Réessayer", "Retry")) { retryCount += 1 }
                        .buttonStyle(DSPrimaryButtonStyle())
                }
                .padding(DS.space(6))
            } else if let posts {
                if posts.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray")
                            .font(.largeTitle).foregroundStyle(DS.onSurfaceMuted)
                        Text(L("Aucun post accessible (flux privé ou vide).",
                               "No accessible posts (private or empty feed)."))
                            .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(DS.space(6))
                } else {
                    List(posts) { post in
                        postRow(post)
                    }
                    .listStyle(.insetGrouped)
                }
            }
        }
        .navigationTitle("u/\(username)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    onDownloadAll("u/\(username)")
                } label: {
                    Image(systemName: "arrow.down.circle.fill").font(.title3)
                }
                .disabled(model.running || KDriveBatchController.shared.isRunning)
                .accessibilityLabel(L("Tout télécharger", "Download all"))
            }
        }
        .errorAlert(errorMessage)
        .task(id: retryCount) {
            if posts == nil { await load() }
        }
    }

    private func postRow(_ post: Post) -> some View {
        let media = MediaExtractor.extract(post.html)
        let thumbnail = MediaExtractor.previewImage(post.html)
        let gallery = media.isEmpty && GalleryFeed.linked(post.html)
        return VStack(alignment: .leading, spacing: 4) {
            if media.isEmpty {
                if gallery || thumbnail != nil {
                    FollowingMediaCard(mediaList: [], index: 0, gallery: gallery,
                                       feedID: post.id, galleryID: GalleryFeed.linkedID(post.html),
                                       thumbnail: thumbnail, model: model)
                }
            } else {
                ForEach(Array(media.enumerated()), id: \.offset) { index, _ in
                    FollowingMediaCard(mediaList: media, index: index, gallery: false,
                                       feedID: post.id, galleryID: nil,
                                       thumbnail: thumbnail, model: model)
                }
            }
            Text(post.title).font(.subheadline.weight(.medium)).lineLimit(2)
            HStack(spacing: 8) {
                if let date = post.publishedAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(DS.onSurfaceMuted)
                }
                if media.isEmpty {
                    if gallery {
                        Label(L("Galerie", "Gallery"), systemImage: "photo.stack")
                            .font(.caption2).foregroundStyle(DS.accentEmphasis)
                    } else {
                        Label(thumbnail == nil
                              ? L("Sans média pris en charge", "No supported media")
                              : L("Aperçu uniquement", "Preview only"), systemImage: "slash.circle")
                            .font(.caption2).foregroundStyle(DS.onSurfaceMuted)
                    }
                } else {
                    Label(L("\(media.count) média\(media.count > 1 ? "s" : "")",
                            "\(media.count) media file\(media.count > 1 ? "s" : "")"),
                          systemImage: media.contains(where: mediaIsVideo) ? "video" : "photo")
                        .font(.caption2).foregroundStyle(DS.accentEmphasis)
                }
            }
        }
        .padding(.vertical, DS.space(1))
    }

    private func mediaIsVideo(_ media: Media) -> Bool {
        switch media {
        case .redditVideo, .redgifs: return true
        case .direct(let url): return isVideo(url)
        }
    }

    @MainActor private func load() async {
        loading = true
        defer { loading = false }
        errorMessage = nil
        do {
            let result = try await model.previewPosts(username: username)
            try Task.checkCancellation()
            posts = result
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            errorMessage = error.localizedDescription
        }
    }
}

private struct FollowingPreviewSelection: Identifiable {
    let urls: [URL]
    let selected: URL
    let id = UUID()
}

struct FollowingMediaCard: View {
    let mediaList: [Media]
    let index: Int
    let gallery: Bool
    let feedID: String
    let galleryID: String?
    let thumbnail: URL?
    var model: Downloader
    let isVideoOverride: Bool?
    let displayURL: URL?
    let headers: [String: String]?
    let mirrors: [[URL]]
    @State private var image: UIImage?
    @State private var imageLoaded = false
    @State private var opening = false
    @State private var openRequest = 0
    @State private var errorMessage: String?
    @State private var selection: FollowingPreviewSelection?
    @State private var temporaryURLs: [URL] = []

    init(mediaList: [Media], index: Int, gallery: Bool, feedID: String,
         galleryID: String?, thumbnail: URL?, model: Downloader,
         isVideoOverride: Bool? = nil, displayURL: URL? = nil,
         headers: [String: String]? = nil, mirrors: [[URL]] = []) {
        self.mediaList = mediaList
        self.index = index
        self.gallery = gallery
        self.feedID = feedID
        self.galleryID = galleryID
        self.thumbnail = thumbnail
        self.model = model
        self.isVideoOverride = isVideoOverride
        self.displayURL = displayURL
        self.headers = headers
        self.mirrors = mirrors
    }

    private var item: Media? {
        mediaList.indices.contains(index) ? mediaList[index] : nil
    }

    private var imageURL: URL? {
        if video { return thumbnail }
        if let displayURL { return displayURL }
        if case .direct(let url)? = item { return url }
        return thumbnail
    }

    private var video: Bool {
        if let isVideoOverride { return isVideoOverride }
        switch item {
        case .redditVideo?, .redgifs?: return true
        case .direct(let url)?: return isVideo(url)
        case nil: return false
        }
    }

    /// Une couverture de galerie seule devient ouvrable après résolution du
    /// JSON du post ; une vignette sans média reste un affichage passif.
    private var openable: Bool { item != nil || gallery }

    var body: some View {
        VStack(spacing: 6) {
            if openable {
                Button {
                    opening = true
                    openRequest += 1
                } label: {
                    artwork
                }
                .buttonStyle(.plain)
                .disabled(opening)
                .accessibilityLabel(gallery && item == nil
                    ? L("Ouvrir la galerie", "Open gallery")
                    : video ? L("Lire la vidéo", "Play video") : L("Agrandir l’image", "Enlarge image"))
            } else {
                // A display-only thumbnail is not a disabled control: keep its colors.
                artwork
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("Aperçu uniquement", "Preview only"))
                    .accessibilityAddTraits(.isImage)
            }
        }
        .errorAlert(errorMessage)
        .task(id: imageURL) {
            image = nil
            imageLoaded = false
            defer { imageLoaded = true }
            guard let imageURL else { return }
            do {
                let decoded = try await model.previewThumbnail(imageURL, headers: headers)
                try Task.checkCancellation()
                image = decoded
            } catch {
                // A missing thumbnail does not prevent opening the original.
            }
        }
        .task(id: openRequest) {
            guard openRequest > 0, opening, openable else { return }
            defer { opening = false }
            errorMessage = nil
            do {
                var list = mediaList
                if list.isEmpty, gallery {
                    list = try await model.previewGalleryMedia(feedID: feedID, galleryID: galleryID)
                }
                guard !list.isEmpty else {
                    throw NetworkError.invalid(L("Aucun média trouvé dans la galerie.", "No media found in the gallery."))
                }
                let slots = try await model.previewMediaList(list, headers: headers, mirrors: mirrors)
                // Décision Jev A bug 12 : si annulé entre la fin du téléchargement
                // et l'affichage, on jette tout de suite au lieu de perdre les fichiers.
                if Task.isCancelled {
                    for url in slots.compactMap({ $0 }) { try? FileManager.default.removeItem(at: url) }
                    throw CancellationError()
                }
                let urls = slots.compactMap { $0 }
                guard !urls.isEmpty else {
                    throw NetworkError.invalid(L("Média indisponible.", "Media unavailable."))
                }
                // Position du média touché parmi les résolus ; un média manquant
                // retombe sur le succès le plus proche avant lui.
                let before = slots.prefix(index).compactMap { $0 }.count
                let selected = (index < slots.count ? slots[index] : nil)
                    ?? urls[min(before, urls.count - 1)]
                temporaryURLs = urls
                selection = FollowingPreviewSelection(urls: urls, selected: selected)
            } catch {
                clearTemporaryFiles()
                if !Task.isCancelled, !(error is CancellationError) { errorMessage = error.localizedDescription }
            }
        }
        .fullScreenCover(item: $selection, onDismiss: clearTemporaryFiles) { preview in
            MediaPreview(urls: preview.urls, selectedURL: preview.selected)
        }
        .onDisappear {
            if selection == nil { clearTemporaryFiles() }
        }
    }

    private var artwork: some View {
        ZStack {
            DS.surface
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else if !imageLoaded {
                ProgressView()
            } else if !video {
                // Une vidéo sans vignette publiée n'a pas d'aperçu manquant :
                // le bouton de lecture ci-dessous suffit, sans message d'échec.
                Label(L("Aperçu indisponible", "Preview unavailable"), systemImage: "photo")
                    .font(.caption).foregroundStyle(DS.onSurfaceMuted)
            }
            if opening {
                ProgressView().padding(DS.space(3)).background(.regularMaterial, in: Circle())
            } else if video {
                Image(systemName: "play.circle.fill").font(.largeTitle)
                    .foregroundStyle(DS.onScrim)
                    .padding(DS.space(1))
                    .background(DS.scrim, in: Circle())
            }
        }
        .frame(maxWidth: .infinity).frame(height: 240)
        .clipped().contentShape(Rectangle())
    }

    private func clearTemporaryFiles() {
        for url in temporaryURLs { try? FileManager.default.removeItem(at: url) }
        temporaryURLs = []
    }
}
