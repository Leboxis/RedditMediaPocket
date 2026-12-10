import SwiftUI
import MediaCore

/// Réglages du serveur Cloudflare : adresse du Worker, clé API, et trace de la
/// dernière restauration de sessions. Le reste de l'app n'affiche plus cette
/// adresse ailleurs, pour qu'une installation sache où partent ses données.
struct ServerSettingsView: View {
    @State private var sessions = SessionCookieSyncService.shared
    @AppStorage(ConfigurationAPI.baseURLDefaultsKey) private var adresseEnregistree = ""
    @State private var brouillon = ""
    @State private var message: String?
    @State private var clePresentee = false
    @State private var hasAPIKey = KeychainStore.get() != nil

    private var adresseEffective: String {
        ConfigurationAPI.baseURL.absoluteString
    }

    private var restaurationStatus: String {
        guard let date = sessions.derniereRestauration else {
            return L("Aucune restauration depuis le serveur", "No restore from the server yet")
        }
        let sites = sessions.sitesRestaures.isEmpty
            ? L("aucun site", "no site")
            : sessions.sitesRestaures.joined(separator: ", ")
        return "\(sites) · \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    var body: some View {
        Form {
            Section {
                TextField(L("URL du serveur", "Server URL"), text: $brouillon)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.done)
                    .onSubmit { enregistrer() }
                Button(L("Enregistrer l'adresse", "Save address")) { enregistrer() }
                    .disabled(brouillon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !adresseEnregistree.isEmpty {
                    Button(L("Revenir au serveur par défaut", "Use the default server"), role: .destructive) {
                        reinitialiser()
                    }
                }
            } header: {
                Text(L("Worker Cloudflare", "Cloudflare Worker"))
            } footer: {
                Text(L("Le serveur garde les comptes suivis et les cookies de session. HTTPS obligatoire. La nouvelle adresse s'applique au prochain lancement de l'app.", "The server keeps followed accounts and session cookies. HTTPS required. The new address applies on the next app launch."))
            }

            Section {
                LabeledContent(L("Adresse effective", "Effective address"), value: adresseEffective)
                Button(L(hasAPIKey ? "Modifier la clé API" : "Ajouter la clé API", hasAPIKey ? "Edit the API key" : "Add the API key")) {
                    clePresentee = true
                }
            } header: {
                Text(L("Connexion", "Connection"))
            } footer: {
                Text(L("La clé API est gardée dans le Keychain de l'iPhone. Elle n'est jamais écrite dans les réglages ordinaires.", "The API key is kept in the iPhone Keychain. It is never written in regular settings."))
            }

            Section {
                LabeledContent(L("Dernière restauration", "Last restore"), value: restaurationStatus)
            } header: {
                Text(L("Sessions", "Sessions"))
            } footer: {
                Text(L("Au lancement, les cookies de session sauvegardés sur le serveur sont réinjectés dans les connexions de l'app. Cette ligne dit lesquels ont été repris.", "At launch, session cookies saved on the server are restored into the app sessions. This line tells which ones were restored."))
            }

            if let message {
                Section {
                    Text(message).foregroundStyle(.secondary)
                }
            }
        }
        .tint(DS.accentEmphasis)
        .navigationTitle(L("Serveur", "Server"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $clePresentee) {
            APIKeySettingsView()
        }
        .onChange(of: clePresentee) { _, presented in
            if !presented { hasAPIKey = KeychainStore.get() != nil }
        }
        .task {
            hasAPIKey = KeychainStore.get() != nil
            if brouillon.isEmpty { brouillon = adresseEnregistree }
        }
    }

    private func enregistrer() {
        let texte = brouillon.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = ConfigurationAPI.normalize(texte) else {
            message = L("Adresse refusée : il faut une adresse HTTPS complète, par exemple https://mon-api.example.workers.dev/", "Address rejected: a full HTTPS address is required, for example https://mon-api.example.workers.dev/")
            return
        }
        adresseEnregistree = url.absoluteString
        brouillon = url.absoluteString
        message = L("Adresse enregistrée. Elle sera utilisée au prochain lancement.", "Address saved. It will be used on the next app launch.")
    }

    private func reinitialiser() {
        adresseEnregistree = ""
        brouillon = ""
        message = L("Adresse par défaut rétablie : \(ConfigurationAPI.defaultBaseURLString)", "Default address restored: \(ConfigurationAPI.defaultBaseURLString)")
    }
}
