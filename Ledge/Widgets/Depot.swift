import SwiftUI

extension DefinitionWidget {
    static let depot = DefinitionWidget(
        id: "depot", nom: tr("Dépôt de fichiers"), categorie: .outils, symbole: "tray.and.arrow.down", couleur: .blue,
        resume: tr("Pose des fichiers ici, reprends-les plus tard."), exemple: tr("2 fichiers"), creer: MoteurDepot.init)
}

/// Garde seulement des raccourcis : les fichiers ne sont ni copiés ni déplacés.
@Observable final class MoteurDepot: Moteur {
    private(set) var fichiers: [URL] = []
    override func demarrer() { fichiers = (lireDonnees([String].self, "depot") ?? []).map { URL(filePath: $0) }; etat = .pret }
    override func panneauChange() { if panneauOuvert { garder(fichiers.filter { (try? $0.checkResourceIsReachable()) == true }) } }
    private func garder(_ l: [URL]) { if l != fichiers { fichiers = l; ecrireDonnees(l.map(\.path), "depot") } }
    @discardableResult func deposer(_ l: [URL]) -> Bool {
        var nouveaux: [URL] = []
        for u in l where u.isFileURL && !fichiers.contains(u) && !nouveaux.contains(u) { nouveaux.append(u) }
        garder(fichiers + nouveaux)
        return !nouveaux.isEmpty
    }
    override var description: String { tr("Dépôt : \(fichiers.count) fichiers") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [tr("88 fichiers")], legendes: [tr("Dépôt")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: fichiers.isEmpty ? tr("Vide") : fichiers.count == 1 ? tr("1 fichier") : tr("\(fichiers.count) fichiers"), legende: tr("Dépôt"))
            .dropDestination(for: URL.self) { l, _ in self.deposer(l) })
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if fichiers.isEmpty {
                Text("Glisse des fichiers ici.").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 90)
                    .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(fichiers, id: \.self) { f in
                            HStack {
                                Image(nsImage: Icones.icone(f.path)).resizable().interpolation(.high).frame(width: 22, height: 22)
                                Text(f.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                Button { self.garder(self.fichiers.filter { $0 != f }) } label: { Image(systemName: "xmark").font(.caption) }
                                    .buttonStyle(.borderless).accessibilityLabel("Retirer \(f.lastPathComponent)")
                            }
                            .contentShape(Rectangle())
                            .onDrag { NSItemProvider(contentsOf: f) ?? NSItemProvider() }
                            .onTapGesture(count: 2) { NSWorkspace.shared.open(f) }
                        }
                    }
                }.frame(height: min(240, CGFloat(fichiers.count) * 28))
                HStack {
                    Button("Tout retirer") { self.garder([]) }
                    Spacer()
                    Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting(self.fichiers) }
                }
                Text("Les fichiers restent à leur place d’origine.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { l, _ in self.deposer(l) })
    }
}
