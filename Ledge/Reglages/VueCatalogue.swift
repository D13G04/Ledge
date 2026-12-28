import SwiftUI

/// Catalogue de widgets par catégorie, avec recherche et aperçu. Sert dans les réglages et en mode édition.
struct VueCatalogue: View {
    let ledge: Ledge
    @State private var recherche = ""

    private func trouves(_ c: CategorieWidget) -> [DefinitionWidget] {
        Catalogue.tous.filter { f in
            f.categorie == c && (recherche.isEmpty || "\(f.nom) \(f.resume)".localizedStandardContains(recherche))
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            TextField("Rechercher un widget", text: $recherche).textFieldStyle(.roundedBorder)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(CategorieWidget.allCases) { c in
                        let l = trouves(c)
                        if !l.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(c.rawValue).font(.headline)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10, alignment: .top)], spacing: 10) {
                                    ForEach(l) { Fiche(ledge: ledge, fiche: $0) }
                                }
                            }
                        }
                    }
                    if CategorieWidget.allCases.allSatisfy({ trouves($0).isEmpty }) {
                        Text("Aucun widget pour « \(recherche) »").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private struct Fiche: View {
        let ledge: Ledge
        let fiche: DefinitionWidget
        var body: some View {
            let present = ledge.magasin.profil.widgets.contains { $0.type == fiche.id }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Compact(symbole: fiche.symbole, valeur: fiche.exemple, legende: fiche.nom).environment(\.tailleBarre, 38).environment(\.couleurWidget, fiche.couleur)
                    Spacer(minLength: 4)
                    Button { present ? ledge.magasin.retirerType(fiche.id) : ledge.magasin.ajouterWidget(fiche.id) } label: {
                        Image(systemName: present ? "checkmark.circle.fill" : "plus.circle").font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .help(present ? "Retirer de la barre" : "Ajouter à la barre")
                    .accessibilityLabel(present ? "Retirer \(fiche.nom)" : "Ajouter \(fiche.nom)")
                }
                Text(fiche.resume).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
            }
            .padding(10)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
