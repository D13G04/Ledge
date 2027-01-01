import AppKit
import SwiftUI

/// Mode `--captures` : rend les vues hors écran en PNG, sans autorisation d'enregistrement.
/// L'effet de verre n'y est pas fidèle.
enum Captures {
    static func produire(dans dossier: URL) async {
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let temporaire = URL.temporaryDirectory.appending(path: "ledge-captures-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporaire) }
        let ledge = Ledge(dossier: temporaire)
        let actions = ActionsMuettes()
        ledge.interface.zoneDeployee = true

        var panneaux: [(String, Moteur)] = []
        for f in Catalogue.tous {
            let m = f.creer(InstanceWidget(type: f.id), f)
            m.stockage = ledge.magasin.stockage
            m.panneauOuvert = true
            m.lancer()
            panneaux.append((f.id, m))
        }
        // Morceau d'exemple, pour contrôler la pochette dans la barre et dans le panneau
        let w = InstanceWidget(type: "musique")
        ledge.magasin.modifier { $0.actif.widgets.append(w) }
        ledge.magasin.modifier { c in
            let l = c.actif.cases.map(\.id)
            c.actif.empiler(l[1], sur: l[0]); c.actif.empiler(l[2], sur: c.actif.cases[0].id)
        }
        ledge.pastilles.exemple(["com.apple.Safari": "3"].merging(ledge.appsNonEpinglees.prefix(2).map { ($0.id, "12") }) { a, _ in a })
        for m in panneaux.map(\.1) + [ledge.widgets.moteurs[w.id]].compactMap(\.self) {
            (m as? MoteurMusique)?.recevoir("Spotify", "Playing", "Never Gonna Give You Up", "Rick Astley", "Whenever You Need Somebody", "spotify:track:4cOdK2wGLETKBW3PvgPWqT")
        }
        try? await Task.sleep(for: .seconds(7))

        for (nom, apparence) in [("clair", NSAppearance.Name.aqua), ("fonce", .darkAqua)] {
            func rendre(_ titre: String, _ v: some View, fond: Bool = true) -> NSImage? {
                image(v.environment(\.enCapture, true), apparence, fond: fond).map { enregistrer($0, dossier.appending(path: "\(titre)-\(nom).png")) }
            }
            _ = rendre("barre", VueBarre(ledge: ledge, actions: actions))
            ledge.corbeille.exemple(true)
            _ = rendre("barre-corbeille-pleine", VueBarre(ledge: ledge, actions: actions))
            ledge.corbeille.exemple(false)
            ledge.interface.edition = true
            _ = rendre("barre-edition", VueBarre(ledge: ledge, actions: actions))
            ledge.interface.edition = false
            _ = rendre("zone", VueZone(ledge: ledge, actions: actions))
            ledge.interface.confirmerToutQuitter = true
            _ = rendre("zone-confirmation", VueZone(ledge: ledge, actions: actions))
            ledge.interface.confirmerToutQuitter = false

            let compacts = panneaux.map(\.1)
            _ = rendre("compacts", Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: compacts.count, by: 5)), id: \.self) { i in
                    GridRow { ForEach(compacts[i..<min(i + 5, compacts.count)], id: \.instance) { CadreCompact(moteur: $0).modifier(CaseWidget()) } }
                }
            }.padding(16).verre(rayon: 18, Apparence()).padding(16).fixedSize())

            var images: [NSImage] = []
            for (id, m) in panneaux {
                if let i = rendre("panneau-\(id)", CadrePanneau(moteur: m) { _, _ in }.verre(rayon: 18, Apparence()).padding(16).fixedSize()) { images.append(i) }
            }
            for (n, debut) in stride(from: 0, to: images.count, by: 8).enumerated() {
                _ = enregistrer(planche(Array(images[debut..<min(debut + 8, images.count)])), dossier.appending(path: "planche-panneaux-\(n + 1)-\(nom).png"))
            }
            for s in SectionReglages.allCases {
                _ = rendre("reglages-\(s.id.replacingOccurrences(of: " ", with: "-"))",
                           ContenuReglages(ledge: ledge, section: s).frame(width: 590, height: 520).background(Color(nsColor: .windowBackgroundColor)), fond: false)
            }
        }
        panneaux.forEach { $0.1.stopper() }
        ledge.widgets.toutArreter()
    }

    private static func image(_ v: some View, _ apparence: NSAppearance.Name, fond: Bool) -> NSImage? {
        let couleurs: [Color] = apparence == .aqua ? [Color(red: 0.75, green: 0.85, blue: 0.95), Color(red: 0.95, green: 0.88, blue: 0.8)]
                                                   : [Color(red: 0.1, green: 0.14, blue: 0.25), Color(red: 0.25, green: 0.12, blue: 0.25)]
        let hote = NSHostingView(rootView: v.background { if fond { LinearGradient(colors: couleurs, startPoint: .topLeading, endPoint: .bottomTrailing) } })
        let f = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        f.isReleasedWhenClosed = false
        f.appearance = NSAppearance(named: apparence)
        f.contentView = hote
        f.setContentSize(hote.fittingSize)
        hote.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.08)
        let b = hote.bounds
        guard b.width > 0, b.height > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(b.width * 2), pixelsHigh: Int(b.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = b.size
        hote.cacheDisplay(in: b, to: rep)
        let i = NSImage(size: b.size); i.addRepresentation(rep)
        return i
    }

    private static func enregistrer(_ i: NSImage, _ url: URL) -> NSImage {
        if let r = i.representations.first as? NSBitmapImageRep { try? r.representation(using: .png, properties: [:])?.write(to: url) }
        return i
    }

    private static func planche(_ l: [NSImage]) -> NSImage {
        let colonnes = 4
        let lignes = stride(from: 0, to: l.count, by: colonnes).map { Array(l[$0..<min($0 + colonnes, l.count)]) }
        let largeur = lignes.map { $0.map(\.size.width).reduce(0, +) }.max() ?? 1
        let hauteurs = lignes.map { $0.map(\.size.height).max() ?? 0 }
        let taille = NSSize(width: largeur, height: hauteurs.reduce(0, +))
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(taille.width), pixelsHigh: Int(taille.height), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        var y = taille.height
        for (i, ligne) in lignes.enumerated() {
            y -= hauteurs[i]
            var x = 0.0
            for im in ligne {
                im.draw(in: NSRect(x: x, y: y + hauteurs[i] - im.size.height, width: im.size.width, height: im.size.height))
                x += im.size.width
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        let r = NSImage(size: taille); r.addRepresentation(rep)
        return r
    }
}

final class ActionsMuettes: ActionsBarre {
    func tailleChange(_ t: CGSize) {}
    func tailleZone(_ t: CGSize) {}
    func largeurWidgets(_ l: CGFloat) {}
    func cadreZone(_ r: CGRect) {}
    func cadreWidget(_ id: UUID, _ r: CGRect) {}
    func avancerPile(_ id: UUID, de pas: Int) {}
    func survolBarre(_ dedans: Bool) {}
    func survolZone(_ dedans: Bool, _ source: SourceZone) {}
    func basculerPanneau(_ id: UUID) {}
    func catalogue() {}
    func commencerEdition() {}
    func finirEdition() {}
}
