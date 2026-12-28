import SwiftUI

extension DefinitionWidget {
    static let demarrage = DefinitionWidget(
        id: "demarrage", nom: "Depuis le démarrage", categorie: .stats, symbole: "power", couleur: .gray,
        resume: "Temps écoulé depuis l’allumage du Mac.", exemple: "3 j 4 h", periode: (60, 60), creer: MoteurDemarrage.init)
}

@Observable final class MoteurDemarrage: Moteur {
    private(set) var date = Date.now
    private(set) var ecoule = 0.0
    override func tic() {
        var t = timeval(), n = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &t, &n, nil, 0) == 0 else { etat = .erreur("La date de démarrage n’a pas pu être lue."); return }
        date = Date(timeIntervalSince1970: Double(t.tv_sec)); ecoule = Date.now.timeIntervalSince(date); etat = .pret
    }
    override var description: String { "Mac démarré depuis \(Formats.duree(ecoule))" }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["88 j 23 h"], legendes: ["Allumé depuis"]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: Formats.duree(ecoule), legende: "Allumé depuis")) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(Formats.duree(ecoule)).font(.system(size: 26, weight: .semibold)).monospacedDigit()
            Ligne(titre: "Démarré le", valeur: date.formatted(Date.FormatStyle(locale: Formats.fr).day().month(.wide).year().hour().minute()))
        })
    }
}
