import EventKit
import SwiftUI

extension DefinitionWidget {
    static let rappels = DefinitionWidget(
        id: "rappels", nom: tr("Rappels"), categorie: .organisation, symbole: "checklist", couleur: .orange,
        resume: tr("Tes rappels du jour et en retard, à cocher."), exemple: tr("2 à faire"),
        autorisation: .rappels,
        options: [OptionWidget(id: "portee", titre: tr("Montrer"), genre: .choix([("jour", tr("Aujourd’hui et en retard")), ("tous", tr("Tous les rappels"))], "jour"))],
        creer: MoteurRappels.init)
}

nonisolated struct Rappel: Identifiable, Equatable, Sendable { let id: String, titre: String, echeance: Date? }

@Observable final class MoteurRappels: Moteur {
    private(set) var liste: [Rappel] = []
    override func demarrer() {
        relire()
        ecouter(.EKEventStoreChanged) { [weak self] in self?.relire() }
        ecouter(.NSCalendarDayChanged) { [weak self] in self?.relire() }
    }
    override func optionsChangees() { relire() }
    override func activer() { Task { await Agenda.demander(.reminder); relire() } }
    private func relire() {
        if let e = Agenda.etat(.reminder) { etat = e; return }
        let fin = choix("portee") == "tous" ? nil : Calendar.current.startOfDay(for: .now + 86400)
        let s = Agenda.store
        let p = s.predicateForIncompleteReminders(withDueDateStarting: nil, ending: fin, calendars: nil)
        Task {
            let l: [Rappel] = await withCheckedContinuation { c in
                s.fetchReminders(matching: p) { @Sendable r in
                    c.resume(returning: (r ?? []).map { Rappel(id: $0.calendarItemIdentifier, titre: $0.title ?? tr("Sans titre"), echeance: $0.dueDateComponents.flatMap { Calendar.current.date(from: $0) }) })
                }
            }
            liste = l.filter { fin == nil || $0.echeance != nil }.sorted { ($0.echeance ?? .distantFuture) < ($1.echeance ?? .distantFuture) }
            etat = liste.isEmpty ? .vide(tr("Rien")) : .pret
        }
    }
    private func cocher(_ r: Rappel) {
        guard let e = Agenda.store.calendarItem(withIdentifier: r.id) as? EKReminder else { return }
        e.isCompleted = true
        do { try Agenda.store.save(e, commit: true); liste.removeAll { $0.id == r.id }; if liste.isEmpty { etat = .vide(tr("Rien")) } }
        catch { etat = .erreur(tr("Le rappel n’a pas pu être coché.")) }
    }
    override var description: String { tr("\(liste.count) rappels à faire") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [tr("88 à faire")], legendes: [tr("Rappels")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: tr("\(liste.count) à faire"), legende: tr("Rappels"))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if liste.isEmpty { Text("Aucun rappel à faire.").foregroundStyle(.secondary) }
            ForEach(liste.prefix(10)) { r in
                Button { self.cocher(r) } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "circle").foregroundStyle(.secondary)
                        Text(r.titre).lineLimit(1)
                        Spacer()
                        if let d = r.echeance { Text(d < Calendar.current.startOfDay(for: .now) ? tr("En retard") : Evenement.jour(d)).font(.caption).foregroundStyle(d < .now ? .orange : .secondary) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).help("Cocher")
            }
            if liste.count > 10 { Text("et \(liste.count - 10) de plus").font(.caption).foregroundStyle(.secondary) }
            Button("Ouvrir Rappels") { AppsOuvertes.ouvrir(URL(filePath: "/System/Applications/Reminders.app")) }
        })
    }
}
