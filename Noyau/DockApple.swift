import Foundation

/// Accès aux préférences du Dock, remplaçable par un double en mémoire dans les tests.
protocol PreferencesDock {
    func lire(_ cle: String) -> Any?
    func ecrire(_ cle: String, _ valeur: Any?)
    func appliquer() -> Bool
}

/// Masque le Dock d'Apple et le remet exactement dans son état d'origine.
///
/// - `dock-origine.plist` : sauvegarde du masquage en cours. Sa présence veut dire « le Dock est masqué par Ledge ».
/// - `dock-premiere-sauvegarde.plist` : toute première sauvegarde, jamais modifiée ni supprimée.
struct GardienDock {
    static let cles = ["autohide", "autohide-delay", "autohide-time-modifier"]
    /// Délai volontairement énorme : il sert aussi de signature pour reconnaître nos propres valeurs.
    static let delaiLedge = 86_400.0

    enum Erreur: Error, Equatable { case sauvegardeImpossible, dejaMasqueSansSauvegarde, sauvegardeIllisible, valeursDifferentes, relanceImpossible }

    let dossier: URL
    let preferences: PreferencesDock

    var sauvegarde: URL { dossier.appending(path: "dock-origine.plist") }
    var premiere: URL { dossier.appending(path: "dock-premiere-sauvegarde.plist") }
    var estMasque: Bool { FileManager.default.fileExists(atPath: sauvegarde.path) }

    private func valeursActuelles() -> [String: Any] {
        Self.cles.reduce(into: [:]) { r, c in r[c] = preferences.lire(c) }
    }
    private func lireSauvegarde(_ url: URL) -> [String: Any]? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]
    }

    func masquer() throws {
        if !estMasque {
            let actuelles = valeursActuelles()
            // Nos valeurs sont en place mais la sauvegarde a disparu : ne pas les prendre pour l'état d'origine.
            if (actuelles["autohide-delay"] as? NSNumber)?.doubleValue == Self.delaiLedge {
                guard lireSauvegarde(premiere) != nil else { throw Erreur.dejaMasqueSansSauvegarde }
                try FileManager.default.copyItem(at: premiere, to: sauvegarde)
            } else {
                guard let d = try? PropertyListSerialization.data(fromPropertyList: actuelles, format: .xml, options: 0)
                else { throw Erreur.sauvegardeImpossible }
                do {
                    try d.write(to: sauvegarde, options: [.withoutOverwriting])
                    if !FileManager.default.fileExists(atPath: premiere.path) { try d.write(to: premiere, options: [.withoutOverwriting]) }
                } catch { throw Erreur.sauvegardeImpossible }
            }
            guard lireSauvegarde(sauvegarde) != nil else { throw Erreur.sauvegardeIllisible }
        }
        preferences.ecrire("autohide", true)
        preferences.ecrire("autohide-delay", Self.delaiLedge)
        guard preferences.appliquer() else { throw Erreur.relanceImpossible }
    }

    /// Remet chaque valeur, ou l'absence de valeur, puis vérifie avant d'effacer la sauvegarde.
    func restaurer() throws {
        guard estMasque else { return }
        guard let origine = lireSauvegarde(sauvegarde) ?? lireSauvegarde(premiere) else { throw Erreur.sauvegardeIllisible }
        for c in Self.cles { preferences.ecrire(c, origine[c]) }
        let relance = preferences.appliquer()
        guard NSDictionary(dictionary: valeursActuelles()).isEqual(to: origine) else { throw Erreur.valeursDifferentes }
        guard relance else { throw Erreur.relanceImpossible }
        try FileManager.default.removeItem(at: sauvegarde)
    }
}

/// Préférences réelles du Dock d'Apple. Le domaine est paramétrable pour les essais.
struct PreferencesDockReelles: PreferencesDock {
    var domaine = "com.apple.dock"
    var relancer = true

    func lire(_ cle: String) -> Any? {
        CFPreferencesAppSynchronize(domaine as CFString)
        return CFPreferencesCopyValue(cle as CFString, domaine as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    func ecrire(_ cle: String, _ valeur: Any?) {
        CFPreferencesSetValue(cle as CFString, valeur as CFPropertyList?, domaine as CFString,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    /// Le Dock ne relit ses réglages qu'à son lancement ; macOS le relance aussitôt.
    func appliquer() -> Bool {
        guard CFPreferencesAppSynchronize(domaine as CFString) else { return false }
        guard relancer else { return true }
        let p = Process()
        p.executableURL = URL(filePath: "/usr/bin/killall"); p.arguments = ["Dock"]
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus == 0 } catch { return false }
    }
}
