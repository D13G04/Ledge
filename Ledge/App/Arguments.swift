import Foundation

/// Options de lancement, surtout utiles au développement et aux essais.
enum Arguments {
    private static let liste = CommandLine.arguments
    private static func valeur(_ nom: String) -> String? {
        guard let i = liste.firstIndex(of: nom), i + 1 < liste.count, !liste[i + 1].hasPrefix("--") else { return nil }
        return liste[i + 1]
    }
    /// Ne touche jamais au Dock d'Apple.
    static let garderDock = liste.contains("--garder-dock")
    /// Rend les vues en PNG dans le dossier donné, puis quitte.
    static let captures: URL? = liste.contains("--captures")
        ? URL(filePath: valeur("--captures") ?? "captures", directoryHint: .isDirectory) : nil
    /// Dossier de réglages de remplacement.
    static let donnees: URL? = valeur("--donnees").map { URL(filePath: $0, directoryHint: .isDirectory) }
    /// Limite « fermer » et « quitter » à ces identifiants (essais).
    static let cibles: [String]? = valeur("--cibles").map { $0.split(separator: ",").map(String.init) }
    /// Mesure la consommation au repos.
    static let mesure: URL? = valeur("--mesure").map { URL(filePath: $0) }
    /// Ajoute aux essais l'ouverture réelle de la vue d'ensemble, visible à l'écran.
    static let essaiVueEnsemble = liste.contains("--vue-ensemble")
    /// Ne joue que le suivi de la vue d'ensemble, deux fois de suite.
    static let essaiVueSeule = liste.contains("--vue-seule")
    /// Joue les essais automatiques et écrit leur résultat dans ce fichier.
    static let essais: URL? = valeur("--essais").map { URL(filePath: $0) }
}
