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
    var petite: CGFloat { taille * 0.6 }
    /// Marge transparente autour de la barre pour ne pas couper l'ombre du verre.
    static let debord: CGFloat = 16
}

/// `[ apps épinglées ] | [ widgets ] | [ apps ouvertes ]`
struct VueBarre: View {
    let ledge: Ledge
    let actions: ActionsBarre
    @State private var centresApps: [String: CGFloat] = [:]
    @State private var centresWidgets: [UUID: CGFloat] = [:]

    private var profil: Profil { ledge.magasin.profil }
    private var edition: Bool { ledge.interface.edition }
    private var m: Mesures { Mesures(taille: profil.apparence.taille * ledge.interface.echelle, arrondi: profil.apparence.arrondi) }

    var body: some View {
        HStack(spacing: m.espace) {
            HStack(spacing: m.espace) {
                ForEach(profil.apps) { app in iconeEpinglee(app) }
                if edition { boutonPlus("Ajouter une app") { ledge.choisirApp() } }
            }
            if !profil.widgets.isEmpty || edition {
                if !profil.apps.isEmpty || edition { separateur }
                HStack(spacing: m.espace * 1.6) {
                    if let l = ledge.interface.largeurWidgets, !edition {
                        ScrollView(.horizontal) { rangeeWidgets }.scrollIndicators(.never).frame(width: l)
                    } else {
                        rangeeWidgets.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { actions.largeurWidgets($0) }
                    }
                    if edition { boutonPlus("Ajouter un widget") { ledge.interface.catalogueOuvert.toggle(); actions.catalogue() } }
                }
            }
            if edition {
                separateur
                Button("Terminé") { actions.finirEdition() }.buttonStyle(.borderedProminent).controlSize(.regular)
            } else if !ledge.appsNonEpinglees.isEmpty {
                if !profil.apps.isEmpty || !profil.widgets.isEmpty { separateur }
                zoneOuvertes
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
        .verre(rayon: m.rayon, transparence: profil.apparence.transparence)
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
        .overlay(alignment: .bottom) {
            Circle().fill(.primary.opacity(0.7)).frame(width: 4, height: 4).offset(y: m.margeV * 0.72).opacity(ouverte ? 1 : 0)
        }
        .help(app.nom)
        .accessibilityLabel(app.nom).accessibilityValue(ouverte ? "ouverte" : "fermée")
        .modifier(ElementEditable(actif: edition, id: app.id, centres: $centresApps, ordre: profil.apps.map(\.id),
                                  retirer: { ledge.magasin.retirerApp(app.id) }, deplacer: { ledge.magasin.deplacerApp($0, $1) }))
        .contextMenu {
            Button("Ouvrir") { AppsOuvertes.ouvrir(URL(filePath: chemin)) }
            Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: chemin)]) }
            Button("Retirer de la barre") { ledge.magasin.retirerApp(app.id) }
            if ouverte, app.id != "com.apple.finder" {
                Divider()
                Button("Quitter \(app.nom)") { ledge.apps.quitter(app.id) }
            }
            Divider()
            menuBarre
        }
    }

    // MARK: Widgets

    private var rangeeWidgets: some View {
        HStack(spacing: m.espace * 1.6) { ForEach(profil.widgets) { w in widget(w) } }
    }

    @ViewBuilder private func widget(_ w: InstanceWidget) -> some View {
        if let moteur = ledge.widgets.moteurs[w.id] {
            let ouvert = ledge.interface.widgetOuvert == w.id
            Button { if !edition { actions.basculerPanneau(w.id) } } label: {
                CadreCompact(moteur: moteur)
                    .frame(height: m.taille)
                    .padding(.horizontal, m.taille * 0.12)
                    .background(.primary.opacity(ouvert ? 0.1 : 0), in: RoundedRectangle(cornerRadius: m.taille * 0.22))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { actions.cadreWidget(w.id, $0) }
            .help(moteur.description)
            .accessibilityLabel(moteur.description)
            .modifier(ElementEditable(actif: edition, id: w.id, centres: $centresWidgets, ordre: profil.widgets.map(\.id),
                                      retirer: { ledge.magasin.retirerWidget(w.id) }, deplacer: { ledge.magasin.deplacerWidget($0, $1) }))
            .contextMenu {
                Button("Retirer « \(moteur.fiche.nom) »") { ledge.magasin.retirerWidget(w.id) }
                Divider()
                menuBarre
            }
        }
    }

    // MARK: Apps ouvertes

    private var zoneOuvertes: some View {
        HStack(spacing: m.espace * 0.6) {
            ForEach(ledge.appsNonEpinglees.prefix(8)) { app in
                Button { ledge.apps.activer(app) } label: {
                    Image(nsImage: Icones.icone(app.url?.path ?? "")).resizable().interpolation(.high).frame(width: m.petite, height: m.petite)
                }
                .buttonStyle(StyleIcone())
                .accessibilityLabel(app.nom)
            }
            if ledge.appsNonEpinglees.count > 8 {
                Text("+\(ledge.appsNonEpinglees.count - 8)").font(.system(size: m.taille * 0.28, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(height: m.hauteur)
        .contentShape(Rectangle())
        .survol { actions.survolZone($0, .barre) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { actions.cadreZone($0) }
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
