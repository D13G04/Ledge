import SwiftUI

/// Zone des apps ouvertes déployée au-dessus de la barre.
struct VueZone: View {
    let ledge: Ledge
    let actions: ActionsBarre

    private var taille: CGFloat { ledge.magasin.profil.apparence.taille }
    private var apps: [AppOuverte] { ledge.appsNonEpinglees }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                let colonnes = min(8, max(apps.count, 1))
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(Array(stride(from: 0, to: apps.count, by: colonnes)), id: \.self) { debut in
                        GridRow { ForEach(apps[debut..<min(debut + colonnes, apps.count)]) { CaseApp(ledge: ledge, app: $0, taille: taille) } }
                    }
                }
                HStack(spacing: 8) {
                    if ledge.interface.confirmerToutQuitter {
                        Text(apps.count == 1 ? "Quitter 1 app ?" : "Quitter \(apps.count) apps ?").font(.callout)
                        Button("Annuler") { ledge.interface.confirmerToutQuitter = false }
                        Button("Quitter") {
                            ledge.interface.confirmerToutQuitter = false
                            ledge.apps.toutQuitter(epinglees: ledge.magasin.profil.apps.map(\.id))
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Tout quitter") { ledge.interface.confirmerToutQuitter = true }.buttonStyle(.borderless).foregroundStyle(.secondary)
                    }
                }
                .controlSize(.small)
                .fixedSize()
                .frame(maxWidth: .infinity)
            }
            .padding(12)
            .verre(rayon: 18, ledge.magasin.profil.apparence, panneau: false)
            // La marge du bas rejoint la barre : la souris ne quitte pas la zone pendant le trajet.
            Color.clear.frame(height: Self.pont)
        }
        .contentShape(Rectangle())
        .survol { actions.survolZone($0, .panneau) }
        .padding([.horizontal, .top], Mesures.debord)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { actions.tailleZone($0) }
    }
    static let pont: CGFloat = 10
}

private struct CaseApp: View {
    let ledge: Ledge
    let app: AppOuverte
    let taille: CGFloat
    @State private var survolee = false

    var body: some View {
        let fenetres = ledge.apps.fenetres[app.pid] ?? []
        Button { ledge.apps.activer(app) } label: {
            VStack(spacing: 3) {
                Image(nsImage: Icones.icone(app.url?.path ?? "")).resizable().interpolation(.high).frame(width: taille, height: taille)
                    .pastille(ledge.pastilles.textes[app.id], taille)
                    .overlay(alignment: .bottomTrailing) {
                        if fenetres.count > 1 {
                            Text("\(fenetres.count)").font(.system(size: 10, weight: .semibold)).monospacedDigit()
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(.regularMaterial, in: Capsule())
                                .accessibilityLabel("\(fenetres.count) fenêtres")
                        }
                    }
                Text(app.nom).font(.system(size: 10)).lineLimit(1).truncationMode(.tail).foregroundStyle(.secondary)
            }
            .padding(.vertical, 5)
            .frame(width: max(64, taille + 20))
            .background(.primary.opacity(survolee ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(StyleIcone())
        .overlay(alignment: .topLeading) {
            if survolee, app.id != "com.apple.finder" {
                // Choix de l'utilisateur (27 décembre 2026) : la croix quitte l'app, même avec plusieurs fenêtres.
                Button { ledge.apps.quitter(app.id) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16))
                        .symbolRenderingMode(.palette).foregroundStyle(.white, .gray)
                }
                .buttonStyle(.plain)
                .help("Quitter \(app.nom)")
                .accessibilityLabel("Quitter \(app.nom)")
            }
        }
        .survol { survolee = $0 }
        .contextMenu {
            if fenetres.isEmpty {
                Text(Fenetres.autorise ? "Aucune fenêtre" : "Fenêtres : autorisation Accessibilité requise")
                if !Fenetres.autorise { Button("Autoriser…") { Fenetres.demanderAutorisation() } }
            }
            ForEach(fenetres) { f in Button(f.titre) { ledge.apps.montrer(f, de: app) } }
            if !fenetres.isEmpty { Button("Fermer la fenêtre récente") { ledge.apps.fermerFenetre(app) } }
            Divider()
            if let u = app.url { Button("Épingler dans la barre") { ledge.magasin.epingler(u) } }
            if app.id != "com.apple.finder" { Button("Quitter \(app.nom)") { ledge.apps.quitter(app.id) } }
        }
    }
}
