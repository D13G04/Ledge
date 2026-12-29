import SwiftUI

extension DefinitionWidget {
    static let notes = DefinitionWidget(
        id: "notes", nom: tr("Notes rapides"), categorie: .outils, symbole: "note.text", couleur: .yellow,
        resume: tr("Un bloc-notes toujours à portée, le même dans tous les profils."), exemple: tr("Pain, lait"), creer: MoteurNotes.init)
}

@Observable final class MoteurNotes: Moteur {
    var texte = "" { didSet { if texte != oldValue { planifier() } } }
    @ObservationIgnored private var attente: DispatchWorkItem?

    override func demarrer() { texte = lireDonnees(String.self, "notes") ?? ""; attente?.cancel(); attente = nil; etat = .pret }
    override func arreter() { enregistrer() }
    override func panneauChange() { if !panneauOuvert { enregistrer() } }
    private func planifier() {
        attente?.cancel()
        let t = DispatchWorkItem { [weak self] in self?.enregistrer() }
        attente = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: t)
    }
    private func enregistrer() {
        guard attente != nil else { return }
        attente?.cancel(); attente = nil
        ecrireDonnees(texte, "notes")
    }
    private var premiere: String { texte.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "" }
    override var description: String { premiere.isEmpty ? tr("Notes rapides") : tr("Notes : \(premiere)") }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: premiere.isEmpty ? tr("Notes") : premiere, legende: premiere.isEmpty ? tr("Vide") : tr("Notes"))) }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        @Bindable var m: MoteurNotes
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                TextEditor(text: $m.texte).font(.body).scrollContentBackground(.hidden).padding(6)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8)).frame(height: 200)
                    .accessibilityLabel("Texte des notes")
                HStack {
                    Text("Enregistré automatiquement").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Tout copier") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(m.texte, forType: .string) }.disabled(m.texte.isEmpty)
                }
            }
        }
    }
}
