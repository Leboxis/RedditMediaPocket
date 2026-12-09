import SwiftUI
import WebKit
import Combine
import MediaCore

@Observable
@MainActor final class RedditSession: NSObject, WKHTTPCookieStoreObserver {
    static let shared = RedditSession()
    let store = WKWebsiteDataStore.default()
    private(set) var hasSession = false
    private(set) var revision = 0
    private(set) var clearing = false
    private override init() {
        super.init()
        store.httpCookieStore.add(self)
        Task { await refresh() }
    }
    nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { @MainActor in await self.refresh() }
    }
    private func allCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            store.httpCookieStore.getAllCookies { continuation.resume(returning: $0) }
        }
    }
    func refresh() async {
        let cookies = await allCookies()
        hasSession = cookies.contains {
            $0.name == "reddit_session" && RedditCookiePolicy.header(cookies: [$0], for: URL(string: "https://www.reddit.com/")!) != nil
        }
        revision += 1
    }
    func cookieHeader(for url: URL) async -> String? {
        guard !clearing, RedditCookiePolicy.allows(url) else { return nil }
        let cookies = await allCookies()
        guard !clearing else { return nil }
        return RedditCookiePolicy.header(cookies: cookies, for: url)
    }
    func logout() async {
        clearing = true
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { continuation.resume() }
        }
        hasSession = false; revision += 1; clearing = false
        NotificationCenter.default.post(name: .pocketSessionsDidChange, object: nil)
    }
}

struct RedditLogin: View {
    @AppStorage(AppLanguage.defaultsKey) private var language = AppLanguage.current
    @Environment(\.dismiss) private var dismiss
    @State private var session = RedditSession.shared
    @State private var message = ""
    @State private var errorMessage: String?
    @State private var showsFeedPreferences = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(DS.onSurfaceMuted).padding(DS.space(3)) }
                RedditWebLogin(errorMessage: $errorMessage, showsFeedPreferences: showsFeedPreferences)
                    .id(showsFeedPreferences)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(session.hasSession ? L("Reddit · session détectée", "Reddit · session detected") : "reddit.com")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(showsFeedPreferences ? L("Connexion", "Sign in") : L("Flux privés", "Private feeds")) {
                        showsFeedPreferences.toggle()
                        message = showsFeedPreferences ? L("Ouvre prefs/feeds pour détecter ton compte (les sauvegardés passent par le listing JSON, plus par RSS), puis ferme cette fenêtre.", "Open prefs/feeds to detect your account (saved posts go through the JSON listing, not RSS anymore), then close this window.") : ""
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await session.refresh(); dismiss() } } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L("Fermer la connexion", "Close sign-in"))
                }
            }
        }
        .errorAlert(errorMessage, onDismiss: { errorMessage = nil })
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

private struct RedditWebLogin: UIViewControllerRepresentable {
    @Binding var errorMessage: String?
    let showsFeedPreferences: Bool
    func makeCoordinator() -> Coordinator { Coordinator(errorMessage: $errorMessage) }
    func makeUIViewController(context: Context) -> UIViewController {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = RedditSession.shared.store
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.scrollView.keyboardDismissMode = .interactive
        let address = showsFeedPreferences ? "https://old.reddit.com/prefs/feeds/" : "https://www.reddit.com/login/"
        view.load(URLRequest(url: URL(string: address)!))
        let controller = UIViewController()
        controller.view.backgroundColor = .systemBackground
        view.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: controller.view.topAnchor),
            view.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: controller.view.keyboardLayoutGuide.topAnchor)
        ])
        return controller
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
        for case let view as WKWebView in controller.view.subviews { view.stopLoading(); view.navigationDelegate = nil }
    }
    final class Coordinator: NSObject, WKNavigationDelegate {
        @Binding var errorMessage: String?
        init(errorMessage: Binding<String?>) { _errorMessage = errorMessage }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard navigationAction.targetFrame?.isMainFrame != false else { decisionHandler(.allow); return }
            guard let url = navigationAction.request.url, RedditCookiePolicy.allows(url) else {
                errorMessage = L("Utilise la connexion Reddit par identifiant et mot de passe.", "Sign in to Reddit with your username and password.")
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.isForMainFrame {
                guard let url = navigationResponse.response.url, RedditCookiePolicy.allows(url) else { decisionHandler(.cancel); return }
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            errorMessage = nil
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in await RedditSession.shared.refresh() }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            guard (error as? URLError)?.code != .cancelled else { return }
            errorMessage = L("Connexion indisponible. Ferme puis réessaie.", "Sign-in unavailable. Close and try again.")
        }
    }
}

// Rebuild cookies for each redirect, preventing forwarding to a media CDN or third party.
final class SafeRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let destination = request.url, let source = response.url,
              let url = SavedFeed.redirectURL(from: source, to: destination) else {
            LogCenter.err(L("Redirection refusée depuis \(LogDiagnostics.requestSummary(response.url ?? request.url ?? URL(string: "https://reddit.com/")!)) : destination incompatible.", "Redirect denied from \(LogDiagnostics.requestSummary(response.url ?? request.url ?? URL(string: "https://reddit.com/")!)): incompatible destination."))
            completionHandler(nil); return
        }
        LogCenter.net(L("Redirection : \(LogDiagnostics.requestSummary(source)) → \(LogDiagnostics.requestSummary(url)).", "Redirect: \(LogDiagnostics.requestSummary(source)) → \(LogDiagnostics.requestSummary(url))."))
        Task { @MainActor in
            var redirected = request
            redirected.url = url
            redirected.setValue(nil, forHTTPHeaderField: "Cookie")
            if url.host != response.url?.host { redirected.setValue(nil, forHTTPHeaderField: "Authorization") }
            // Anti-hotlink X-Fetish : conserve le Referer d'album sur le
            // stockage, sinon `remote_control.php` répond HTTP 403.
            if XFetishAPI.isXFetish(url) {
                let current = task.currentRequest ?? task.originalRequest
                if redirected.value(forHTTPHeaderField: "Referer") == nil,
                   let referer = current?.value(forHTTPHeaderField: "Referer") {
                    redirected.setValue(referer, forHTTPHeaderField: "Referer")
                }
                if redirected.value(forHTTPHeaderField: "Referer") == nil {
                    redirected.setValue("https://x-fetish.tube/", forHTTPHeaderField: "Referer")
                }
                if redirected.value(forHTTPHeaderField: "Origin") == nil {
                    redirected.setValue(current?.value(forHTTPHeaderField: "Origin") ?? "https://x-fetish.tube", forHTTPHeaderField: "Origin")
                }
            } else if XMegaDriveAPI.isXMegaDrive(url) {
                let current = task.currentRequest ?? task.originalRequest
                if redirected.value(forHTTPHeaderField: "Referer") == nil,
                   let referer = current?.value(forHTTPHeaderField: "Referer") {
                    redirected.setValue(referer, forHTTPHeaderField: "Referer")
                }
                if redirected.value(forHTTPHeaderField: "Referer") == nil {
                    redirected.setValue("https://www.xmegadrive.com/", forHTTPHeaderField: "Referer")
                }
                if redirected.value(forHTTPHeaderField: "Origin") == nil {
                    redirected.setValue(current?.value(forHTTPHeaderField: "Origin") ?? "https://www.xmegadrive.com", forHTTPHeaderField: "Origin")
                }
            }
            if let cookie = await RedditSession.shared.cookieHeader(for: url) {
                redirected.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
            // X suit la même règle après une redirection : reconstruit pour la
            // destination, retiré dès que l'hôte change, et jamais transmis au
            // CDN média (exclu par `XTwitterCookiePolicy`).
            if let cookie = await XSession.shared.cookieHeader(for: url) {
                redirected.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
            // TikTok suit la même règle après une redirection : reconstruit
            // pour la destination, retiré dès que l'hôte change, et jamais
            // transmis au CDN de médias (exclu par `TikTokCookiePolicy`).
            if let cookie = await TikTokSession.shared.cookieHeader(for: url) {
                redirected.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
            // Instagram suit la même règle après une redirection : reconstruit
            // pour la destination, jamais transmis aux CDN médias.
            if let cookie = await InstagramSession.shared.cookieHeader(for: url) {
                redirected.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
            completionHandler(redirected)
        }
    }
}

