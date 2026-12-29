import EventKit
import SwiftUI

extension DefinitionWidget {
    static let evenement = DefinitionWidget(
        id: "evenement", nom: tr("Prochain événement"), categorie: .organisation, symbole: "calendar", couleur: .red,
        resume: tr("Le prochain rendez-vous de ton calendrier."), exemple: "14:30",
        periode: (60, 60), autorisation: .calendrier,
        options: [OptionWidget(id: "journees", titre: tr("Compter les journées entières"), genre: .bascule(false))],
        creer: MoteurEvenement.init)
}

@Observable final class MoteurEvenement: Moteur {
    private(set) var suite: [Evenement] = []

    override func demarrer() { ecouter(.EKEventStoreChanged) { [weak self] in self?.tic() } }
    override func optionsChangees() { tic() }
    override func activer() { Task { await Agenda.demander(.event); tic() } }
    override func tic() {
        if let e = Agenda.etat(.event) { etat = e; return }
        let l = Agenda.evenements(jusqua: .now + 7 * 86400).filter { bascule("journees") || !$0.jourEntier }
        if l != suite { suite = l }
        etat = l.isEmpty ? .vide(tr("Rien")) : .pret
    }
    override var description: String { suite.first.map { "\($0.titre), \($0.quand())" } ?? fiche.nom }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Gabarit.titre], legendes: [fiche.nom, tr("Toute la journée")] + Formats.heuresLarges.flatMap { [tr("Jusqu’à \($0)"), "\(Evenement.jour(.now + 2 * 86400)) \($0)"] }) }
    override func compact() -> AnyView {
        guard let e = suite.first else { return AnyView(EmptyView()) }
        return AnyView(Compact(symbole: fiche.symbole, valeur: e.titre, legende: e.quand()))
    }
    override func panneau() -> AnyView { AnyView(Panneau(suite: suite)) }

    struct Panneau: View {
        let suite: [Evenement]
        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                if suite.isEmpty { Text("Rien de prévu dans les sept prochains jours.").foregroundStyle(.secondary) }
                ForEach(Array(suite.prefix(6).enumerated()), id: \.element.id) { i, e in
                    if i == 0 || !Calendar.current.isDate(suite[i - 1].debut, inSameDayAs: e.debut) {
                        Text(Calendar.current.isDateInToday(e.debut) || e.debut < .now ? tr("Aujourd’hui") : Evenement.jour(e.debut))
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    LigneEvenement(e: e)
                }
                Button("Ouvrir Calendrier") { AppsOuvertes.ouvrir(URL(filePath: "/System/Applications/Calendar.app")) }
            }
        }
    }
}
