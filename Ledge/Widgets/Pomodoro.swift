import SwiftUI

extension DefinitionWidget {
    static let pomodoro = DefinitionWidget(
        id: "pomodoro", nom: tr("Pomodoro"), categorie: .organisation, symbole: "circle.dotted.circle", couleur: .pink,
        resume: tr("Alterne périodes de travail et pauses."), exemple: "24:10",
        options: [OptionWidget(id: "travail", titre: tr("Travail"), genre: .nombre(5...90, pas: 5, 25, unite: "min")),
                  OptionWidget(id: "pause", titre: tr("pomodoro.pause"), genre: .nombre(1...30, pas: 1, 5, unite: "min")),
                  OptionWidget(id: "longue", titre: tr("Longue pause"), genre: .nombre(5...60, pas: 5, 15, unite: "min"))],
        creer: MoteurPomodoro.init)
}

@Observable final class MoteurPomodoro: Moteur {
    enum Phase: String, Codable { case travail, pause, longue }
    struct Etat: Codable, Equatable { var phase = Phase.travail, fin: Date?, pause: Int?, faits = 0, attente = true }
    private(set) var e = Etat()
    private(set) var restant = 0
    @ObservationIgnored private var alarme: UUID?

    override func demarrer() { e = lireDonnees(Etat.self, "pomodoro") ?? Etat(); etat = .pret; armer() }
    override func arreter() { Horloge.partagee.annuler(alarme) }
    override func optionsChangees() { tic() }
    override var periode: Double? { e.fin == nil ? nil : 1 }
    private func duree(_ p: Phase) -> Int { Int(nombre(p.rawValue)) * 60 }
    override func tic() { restant = e.fin.map { max(0, Int($0.timeIntervalSinceNow.rounded(.up))) } ?? e.pause ?? duree(e.phase) }

    private func changer(_ n: Etat) { e = n; ecrireDonnees(n, "pomodoro"); armer() }
    private func armer() {
        Horloge.partagee.annuler(alarme); alarme = nil
        if let f = e.fin {
            if f <= .now { finir(avecSon: false); return }
            alarme = Horloge.partagee.alarme(f) { [weak self] in self?.finir(avecSon: true) }
        }
        tic(); rythmer()
    }
    /// Prépare la phase suivante sans la lancer : c'est l'utilisateur qui reprend.
    func finir(avecSon: Bool) {
        let faits = e.faits + (e.phase == .travail ? 1 : 0)
        let suivante: Phase = e.phase != .travail ? .travail : faits % 4 == 0 ? .longue : .pause
        changer(Etat(phase: suivante, faits: faits))
        if avecSon { NSSound(named: "Glass")?.play(); attirerAttention() }
    }
    func demarrerPhase() { changer(Etat(phase: e.phase, fin: .now + Double(e.pause ?? duree(e.phase)), faits: e.faits, attente: false)) }
    func suspendre() { tic(); changer(Etat(phase: e.phase, pause: restant, faits: e.faits, attente: false)) }
    func recommencer() { changer(Etat()) }

    private var nomPhase: String { switch e.phase { case .travail: tr("Travail"); case .pause: tr("pomodoro.pause"); case .longue: tr("Longue pause") } }
    override var description: String { tr("Pomodoro, \(nomPhase.lowercased()) : \(Formats.chrono(restant))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["88:88"], legendes: [tr("Longue pause")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: e.phase == .travail ? fiche.symbole : "cup.and.saucer", valeur: Formats.chrono(restant), legende: nomPhase,
                        jauge: Double(restant) / Double(max(duree(e.phase), 1))))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            Text(nomPhase).foregroundStyle(.secondary)
            Text(Formats.chrono(restant)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
            Jauge(parts: [(1 - Double(restant) / Double(max(duree(e.phase), 1)), .accentColor)])
            HStack {
                if e.fin != nil { Button("Suspendre") { self.suspendre() } }
                else { Button(e.pause != nil ? "Reprendre" : "Commencer") { self.demarrerPhase() }.buttonStyle(.borderedProminent) }
                Button("Passer") { self.finir(avecSon: false) }
                Spacer()
                Button("Remettre à zéro") { self.recommencer() }
            }
            Ligne(titre: tr("Périodes de travail terminées"), valeur: "\(e.faits)")
        })
    }
}
