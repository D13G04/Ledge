import SwiftUI

extension DefinitionWidget {
    static let minuteur = DefinitionWidget(
        id: "minuteur", nom: tr("Minuteur"), categorie: .outils, symbole: "timer", couleur: .orange,
        resume: tr("Compte à rebours avec un son à la fin."), exemple: "4:32", creer: MoteurMinuteur.init)
}

@Observable final class MoteurMinuteur: Moteur {
    struct Etat: Codable, Equatable { var duree = 300, fin: Date?, pause: Int?, termine = false }
    private(set) var e = Etat()
    private(set) var restant = 0
    @ObservationIgnored private var alarme: UUID?

    override func demarrer() { e = lireDonnees(Etat.self, "minuteur") ?? Etat(); etat = .pret; armer() }
    override func arreter() { Horloge.partagee.annuler(alarme) }
    /// Une seconde seulement quand un compte à rebours avance.
    override var periode: Double? { e.fin == nil ? nil : 1 }
    override func tic() { restant = e.fin.map { max(0, Int($0.timeIntervalSinceNow.rounded(.up))) } ?? e.pause ?? e.duree }

    private func changer(_ n: Etat) { e = n; ecrireDonnees(n, "minuteur"); armer() }
    private func armer() {
        Horloge.partagee.annuler(alarme); alarme = nil
        if let f = e.fin {
            if f <= .now { sonner(avecSon: false); return }
            alarme = Horloge.partagee.alarme(f) { [weak self] in self?.sonner(avecSon: true) }
        }
        tic(); rythmer()
    }
    private func sonner(avecSon: Bool) {
        changer(Etat(duree: e.duree, termine: true))
        if avecSon { NSSound(named: "Glass")?.play(); attirerAttention() }
    }
    func lancerPour(_ s: Int) { changer(Etat(duree: s, fin: .now + Double(s))) }
    func basculerPause() {
        tic()
        if e.fin != nil { changer(Etat(duree: e.duree, pause: restant)) }
        else if let p = e.pause { changer(Etat(duree: e.duree, fin: .now + Double(p))) }
    }
    func arreterCompte() { changer(Etat(duree: e.duree)) }
    func regler(_ minutes: Int) { changer(Etat(duree: minutes * 60)) }

    override var description: String { e.termine ? tr("Minuteur terminé") : tr("Minuteur : \(Formats.chrono(restant))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [e.duree >= 3600 ? "8:88:88" : "88:88", tr("Terminé")], legendes: [tr("En pause"), tr("Minuteur")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: e.termine ? "bell" : fiche.symbole, valeur: e.termine ? tr("Terminé") : Formats.chrono(restant),
                        legende: e.pause != nil ? tr("En pause") : tr("Minuteur"), teinte: e.termine ? .red : nil, jauge: e.termine ? 1 : Double(restant) / Double(max(e.duree, 1))))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurMinuteur
        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                Text(m.e.termine ? tr("Terminé") : Formats.chrono(m.restant)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
                if m.e.fin != nil || m.e.pause != nil {
                    Jauge(parts: [(1 - Double(m.restant) / Double(max(m.e.duree, 1)), .accentColor)])
                    HStack {
                        Button(m.e.fin != nil ? "Pause" : "Reprendre") { m.basculerPause() }
                        Button("Arrêter") { m.arreterCompte() }
                    }
                } else {
                    HStack(spacing: 6) {
                        ForEach([5, 10, 15, 25, 45], id: \.self) { n in Button("\(n) min") { m.lancerPour(n * 60) } }
                    }.controlSize(.small)
                    HStack {
                        Stepper("\(m.e.duree / 60) min", value: Binding(get: { m.e.duree / 60 }, set: { m.regler($0) }), in: 1...600)
                        Spacer()
                        Button("Démarrer") { m.lancerPour(m.e.duree) }.buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }
}
