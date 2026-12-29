import AppKit
import Sparkle

/// Mises à jour par Sparkle. Réservé à l'app publiée : les copies de développement, d'essai et de mesure ne cherchent rien.
@Observable final class MisesAJour {
    @ObservationIgnored private let sparkle: SPUStandardUpdaterController?
    /// Recherche quotidienne. Sparkle demande l'accord de l'utilisateur au deuxième lancement.
    private(set) var automatique = false

    static let version: String = {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }()

    init(active: Bool) {
        #if DEBUG
        sparkle = nil
        #else
        sparkle = active ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil) : nil
        #endif
        actualiser()
    }

    var possible: Bool { sparkle != nil }
    func actualiser() { automatique = sparkle?.updater.automaticallyChecksForUpdates ?? false }
    func regler(automatique oui: Bool) { sparkle?.updater.automaticallyChecksForUpdates = oui; actualiser() }
    func rechercher() {
        NSApp.activate()
        sparkle?.checkForUpdates(nil)
    }
}
