import SwiftUI

extension DefinitionWidget {
    static let convertisseur = DefinitionWidget(
        id: "convertisseur", nom: tr("Convertisseur"), categorie: .outils, symbole: "arrow.left.arrow.right", couleur: .orange,
        resume: tr("Longueurs, masses, températures, volumes, vitesses et données."), exemple: tr("Convertir"), creer: MoteurConvertisseur.init)
}

@Observable final class MoteurConvertisseur: Moteur {
    override func demarrer() { etat = .pret }
    private var famille: FamilleUnites { FamilleUnites.toutes.first { $0.id == options["famille"]?.texte } ?? FamilleUnites.toutes[0] }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: tr("Convertir"), legende: famille.nom)) }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurConvertisseur
        @State private var texte = "1"
        var body: some View {
            let f = m.famille
            let de = f.unites.first { $0.id == m.options["de"]?.texte }?.id ?? f.unites[0].id
            let vers = f.unites.first { $0.id == m.options["vers"]?.texte }?.id ?? f.unites[1].id
            let r = FamilleUnites.lire(texte).flatMap { f.convertir($0, de: de, vers: vers) }.map(FamilleUnites.ecrire)
            VStack(alignment: .leading, spacing: 10) {
                Picker("Type", selection: liaison("famille", f.id)) { ForEach(FamilleUnites.toutes) { Text($0.nom).tag($0.id) } }
                HStack {
                    TextField("Valeur", text: $texte).textFieldStyle(.roundedBorder)
                    unites(tr("De"), f, liaison("de", de))
                }
                HStack {
                    Text(r ?? "—").font(.title3.weight(.semibold)).monospacedDigit().textSelection(.enabled).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer()
                    unites(tr("Vers"), f, liaison("vers", vers))
                }
                HStack {
                    Button("Inverser") { m.enregistrerOptions(["de": .texte(vers), "vers": .texte(de)]) }
                    Button("Copier") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(r ?? "", forType: .string) }.disabled(r == nil)
                }
            }
        }
        private func liaison(_ cle: String, _ v: String) -> Binding<String> { Binding(get: { v }, set: { m.enregistrerOption(cle, .texte($0)) }) }
        private func unites(_ titre: String, _ f: FamilleUnites, _ b: Binding<String>) -> some View {
            Picker(titre, selection: b) { ForEach(f.unites) { Text($0.nom).tag($0.id) } }.labelsHidden().frame(width: 160)
        }
    }
}
