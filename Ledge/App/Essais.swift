import AppKit
import SwiftUI

/// Essais de l'app réelle, joués dans son propre processus (`--essais fichier.json`, version Debug).
/// « Fermer » et « Tout quitter » ne visent que l'app factice, imposée par `--cibles`.
enum Essais {
    private static func declencheurTypes(_ b: ControleurBarre) -> [NSPasteboard.PasteboardType] { b.declencheur.contentView?.registeredDraggedTypes ?? [] }
    struct Resultat: Codable { let nom: String; let reussi: Bool; let detail: String }

    static func jouer(ledge: Ledge, barre: ControleurBarre, sortie: URL) {
#if DEBUG
        Task {
            var r: [Resultat] = []
            // La vraie souris peut survoler la barre pendant les essais : on note ses passages en bas de l'écran.
            var dernierPassage: Double?
            let temoinSouris = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                MainActor.assumeIsolated { if NSEvent.mouseLocation.y < 260 { dernierPassage = ProcessInfo.processInfo.systemUptime } }
            }
            defer { temoinSouris.invalidate() }
            @MainActor func noter(_ nom: String, _ ok: Bool, _ detail: String = "") {
                let t = ProcessInfo.processInfo.systemUptime
                let vues = barre.journal.map { "\($0.s) il y a \(String(format: "%.1f", t - $0.t)) s" }.suffix(4)
                r.append(Resultat(nom: nom, reussi: ok, detail: ok ? detail : "\(detail) [Mission Control : \(vues.isEmpty ? "jamais ouvert" : vues.joined(separator: ", ")) ; vraie souris en bas : \(dernierPassage.map { "il y a \(String(format: "%.1f", t - $0)) s" } ?? "jamais")]"))
                if let d = try? JSONEncoder().encode(r) { try? d.write(to: sortie) }
            }
            func attendre(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
            let factice = "local.ledge.AppFactice"
            guard Arguments.garderDock, Arguments.cibles == [factice], Arguments.donnees != nil else {
                noter("Conditions de sécurité", false, "il faut --garder-dock, --donnees et --cibles \(factice)"); NSApp.terminate(nil); return
            }
            await attendre(2.5)
            let e = NSScreen.screens[0].frame

            @MainActor func essayerVue(_ retards: [Double]) async {
            // Départ remarqué à l'heure, un peu tard, ou presque à la fin : la barre doit toujours bouger en douceur.
            for retard in retards {
                barre.sentinelle.retardEssai = retard
                for sens in ["ouverture", "fermeture"] {
                    _ = await Commande.lire("/usr/bin/open", ["-a", "Mission Control"])
                    let debut = ProcessInfo.processInfo.systemUptime
                    var l: [(t: Double, p: Double)] = []
                    while ProcessInfo.processInfo.systemUptime - debut < 1.9 {
                        l.append((ProcessInfo.processInfo.systemUptime - debut, barre.presente ? Double(barre.sortie ?? 1) : 0))
                        try? await Task.sleep(for: .milliseconds(4))
                    }
                    let entre = Set(l.map(\.p).filter { $0 > 0.02 && $0 < 0.98 })
                    let saut = zip(l, l.dropFirst()).map { abs($1.p - $0.p) }.max() ?? 1
                    let finale = l.last?.p ?? -1
                    noter("Vue d’ensemble, signal retardé de \(retard) s : \(sens) en douceur", entre.count >= 8 && saut < 0.25 && finale == (sens == "ouverture" ? 1 : 0),
                          "\(entre.count) positions, plus grand pas \(String(format: "%.2f", saut)) à \(String(format: "%.2f", zip(l, l.dropFirst()).first { abs($1.p - $0.p) == saut }?.1.t ?? -1)) s, début \(String(format: "%.2f", l.first { abs($0.p - l[0].p) > 0.02 }?.t ?? -1)) s, fin \(finale)")
                }
            }
            barre.sentinelle.retardEssai = 0
            }
            if Arguments.essaiVueSeule {
                ledge.magasin.modifier { $0.visibilite = .toujoursCachee }
                barre.positionSouris = { NSPoint(x: 700, y: 600) }
                await attendre(1.5)
                await essayerVue([0, 0]); NSApp.terminate(nil); return
            }

            let attendus = ledge.magasin.profil.widgets.filter { Catalogue.fiche($0.type) != nil }.count

            // Barre
            let b = barre.barre.frame
            noter("Barre visible et centrée en bas", barre.visible && barre.presente && abs(b.midX - e.midX) <= 1 && b.minY < 60, "\(b)")
            noter("Barre sans activation", !NSApp.isActive)
            noter("Widgets de départ créés", ledge.widgets.moteurs.count == attendus, "\(ledge.widgets.moteurs.count)")

            let inscrites = NSApp.windows.filter { $0.isVisible && !$0.isExcludedFromWindowsMenu }
            noter("Aucune fenêtre interne proposée à Spotlight", inscrites.isEmpty, "\(inscrites.map { "\(type(of: $0)) \($0.title)" })")

            // Clic réel (événement envoyé à la fenêtre) sur le premier widget
            @MainActor func clic(_ f: NSWindow, _ p: NSPoint) async {
                for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let ev = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: f.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { f.sendEvent(ev) }
                    await attendre(0.05)
                }
                await attendre(0.5)
            }
            if let w = ledge.magasin.profil.widgets.first, let a = barre.cadreConnu(w.id) {
                let p = NSPoint(x: a.midX, y: b.height - a.midY)
                await clic(barre.barre, p)
                noter("Clic sur un widget ouvre son panneau", barre.detail.isVisible && ledge.interface.widgetOuvert == w.id, "\(barre.detail.frame)")
                noter("Panneau au-dessus de la barre et dans l’écran", barre.detail.frame.minY >= b.minY && e.contains(barre.detail.frame.insetBy(dx: 16, dy: 16)))
                await clic(barre.barre, p)
                noter("Second clic ferme le panneau", !barre.detail.isVisible)
            } else { noter("Clic sur un widget ouvre son panneau", false, "cadre inconnu") }

            // Une icône doit avoir le même aspect en petit (barre) et en grand (panneau)
            @MainActor func clarte(_ i: NSImage, _ px: Int) -> Double {
                guard let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return -1 }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
                i.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
                NSGraphicsContext.restoreGraphicsState()
                var somme = 0.0
                for x in 0..<px { for y in 0..<px { somme += Double(r.colorAt(x: x, y: y)?.brightnessComponent ?? 0) } }
                return somme / Double(px * px)
            }
            var ecarts: [String] = []
            let chemins = ledge.apps.liste.compactMap { $0.url?.path } + ["/Applications/Microsoft Word.app"].filter { FileManager.default.fileExists(atPath: $0) }
            for ch in chemins {
                let i = Icones.icone(ch)
                if abs(clarte(i, 24) - clarte(i, 128)) > 0.06 { ecarts.append(ch) }
            }
            noter("Icônes identiques en petit et en grand", ecarts.isEmpty, "\(chemins.count) apps, écarts : \(ecarts)")

            // App factice dans la zone
            let url = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "AppFactice.app")
            let c = NSWorkspace.OpenConfiguration(); c.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: c)
            await attendre(1.5)
            let app = ledge.appsNonEpinglees.first { $0.id == factice }
            noter("App ouverte détectée", app != nil)
            let tPastilles = ProcessInfo.processInfo.systemUptime
            for a in ledge.apps.liste { _ = LecturePastilles.texte(a.pid) }
            let duree = (ProcessInfo.processInfo.systemUptime - tPastilles) * 1000
            ledge.pastilles.relever(); await attendre(0.5)
            noter("Pastille de l’app factice", ledge.pastilles.textes[factice] == "5", "\(ledge.pastilles.textes), lecture \(String(format: "%.1f", duree)) ms")
            ledge.magasin.modifier { $0.pastilles = false }; await attendre(0.2)
            noter("Pastilles coupées par le réglage", ledge.pastilles.textes.isEmpty)
            ledge.magasin.modifier { $0.pastilles = true }; await attendre(0.5)

            // Corbeille : un fichier fabriqué ici, jeté sur une image disque d'essai pour ne rien laisser dans celle de l'utilisateur.
            let largeurAvec = barre.barre.frame.width
            ledge.magasin.modifier { $0.corbeille = false }; await attendre(0.5)
            noter("Corbeille retirée par le réglage", barre.barre.frame.width < largeurAvec, "\(largeurAvec) → \(barre.barre.frame.width)")
            ledge.magasin.modifier { $0.corbeille = true }; await attendre(0.5)
            noter("Corbeille remise au bout de la barre", barre.barre.frame.width == largeurAvec)
            let dossier = URL.temporaryDirectory.appending(path: "ledge-corbeille-\(UUID().uuidString)", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            let compteVide = Corbeille.nombre(dossier)
            try? Data().write(to: dossier.appending(path: ".DS_Store"))
            let rangement = Corbeille.nombre(dossier)
            try? Data().write(to: dossier.appending(path: "un fichier"))
            noter("Corbeille : vide ou pleine sans lire son contenu", compteVide == 0 && rangement == 0 && Corbeille.nombre(dossier) == 1, "\(compteVide), \(rangement), \(Corbeille.nombre(dossier))")
            try? FileManager.default.removeItem(at: dossier)
            let image = URL(filePath: "/Volumes/LedgeEssai/a-jeter.txt")
            if FileManager.default.createFile(atPath: image.path, contents: Data("essai".utf8)) {
                var fini: Bool?
                let accepte = Corbeille.jeter([image]) { fini = $0 }; await attendre(2)
                noter("Corbeille : un fichier déposé est jeté", accepte && fini == true && !FileManager.default.fileExists(atPath: image.path), "\(String(describing: fini))")
            }
            noter("Corbeille : une adresse web est refusée", !Corbeille.jeter([URL(string: "https://example.com")!]) { _ in })
            noter("Corbeille : aucun vidage pendant les essais", await Corbeille.vider() == false)
            noter("Ouverture avec la session : état lu, copie d’essai refusée", !ledge.ouvertureSession.possible, "état \(ledge.ouvertureSession.etat.rawValue)")
            // Position simulée : la vraie souris de l'utilisateur n'est ni lue ni déplacée.
            var point = NSPoint(x: -500, y: -500)
            barre.positionSouris = { point }
            barre.survolZone(true, .barre); await attendre(0.6)
            noter("Zone déployée au survol", barre.zone.isVisible && barre.zone.frame.height > 50, "\(barre.zone.frame)")
            let ecart = barre.zone.frame.minY - (barre.barre.frame.maxY - Mesures.debord)
            noter("Zone contiguë à la barre", abs(ecart) <= 1, "écart \(ecart)")
            barre.survolZone(false, .barre); await attendre(0.15); barre.survolZone(true, .barre); await attendre(0.5)
            noter("Un court passage dehors ne referme pas", barre.zone.isVisible)
            // Passage de la barre aux icônes, dans les deux ordres possibles des événements
            point = NSPoint(x: barre.zone.frame.midX, y: barre.zone.frame.midY)
            barre.survolZone(true, .panneau); barre.survolZone(false, .barre); await attendre(1.2)
            noter("Zone ouverte, entrée signalée avant la sortie", barre.zone.isVisible)
            barre.survolZone(false, .panneau); barre.survolZone(true, .barre); barre.survolZone(false, .barre); await attendre(1.2)
            noter("Zone ouverte si l’entrée n’est pas signalée", barre.zone.isVisible)
            barre.survolZone(true, .panneau); point = NSPoint(x: -500, y: -500); barre.survolZone(false, .panneau); await attendre(0.6)
            noter("Zone repliée à la sortie", !barre.zone.isVisible)
            barre.positionSouris = { NSEvent.mouseLocation }

            if app != nil {
                // Vrai clic sur la croix de l'app factice : on repère sa case dans le panneau déployé.
                barre.positionSouris = { NSPoint(x: barre.zone.frame.midX, y: barre.zone.frame.midY) }
                barre.survolZone(true, .panneau); await attendre(0.6)
                @MainActor func vues(_ v: NSView) -> [ZoneSurvol.Vue] {
                    if let z = v as? ZoneSurvol.Vue { return [z] }
                    return v.subviews.flatMap { vues($0) }
                }
                let toutes: [(ZoneSurvol.Vue, CGRect)] = vues(barre.zone.contentView!).map { v in (v, v.convert(v.bounds, to: nil)) }
                let cases = toutes.filter { $0.1.width < 120 }
                    .sorted { (g: (ZoneSurvol.Vue, CGRect), d: (ZoneSurvol.Vue, CGRect)) -> Bool in
                        if abs(g.1.midY - d.1.midY) > 5 { return g.1.midY > d.1.midY }
                        return g.1.midX < d.1.midX
                    }
                let rang = ledge.appsNonEpinglees.firstIndex { $0.id == factice } ?? -1
                if cases.indices.contains(rang), cases.count == ledge.appsNonEpinglees.count {
                    let (vue, r) = cases[rang]
                    vue.action(true); await attendre(0.4)
                    let avant = Set(ledge.apps.liste.map(\.id))
                    await clic(barre.zone, NSPoint(x: r.minX + 8, y: r.maxY - 8)); await attendre(1.5)
                    let disparues = avant.subtracting(ledge.apps.liste.map(\.id))
                    noter("La croix quitte l’app factice, malgré plusieurs fenêtres", disparues == [factice], "\(disparues)")
                } else { noter("La croix quitte l’app factice, malgré plusieurs fenêtres", false, "cases \(cases.count), rang \(rang)") }
                _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: c)
                await attendre(1.5)
                barre.positionSouris = { NSEvent.mouseLocation }
                barre.replierZone()
                let avant = Set(ledge.apps.liste.map(\.id))
                ledge.apps.toutQuitter(epinglees: ledge.magasin.profil.apps.map(\.id)); await attendre(2)
                let apres = Set(ledge.apps.liste.map(\.id))
                noter("Tout quitter ne touche que l’app factice", avant.subtracting(apres) == [factice], "disparues : \(avant.subtracting(apres))")
            }
            // Forcer à quitter : l'app factice refuse la demande polie, comme une app bloquée.
            let refus = NSWorkspace.OpenConfiguration(); refus.activates = false; refus.arguments = ["--refuse"]
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: refus); await attendre(1.5)
            let avantForcer = Set(ledge.apps.liste.map(\.id))
            ledge.apps.quitter(factice); await attendre(1)
            noter("L’app factice refuse de quitter", ledge.apps.estOuverte(factice))
            noter("Forcer à quitter : ni le Finder, ni Ledge, ni une app hors cible",
                  !ledge.apps.peutForcer("com.apple.finder") && !ledge.apps.peutForcer(Ledge.identifiant) && !ledge.apps.forcer("com.apple.finder")
                  && !ledge.apps.forcer("local.ledge.absente"))
            let force = ledge.apps.forcer(factice); await attendre(1)
            let disparuesForcer = avantForcer.subtracting(ledge.apps.liste.map(\.id))
            noter("Forcer à quitter ferme l’app factice, et elle seule", force && disparuesForcer == [factice], "disparues : \(disparuesForcer)")

            noter("Valeurs affichées", true, ledge.magasin.profil.widgets.compactMap { ledge.widgets.moteurs[$0.id]?.description }.joined(separator: " ; "))

            // Presse-papiers : essayé sur une planche privée, jamais sur celle de l'utilisateur.
            let planche = NSPasteboard(name: .init("local.ledge.essai"))
            let pp = MoteurPressePapiers(InstanceWidget(type: "presse-papiers"), .pressePapiers)
            planche.clearContents(); planche.setString("bonjour", forType: .string); pp.lire(planche)
            planche.declareTypes([.string, .init("org.nspasteboard.ConcealedType")], owner: nil); planche.setString("secret", forType: .string); pp.lire(planche)
            noter("Presse-papiers : copie gardée, mot de passe ignoré", pp.copies.map(\.texte) == ["bonjour"])
            pp.tic()
            noter("Presse-papiers désactivé au départ", pp.periode == nil && { if case .aActiver = pp.etat { true } else { false } }())
            planche.releaseGlobally()

            // Minuteur
            let mi = MoteurMinuteur(InstanceWidget(type: "minuteur"), .minuteur)
            mi.stockage = ledge.magasin.stockage; mi.lancer()
            noter("Minuteur : aucun rythme au repos", mi.periode == nil)
            mi.lancerPour(3); await attendre(1.2); mi.basculerPause(); let p1 = mi.restant; await attendre(1.2)
            noter("Minuteur : pause", mi.restant == p1 && p1 >= 1 && mi.periode == nil, "\(p1)")
            mi.basculerPause(); await attendre(3)
            noter("Minuteur : fin", mi.e.termine && mi.periode == nil)
            mi.stopper()

            // Pomodoro : quatre périodes de travail mènent à la longue pause
            let po = MoteurPomodoro(InstanceWidget(type: "pomodoro"), .pomodoro)
            po.stockage = ledge.magasin.stockage; po.lancer()
            for _ in 0..<7 { po.finir(avecSon: false) }
            noter("Pomodoro : longue pause après quatre périodes", po.e.phase == .longue && po.e.faits == 4 && po.restant == 900, "\(po.e)")
            po.demarrerPhase(); noter("Pomodoro : rythme actif seulement en marche", po.periode == 1); po.suspendre(); po.stopper()

            // Anti-veille : vérifié auprès de macOS
            let av = MoteurAntiVeille(InstanceWidget(type: "anti-veille"), .antiVeille); av.lancer(); av.activer(jusqua: nil)
            let a1 = await Commande.lire("/usr/bin/pmset", ["-g", "assertions"])?.contains("Ledge : anti-veille") ?? false
            av.stopper()
            let a2 = await Commande.lire("/usr/bin/pmset", ["-g", "assertions"])?.contains("Ledge : anti-veille") ?? true
            noter("Anti-veille posé puis levé", a1 && !a2)

            // Musique : annonces simulées, aucune app n'est commandée
            let mu = MoteurMusique(InstanceWidget(type: "musique"), .musique); mu.lancer()
            mu.recevoir("Music", "Playing", "Titre", "Artiste", "Album"); let m1 = mu.piste?.titre == "Titre" && mu.etat == .pret
            mu.recevoir("Music", "Stopped", nil, nil, nil)
            noter("Musique : titre reçu puis arrêt", m1 && mu.piste == nil)
            // Pochette d'un morceau public de Spotify, sans commander l'app
            let morceau = "spotify:track:4cOdK2wGLETKBW3PvgPWqT"
            mu.recevoir("Spotify", "Playing", "Titre", "Artiste", "Album", morceau)
            for _ in 0..<40 where mu.pochette == nil { await attendre(0.2) }
            let im = mu.pochette
            noter("Musique : pochette Spotify reçue", (im?.width ?? 0) > 100 && (im?.width ?? 0) <= 256, "\(im?.width ?? 0) × \(im?.height ?? 0)")
            mu.recevoir("Spotify", "Paused", "Titre", "Artiste", "Album", morceau)
            noter("Musique : pochette gardée en pause", mu.pochette === im && im != nil)
            mu.recevoir("Spotify", "Playing", "Local", "Artiste", "Album", "spotify:local:a:b:c:1"); let vide = mu.pochette == nil
            await attendre(0.5)
            noter("Musique : pas de pochette d’un autre morceau", vide && mu.pochette == nil)
            mu.recevoir("Spotify", "Stopped", nil, nil, nil); mu.stopper()

            // Dépôt et liens
            let de = MoteurDepot(InstanceWidget(type: "depot"), .depot); de.stockage = ledge.magasin.stockage; de.lancer()
            de.deposer([sortie, sortie]); de.deposer([sortie])
            noter("Dépôt sans doublon", Set(de.fichiers).count == de.fichiers.count && de.fichiers.count == 1, "\(de.fichiers.count)"); de.stopper()
            noter("Liens : adresses filtrées", MoteurLiens.adresse("apple.com")?.absoluteString == "https://apple.com" && MoteurLiens.adresse("javascript:x") == nil && MoteurLiens.adresse("file:///etc") == nil && MoteurLiens.adresse("pas un lien") == nil)

            // Éjection : seulement l'image disque d'essai montée par essayer.sh
            let ej = MoteurEjecter(InstanceWidget(type: "ejecter"), .ejecter); ej.lancer()
            if let v = ej.volumes.first(where: { $0.nom == "LedgeEssai" }) {
                // Le Finder garde un moment le disque où un fichier vient d'être jeté.
                let t = ProcessInfo.processInfo.systemUptime
                ej.ejecter(v)
                while ej.volumes.contains(where: { $0.nom == "LedgeEssai" }), ej.echec == nil, ProcessInfo.processInfo.systemUptime - t < 12 { await attendre(0.2) }
                noter("Éjection de l’image disque d’essai", !ej.volumes.contains { $0.nom == "LedgeEssai" }, "\(ej.echec ?? "") \(String(format: "%.1f", ProcessInfo.processInfo.systemUptime - t)) s")
            } else { noter("Éjection de l’image disque d’essai", false, "volume absent") }
            ej.stopper()

            // Notes : relues après un arrêt
            let n1 = MoteurNotes(InstanceWidget(type: "notes"), .notes); n1.stockage = ledge.magasin.stockage; n1.lancer(); n1.texte = "Pain\nLait"; n1.stopper()
            let n2 = MoteurNotes(InstanceWidget(type: "notes"), .notes); n2.stockage = ledge.magasin.stockage; n2.lancer()
            noter("Notes retrouvées après redémarrage", n2.texte == "Pain\nLait"); n2.stopper()

            // Dossier des apps ouvertes : même largeur quel que soit leur nombre
            let connues = ledge.appsNonEpinglees
            let tailles = Set([1, 2, 4, 5, 7, 12].map { n in
                NSHostingView(rootView: DossierApps(apps: (0..<n).compactMap { connues.isEmpty ? nil : connues[$0 % connues.count] }, taille: 48)).fittingSize.width
            })
            noter("Dossier des apps de largeur fixe", tailles == [48], "\(tailles)")

            // Largeur fixe : la barre ne doit pas bouger quand une valeur change
            @MainActor func largeur(_ v: some View) -> CGFloat { NSHostingView(rootView: v).fittingSize.width }
            var mouvants: [String] = [], etroits: [String] = []
            for m in ledge.widgets.moteurs.values.map(\.fiche.id).sorted() + ["reseau", "disque", "gpu", "minuteur", "pomodoro", "demarrage", "meteo"] {
                guard let fi = Catalogue.fiche(m) else { continue }
                let mo = fi.creer(InstanceWidget(type: m), fi)
                guard let g = mo.gabarit else { mouvants.append("\(m) sans gabarit"); continue }
                let l = Set(["0", "7 %", "100 %", "Une valeur bien trop longue"].map { largeur(Compact(symbole: fi.symbole, valeur: $0, legende: "x").environment(\.gabarit, g)) })
                if l.count != 1 { mouvants.append("\(m) \(l)") }
            }
            noter("Largeur d’un widget indépendante de sa valeur", mouvants.isEmpty, "\(mouvants)")
            for (texte, modele) in [0.0, 0.07, 0.99, 1].map({ (Formats.pourcent($0), Formats.pourcent(1)) })
                + [0, 5e3, 999e3, 1e6, 9.9e6, 88e6, 999e6].map({ ("↓ " + Formats.debit($0), "↓ " + Formats.debit(888e6)) })
                + [60, 7200, 86400 * 88.99].map({ (Formats.duree($0), Formats.duree(86400 * 88.99)) }) {
                if largeur(Compact(valeur: texte)) > largeur(Compact(valeur: modele)) + 0.5 { etroits.append(texte) }
            }
            noter("Place réservée suffisante pour les valeurs extrêmes", etroits.isEmpty, "\(etroits)")
            let reseau = InstanceWidget(type: "reseau")
            ledge.magasin.modifier { $0.actif.widgets.append(reseau) }; await attendre(1.5)
            var largeurs: Set<CGFloat> = [], releves: Set<String> = []
            for _ in 0..<24 {
                largeurs.insert(barre.barre.frame.width)
                releves.insert(ledge.magasin.profil.widgets.compactMap { ledge.widgets.moteurs[$0.id]?.description }.joined(separator: " "))
                await attendre(0.5)
            }
            noter("Largeur de la barre stable pendant 12 s de relevés", largeurs.count == 1 && releves.count > 1, "largeurs \(largeurs), \(releves.count) relevés différents")
            ledge.magasin.modifier { $0.actif.widgets.removeAll { $0.id == reseau.id } }; await attendre(0.4)

            // Modes de visibilité
            ledge.magasin.modifier { $0.visibilite = .toujoursCachee }; await attendre(1)
            noter("Mode toujours cachée : barre cachée", !barre.presente && barre.declencheur.isVisible, "souris \(NSEvent.mouseLocation), barre \(barre.barre.frame)")
            noter("Relevés suspendus quand la barre est cachée", Horloge.partagee.suspendue)
            barre.survolDeclencheur(true); await attendre(0.5)
            noter("La souris en bas rappelle la barre", barre.presente)
            barre.survolDeclencheur(false); await attendre(1)
            let surBarre = barre.barre.frame.contains(NSEvent.mouseLocation)
            noter("La barre se recache quand la souris sort", !barre.presente || surBarre, surBarre ? "souris posée sur la barre" : "")
            @MainActor func etatBarre() -> String {
                "souris \(NSEvent.mouseLocation), zone \(ledge.interface.zoneDeployee), panneau \(barre.detail.isVisible), réglages \(ledge.interface.reglagesOuverts)"
            }
            // Un fichier tenu à la souris : position et bouton simulés, rien n'est déplacé
            let types = declencheurTypes(barre)
            noter("Glissement : le bas de l’écran reconnaît les fichiers", types.contains(.fileURL) && barre.declencheur.isVisible)
            var main = NSPoint(x: b.midX, y: 0), tenu = true
            barre.positionSouris = { main }; barre.boutonEnfonce = { tenu }
            barre.glissementAuBord(); await attendre(0.5)
            noter("Glissement : la barre cachée apparaît", barre.presente)
            main = NSPoint(x: b.midX, y: b.midY); await attendre(1.6)
            noter("Glissement : la barre reste ouverte sous le fichier", barre.presente)
            tenu = false; await attendre(1.2)
            noter("Glissement : la barre reste ouverte juste après le dépôt", barre.presente)
            main = NSPoint(x: b.midX, y: 500); await attendre(1.4)
            noter("Glissement : la barre se recache ensuite", !barre.presente, etatBarre())
            tenu = true; main = NSPoint(x: 5, y: 0); barre.glissementAuBord(); await attendre(1.2)
            noter("Glissement : ouverte aussi depuis un coin", barre.presente)
            main = NSPoint(x: 5, y: 500); await attendre(1.4)
            noter("Glissement abandonné : la barre se recache", !barre.presente)
            // La zone et la barre apparaissent et partent en douceur, et partent ensemble. Souris simulée.
            @MainActor func suivre(_ duree: Double) async -> [(t: Double, zone: Double, barre: Double)] {
                let debut = ProcessInfo.processInfo.systemUptime
                var l: [(t: Double, zone: Double, barre: Double)] = []
                while ProcessInfo.processInfo.systemUptime - debut < duree {
                    l.append((ProcessInfo.processInfo.systemUptime - debut, barre.zone.isVisible ? barre.zone.alphaValue : 0, barre.presente ? barre.barre.alphaValue : 0))
                    await attendre(0.015)
                }
                return l
            }
            tenu = false; main = NSPoint(x: b.midX, y: b.midY)
            barre.survolDeclencheur(true); await attendre(0.6)
            barre.survolZone(true, .barre)
            let montee = await suivre(0.45)
            noter("Zone : apparition progressive", montee.filter { $0.zone > 0.02 && $0.zone < 0.98 }.count >= 3 && montee.last?.zone == 1, "\(montee.map { ($0.zone * 100).rounded() / 100 })")
            // Passage dans la zone, puis sortie de tout
            main = NSPoint(x: barre.zone.frame.midX, y: barre.zone.frame.midY)
            barre.survolZone(true, .panneau); barre.survolZone(false, .barre); await attendre(0.6)
            noter("Zone ouverte et barre présente sous la souris", barre.zone.isVisible && barre.presente)
            main = NSPoint(x: b.midX, y: 600); barre.survolZone(false, .panneau)
            let depart = await suivre(0.8)
            let departZone = depart.first { $0.zone < 0.98 }?.t ?? -1, departBarre = depart.first { $0.barre < 0.98 }?.t ?? -9
            let finZone = depart.first { $0.zone == 0 }?.t ?? -1, finBarre = depart.first { $0.barre == 0 }?.t ?? -9
            noter("Zone : disparition progressive", depart.filter { $0.zone > 0.02 && $0.zone < 0.98 }.count >= 3)
            noter("Zone et barre partent et finissent ensemble", abs(departZone - departBarre) < 0.04 && abs(finZone - finBarre) < 0.04,
                  "départ \(departZone) / \(departBarre), fin \(finZone) / \(finBarre)")
            // Retour pendant le départ
            main = NSPoint(x: b.midX, y: b.midY); barre.survolDeclencheur(true); await attendre(0.5)
            barre.survolZone(true, .barre); await attendre(0.5)
            barre.replierZone(); await attendre(0.1); barre.survolZone(true, .barre); await attendre(0.6)
            noter("Zone rappelée pendant son départ", barre.zone.isVisible && barre.zone.alphaValue == 1 && !barre.zone.ignoresMouseEvents)
            main = NSPoint(x: b.midX, y: 600); barre.survolZone(false, .barre); await attendre(1.2)
            noter("Zone et barre cachées ensuite", !barre.zone.isVisible && !barre.presente)
            // Barre cachée, souris à la place du dossier : rien ne s'ouvre. Puis la barre arrive sous la souris, et la zone s'ouvre avec elle.
            main = NSPoint(x: barre.cadreDossier.midX, y: barre.cadreDossier.midY)
            barre.survolZone(true, .barre); await attendre(0.6)
            noter("Barre cachée : les apps ouvertes ne s’affichent pas sans elle", !barre.zone.isVisible && !ledge.interface.zoneDeployee && !barre.presente)
            barre.survolDeclencheur(true); await attendre(0.8)
            noter("Barre rappelée sous la souris : la zone s’ouvre avec elle", barre.zone.isVisible && barre.presente)
            main = NSPoint(x: b.midX, y: 600); barre.survolZone(false, .barre); await attendre(1.2)
            noter("Zone et barre repartent ensemble", !barre.zone.isVisible && !barre.presente)
            barre.positionSouris = { NSEvent.mouseLocation }; barre.boutonEnfonce = { NSEvent.pressedMouseButtons & 1 != 0 }

            if Arguments.essaiVueEnsemble {
                func numeros() -> [(proprietaire: String, niveau: Int, numero: Int)] {
                    (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).map {
                        ($0[kCGWindowOwnerName as String] as? String ?? "", $0[kCGWindowLayer as String] as? Int ?? 0, $0[kCGWindowNumber as String] as? Int ?? 0) }
                }
                barre.positionSouris = { NSPoint(x: 700, y: 600) }
                // Positions intermédiaires de la barre pendant un mouvement : elle doit suivre, pas sauter.
                @MainActor func suivre(_ duree: Double) async -> Set<CGFloat> {
                    var vues: Set<CGFloat> = []
                    let fin = ProcessInfo.processInfo.systemUptime + duree
                    while ProcessInfo.processInfo.systemUptime < fin {
                        if let x = barre.sortie, x > 0.02, x < 0.98 { vues.insert(x) }
                        try? await Task.sleep(for: .milliseconds(4))
                    }
                    return vues
                }
                await essayerVue([0, 0.12, 0.6])
                _ = await Commande.lire("/usr/bin/open", ["-a", "Mission Control"])
                let montee = await suivre(1.8)
                let l = numeros(), rangBarre = l.firstIndex { $0.numero == barre.barre.windowNumber }, rangDock = l.firstIndex { $0.proprietaire == "Dock" && $0.niveau == 20 }
                noter("Vue d’ensemble : la barre cachée apparaît", barre.presente)
                noter("Vue d’ensemble : la barre passe devant le Dock", rangBarre != nil && rangDock != nil && rangBarre! < rangDock!, "\(String(describing: rangBarre)) / \(String(describing: rangDock))")
                _ = await Commande.lire("/usr/bin/open", ["-a", "Mission Control"])
                let descente = await suivre(2)
                noter("Vue d’ensemble : la barre suit l’ouverture et la fermeture", montee.count >= 8 && descente.count >= 8, "\(montee.count) et \(descente.count) positions")
                noter("Vue d’ensemble quittée : la barre se recache", !barre.presente)
                barre.positionSouris = { NSEvent.mouseLocation }
            }

            // La barre reste affichée pendant que les réglages sont ouverts
            @MainActor func surLaBarre() -> Bool { b.contains(NSEvent.mouseLocation) }
            ledge.ouvrirReglages(.apparence); await attendre(1.2)
            let fenetre = NSApp.windows.first { $0.title == "Réglages de Ledge" || $0.contentViewController is NSHostingController<VueReglages> }
            noter("Réglages ouverts : la barre cachée apparaît et reste", fenetre?.isVisible == true && barre.presente)
            let taille = ledge.magasin.profil.apparence.taille, avantTaille = barre.barre.frame.height
            ledge.magasin.modifier { $0.actif.apparence.taille = taille + 12 }; await attendre(0.6)
            noter("Réglages ouverts : un changement de taille se voit", barre.presente && barre.barre.frame.height > avantTaille, "\(avantTaille) → \(barre.barre.frame.height)")
            @MainActor func verres(_ v: NSView) -> [VerreDock.Vue] {
                if let d = v as? VerreDock.Vue { return [d] }
                return v.subviews.flatMap { verres($0) }
            }
            let verre = barre.barre.contentView.flatMap { verres($0).first }
            noter("Verre du Dock réglé, même après un changement de taille", VerreDock.disponible && verre?.regle == true && LisereDock.filtre != nil)
            ledge.magasin.modifier { $0.actif.apparence.taille = taille }; await attendre(0.6)
            barre.survolDeclencheur(true); barre.survolDeclencheur(false); await attendre(1)
            noter("Réglages ouverts : la sortie de la souris ne cache pas la barre", barre.presente)
            ledge.magasin.modifier { $0.visibilite = .eviteFenetres }; await attendre(1)
            noter("Réglages ouverts : visible aussi en mode éviter les fenêtres", barre.presente)
            ledge.magasin.modifier { $0.visibilite = .toujoursCachee }; await attendre(0.8)
            noter("Réglages ouverts : visible en repassant à toujours cachée", barre.presente)
            fenetre?.miniaturize(nil); await attendre(1.8)
            noter("Réglages réduits : la barre se recache", !barre.presente || surLaBarre(), etatBarre())
            fenetre?.deminiaturize(nil); await attendre(1.5)
            noter("Réglages rétablis : la barre revient", barre.presente)
            fenetre?.close(); await attendre(1.2)
            noter("Réglages fermés : la barre se recache", !barre.presente || surLaBarre(), surLaBarre() ? "souris posée sur la barre" : "")
            ledge.magasin.modifier { $0.visibilite = .eviteFenetres }; await attendre(1)
            let touchee = Fenetres.cadresVisibles(sauf: getpid()).contains {
                Calculs.versAppKit($0, hauteurEcranPrincipal: e.height).intersects(b.insetBy(dx: Mesures.debord, dy: Mesures.debord - 2))
            }
            noter("Mode éviter les fenêtres", barre.presente == !touchee || surBarre, "fenêtre sur la barre : \(touchee), barre visible : \(barre.presente)")
            ledge.magasin.modifier { $0.visibilite = .toujoursVisible }; await attendre(0.6)
            noter("Retour au mode toujours visible", barre.presente)

            // Mode changé pendant la vue d'ensemble : la barre doit revenir
            ledge.magasin.modifier { $0.visibilite = .toujoursCachee }; await attendre(0.8)
            barre.simulerVueEnsemble(debut: true)
            ledge.magasin.modifier { $0.visibilite = .toujoursVisible }; await attendre(0.3)
            barre.simulerVueEnsemble(debut: false); await attendre(0.5)
            noter("Mode changé pendant la vue d’ensemble : la barre reste", barre.presente && barre.barre.alphaValue == 1)

            // Pile : les trois premiers widgets dans une case
            let avantPile = ledge.magasin.profil.widgets
            let l0 = ledge.magasin.profil.cases.map(\.id)
            ledge.magasin.modifier { c in c.actif.empiler(l0[1], sur: l0[0]); c.actif.empiler(l0[2], sur: c.actif.cases[0].id) }
            await attendre(0.6)
            let pile = ledge.magasin.profil.cases[0]
            noter("Pile : trois widgets dans une case", pile.membres.count == 3 && pile.affiche.id == avantPile[0].id && ledge.widgets.moteurs.count == attendus)
            noter("Pile : seul le widget montré fait des relevés", pile.membres.map { ledge.widgets.moteurs[$0.id]!.affiche } == [true, false, false])
            if let a = barre.cadreConnu(pile.affiche.id) {
                let largeur = barre.barre.frame.width, centre = CGPoint(x: a.midX, y: a.midY)
                barre.defiler(centre, -8, continu: true, debut: true); barre.defiler(centre, -30, continu: true); barre.defiler(centre, -30, continu: true)
                await attendre(0.6)
                noter("Pile : un geste avance d’un widget", ledge.magasin.profil.cases[0].rang == 1, "rang \(ledge.magasin.profil.cases[0].rang)")
                barre.defiler(centre, -1, continu: false); await attendre(0.5); barre.defiler(centre, -1, continu: false); await attendre(0.5)
                noter("Pile : la molette avance et revient au début", ledge.magasin.profil.cases[0].rang == 0)
                noter("Pile : largeur de barre fixe", barre.barre.frame.width == largeur, "\(largeur) → \(barre.barre.frame.width)")
                barre.defiler(centre, 30, continu: true, debut: true); await attendre(0.5)
                let montre = ledge.magasin.profil.cases[0].affiche.id
                await clic(barre.barre, NSPoint(x: a.midX, y: barre.barre.frame.height - a.midY))
                noter("Pile : le clic ouvre le widget montré", montre == avantPile[2].id && ledge.interface.widgetOuvert == montre)
                barre.fermerPanneau()
            } else { noter("Pile : cadre connu", false) }
            ledge.magasin.modifier { $0.actif.separer(pile.id) }; await attendre(0.5)
            noter("Pile séparée : ordre et widgets d’origine", ledge.magasin.profil.widgets == avantPile)

            // Mode de concentration, joué comme macOS le ferait
            let habituel = ledge.magasin.profil.id
            let cours = Profil(nom: "Concentration", apps: [.finder], widgets: [InstanceWidget(type: "memoire")])
            ledge.magasin.modifier { $0.ajouter(cours); $0.activer(habituel) }
            ledge.magasin.modifier { $0.suivreConcentration(cours.id) }; await attendre(0.5)
            let pendant = ledge.magasin.profil.id
            ledge.magasin.modifier { $0.suivreConcentration(nil) }; await attendre(0.5)
            noter("Concentration : profil affiché puis rendu", pendant == cours.id && ledge.magasin.profil.id == habituel)
            ledge.magasin.modifier { $0.supprimerProfil(cours.id) }

            // Édition et profils
            barre.commencerEdition(); await attendre(0.4)
            noter("Mode édition", ledge.interface.edition)
            let ordre = ledge.magasin.profil.widgets.map(\.type)
            if let a = barre.cadreConnu(ledge.magasin.profil.widgets[0].id), let z = barre.cadreConnu(ledge.magasin.profil.widgets[1].id) {
                let h = barre.barre.frame.height
                @MainActor func souris(_ t: NSEvent.EventType, _ x: CGFloat) {
                    if let ev = NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: h - a.midY), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: barre.barre.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { barre.barre.sendEvent(ev) }
                }
                souris(.leftMouseDown, a.midX)
                for i in 1...10 { souris(.leftMouseDragged, a.midX + (z.midX + 6 - a.midX) * CGFloat(i) / 10); await attendre(0.03) }
                souris(.leftMouseUp, z.midX + 6); await attendre(0.4)
                let nouvel = ledge.magasin.profil.widgets.map(\.type)
                noter("Glisser un widget change l’ordre", nouvel.prefix(2) == [ordre[1], ordre[0]] && nouvel.count == ordre.count, "\(nouvel)")
            }
            if let premier = ledge.magasin.profil.widgets.first, let a = barre.cadreConnu(premier.id) {
                await clic(barre.barre, NSPoint(x: a.minX + 2, y: barre.barre.frame.height - a.minY - 5))
                noter("La pastille retire le widget", !ledge.magasin.profil.widgets.contains { $0.id == premier.id }, "\(ledge.magasin.profil.widgets.count) restants")
                ledge.magasin.modifier { $0.actif.widgets.append(premier) }; await attendre(0.3)
            }
            ledge.interface.catalogueOuvert = true; barre.catalogue(); await attendre(0.4)
            noter("Catalogue ouvert en édition", barre.detail.isVisible)
            barre.finirEdition(); await attendre(0.3)
            let ancien = ledge.magasin.profil.id
            ledge.magasin.modifier { $0.ajouter(Profil(nom: "Essai", apps: [], widgets: [])) }; await attendre(0.6)
            noter("Profil vide : aucun moteur actif", ledge.widgets.moteurs.isEmpty && barre.presente)
            ledge.magasin.modifier { $0.activer(ancien) }; await attendre(0.6)
            noter("Retour au profil d’origine", ledge.widgets.moteurs.count == attendus)
            ledge.magasin.modifier { c in for f in Catalogue.tous { c.actif.widgets.append(InstanceWidget(type: f.id)) } }; await attendre(6)
            noter("Barre trop large réduite à l’écran", barre.barre.frame.width - 2 * Mesures.debord <= e.width,
                  "largeur \(barre.barre.frame.width), échelle \(ledge.interface.echelle)")
            for f in Catalogue.tous {
                let m = ledge.magasin.profil.widgets.last { $0.type == f.id }.flatMap { ledge.widgets.moteurs[$0.id] }
                noter("Widget \(f.nom)", { if case .erreur = m?.etat { false } else { m != nil } }(), "\(m.map { "\($0.etat)" } ?? "absent") · \(m?.description ?? "")")
            }
            NSApp.terminate(nil)
        }
#endif
    }
}
