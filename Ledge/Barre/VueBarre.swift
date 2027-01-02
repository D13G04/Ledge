import SwiftUI
import UniformTypeIdentifiers

/// Dimensions dérivées de la taille choisie.
struct Mesures {
    let taille: CGFloat
    let arrondi: Double
    var margeH: CGFloat { taille * 0.25 }
    var margeV: CGFloat { taille * 0.175 }
    var espace: CGFloat { taille * 0.2 }
    var hauteur: CGFloat { taille + margeV * 2 }
    var rayon: CGFloat { hauteur / 2 * arrondi }
    /// Marge transparente autour de la barre pour ne pas couper l'ombre du verre.
    static let debord: CGFloat = 16
}

/// `[ apps épinglées ] | [ widgets ] | [ apps ouvertes ]`
struct VueBarre: View {
    let ledge: Ledge
    let actions: ActionsBarre
    @State private var centresApps: [String: CGFloat] = [:]
    @State private var centresWidgets: [UUID: CGFloat] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduire

    private var profil: Profil { ledge.magasin.profil }
    private var edition: Bool { ledge.interface.edition }
    private var m: Mesures { Mesures(taille: profil.apparence.taille * ledge.interface.echelle, arrondi: profil.apparence.arrondi) }

    var body: some View {
        HStack(spacing: m.espace) {
            HStack(spacing: m.espace) {
                ForEach(profil.apps) { app in iconeEpinglee(app) }
                if edition { boutonPlus(tr("Ajouter une app")) { ledge.choisirApp() } }
            }
            if !profil.widgets.isEmpty || edition {
                if !profil.apps.isEmpty || edition { separateur }
                HStack(spacing: m.espace * 0.7) {
                    if let l = ledge.interface.largeurWidgets, !edition {
                        ScrollView(.horizontal) { rangeeWidgets }.scrollIndicators(.never).frame(width: l)
                    } else {
                        rangeeWidgets.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { actions.largeurWidgets($0) }
                    }
                    if edition { boutonPlus(tr("Ajouter un widget")) { ledge.interface.catalogueOuvert.toggle(); actions.catalogue() } }
                }
            }
            if edition {
                separateur
                Button("Terminé") { actions.finirEdition() }.buttonStyle(.borderedProminent).controlSize(.regular)
            } else if !ledge.appsNonEpinglees.isEmpty || ledge.magasin.configuration.corbeille {
                if !profil.apps.isEmpty || !profil.widgets.isEmpty { separateur }
                if !ledge.appsNonEpinglees.isEmpty { zoneOuvertes }
                if ledge.magasin.configuration.corbeille { IconeCorbeille(corbeille: ledge.corbeille, taille: m.taille).contextMenu { menuCorbeille } }
            }
        }
        .environment(\.tailleBarre, m.taille)
        .padding(.horizontal, m.margeH)
        .frame(minWidth: m.hauteur * 1.5, minHeight: m.hauteur, maxHeight: m.hauteur)
        .coordinateSpace(name: "barre")
        .contentShape(Rectangle())
        .contextMenu { menuBarre }
        .dropDestination(for: URL.self) { urls, _ in
            let apps = urls.filter { $0.pathExtension == "app" }
            apps.forEach { ledge.magasin.epingler($0) }
            return !apps.isEmpty
        }
        .verre(rayon: m.rayon, profil.apparence, panneau: false)
        .survol { actions.survolBarre($0) }
        .padding(Mesures.debord)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { actions.tailleChange($0) }
    }

    private var separateur: some View {
        Capsule().fill(.primary.opacity(0.18)).frame(width: 1, height: m.taille * 0.7)
    }

    private func boutonPlus(_ aide: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus").font(.system(size: m.taille * 0.35, weight: .medium))
                .frame(width: m.taille * 0.8, height: m.taille * 0.8)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: m.taille * 0.22))
        }
        .buttonStyle(.plain).help(aide).accessibilityLabel(aide)
    }

    // MARK: Apps épinglées

    private func iconeEpinglee(_ app: AppEpinglee) -> some View {
        let ouverte = ledge.apps.estOuverte(app.id)
        let chemin = Icones.chemin(app)
        return Button { if !edition { AppsOuvertes.ouvrir(URL(filePath: chemin)) } } label: {
            Image(nsImage: Icones.icone(chemin)).resizable().interpolation(.high).frame(width: m.taille, height: m.taille)
        }
        .buttonStyle(StyleIcone())
        .pastille(ledge.pastilles.textes[app.id], m.taille)
        .overlay(alignment: .bottom) {
            Circle().fill(.primary.opacity(0.7)).frame(width: 4, height: 4).offset(y: m.margeV * 0.72).opacity(ouverte ? 1 : 0)
        }
        .help(app.nom)
        .accessibilityLabel(app.nom).accessibilityValue((ouverte ? tr("ouverte") : tr("fermée")) + (ledge.pastilles.textes[app.id].map { tr(", pastille \($0)") } ?? ""))
        .modifier(ElementEditable(actif: edition, id: app.id, centres: $centresApps, ordre: profil.apps.map(\.id),
                                  retirer: { ledge.magasin.retirerApp(app.id) }, deplacer: { ledge.magasin.deplacerApp($0, $1) }))
        .contextMenu {
            Button("Ouvrir") { AppsOuvertes.ouvrir(URL(filePath: chemin)) }
            Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: chemin)]) }
            Button("Retirer de la barre") { ledge.magasin.retirerApp(app.id) }
            if ouverte, app.id != "com.apple.finder" {
                Divider()
                Button("Quitter \(app.nom)") { ledge.apps.quitter(app.id) }
                if ledge.apps.peutForcer(app.id) { Button("Forcer à quitter…") { ledge.apps.demanderForcer(app.id, app.nom) } }
            }
            Divider()
            menuBarre
        }
    }

    // MARK: Widgets

    private var rangeeWidgets: some View {
        HStack(spacing: m.espace * 0.7) { ForEach(profil.cases) { c in caseWidget(c) } }
    }

    @ViewBuilder private func caseWidget(_ c: CaseBarre) -> some View {
        let w = c.affiche
        if let moteur = ledge.widgets.moteurs[w.id] {
            Button { if !edition { actions.basculerPanneau(w.id) } } label: {
                contenu(c, moteur)
                    .modifier(CaseWidget(ouvert: ledge.interface.widgetOuvert == w.id))
                    .overlay(alignment: .trailing) { if c.pile { pointsPile(c) } }
                    .clipShape(c.pile ? AnyShape(Capsule()) : AnyShape(Rectangle()))
            }
            .buttonStyle(.plain)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in c.membres.forEach { actions.cadreWidget($0.id, r) } }
            .help(c.pile ? tr("\(moteur.description)\nFais défiler pour voir les autres widgets de la pile.") : moteur.description)
            .accessibilityLabel(c.pile ? tr("\(moteur.description), pile, \(c.rang + 1) sur \(c.membres.count)") : moteur.description)
            .accessibilityAdjustableAction { sens in if c.pile { actions.avancerPile(c.id, de: sens == .increment ? 1 : -1) } }
            .modifier(ElementEditable(actif: edition, id: c.id, centres: $centresWidgets, ordre: profil.cases.map(\.id),
                                      retirer: { ledge.magasin.retirerWidget(w.id) }, deplacer: { ledge.magasin.deplacerCase($0, $1) }))
            .overlay(alignment: .bottomTrailing) {
                if edition, profil.cases.count > 1 || c.pile {
                    Menu { menuPile(c) } label: {
                        Image(systemName: "square.stack.3d.up.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 17, height: 17).background(.gray, in: Circle())
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                    .offset(x: 4, y: 4).help("Empiler").accessibilityLabel("Empiler")
                }
            }
            .contextMenu {
                menuPile(c)
                Divider()
                Button("Retirer « \(moteur.fiche.nom) »") { ledge.magasin.retirerWidget(w.id) }
                Divider()
                menuBarre
            }
        }
    }

    /// Une pile a la largeur de son widget le plus large : la barre ne bouge pas quand on la fait défiler.
    @ViewBuilder private func contenu(_ c: CaseBarre, _ moteur: Moteur) -> some View {
        if c.pile {
            ZStack(alignment: .leading) {
                ForEach(c.membres) { w in if let m = ledge.widgets.moteurs[w.id] { CadreCompact(moteur: m).hidden() } }
                CadreCompact(moteur: moteur).id(moteur.instance).frame(maxHeight: .infinity)
                    .transition(reduire ? .opacity : .push(from: ledge.interface.pileVersLeHaut ? .bottom : .top))
            }
            .animation(.snappy(duration: 0.28), value: moteur.instance)
        } else { CadreCompact(moteur: moteur) }
    }

    private func pointsPile(_ c: CaseBarre) -> some View {
        let cote = max(2.5, m.taille * (c.membres.count > 5 ? 0.065 : 0.085))
        return VStack(spacing: cote * 0.8) {
            ForEach(c.membres) { w in Circle().fill(.primary.opacity(w.id == c.affiche.id ? 0.85 : 0.28)).frame(width: cote, height: cote) }
        }
        .padding(.trailing, m.taille * 0.14)
        .accessibilityHidden(true)
    }

    private func nom(_ w: InstanceWidget) -> String { Catalogue.fiche(w.type)?.nom ?? w.type }

    @ViewBuilder private func menuPile(_ c: CaseBarre) -> some View {
        if c.pile {
            Section("Pile") {
                ForEach(c.membres) { w in
                    Toggle(nom(w), isOn: Binding(get: { w.id == c.affiche.id }, set: { _ in ledge.magasin.modifier { $0.actif.montrerDansPile(w.id) } }))
                }
            }
        }
        let autres = profil.cases.filter { $0.id != c.id }
        if !autres.isEmpty {
            Menu(c.pile ? "Ajouter à la pile" : "Empiler avec") {
                ForEach(autres) { a in
                    Button(a.membres.map(nom).joined(separator: ", ")) { ledge.magasin.modifier { $0.actif.empiler(a.id, sur: c.id) } }
                }
            }
        }
        if c.pile {
            Button("Sortir « \(nom(c.affiche)) » de la pile") { ledge.magasin.modifier { $0.actif.sortirDePile(c.affiche.id) } }
            Button("Séparer la pile") { ledge.magasin.modifier { $0.actif.separer(c.id) } }
        }
    }

    // MARK: Apps ouvertes

    private var zoneOuvertes: some View {
        let apps = ledge.appsNonEpinglees
        return Button { actions.survolZone(true, .barre) } label: {
            DossierApps(apps: apps, taille: m.taille, ouvert: ledge.interface.zoneDeployee)
                .animation(.easeInOut(duration: ControleurBarre.duree), value: ledge.interface.zoneDeployee)
        }
        .buttonStyle(StyleIcone())
        .pastille(Calculs.pastilleReunie(apps.compactMap { ledge.pastilles.textes[$0.id] }), m.taille)
        .accessibilityLabel("Apps ouvertes").accessibilityValue(apps.map(\.nom).joined(separator: ", "))
        .frame(height: m.hauteur)
        .contentShape(Rectangle())
        .survol { actions.survolZone($0, .barre) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { actions.cadreZone($0) }
    }

    @ViewBuilder private var menuCorbeille: some View {
        Button("Ouvrir") { Corbeille.ouvrir() }
        Button("Vider…") { ledge.corbeille.demanderVidage() }
        Divider()
        Button("Retirer de la barre") { ledge.magasin.modifier { $0.corbeille = false } }
        Divider()
        menuBarre
    }

    @ViewBuilder private var menuBarre: some View {
        Button(edition ? "Terminer la modification" : "Modifier la barre") { edition ? actions.finirEdition() : actions.commencerEdition() }
        Menu("Profils") {
            ForEach(ledge.magasin.configuration.profils) { p in
                Toggle(p.nom, isOn: Binding(get: { p.id == profil.id }, set: { _ in ledge.magasin.modifier { $0.activer(p.id) } }))
            }
        }
        Button("Réglages…") { ledge.ouvrirReglages() }
        Divider()
        Button("Quitter Ledge") { NSApp.terminate(nil) }
    }
}

/// Corbeille du Mac : un clic l'ouvre, un fichier déposé y part.
struct IconeCorbeille: View {
    let corbeille: Corbeille
    let taille: CGFloat
    @State private var visee = false

    var body: some View {
        Button { Corbeille.ouvrir() } label: {
            Image(nsImage: NSImage(named: corbeille.pleine ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage())
                .resizable().interpolation(.high).frame(width: taille, height: taille)
                .brightness(visee ? -0.2 : 0)
        }
        .buttonStyle(StyleIcone())
        .dropDestination(for: URL.self) { l, _ in corbeille.deposer(l) } isTargeted: { visee = $0 }
        .help("Corbeille")
        .accessibilityLabel("Corbeille").accessibilityValue(corbeille.pleine ? tr("pleine") : tr("vide"))
    }
}

struct StyleIcone: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label.brightness(configuration.isPressed ? -0.15 : 0).contentShape(Rectangle())
    }
}

/// Pastille « retirer » et déplacement à la souris en mode édition.
struct ElementEditable<ID: Hashable>: ViewModifier {
    let actif: Bool
    let id: ID
    @Binding var centres: [ID: CGFloat]
    let ordre: [ID]
    let retirer: () -> Void
    let deplacer: (Int, Int) -> Void
    @State private var decalage: CGFloat = 0
    @State private var origine: CGFloat?

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!actif)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("barre")).midX } action: { centres[id] = $0 }
            .contentShape(Rectangle())
            .offset(x: decalage)
            .zIndex(decalage == 0 ? 0 : 1)
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("barre")).onChanged { g in
                let depart = origine ?? centres[id] ?? g.startLocation.x
                origine = depart
                let position = depart + g.translation.width
                if let i = ordre.firstIndex(of: id) {
                    let c = ordre.map { centres[$0] ?? 0 }
                    let vers = Calculs.indexDepose(centres: c, depart: i, position: position)
                    if vers != i { deplacer(i, vers) }
                }
                decalage = position - (centres[id] ?? position)
            }.onEnded { _ in decalage = 0; origine = nil }, isEnabled: actif)
            .overlay(alignment: .topLeading) {
                if actif {
                    Button(action: retirer) {
                        Image(systemName: "minus.circle.fill").font(.system(size: 15))
                            .symbolRenderingMode(.palette).foregroundStyle(.white, .gray)
                    }
                    .buttonStyle(.plain).offset(x: -6, y: -3).accessibilityLabel("Retirer")
                }
            }
    }
}

extension View {
    /// Pastille de notification rouge, au coin d'une icône.
    func pastille(_ texte: String?, _ taille: CGFloat) -> some View {
        overlay(alignment: .topTrailing) {
            if let texte {
                let h = max(13, taille * 0.38)
                Text(Calculs.pastilleCourte(texte)).font(.system(size: h * 0.68, weight: .medium)).monospacedDigit().foregroundStyle(.white)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, h * 0.28).frame(minWidth: h, minHeight: h, maxHeight: h)
                    .background(Color(nsColor: .systemRed), in: Capsule())
                    .offset(x: h * 0.3, y: -h * 0.26)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
