import SwiftUI

extension DefinitionWidget {
    static let thermique = DefinitionWidget(
        id: "thermique", nom: tr("État thermique"), categorie: .stats, symbole: "thermometer.medium", couleur: .green,
        resume: tr("Indique si le Mac ralentit pour refroidir."), exemple: tr("Normal"), creer: MoteurThermique.init)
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
        case .nominal: (tr("Normal"), tr("Le Mac tourne à pleine vitesse."), nil)
        case .fair: (tr("Tiède"), tr("Le Mac chauffe un peu, sans effet visible."), nil)
        case .serious: (tr("Chaud"), tr("macOS réduit les performances pour refroidir le Mac."), .orange)
        case .critical: (tr("Critique"), tr("Le Mac doit refroidir. Ferme les apps les plus gourmandes."), .red)
        @unknown default: (tr("Inconnu"), "", nil)
        }
    }
    override var description: String { tr("État thermique : \(texte.0)") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [tr("Normal"), tr("Tiède"), tr("Chaud"), tr("Critique"), tr("Inconnu")], legendes: [tr("Thermique")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: texte.0, legende: tr("Thermique"), teinte: texte.2)) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(texte.0).font(.system(size: 26, weight: .semibold))
            Text(texte.1).foregroundStyle(.secondary)
            Text("macOS donne ce niveau à la place d’une température en degrés.").font(.caption).foregroundStyle(.secondary)
        })
    }
}
