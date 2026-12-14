import SwiftUI
import MediaCore

/// Ajout d'un ou plusieurs comptes suivis, avec vérification du compte quand la
/// session de la plateforme est ouverte. Les saisies refusées restent dans le
/// champ pour être corrigées sans tout ressaisir.
struct AjoutSuiviView: View {
    var model: Downloader
    let plateforme: PlateformeSuivi
    var onTermine: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var saisie = ""
    @State private var enCours = false
    @State private var bilan = Bilan()
    @State private var tacheAjout: Task<Void, Never>?

    private struct Bilan {
        var ajoutes: [String] = []
        var dejaSuivis: [String] = []
        var refuses: [String] = []
        var sansVerification: [String] = []
    }

    private var nomPlatforme: String {
        switch plateforme {
        case .reddit: return "Reddit"
        case .x: return "X"
        case .tiktok: return "TikTok"
        }
    }

    private var exemple: String {
        switch plateforme {
        case .reddit: return L("u/pseudo ou lien reddit.com/user/…", "u/username or reddit.com/user/… link")
        case .x: return L("@pseudo ou lien x.com/…", "@username or x.com/… link")
        case .tiktok: return L("@pseudo ou lien tiktok.com/@…", "@username or tiktok.com/@… link")
        }
    }

    private var aide: String {
        switch plateforme {
        case .reddit:
            return L("Un pseudo par ligne. Un compte Reddit ajouté ici reste suivi même s'il ne figure pas dans ta liste d'amis.",
                     "One username per line. A Reddit account added here stays followed even when it is not in your friends list.")
        case .x, .tiktok:
            return L("Un pseudo par ligne, ou plusieurs séparés par des virgules. Chaque compte est vérifié quand la session \(nomPlatforme) est ouverte ; sinon seul le format est contrôlé.",
                     "One username per line, or several separated by commas. Each account is checked when the \(nomPlatforme) session is open; otherwise only the format is validated.")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(exemple, text: $saisie, axis: .vertical)
                        .lineLimit(3...8)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(enCours)
                } header: {
                    Text(L("Comptes à suivre", "Accounts to follow"))
                } footer: {
                    Text(aide)
                }

                if !bilan.ajoutes.isEmpty {
                    Section(L("Ajoutés", "Added")) {
                        ForEach(Array(bilan.ajoutes.enumerated()), id: \.offset) { _, pseudo in
                            Label(pseudo, systemImage: "checkmark.circle.fill")
                        }
                    }
                }

                if !bilan.dejaSuivis.isEmpty {
                    Section(L("Déjà suivis", "Already followed")) {
                        ForEach(Array(bilan.dejaSuivis.enumerated()), id: \.offset) { _, pseudo in
                            Label(pseudo, systemImage: "equal.circle")
                        }
                    }
                }

                if !bilan.refuses.isEmpty {
                    Section {
                        ForEach(Array(bilan.refuses.enumerated()), id: \.offset) { _, refus in
                            Text(refus)
                                .font(.footnote)
                        }
                    } header: {
                        Text(L("Refusés", "Refused"))
                    } footer: {
                        Text(L("Ces saisies restent dans le champ pour être corrigées.",
                               "These entries stay in the field so you can fix them."))
                    }
                }

                if !bilan.sansVerification.isEmpty {
                    Section {
                        Text(L("Ajoutés sans vérification : la session \(nomPlatforme) n'est pas ouverte.",
                               "Added without verification: the \(nomPlatforme) session is not open."))
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle(L("Ajouter un suivi", "Add a follow"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if enCours {
                        ProgressView()
                    } else {
                        Button(L("Ajouter", "Add")) {
                            tacheAjout?.cancel()
                            tacheAjout = Task { await ajouter() }
                        }
                        .disabled(saisie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Fermer", "Close")) {
                        tacheAjout?.cancel()
                        dismiss()
                    }
                }
            }
        }
        .tint(DS.accentEmphasis)
        .onDisappear {
            tacheAjout?.cancel()
            tacheAjout = nil
        }
    }

    @MainActor private func ajouter() async {
        enCours = true
        defer {
            enCours = false
            tacheAjout = nil
        }
        var nouveau = Bilan()
        var restants: [String] = []
        for brut in SuiviStore.decouperSaisie(saisie) {
            if Task.isCancelled { break }
            do {
                let resolution = try await model.resoudreCompteSuivi(brut, plateforme: plateforme)
                try Task.checkCancellation()
                let ajout = SuiviStore.ajouterSuivisManuels(resolution.pseudo, plateforme: plateforme)
                nouveau.ajoutes.append(contentsOf: ajout.ajoutes)
                nouveau.dejaSuivis.append(contentsOf: ajout.dejaSuivis)
                if plateforme != .reddit, !resolution.verifie, !ajout.ajoutes.isEmpty {
                    nouveau.sansVerification.append(contentsOf: ajout.ajoutes)
                }
            } catch is CancellationError {
                break
            } catch {
                nouveau.refuses.append("\(brut) — \(error.localizedDescription)")
                restants.append(brut)
            }
        }
        bilan = nouveau
        saisie = restants.joined(separator: "\n")
        if !nouveau.ajoutes.isEmpty { onTermine() }
    }
}
