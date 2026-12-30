import AppKit
import SwiftUI

/// La zone des apps a deux parties : les petites icônes de la barre et le panneau déployé.
enum SourceZone { case barre, panneau }

/// Ce que les vues peuvent demander au contrôleur.
protocol ActionsBarre: AnyObject {
    func tailleChange(_ t: CGSize)
    func tailleZone(_ t: CGSize)
    func largeurWidgets(_ l: CGFloat)
    func cadreZone(_ r: CGRect)
    func cadreWidget(_ id: UUID, _ r: CGRect)
    func avancerPile(_ id: UUID, de pas: Int)
    func survolBarre(_ dedans: Bool)
    func survolZone(_ dedans: Bool, _ source: SourceZone)
    func basculerPanneau(_ id: UUID)
    func catalogue()
    func commencerEdition()
    func finirEdition()
}

/// Place, montre et cache la barre et ses panneaux.
final class ControleurBarre: ActionsBarre {
    private let ledge: Ledge
    let barre = PanneauFlottant()
    let zone = PanneauFlottant()
    let detail = PanneauFlottant()
    /// Bande invisible en bas de l'écran qui rappelle la barre cachée.
    let declencheur = PanneauFlottant()
    let sentinelle = Sentinelle()
    /// Dans la vue d'ensemble, macOS amortit les fenêtres qu'on déplace. Le contenu glisse donc dans une fenêtre fixe.
    private let contenant = NSView()
    private lazy var contenu = VueHote(rootView: VueBarre(ledge: ledge, actions: self))
    private lazy var mouvementBarre = Glissement(barre)
    private lazy var mouvementZone = Glissement(zone)

    private var tailleBarre = CGSize.zero
    private var tailleZoneVue = CGSize.zero
    private var tailleDetail = CGSize.zero
    private var largeurWidgets: CGFloat = 0
    private var ancreZone = CGRect.zero
    /// Place finale de la zone, même pendant son animation.
    private var cadreZoneFinal = CGRect.zero
    private var ancres: [UUID: CGRect] = [:]
    private var ancreDetail: UUID?
    private var moniteurDefilement: Any?
    private var cumulDefilement: CGFloat = 0
    private var defilementFait = false
    private var dernierDefilement = 0.0
    private var fermetureZone: DispatchWorkItem?
    private var verification: DispatchWorkItem?
    private var moniteurs: [Any] = []
    private var moniteurSouris: Any?
    private var veille: UUID?
    private var souris = false
    private var menuOuvert = false
    private var sourcesZone: Set<SourceZone> = []
    /// Remplacée dans les essais.
    var positionSouris: () -> NSPoint = { NSEvent.mouseLocation }
    var boutonEnfonce: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }
    private var glissement = false
    private var signature = ""
    private var rappelee = false
    private var ecranEteint = false
    private(set) var visible = false
    /// Part de la barre sortie du bas de l'écran, quand elle suit la vue d'ensemble.
    private(set) var sortie: CGFloat?
    private var visibleAvantVueEnsemble = false
    private var energieEnAttente = false

    init(ledge: Ledge) { self.ledge = ledge }

    private var mode: ModeVisibilite { ledge.magasin.configuration.visibilite }
    private var ecran: NSScreen? { NSScreen.screens.first }
    private var reduireAnimations: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func demarrer() {
        barre.contentView = contenant
        contenu.frame = contenant.bounds
        contenu.autoresizingMask = [.width, .height]
        contenant.addSubview(contenu)
        zone.contentView = VueHote(rootView: VueZone(ledge: ledge, actions: self))
        detail.accepteClavier = true
        detail.surEchap = { [weak self] in self?.fermerPanneau() }
        // Une fenêtre presque transparente mais pas vide, pour recevoir la souris.
        declencheur.backgroundColor = NSColor.black.withAlphaComponent(0.005)
        let bord = VueDeclencheur()
        bord.survol = { [weak self] in self?.survolDeclencheur($0) }
        bord.glissement = { [weak self] in self?.glissementAuBord() }
        declencheur.contentView = bord
        for p in [zone, detail] { p.level = .init(barre.level.rawValue + 1) }
        // Défilement sur une pile de widgets : l'événement arrive même si Ledge n'est pas l'app active.
        moniteurDefilement = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            guard let self, e.window === self.barre, abs(e.scrollingDeltaY) >= abs(e.scrollingDeltaX) else { return e }
            let p = CGPoint(x: e.locationInWindow.x, y: self.barre.frame.height - e.locationInWindow.y)
            let debut = e.phase == .began || e.phase == .mayBegin
            return self.defiler(p, e.scrollingDeltaY, continu: e.hasPreciseScrollingDeltas, debut: debut, elan: !e.momentumPhase.isEmpty) ? nil : e
        }
        sentinelle.debut = { [weak self] in self?.debutVueEnsemble() }
        sentinelle.avancement = { [weak self] p in self?.suivreVueEnsemble(p) }
        sentinelle.fermeture = { [weak self] in self?.fermetureVueEnsemble() }
        sentinelle.fin = { [weak self] in self?.finVueEnsemble() }
        sentinelle.demarrer()
        // Le premier affichage du verre est lent : il est fait ici, à une opacité imperceptible, plutôt que pendant un mouvement.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, !self.visible, self.sortie == nil, !self.barre.isVisible else { return }
            self.barre.ignoresMouseEvents = true
            self.barre.alphaValue = 0.01
            self.barre.setFrame(self.cadreBarre, display: true)
            self.barre.orderFrontRegardless()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                if let self, !self.presente { self.ranger() }
            }
        }

        let c = NotificationCenter.default, w = NSWorkspace.shared.notificationCenter
        ecouter(c, NSApplication.didChangeScreenParametersNotification) { $0.placer(); $0.evaluer() }
        ecouter(c, NSWindow.didChangeOcclusionStateNotification) { $0.majEnergie() }
        for n in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            ecouter(w, n) { $0.ecranEteint = true; $0.majEnergie() }
        }
        for n in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.didWakeNotification] {
            ecouter(w, n) { $0.ecranEteint = false; $0.placer(); $0.evaluer(); $0.majEnergie() }
        }
        for n in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                  NSWorkspace.didTerminateApplicationNotification] {
            ecouter(w, n) { if $0.mode == .eviteFenetres { $0.evaluer() } }
        }
        // Un menu contextuel sort de la barre : rien ne doit se refermer tant qu'il est ouvert.
        ecouter(c, NSMenu.didBeginTrackingNotification) { $0.menuOuvert = true }
        ecouter(c, NSMenu.didEndTrackingNotification) {
            $0.menuOuvert = false
            $0.planifierFermeture()
            $0.verifierPlusTard()
        }
        ledge.widgets.attirerAttention = { [weak self] in self?.rappeler(pendant: 6) }
        ledge.surReglages = { [weak self] in
            guard let self else { return }
            if self.ledge.interface.reglagesOuverts { self.evaluer() } else { self.verifierPlusTard() }
        }
        suivreReglages()
        appliquerMode()
    }

    private func ecouter(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping @MainActor (ControleurBarre) -> Void) {
        c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { f(self) } }
        }
    }

    /// Observe seulement le mode de visibilité, le profil et l'app ouverte dans le panneau.
    private func suivreReglages() {
        withObservationTracking {
            _ = ledge.magasin.configuration.visibilite
            _ = ledge.magasin.configuration.profilActif
            _ = ledge.magasin.profil.widgets
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                if let id = self.ancreDetail, self.ledge.widgets.moteurs[id] == nil { self.fermerPanneau() }
                self.reglagesChanges()
                self.suivreReglages()
            }
        }
    }

    /// Ne refait le placement que pour ce qui le concerne, pas à chaque option d'un widget.
    private func reglagesChanges() {
        let p = ledge.magasin.profil
        let nouvelle = "\(mode)|\(p.id)|\(p.widgets.map(\.id))|\(p.apps.map(\.id))|\(p.apparence.taille)"
        guard nouvelle != signature else { return }
        signature = nouvelle
        ledge.interface.echelle = 1
        ledge.interface.largeurWidgets = nil
        appliquerMode()
    }

    // MARK: Placement

    func tailleChange(_ t: CGSize) {
        guard t != tailleBarre else { return }
        tailleBarre = t
        ajusterEchelle()
        placer()
        if !visible { evaluer() }
    }
    func tailleZone(_ t: CGSize) { tailleZoneVue = t; placerZone() }
    func largeurWidgets(_ l: CGFloat) { largeurWidgets = l }
    func cadreZone(_ r: CGRect) { ancreZone = r; placerZone() }
    func cadreWidget(_ id: UUID, _ r: CGRect) { ancres[id] = r; if ancreDetail == id { placerDetail() } }

    /// Cadre d'un widget dans la fenêtre de la barre (essais).
    func cadreConnu(_ id: UUID) -> CGRect? { ancres[id] }

    private func ajusterEchelle() {
        guard let e = ecran, tailleBarre.width > 0 else { return }
        let actuelle = ledge.interface.echelle
        let naturelle = (tailleBarre.width - 2 * Mesures.debord) / actuelle
        let voulue = Calculs.echelle(largeurNaturelle: naturelle, disponible: e.frame.width - 24)
        if voulue < actuelle || (voulue == 1 && naturelle < (e.frame.width - 24) * 0.95 && actuelle < 1) { ledge.interface.echelle = voulue }
        // Même réduite de moitié, une barre trop chargée dépasse : les widgets défilent alors.
        let exces = tailleBarre.width - 2 * Mesures.debord - (e.frame.width - 24)
        let base = ledge.interface.largeurWidgets ?? largeurWidgets
        if actuelle <= 0.5, exces > 0.5, base > exces + 80 { ledge.interface.largeurWidgets = (base - exces).rounded(.down) }
    }

    private var cadreBarre: CGRect {
        guard let e = ecran else { return .zero }
        // Le débord transparent est compensé pour que la partie visible soit à 8 points du bord.
        return Calculs.cadreBarre(ecran: e.frame, zoneUtile: ledge.dock.masque ? e.frame : e.visibleFrame,
                                  taille: tailleBarre, marge: 8 - Mesures.debord)
    }
    /// Partie visible de la barre, à l'écran.
    private var corpsBarre: CGRect { cadreBarre.insetBy(dx: Mesures.debord, dy: Mesures.debord) }

    private func placer() {
        guard tailleBarre.width > 0 else { return }
        if let sortie { poser(sortie) } else if visible {
            if mouvementBarre.enCours, barre.frame.size == cadreBarre.size { mouvementBarre.viser(cadreBarre.origin) }
            else if mouvementBarre.enCours {
                barre.setContentSize(cadreBarre.size); mouvementBarre.viser(cadreBarre.origin)
            } else { barre.setFrame(cadreBarre, display: true) }
        }
        placerZone(); placerDetail(); placerDeclencheur()
    }

    /// Coordonnées SwiftUI (origine en haut de la fenêtre) vers l'écran.
    private func versEcran(_ r: CGRect) -> CGRect {
        CGRect(x: cadreBarre.minX + r.minX, y: cadreBarre.maxY - r.maxY, width: r.width, height: r.height)
    }

    private func placerZone() {
        // Rien à refaire si la place est la même : cela couperait l'animation en cours.
        guard ledge.interface.zoneDeployee, let cadre = cadreZoneVoulu, cadre != cadreZoneFinal else { return }
        cadreZoneFinal = cadre
        if mouvementZone.enCours { zone.setContentSize(cadre.size); mouvementZone.viser(cadre.origin) } else { zone.setFrame(cadre, display: true) }
    }
    private var cadreZoneVoulu: CGRect? {
        guard let e = ecran, tailleZoneVue.width > 0 else { return nil }
        var ancre = versEcran(ancreZone)
        ancre.size.height = corpsBarre.maxY - ancre.minY
        return Calculs.cadreAuDessus(ancre: ancre, taille: tailleZoneVue, ecran: e.frame, ecart: 0)
    }

    private func placerDetail() {
        guard detail.isVisible || ancreDetail != nil || ledge.interface.catalogueOuvert, let e = ecran, tailleDetail.width > 0 else { return }
        var ancre = ancreDetail.flatMap { ancres[$0] }.map(versEcran) ?? corpsBarre
        ancre.size.height = corpsBarre.maxY - ancre.minY
        detail.setFrame(Calculs.cadreAuDessus(ancre: ancre, taille: tailleDetail, ecran: e.frame, ecart: 10 - Mesures.debord), display: true)
    }

    private func placerDeclencheur() {
        guard mode != .toujoursVisible, let e = ecran else { declencheur.orderOut(nil); return }
        let r = visible ? CGRect(x: corpsBarre.minX, y: e.frame.minY, width: corpsBarre.width, height: 8)
                        : CGRect(x: e.frame.minX, y: e.frame.minY, width: e.frame.width, height: 2)
        declencheur.setFrame(r, display: true)
        declencheur.orderFrontRegardless()
    }

    // MARK: Visibilité

    private func appliquerMode() {
        let toutesFenetres: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        for p in [barre, zone, detail, declencheur] {
            p.collectionBehavior = toutesFenetres.union(mode == .toujoursVisible ? .fullScreenNone : .fullScreenAuxiliary)
        }
        moniteurs.forEach(NSEvent.removeMonitor); moniteurs = []
        Horloge.partagee.annuler(veille); veille = nil
        rappelee = false
        if mode == .eviteFenetres {
            // Les fenêtres se déplacent à la souris : un contrôle au relâchement suffit presque toujours.
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self?.evaluer() }
            }) { moniteurs.append(m) }
        }
        evaluer()
        placerDeclencheur()
        majEnergie()
    }

    private var occupee: Bool { ledge.interface.zoneDeployee || occupeeHorsZone }
    private var occupeeHorsZone: Bool {
        ledge.interface.edition || detail.isVisible || menuOuvert
            || ledge.interface.reglagesOuverts || sentinelle.vueEnsemble
    }

    /// Décide si la barre doit être affichée.
    func evaluer() {
        let voulue: Bool = switch mode {
        case .toujoursVisible: true
        case .toujoursCachee: rappelee || occupee
        case .eviteFenetres: rappelee || occupee || !fenetreTouche()
        }
        voulue ? montrer() : cacher()
    }

    private func fenetreTouche() -> Bool {
        guard let h = ecran?.frame.height, tailleBarre.width > 0 else { return false }
        let zoneBarre = corpsBarre.insetBy(dx: 0, dy: -2)
        return Fenetres.cadresVisibles(sauf: getpid()).contains {
            Calculs.versAppKit($0, hauteurEcranPrincipal: h).intersects(zoneBarre)
        }
    }

    private func montrer() {
        guard !visible, sortie == nil, tailleBarre.width > 0 else { return }
        visible = true
        decaler(0)
        // Rappelée pendant qu'elle part, elle repart de là où elle est.
        if !presente {
            barre.alphaValue = 0
            barre.setFrame(cadreBarre.offsetBy(dx: 0, dy: -Self.course), display: true)
        }
        sortir()
        mouvementBarre.aller(alpha: 1, origine: cadreBarre.origin, duree: dureeVoulue, entree: true) { [weak self] in
            guard let self else { return }
            self.placer()
            // La souris attendait déjà à la place du dossier : aucune nouvelle entrée ne sera signalée.
            if self.visible, self.sourcesZone.contains(.barre), self.cadreDossier.contains(self.positionSouris()) { self.deployerZone() }
        }
        placerDeclencheur(); majEnergie()
    }

    private func cacher() {
        guard visible, sortie == nil else { return }
        visible = false; souris = false
        fermerPanneau(); replierZone()
        mouvementBarre.aller(alpha: 0, origine: cadreBarre.offsetBy(dx: 0, dy: -Self.course).origin, duree: dureeVoulue, entree: false) { [weak self] in
            if let self, !self.visible { self.ranger() }
        }
        placerDeclencheur(); majEnergie()
    }

    /// Même durée et même courbe pour la barre et la zone : elles partent et arrivent ensemble.
    static let duree = 0.22
    private static let course: CGFloat = 20
    private var dureeVoulue: Double { reduireAnimations ? 0 : Self.duree }

    // MARK: Vue d'ensemble (Mission Control)

    /// Comme le Dock d'Apple, la barre monte et redescend au rythme exact de la vue d'ensemble.
    /// Débuts et fins de vue d'ensemble, pour interpréter un essai échoué.
    private(set) var journal: [(t: Double, s: String)] = []
    private func debutVueEnsemble() {
        if Arguments.essais != nil { journal.append((ProcessInfo.processInfo.systemUptime, "début")) }
        visibleAvantVueEnsemble = visible
        guard mode != .toujoursVisible, !visible, tailleBarre.width > 0 else { return }
        visible = true
        poser(0)
        sortir()
        placerDeclencheur()
        // Les relevés reprennent une fois la barre en place : ils feraient sauter des images.
        energieEnAttente = true
    }
    private func suivreVueEnsemble(_ p: CGFloat) {
        if sortie != nil { poser(p) }
        if p >= 1, energieEnAttente { energieEnAttente = false; majEnergie() }
    }

    private func fermetureVueEnsemble() {
        let reste: Bool = switch mode {
        case .toujoursVisible: true
        case .toujoursCachee: sourisPresDeLaBarre || ledge.interface.edition || menuOuvert || ledge.interface.reglagesOuverts
        case .eviteFenetres: visibleAvantVueEnsemble || sourisPresDeLaBarre
        }
        if reste { if sortie != nil { poser(1) }; sortie = nil; return }
        guard visible else { return }
        fermerPanneau(); replierZone()
        poser(1)
    }

    func simulerVueEnsemble(debut: Bool) { debut ? debutVueEnsemble() : finVueEnsemble() }
    private func finVueEnsemble() {
        if Arguments.essais != nil { journal.append((ProcessInfo.processInfo.systemUptime, "fin")) }
        energieEnAttente = false
        guard sortie != nil else { verifierPlusTard(0.1); return }
        sortie = nil
        visible = false; souris = false; rappelee = false
        fermerPanneau(); replierZone()
        ranger()
        placerDeclencheur(); majEnergie()
        // Le mode ou les réglages ont pu changer pendant la vue d'ensemble : la barre reprend l'état voulu maintenant.
        evaluer()
    }

    /// Cachée, la barre reste prête, transparente et insensible à la souris : recréer sa fenêtre en verre
    /// à chaque apparition fait perdre une cinquantaine de millisecondes au début du mouvement.
    private func ranger() {
        barre.alphaValue = 0
        barre.ignoresMouseEvents = true
        decaler(0)
    }
    private func sortir() {
        barre.ignoresMouseEvents = false
        barre.orderFrontRegardless()
    }
    /// La barre est à l'écran pour l'utilisateur.
    var presente: Bool { barre.isVisible && !barre.ignoresMouseEvents }

    private func decaler(_ d: CGFloat) {
        let o = CGPoint(x: 0, y: -d)
        if contenu.frame.origin != o { contenu.setFrameOrigin(o) }
    }
    private func poser(_ p: CGFloat) {
        mouvementBarre.abandonner()
        sortie = p
        barre.alphaValue = reduireAnimations ? p : 1
        let c = cadreBarre
        if barre.frame != c { barre.setFrame(c, display: true) }
        // Le bas de la fenêtre touche le bord de l'écran : décalé de sa hauteur, le contenu est entièrement caché.
        decaler(reduireAnimations ? 0 : (1 - p) * c.height)
    }

    func survolDeclencheur(_ dedans: Bool) { dedans ? rappeler() : verifierPlusTard() }
    func survolBarre(_ dedans: Bool) { souris = dedans; if !dedans { verifierPlusTard() } }

    /// Fait revenir une barre cachée.
    private func rappeler(pendant secondes: Double? = nil) {
        guard mode != .toujoursVisible else { return }
        rappelee = true; evaluer()
        if let s = secondes { verifierPlusTard(s) } else { verification?.cancel() }
    }
    private func verifierPlusTard(_ delai: Double = 0.45) {
        guard mode != .toujoursVisible else { return }
        verification?.cancel()
        let t = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.sourisPresDeLaBarre {
                // Sa sortie relancera ce contrôle, sauf si son entrée n'a pas été annoncée (après un glissement).
                if !self.souris { self.verifierPlusTard() }
                return
            }
            if self.occupee { return }
            self.rappelee = false; self.evaluer()
        }
        verification = t
        DispatchQueue.main.asyncAfter(deadline: .now() + delai, execute: t)
    }

    private var sourisPresDeLaBarre: Bool {
        let p = positionSouris()
        if corpsBarre.insetBy(dx: -4, dy: -10).contains(p) { return true }
        guard let e = ecran?.frame else { return false }
        return p.y <= e.minY + 3 && p.x >= e.minX && p.x <= e.maxX
    }

    /// Un fichier tenu à la souris atteint le bas de l'écran.
    func glissementAuBord() {
        guard mode != .toujoursVisible, !glissement else { return }
        glissement = true
        rappeler()
        suivreGlissement()
    }
    /// Suivi limité à la durée du geste : macOS n'annonce pas sa fin aux autres apps.
    private func suivreGlissement() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.glissement else { return }
            if self.boutonEnfonce(), self.sourisPresDeLaBarre { self.suivreGlissement(); return }
            self.glissement = false
            self.souris = false
            self.verifierPlusTard()
        }
    }

    /// Plus aucun relevé quand personne ne peut voir la barre.
    private func majEnergie() {
        // Une mesure doit porter sur une barre active, même écran verrouillé.
        let vue = visible && !energieEnAttente && (Arguments.mesure != nil || (!ecranEteint && barre.occlusionState.contains(.visible)))
        Horloge.partagee.suspendue = !vue
        if mode == .eviteFenetres, !ecranEteint {
            // Filet de sécurité pour les fenêtres déplacées au clavier.
            if vue, veille == nil { veille = Horloge.partagee.abonner(periode: 3) { [weak self] in self?.evaluer() } }
        }
    }

    // MARK: Zone des apps

    func survolZone(_ dedans: Bool, _ source: SourceZone) {
        if dedans {
            sourcesZone.insert(source)
            // Même cachée, la barre signale encore la souris à macOS : son dossier ne doit pas s'ouvrir sans elle.
            guard source == .panneau || visible else { return }
            fermetureZone?.cancel()
            deployerZone()
        } else {
            sourcesZone.remove(source)
            planifierFermeture()
        }
    }

    /// En passant de la barre au panneau, la sortie de l'une peut arriver après l'entrée dans l'autre.
    /// La position réelle de la souris décide donc, pas le dernier événement reçu.
    private func planifierFermeture() {
        fermetureZone?.cancel()
        guard ledge.interface.zoneDeployee else { return }
        let t = DispatchWorkItem { [weak self] in
            guard let self, !self.menuOuvert else { return }
            guard self.sourisDansZone else { self.quitterZone(); return }
            // Dedans sans entrée signalée : aucune sortie ne viendra, il faut revérifier.
            if self.sourcesZone.isEmpty { self.planifierFermeture() }
        }
        fermetureZone = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: t)
    }

    /// La souris a quitté la zone. Si elle a aussi quitté une barre qui se cache, les deux partent en même temps.
    private func quitterZone() {
        let barreAussi = mode != .toujoursVisible && !sourisPresDeLaBarre && !occupeeHorsZone
        replierZone()
        guard barreAussi else { return }
        verification?.cancel()
        rappelee = false
        evaluer()
    }

    /// Place du dossier des apps ouvertes à l'écran, barre affichée.
    var cadreDossier: CGRect { versEcran(ancreZone) }
    private var sourisDansZone: Bool {
        let p = positionSouris(), d = Mesures.debord, z = cadreZoneFinal
        let panneau = CGRect(x: z.minX + d, y: z.minY, width: z.width - 2 * d, height: z.height - d)
        return panneau.insetBy(dx: -1, dy: -1).contains(p) || cadreDossier.insetBy(dx: -1, dy: -1).contains(p)
    }
    func deployerZone() {
        guard !ledge.interface.zoneDeployee, !ledge.interface.edition, !ledge.appsNonEpinglees.isEmpty,
              !detail.isKeyWindow else { return }
        fermerPanneau()
        ledge.interface.zoneDeployee = true
        cadreZoneFinal = cadreZoneVoulu ?? zone.frame
        zone.ignoresMouseEvents = false
        // Rappelée pendant qu'elle part, elle repart de là où elle est.
        if !zone.isVisible {
            zone.alphaValue = 0
            zone.setFrame(cadreZoneFinal.offsetBy(dx: 0, dy: -Self.glisse), display: true)
        }
        zone.orderFrontRegardless()
        mouvementZone.aller(alpha: 1, origine: cadreZoneFinal.origin, duree: dureeVoulue, entree: true)
    }
    private static let glisse: CGFloat = 12
    func replierZone() {
        guard ledge.interface.zoneDeployee else { return }
        ledge.interface.zoneDeployee = false
        fermetureZone?.cancel()
        sourcesZone = []
        ledge.interface.confirmerToutQuitter = false
        // En partant, elle ne doit plus réagir à la souris, sinon elle se rouvrirait.
        zone.ignoresMouseEvents = true
        mouvementZone.aller(alpha: 0, origine: cadreZoneFinal.offsetBy(dx: 0, dy: -Self.glisse).origin, duree: dureeVoulue, entree: false) { [weak self] in
            if let self, !self.ledge.interface.zoneDeployee { self.zone.orderOut(nil) }
        }
        verifierPlusTard()
    }

    private func apparaitre(_ p: PanneauFlottant) {
        if reduireAnimations { p.alphaValue = 1; p.orderFrontRegardless(); return }
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; p.animator().alphaValue = 1 }
    }

    // MARK: Panneau d'un widget et catalogue

    func basculerPanneau(_ id: UUID) {
        if ancreDetail == id { fermerPanneau(); return }
        guard let moteur = ledge.widgets.moteurs[id] else { return }
        fermerPanneau(); replierZone()
        ancreDetail = id
        ledge.interface.widgetOuvert = id
        moteur.panneauOuvert = true
        afficherDetail(CadrePanneau(moteur: moteur) { [weak self] cle, v in self?.ledge.magasin.regler(id, [cle: v]) })
    }

    func catalogue() {
        let ouvrir = ledge.interface.catalogueOuvert
        fermerPanneau()
        guard ouvrir else { return }
        ledge.interface.catalogueOuvert = true
        afficherDetail(VueCatalogue(ledge: ledge).padding(16).frame(width: 560, height: 380))
    }

    private func afficherDetail(_ v: some View) {
        let a = ledge.magasin.profil.apparence
        detail.contentView = VueHote(rootView: v
            .verre(rayon: 18, a)
            .padding(Mesures.debord)
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] in self?.tailleDetail = $0; self?.placerDetail() })
        detail.contentView?.layoutSubtreeIfNeeded()
        tailleDetail = detail.contentView?.fittingSize ?? .zero
        placerDetail()
        apparaitre(detail)
        // Écoute des clics ailleurs, seulement tant que le panneau est ouvert.
        moniteurSouris = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, !self.ledge.interface.edition else { return }
            self.fermerPanneau()
        }
    }

    func fermerPanneau() {
        ledge.interface.catalogueOuvert = false
        ledge.interface.widgetOuvert = nil
        if let id = ancreDetail { ledge.widgets.moteurs[id]?.panneauOuvert = false }
        ancreDetail = nil
        if let m = moniteurSouris { NSEvent.removeMonitor(m); moniteurSouris = nil }
        guard detail.isVisible else { return }
        detail.orderOut(nil)
        detail.contentView = nil
        tailleDetail = .zero
        verifierPlusTard()
    }

    // MARK: Piles de widgets

    /// Un geste avance d'un seul widget, quelle que soit sa force. Renvoie vrai si le défilement visait une pile.
    @discardableResult func defiler(_ p: CGPoint, _ delta: CGFloat, continu: Bool, debut: Bool = false, elan: Bool = false) -> Bool {
        guard !ledge.interface.edition,
              let c = ledge.magasin.profil.cases.first(where: { $0.pile && ancres[$0.affiche.id]?.contains(p) == true }) else { return false }
        if debut { cumulDefilement = 0; defilementFait = false }
        guard !elan else { return true }
        let maintenant = ProcessInfo.processInfo.systemUptime
        // Une molette n'annonce pas ses gestes : une pause en sépare deux.
        if maintenant - dernierDefilement > 0.25 { cumulDefilement = 0; defilementFait = false }
        dernierDefilement = maintenant
        cumulDefilement += delta
        guard !defilementFait, abs(cumulDefilement) >= (continu ? 12 : 0.1) else { return true }
        defilementFait = true
        avancerPile(c.id, de: cumulDefilement < 0 ? 1 : -1)
        return true
    }
    func avancerPile(_ id: UUID, de pas: Int) {
        if let c = ledge.magasin.profil.cases.first(where: { $0.id == id }), c.membres.contains(where: { $0.id == ancreDetail }) { fermerPanneau() }
        ledge.interface.pileVersLeHaut = pas > 0
        ledge.magasin.modifier { $0.actif.avancer(id, de: pas) }
    }

    // MARK: Édition

    func commencerEdition() { fermerPanneau(); replierZone(); ledge.interface.edition = true; evaluer() }
    func finirEdition() { fermerPanneau(); ledge.interface.edition = false; verifierPlusTard() }
}
