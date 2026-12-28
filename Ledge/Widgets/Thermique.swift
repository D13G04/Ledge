import SwiftUI

extension DefinitionWidget {
    static let thermique = DefinitionWidget(
        id: "thermique", nom: "État thermique", categorie: .stats, symbole: "thermometer.medium", couleur: .green,
        resume: "Indique si le Mac ralentit pour refroidir.", exemple: "Normal", creer: MoteurThermique.init)
}

@Observable final class MoteurThermique: Moteur {
    private(set) var niveau = ProcessInfo.ThermalState.nominal
    override func demarrer() {
        lire()
        ecouter(ProcessInfo.thermalStateDidChangeNotification) { [weak self] in self?.lire() }
    }
    private func lire() { niveau = ProcessInfo.processInfo.thermalState; etat = .pret }
    private var texte: (String, String, Color?) {
        switch niveau {
        case .nominal: ("Normal", "Le Mac tourne à pleine vitesse.", nil)
        case .fair: ("Tiède", "Le Mac chauffe un peu, sans effet visible.", nil)
        case .serious: ("Chaud", "macOS réduit les performances pour refroidir le Mac.", .orange)
        case .critical: ("Critique", "Le Mac doit refroidir. Ferme les apps les plus gourmandes.", .red)
        @unknown default: ("Inconnu", "", nil)
        }
    }
    override var description: String { "État thermique : \(texte.0)" }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["Normal", "Tiède", "Chaud", "Critique", "Inconnu"], legendes: ["Thermique"]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: texte.0, legende: "Thermique", teinte: texte.2)) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(texte.0).font(.system(size: 26, weight: .semibold))
            Text(texte.1).foregroundStyle(.secondary)
            Text("macOS donne ce niveau à la place d’une température en degrés.").font(.caption).foregroundStyle(.secondary)
        })
    }
}
