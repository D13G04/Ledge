import Foundation

/// Suit une position exactement tant qu'elle avance normalement. Si elle saute, l'écart est rattrapé en douceur.
struct SuiviDoux {
    /// Vitesse, en parcours par seconde, au-delà de laquelle un mouvement est un saut. Mission Control ne dépasse pas 10.
    static let vitesse = 11.0
    static let duree = 0.26
    private var derniere: CGFloat = 0, valeur: CGFloat = 0
    private var ecart: CGFloat = 0
    private var tEcart = -1.0, tDernier: Double

    init(_ t: Double = 0) { tDernier = t }

    /// Plus rien à rattraper.
    var pose: Bool { abs(valeur - derniere) < 0.002 }

    mutating func suivre(_ cible: CGFloat, _ t: Double) -> CGFloat {
        let saut = cible - derniere
        // Au-delà d'un soixantième de seconde, l'image est en retard : le chemin manqué se rattrape aussi en douceur.
        if abs(saut) > Self.vitesse * min(1.0 / 60, max(1.0 / 120, t - tDernier)) + 0.02 {
            ecart = cible - valeur; tEcart = t
        }
        derniere = cible; tDernier = t
        let x = tEcart < 0 ? 1 : min(1, (t - tEcart) / Self.duree)
        valeur = cible - ecart * (1 - x * x * (3 - 2 * x))
        return min(1, max(0, valeur))
    }
}
