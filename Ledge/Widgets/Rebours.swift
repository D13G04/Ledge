import SwiftUI

extension DefinitionWidget {
    static let rebours = DefinitionWidget(
        id: "rebours", nom: tr("Compte à rebours"), categorie: .organisation, symbole: "calendar.badge.clock", couleur: .red,
        resume: tr("Nombre de jours jusqu’à une date de ton choix."), exemple: tr("12 jours"), creer: MoteurRebours.init)
}

@Observable final class MoteurRebours: Moteur {
    private(set) var jours = 0
    override func demarrer() { calculer(); ecouter(.NSCalendarDayChanged) { [weak self] in self?.calculer() } }
    override func optionsChangees() { calculer() }
    private var date: Date? { options["date"]?.nombre.map { Date(timeIntervalSince1970: $0) } }
    private var titre: String { (options["titre"]?.texte ?? "").siVide(tr("Compte à rebours")) }
    private func calculer() {
        guard let d = date else { etat = .vide(tr("Choisir")); return }
        jours = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: d)).day ?? 0
        etat = .pret
    }
    private var texte: String {
        switch jours { case 0: tr("Aujourd’hui"); case 1: tr("Demain"); case -1: tr("Hier"); case ..<0: tr("Il y a \(-jours) j"); default: tr("\(jours) jours") }
    }
    override var description: String { date == nil ? tr("Compte à rebours sans date") : "\(titre) : \(texte)" }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: texte, legende: titre)) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 12) {
            if date != nil { Text(texte).font(.system(size: 28, weight: .semibold)) } else { Text("Choisis une date.").foregroundStyle(.secondary) }
            TextField("Nom, par exemple Vacances", text: Binding(get: { self.options["titre"]?.texte ?? "" }, set: { self.enregistrerOption("titre", .texte($0)) }))
                .textFieldStyle(.roundedBorder)
            DatePicker("Date", selection: Binding(get: { self.date ?? .now }, set: { self.enregistrerOption("date", .nombre($0.timeIntervalSince1970.rounded())) }), displayedComponents: .date)
        })
    }
}
