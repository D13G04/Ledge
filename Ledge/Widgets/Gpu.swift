import IOKit
import SwiftUI

extension DefinitionWidget {
    static let gpu = DefinitionWidget(
        id: "gpu", nom: tr("Puce graphique"), categorie: .stats, symbole: "cube.transparent", couleur: .teal,
        resume: tr("Charge de la puce graphique."), exemple: Formats.pourcent(0.08), periode: (5, 2), creer: MoteurGpu.init)
}

@Observable final class MoteurGpu: Moteur {
    private(set) var charge = 0.0
    private(set) var memoire: UInt64?
    private(set) var historique: [Double] = []

    override func tic() {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &it) == KERN_SUCCESS else { echec(); return }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            guard let d = IORegistryEntryCreateCFProperty(s, "PerformanceStatistics" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any],
                  let u = d["Device Utilization %"] as? Int else { continue }
            charge = Double(u) / 100
            memoire = d["In use system memory"] as? UInt64
            historique.pousser(charge)
            etat = .pret
            return
        }
        echec()
    }
    private func echec() { etat = .erreur(tr("Ce Mac ne publie pas la charge de sa puce graphique.")) }
    override var description: String { tr("Puce graphique : \(Formats.pourcent(charge))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Formats.pourcent(1)], legendes: [tr("Graphique")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: Formats.pourcent(charge), legende: tr("Graphique"), jauge: charge)) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(Formats.pourcent(charge)).font(.system(size: 30, weight: .semibold)).monospacedDigit()
            Courbe(valeurs: historique, maximum: 1)
            if let m = memoire { Ligne(titre: tr("Mémoire utilisée"), valeur: Formats.memoire(m)) }
        })
    }
}
