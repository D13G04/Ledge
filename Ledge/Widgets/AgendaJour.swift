import EventKit
import SwiftUI

extension DefinitionWidget {
    static let agenda = DefinitionWidget(
        id: "agenda", nom: tr("Agenda du jour"), categorie: .organisation, symbole: "list.bullet.rectangle", couleur: .red,
        resume: tr("Ce qui reste au programme aujourd’hui."), exemple: tr("3 restants"),
        periode: (60, 60), autorisation: .calendrier, creer: MoteurAgenda.init)
}

@Observable final class MoteurAgenda: Moteur {
    private(set) var suite: [Evenement] = []
    override func demarrer() { ecouter(.EKEventStoreChanged) { [weak self] in self?.tic() } }
    override func activer() { Task { await Agenda.demander(.event); tic() } }
    override func tic() {
        if let e = Agenda.etat(.event) { etat = e; return }
        let minuit = Calendar.current.startOfDay(for: .now + 86400)
        let l = Agenda.evenements(jusqua: minuit).filter { $0.debut < minuit }
        if l != suite { suite = l }
        etat = l.isEmpty ? .vide(tr("Libre")) : .pret
    }
    override var description: String { suite.isEmpty ? tr("Rien de plus aujourd’hui") : tr("\(suite.count) événements restants aujourd’hui") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [tr("88 restants")], legendes: [tr("Aujourd’hui")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: suite.count == 1 ? tr("1 restant") : tr("\(suite.count) restants"), legende: tr("Aujourd’hui")))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            if suite.isEmpty { Text("Plus rien au programme aujourd’hui.").foregroundStyle(.secondary) }
            ForEach(suite.prefix(9)) { LigneEvenement(e: $0) }
            if suite.count > 9 { Text("et \(suite.count - 9) de plus").font(.caption).foregroundStyle(.secondary) }
            Button("Ouvrir Calendrier") { AppsOuvertes.ouvrir(URL(filePath: "/System/Applications/Calendar.app")) }
        })
    }
}
