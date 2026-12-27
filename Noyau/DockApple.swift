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
/// - `dock-premiere-sauvegarde-2.plist` : la même, avec la taille du Dock, si la précédente date d'avant ce réglage.
struct GardienDock {
    static let clesAnciennes = ["autohide", "autohide-delay", "autohide-time-modifier"]
    static let cles = clesAnciennes + ["tilesize"]
    /// Liste des clés couvertes par une sauvegarde : distingue une valeur absente d'une valeur jamais relevée.
    static let marque = "ledge-cles"
    /// La vue d'ensemble des fenêtres montre toujours le Dock : minuscule, il tient derrière la barre de Ledge.
    static let tailleLedge = 1
    /// Délai volontairement énorme : il sert aussi de signature pour reconnaître nos propres valeurs.
    static let delaiLedge = 86_400.0

    enum Erreur: Error, Equatable { case sauvegardeImpossible, dejaMasqueSansSauvegarde, sauvegardeIllisible, valeursDifferentes, relanceImpossible }

    let dossier: URL
    let preferences: PreferencesDock

    var sauvegarde: URL { dossier.appending(path: "dock-origine.plist") }
    var premiere: URL { dossier.appending(path: "dock-premiere-sauvegarde.plist") }
    var premiereComplete: URL { dossier.appending(path: "dock-premiere-sauvegarde-2.plist") }
    private var secours: URL { FileManager.default.fileExists(atPath: premiereComplete.path) ? premiereComplete : premiere }
    var estMasque: Bool { FileManager.default.fileExists(atPath: sauvegarde.path) }

    private func clesDe(_ s: [String: Any]) -> [String] { s[Self.marque] as? [String] ?? Self.clesAnciennes }
    private func valeursActuelles(_ cles: [String]) -> [String: Any] {
        cles.reduce(into: [:]) { r, c in r[c] = preferences.lire(c) }
    }
    private func lireSauvegarde(_ url: URL) -> [String: Any]? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]
    }

    func masquer() throws {
        if !estMasque {
            var actuelles = valeursActuelles(Self.cles)
            // Nos valeurs sont en place mais la sauvegarde a disparu : ne pas les prendre pour l'état d'origine.
            if (actuelles["autohide-delay"] as? NSNumber)?.doubleValue == Self.delaiLedge {
                guard lireSauvegarde(secours) != nil else { throw Erreur.dejaMasqueSansSauvegarde }
                try FileManager.default.copyItem(at: secours, to: sauvegarde)
            } else {
                actuelles[Self.marque] = Self.cles
                guard let d = try? PropertyListSerialization.data(fromPropertyList: actuelles, format: .xml, options: 0)
                else { throw Erreur.sauvegardeImpossible }
                do {
                    try d.write(to: sauvegarde, options: [.withoutOverwriting])
                    if !FileManager.default.fileExists(atPath: premiere.path) { try d.write(to: premiere, options: [.withoutOverwriting]) }
                    else if lireSauvegarde(premiere)?[Self.marque] == nil, !FileManager.default.fileExists(atPath: premiereComplete.path) {
                        try d.write(to: premiereComplete, options: [.withoutOverwriting])
                    }
                } catch { throw Erreur.sauvegardeImpossible }
            }
            guard lireSauvegarde(sauvegarde) != nil else { throw Erreur.sauvegardeIllisible }
        }
        // Une sauvegarde d'avant ce réglage ne permettrait pas de rendre la taille : ne pas y toucher.
        let couvertes = lireSauvegarde(sauvegarde).map(clesDe) ?? []
        preferences.ecrire("autohide", true)
        preferences.ecrire("autohide-delay", Self.delaiLedge)
        if couvertes.contains("tilesize") { preferences.ecrire("tilesize", Self.tailleLedge) }
        guard preferences.appliquer() else { throw Erreur.relanceImpossible }
    }

    /// Remet chaque valeur, ou l'absence de valeur, puis vérifie avant d'effacer la sauvegarde.
    func restaurer() throws {
        guard estMasque else { return }
        guard var origine = lireSauvegarde(sauvegarde) ?? lireSauvegarde(secours) else { throw Erreur.sauvegardeIllisible }
        let cles = clesDe(origine)
        origine[Self.marque] = nil
        for c in cles { preferences.ecrire(c, origine[c]) }
        let relance = preferences.appliquer()
        guard NSDictionary(dictionary: valeursActuelles(cles)).isEqual(to: origine) else { throw Erreur.valeursDifferentes }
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
