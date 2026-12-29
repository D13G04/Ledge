import Foundation

nonisolated struct TicsProcesseur: Equatable, Sendable {
    var utilisateur: UInt64 = 0, systeme: UInt64 = 0, inactif: UInt64 = 0, nice: UInt64 = 0
}

nonisolated struct ChargeProcesseur: Equatable, Sendable {
    var utilisateur = 0.0, systeme = 0.0
    var total: Double { utilisateur + systeme }

    /// Part de temps occupé entre deux relevés (0…1). Les compteurs du noyau sont sur 32 bits et peuvent reboucler.
    init(avant: TicsProcesseur, apres: TicsProcesseur) {
        func ecart(_ a: UInt64, _ b: UInt64) -> Double { Double(b >= a ? b - a : b + (1 << 32) - a) }
        let u = ecart(avant.utilisateur, apres.utilisateur) + ecart(avant.nice, apres.nice)
        let s = ecart(avant.systeme, apres.systeme)
        let total = u + s + ecart(avant.inactif, apres.inactif)
        guard total > 0 else { return }
        utilisateur = u / total; systeme = s / total
    }
    init(utilisateur: Double = 0, systeme: Double = 0) { self.utilisateur = utilisateur; self.systeme = systeme }

    static func moyenne(_ l: [ChargeProcesseur]) -> ChargeProcesseur {
        guard !l.isEmpty else { return ChargeProcesseur() }
        return ChargeProcesseur(utilisateur: l.map(\.utilisateur).reduce(0, +) / Double(l.count),
                                systeme: l.map(\.systeme).reduce(0, +) / Double(l.count))
    }
}

nonisolated enum Calculs {
    /// Débit en octets par seconde. Un compteur qui recule (interface relancée) donne zéro.
    static func debit(avant: UInt64, apres: UInt64, secondes: Double) -> Double {
        guard secondes > 0, apres >= avant else { return 0 }
        return Double(apres - avant) / secondes
    }

    /// Place d'arrivée d'un élément déplacé, d'après les centres des autres éléments.
    static func indexDepose(centres: [CGFloat], depart: Int, position: CGFloat) -> Int {
        guard centres.indices.contains(depart) else { return depart }
        var i = depart
        while i + 1 < centres.count, position > centres[i + 1] { i += 1 }
        while i > 0, position < centres[i - 1] { i -= 1 }
        return i
    }

    /// Cibles de « Tout quitter ». Le Finder, Ledge et les apps épinglées n'en font jamais partie.
    static func ciblesToutQuitter(ouvertes: [String], epinglees: [String], ledge: String, autorisees: [String]? = nil) -> [String] {
        let exclues = Set(epinglees).union(["com.apple.finder", ledge])
        return ouvertes.filter { !exclues.contains($0) && (autorisees?.contains($0) ?? true) }
    }

    /// Cadre de la barre, centrée en bas de la zone utile.
    static func cadreBarre(ecran: CGRect, zoneUtile: CGRect, taille: CGSize, marge: CGFloat) -> CGRect {
        CGRect(x: (ecran.midX - taille.width / 2).rounded(), y: (zoneUtile.minY + marge).rounded(),
               width: taille.width, height: taille.height)
    }

    /// Cadre d'un panneau au-dessus de son point d'ancrage, gardé dans l'écran.
    static func cadreAuDessus(ancre: CGRect, taille: CGSize, ecran: CGRect, ecart: CGFloat) -> CGRect {
        let maxX = max(ecran.minX + 8, ecran.maxX - taille.width - 8)
        let x = (ancre.midX - taille.width / 2).borne((ecran.minX + 8)...maxX)
        return CGRect(x: x.rounded(), y: ancre.maxY + ecart, width: taille.width, height: taille.height)
    }

    /// Passe des coordonnées CoreGraphics (origine en haut) aux coordonnées AppKit (origine en bas).
    static func versAppKit(_ r: CGRect, hauteurEcranPrincipal h: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    /// Réduction automatique quand la barre dépasserait de l'écran, par pas de 5 % pour rester stable.
    static func echelle(largeurNaturelle: CGFloat, disponible: CGFloat) -> CGFloat {
        guard largeurNaturelle > disponible, largeurNaturelle > 0 else { return 1 }
        return max(0.5, (disponible / largeurNaturelle * 20).rounded(.down) / 20)
    }
}

extension Calculs {
    /// Pastille du dossier des apps ouvertes : la somme si toutes sont des nombres, sinon un simple point.
    static func pastilleReunie(_ l: [String]) -> String? {
        guard !l.isEmpty else { return nil }
        let n = l.compactMap { Int($0) }
        return n.count == l.count ? pastilleCourte(String(n.reduce(0, +))) : l.count == 1 ? pastilleCourte(l[0]) : "•"
    }
    static func pastilleCourte(_ s: String) -> String {
        if let n = Int(s), n > 999 { return "999+" }
        return s.count > 4 ? "•" : s
    }
}
