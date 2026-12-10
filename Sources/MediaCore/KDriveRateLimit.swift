import Observation
import Foundation

@MainActor
@Observable
public final class KDriveRateLimitCenter {
    public static let shared = KDriveRateLimitCenter()
    public static let pacingEnabledDefaultsKey = "kDriveUploadPacingEnabled"
    public static let pacingLimitDefaultsKey = "kDriveUploadPacingLimit"

    public private(set) var limitedUntil: Date?
    public private(set) var requestsLastMinute: Int = 0
    public private(set) var nextSlotDelay: TimeInterval = 0

    @ObservationIgnored private var pacer: SlidingWindowPacer
    private let defaults: UserDefaults
    /// Limite officielle Infomaniak : 60 requêtes/minute, non augmentable,
    /// quel que soit l'abonnement (kDrive 6 To inclus).
    public static let officialLimitPerMinute = 60
    /// Plafond par défaut (60) : toutes les requêtes kDrive (chunks compris)
    /// passent par `waitForRequestSlot`, espacées uniformément. Le plafond
    /// est réglable de 60 à 600 req/min dans Réglages.
    public static let pacingLimitPerMinute = KDriveUploadPolicy.defaultPacingLimitPerMinute

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.pacer = SlidingWindowPacer(limit: Self.currentPacingLimit(defaults: defaults))
    }

    public nonisolated static func isPacingEnabled(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: pacingEnabledDefaultsKey) == nil { return true }
        return defaults.bool(forKey: pacingEnabledDefaultsKey)
    }

    public nonisolated static func currentPacingLimit(defaults: UserDefaults = .standard) -> Int {
        if defaults.object(forKey: pacingLimitDefaultsKey) == nil {
            return KDriveUploadPolicy.defaultPacingLimitPerMinute
        }
        return KDriveUploadPolicy.clampedPacingLimit(defaults.integer(forKey: pacingLimitDefaultsKey))
    }

    public var isPacingEnabled: Bool {
        Self.isPacingEnabled(defaults: defaults)
    }

    public var pacingLimit: Int {
        Self.currentPacingLimit(defaults: defaults)
    }

    public var apiRateLabel: String {
        isPacingEnabled
            ? "\(requestsLastMinute)/\(pacingLimit) req/min"
            : "\(requestsLastMinute) req/min"
    }

    /// Aligne le pacer sur le plafond courant : `@AppStorage` peut modifier
    /// `UserDefaults` sans passer par `updatePacingLimit`.
    private func syncPacerLimit() {
        let limit = pacingLimit
        if pacer.limit != limit { pacer.updateLimit(limit) }
    }

    /// Applique un nouveau plafond (curseur des Réglages) et rafraîchit
    /// immédiatement l'état affiché.
    public func updatePacingLimit(_ limit: Int, now: Date = Date()) {
        let clamped = KDriveUploadPolicy.clampedPacingLimit(limit)
        pacer.updateLimit(clamped)
        refreshPacingInfo(now: now)
    }

    /// À appeler après chaque réponse kDrive (listing, envoi, test…).
    /// Retient la fenêtre de rate limit (429 ou code d'erreur dédié) et
    /// lève l'état dès qu'une requête réussit après la fenêtre.
    public nonisolated static func register(response: HTTPURLResponse, body: Data?) {
        let retryAfter = response.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) }
        let statusCode = response.statusCode
        let isRateLimitBody = statusCode == 429 || Self.isRateLimitErrorCode(body)
        Task { @MainActor in
            shared.sync(statusCode: statusCode, retryAfter: retryAfter, isRateLimitBody: isRateLimitBody)
        }
    }

    /// À appeler avant chaque requête kDrive (listing, envoi, chunk, test…)
    /// : bloque jusqu'à ce qu'un créneau soit disponible dans la fenêtre
    /// glissante de pacing (si activée), ou que la fenêtre de rate limit
    /// imposée par le serveur (429 / `Retry-After`) soit passée.
    public nonisolated static func waitForRequestSlot() async {
        while true {
            // Arrêt demandé : on sort tout de suite au lieu d'attendre le
            // créneau (le `try?` ci-dessous avale le CancellationError).
            if Task.isCancelled { return }
            let wait = await MainActor.run { shared.reserveSlot() }
            if wait <= 0 { return }
            try? await Task.sleep(nanoseconds: UInt64(max(wait, 0.1) * 1_000_000_000))
        }
    }

    /// Enregistre le départ d'une requête et renvoie le délai (en s) avant le
    /// prochain créneau ; 0 si la requête peut partir immédiatement.
    public func reserveSlot(now: Date = Date()) -> TimeInterval {
        syncPacerLimit()
        if let until = limitedUntil, until > now {
            let wait = until.timeIntervalSince(now)
            if abs(nextSlotDelay - wait) > 0.05 { nextSlotDelay = wait }
            return wait
        }
        guard isPacingEnabled else {
            pacer.record(now: now)
            let count = pacer.count(at: now)
            if requestsLastMinute != count { requestsLastMinute = count }
            if nextSlotDelay != 0 { nextSlotDelay = 0 }
            return 0
        }
        let wait = pacer.reserveSlot(now: now)
        let count = pacer.count(at: now)
        if requestsLastMinute != count { requestsLastMinute = count }
        let nextDelay = pacer.nextSlotWait(now: now)
        if abs(nextSlotDelay - nextDelay) > 0.05 { nextSlotDelay = nextDelay }
        return wait > 0 ? max(wait, 0.1) : 0
    }

    /// Rafraîchit les compteurs de cadence sans consommer de créneau, pour
    /// afficher en continu l'état de l'API pendant un envoi.
    public func refreshPacingInfo(now: Date = Date()) {
        syncPacerLimit()
        let count = pacer.count(at: now)
        if requestsLastMinute != count { requestsLastMinute = count }
        let nextDelay: TimeInterval
        if let until = limitedUntil, until > now {
            nextDelay = until.timeIntervalSince(now)
        } else if isPacingEnabled {
            nextDelay = pacer.nextSlotWait(now: now)
        } else {
            nextDelay = 0
        }
        if abs(nextSlotDelay - nextDelay) > 0.05 { nextSlotDelay = nextDelay }
    }

    /// Codes d'erreur officiels (`error.code`) qui traduisent un rate limit.
    nonisolated private static func isRateLimitErrorCode(_ body: Data?) -> Bool {
        guard let body, !body.isEmpty else { return false }
        // Chemin rapide sur 2xx : évite JSONSerialization si `"error"` absent.
        guard body.range(of: Data("\"error\"".utf8)) != nil,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let result = json["result"] as? String, result == "error"
        else { return false }
        let error = json["error"] as? [String: Any]
        let code = (error?["code"] as? String) ?? ""
        let description = (error?["description"] as? String) ?? ""
        return code.contains("too_many_requests")
            || code.contains("rate_limit")
            || code.contains("limit_exceeded")
            || description.lowercased().contains("too many requests")
    }

    func sync(statusCode: Int, retryAfter: Double?, isRateLimitBody: Bool, now: Date = Date()) {
        syncPacerLimit()
        // Le pacer est alimenté par `reserveSlot` (avant l'envoi) :
        // ne pas compter deux fois la même requête ici.
        let count = pacer.count(at: now)
        if requestsLastMinute != count { requestsLastMinute = count }

        // Mécanisme officiel d'erreur Infomaniak (developer.infomaniak.com) :
        // HTTP 429 ou corps JSON `result: "error"` avec un code de bridage.
        if statusCode == 429 || isRateLimitBody {
            let window = min(max(retryAfter ?? 60, 1), 3600)
            if (limitedUntil ?? .distantPast) < now {
                CoreLog.err(L("kDrive : rate limit API détecté — reprise estimée dans \(Int(window)) s.", "kDrive: API rate limit detected — estimated resume in \(Int(window)) s."))
            }
            let target = max(limitedUntil ?? .distantPast, now.addingTimeInterval(window))
            if limitedUntil != target { limitedUntil = target }
            return
        }
        let effectiveLimit = pacingLimit
        if isPacingEnabled && count > effectiveLimit {
            if let oldest = pacer.oldest(at: now) {
                let resume = oldest.addingTimeInterval(60)
                if (limitedUntil ?? .distantPast) < now {
                    CoreLog.err(L("kDrive : \(count) requêtes API en 60 s (plafond : \(effectiveLimit)/min) — reprise estimée à \(resume.formatted(date: .omitted, time: .standard)).", "kDrive: \(count) API requests in 60 s (cap: \(effectiveLimit)/min) — estimated resume at \(resume.formatted(date: .omitted, time: .standard))."))
                }
                let target = max(limitedUntil ?? .distantPast, resume)
                if limitedUntil != target { limitedUntil = target }
            }
            return
        }
        if (200..<300).contains(statusCode), now > (limitedUntil ?? .distantPast), limitedUntil != nil {
            limitedUntil = nil
        }
    }
}
