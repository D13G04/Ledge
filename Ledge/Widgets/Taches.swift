import SwiftUI

extension DefinitionWidget {
    static let taches = DefinitionWidget(
        id: "taches", nom: tr("Liste de tâches"), categorie: .organisation, symbole: "checkmark.circle", couleur: .green,
        resume: tr("Une petite liste à cocher, propre à Ledge."), exemple: tr("2 à faire"), creer: MoteurTaches.init)
}

struct Tache: Codable, Identifiable, Equatable { var id = UUID(); var texte: String; var faite = false }

@Observable final class MoteurTaches: Moteur {
    private(set) var liste: [Tache] = []
    override func demarrer() { liste = lireDonnees([Tache].self, "taches") ?? []; etat = .pret }
    func modifier(_ f: (inout [Tache]) -> Void) { f(&liste); ecrireDonnees(liste, "taches") }
    func ajouter(_ t: String) {
        let t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { modifier { $0.append(Tache(texte: t)) } }
    }
    private var restantes: Int { liste.filter { !$0.faite }.count }
    override var description: String { tr("\(restantes) tâches à faire") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [tr("88 à faire"), tr("Tout est fait")], legendes: [tr("Tâches")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: liste.isEmpty ? tr("Aucune") : restantes == 0 ? tr("Tout est fait") : tr("\(restantes) à faire"), legende: tr("Tâches")))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurTaches
        @State private var texte = ""
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Nouvelle tâche, puis Entrée", text: $texte).textFieldStyle(.roundedBorder).onSubmit { m.ajouter(texte); texte = "" }
                if !m.liste.isEmpty {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(m.liste) { t in
                                HStack {
                                    Button { m.modifier { l in if let i = l.firstIndex(where: { $0.id == t.id }) { l[i].faite.toggle() } } } label: {
                                        HStack {
                                            Image(systemName: t.faite ? "checkmark.circle.fill" : "circle").foregroundStyle(.secondary)
                                            Text(t.texte).strikethrough(t.faite).foregroundStyle(t.faite ? .secondary : .primary)
                                            Spacer(minLength: 0)
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                    Button { m.modifier { $0.removeAll { $0.id == t.id } } } label: { Image(systemName: "xmark").font(.caption) }
                                        .buttonStyle(.borderless).accessibilityLabel("Supprimer \(t.texte)")
                                }
                            }
                        }
                    }.frame(height: min(240, CGFloat(m.liste.count) * 24 + 4))
                    if m.liste.contains(where: \.faite) { Button("Retirer les tâches faites") { m.modifier { $0.removeAll(where: \.faite) } } }
                }
            }
        }
    }
}
