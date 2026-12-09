import Foundation

/// Requêtes XMegaDrive alignées sur le lecteur web (`kt_player`) :
/// `get_file` redirige vers `video*.xmegadrive.com/remote_control.php?file=…&acctoken=…`.
/// Ces en-têtes reproduisent le trafic du navigateur. Le jeton reste dans l'URL,
/// jamais dans les logs (voir `LogDiagnostics`).
public enum XMegaDriveAPI {
    public static let siteRoot = URL(string: "https://www.xmegadrive.com/")!

    public static func isXMegaDrive(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "xmegadrive.com" || host.hasSuffix(".xmegadrive.com")
    }

    public static let userAgent = XFetishAPI.userAgent
    public static let videoAccept = XFetishAPI.videoAccept

    public static func headers(referer: URL? = nil, accept: String = XMegaDriveAPI.videoAccept) -> [String: String] {
        [
            "Referer": referer?.absoluteString ?? "https://www.xmegadrive.com/",
            "Origin": "https://www.xmegadrive.com",
            "Accept": accept,
        ]
    }
}
