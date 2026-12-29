import SwiftUI
import UniformTypeIdentifiers

extension DefinitionWidget {
    static let liens = DefinitionWidget(
        id: "liens", nom: tr("Liens favoris"), categorie: .outils, symbole: "link", couleur: .blue,
        resume: tr("Tes sites les plus utiles, ouverts en un clic."), exemple: tr("4 liens"), creer: MoteurLiens.init)
    static let textes = DefinitionWidget(
        id: "textes", nom: tr("Textes à réutiliser"), categorie: .outils, symbole: "text.quote", couleur: .orange,
        resume: tr("Adresses, formules, signatures : un clic pour copier."), exemple: tr("3 textes"), creer: MoteurTextes.init)
    static let dossiers = DefinitionWidget(
        id: "dossiers", nom: tr("Dossiers favoris"), categorie: .outils, symbole: "folder", couleur: .blue,
        resume: tr("Ouvre tes dossiers habituels dans le Finder."), exemple: tr("3 dossiers"), creer: MoteurDossiers.init)
}

struct EntreePerso: Codable, Identifiable, Equatable { var id = UUID(); var nom: String; var contenu: String }

/// Base des listes que l'utilisateur remplit lui-même. Elles sont communes à tous les profils.
@Observable class MoteurListe: Moteur {
    private(set) var liste: [EntreePerso] = []
    var cle: String { fiche.id }
    var depart: [EntreePerso] { [] }
    /// « 1 lien », « 4 liens ».
    var compte: String { "\(liste.count)" }
    override func demarrer() { liste = lireDonnees([EntreePerso].self, cle) ?? depart; etat = .pret }
    func ajouter(_ e: EntreePerso) { liste.append(e); ecrireDonnees(liste, cle) }
    func retirer(_ e: EntreePerso) { liste.removeAll { $0.id == e.id }; ecrireDonnees(liste, cle) }
    func utiliser(_ e: EntreePerso) {}
    func image(_ e: EntreePerso) -> Image { Image(systemName: fiche.symbole) }
    func formulaire() -> AnyView { AnyView(EmptyView()) }

    override var description: String { fiche.nom }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: compte, legende: tr("Favoris")))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if liste.isEmpty { Text("La liste est vide.").foregroundStyle(.secondary) } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(liste) { e in
                            HStack {
                                Button { self.utiliser(e) } label: {
                                    HStack(spacing: 8) { self.image(e).foregroundStyle(.secondary).frame(width: 18); Text(e.nom).lineLimit(1); Spacer(minLength: 0) }
                                        .padding(.vertical, 4).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Button { self.retirer(e) } label: { Image(systemName: "xmark").font(.caption) }.buttonStyle(.borderless).accessibilityLabel("Retirer \(e.nom)")
                            }
                        }
                    }
                }.frame(height: min(240, CGFloat(liste.count) * 28 + 2))
            }
            Divider()
            formulaire()
        })
    }
}

@Observable final class MoteurLiens: MoteurListe {
    override var compte: String { liste.count == 1 ? tr("1 lien") : tr("\(liste.count) liens") }
    override func utiliser(_ e: EntreePerso) { if let u = Self.adresse(e.contenu) { NSWorkspace.shared.open(u) } }
    /// N'accepte que des adresses web ; « https » est ajouté si besoin.
    static func adresse(_ s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(" "), let u = URL(string: t.contains("://") ? t : "https://\(t)"),
              ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host()?.contains(".") == true || u.host() == "localhost" else { return nil }
        return u
    }
    override func formulaire() -> AnyView { AnyView(Ajout(m: self)) }
    private struct Ajout: View {
        let m: MoteurLiens
        @State private var texte = ""
        @State private var refus = false
        var body: some View {
            TextField("Adresse du site, puis Entrée", text: $texte).textFieldStyle(.roundedBorder).onSubmit {
                guard let u = MoteurLiens.adresse(texte) else { refus = true; return }
                refus = false
                m.ajouter(EntreePerso(nom: (u.host() ?? texte).replacingOccurrences(of: "www.", with: ""), contenu: u.absoluteString)); texte = ""
            }
            if refus { Text("Cette adresse ne semble pas valide.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}

@Observable final class MoteurTextes: MoteurListe {
    private var copie: UUID?
    override var compte: String { liste.count == 1 ? tr("1 texte") : tr("\(liste.count) textes") }
    override func utiliser(_ e: EntreePerso) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(e.contenu, forType: .string); copie = e.id
    }
    override func image(_ e: EntreePerso) -> Image { Image(systemName: copie == e.id ? "checkmark" : "doc.on.doc") }
    override func panneauChange() { copie = nil }
    override func formulaire() -> AnyView { AnyView(Ajout(m: self)) }
    private struct Ajout: View {
        let m: MoteurTextes
        @State private var nom = ""
        @State private var texte = ""
        var body: some View {
            TextField("Nom", text: $nom).textFieldStyle(.roundedBorder)
            TextField("Texte à copier", text: $texte, axis: .vertical).lineLimit(2...5).textFieldStyle(.roundedBorder)
            Button("Ajouter") { m.ajouter(EntreePerso(nom: nom.siVide(String(texte.prefix(30))), contenu: texte)); nom = ""; texte = "" }
                .disabled(texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

@Observable final class MoteurDossiers: MoteurListe {
    override var compte: String { liste.count == 1 ? tr("1 dossier") : tr("\(liste.count) dossiers") }
    override var depart: [EntreePerso] {
        [(URL.downloadsDirectory, tr("Téléchargements")), (.documentsDirectory, tr("Documents")), (.desktopDirectory, tr("Bureau"))].map { EntreePerso(nom: $1, contenu: $0.path) }
    }
    override func utiliser(_ e: EntreePerso) { NSWorkspace.shared.open(URL(filePath: e.contenu, directoryHint: .isDirectory)) }
    override func formulaire() -> AnyView {
        AnyView(Button("Ajouter un dossier…") {
            let p = NSOpenPanel()
            p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true; p.prompt = tr("Ajouter")
            NSApp.activate()
            if p.runModal() == .OK { p.urls.forEach { self.ajouter(EntreePerso(nom: FileManager.default.displayName(atPath: $0.path), contenu: $0.path)) } }
        })
    }
}
