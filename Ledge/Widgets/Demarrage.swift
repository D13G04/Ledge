import SwiftUI

extension DefinitionWidget {
    static let demarrage = DefinitionWidget(
        id: "demarrage", nom: tr("Depuis le démarrage"), categorie: .stats, symbole: "power", couleur: .gray,
        resume: tr("Temps écoulé depuis l’allumage du Mac."), exemple: Formats.duree(273_600), periode: (60, 60), creer: MoteurDemarrage.init)
}

@Observable final class MoteurDemarrage: Moteur {
    private(set) var date = Date.now
    private(set) var ecoule = 0.0
    override func tic() {
        var t = timeval(), n = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &t, &n, nil, 0) == 0 else { etat = .erreur(tr("La date de démarrage n’a pas pu être lue.")); return }
        date = Date(timeIntervalSince1970: Double(t.tv_sec)); ecoule = Date.now.timeIntervalSince(date); etat = .pret
    }
    override var description: String { tr("Mac démarré depuis \(Formats.duree(ecoule))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Formats.duree(86400 * 88.99)], legendes: [tr("Allumé depuis")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: Formats.duree(ecoule), legende: tr("Allumé depuis"))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(Formats.duree(ecoule)).font(.system(size: 26, weight: .semibold)).monospacedDigit()
            Ligne(titre: tr("Démarré le"), valeur: date.formatted(Date.FormatStyle(locale: Langue.courante.locale).day().month(.wide).year().hour().minute()))
        })
    }
}
