import AppKit
import QuartzCore

/// Suit la vue d'ensemble des fenêtres (Mission Control), que macOS n'annonce pas, pour que la barre bouge avec elle.
///
/// - Début : un signal du serveur de fenêtres (`SignalFenetres`, privé), émis juste avant le premier mouvement.
///   Sans lui, une fenêtre témoin que macOS retire dans la vue d'ensemble sert de signal, un peu plus tard.
/// - Avancement : les fenêtres rétrécissent, et leur taille se lit image par image dans la liste publique des fenêtres.
///   Un geste lent, arrêté ou annulé est donc suivi comme le reste.
/// - Repos : aucun relevé, ni bureau affiché, ni vue d'ensemble immobile.
final class Sentinelle: NSObject {
    private let fenetre = PanneauFlottant()
    /// Vrai du premier au dernier mouvement.
    private(set) var vueEnsemble = false
    var debut: () -> Void = {}
    /// De 0 (bureau) à 1 (vue d'ensemble complète).
    var avancement: (CGFloat) -> Void = { _ in }
    /// La vue d'ensemble commence à se refermer après avoir été complète.
    var fermeture: () -> Void = {}
    var fin: () -> Void = {}

    private var lien: CADisplayLink?
    private var t0 = 0.0, tComplet = 0.0, tImmobile = 0.0
    private var complete = false, ferme = false
    private var dock: CGWindowID?
    private var temoin: (id: CGWindowID, largeur: CGFloat, cle: String)?
    private var echelle: CGFloat = 1
    /// Échelle atteinte la dernière fois, selon le nombre de fenêtres.
    private var echellesFinales: [String: CGFloat] = [:]
    private var derniereEchelle: CGFloat = 0.5

    func demarrer() {
        fenetre.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        fenetre.backgroundColor = NSColor.black.withAlphaComponent(0.005)
        fenetre.ignoresMouseEvents = true
        placer()
        fenetre.orderFrontRegardless()
        let c = NotificationCenter.default
        c.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: fenetre, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.suivre() }
        }
        c.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.placer() }
        }
        SignalFenetres.ecouter { [weak self] in self?.suivre() }
    }

    private func placer() {
        guard let e = NSScreen.screens.first?.frame else { return }
        fenetre.setFrame(NSRect(x: e.minX, y: e.midY, width: 2, height: 2), display: true)
    }

    // MARK: Suivi

    private func suivre() {
        guard lien == nil, let ecran = NSScreen.screens.first else { return }
        t0 = CACurrentMediaTime(); tImmobile = t0
        if !vueEnsemble { relever() }
        let l = ecran.displayLink(target: self, selector: #selector(image))
        l.add(to: .main, forMode: .common)
        lien = l
        image(l)
    }
    private func arreter() { lien?.invalidate(); lien = nil }

    /// Note la plus grande fenêtre et sa taille avant tout mouvement.
    private func relever() {
        temoin = nil; dock = nil; echelle = 1
        let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        dock = l.first(where: Self.estVueEnsemble).flatMap(Self.numero)
        // Déjà commencée : sa taille de départ n'est plus lisible, le temps servira de guide.
        guard dock == nil else { return }
        let fenetres = l.filter { ($0[kCGWindowLayer as String] as? Int) == 0 && ($0[kCGWindowAlpha as String] as? Double ?? 0) > 0.05 }
            .compactMap { f in Self.numero(f).flatMap { n in Self.cadre(f).map { (n, $0) } } }.filter { $0.1.width > 100 && $0.1.height > 60 }
        if let g = fenetres.max(by: { $0.1.width * $0.1.height < $1.1.width * $1.1.height }) {
            let pleinEcran = g.1.width >= (NSScreen.screens.first?.frame.width ?? 0)
            temoin = (g.0, g.1.width, "\(fenetres.count)\(pleinEcran)")
        }
    }

    @objc private func image(_ l: CADisplayLink) {
        let t = CACurrentMediaTime()
        if dock == nil {
            dock = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).first(where: Self.estVueEnsemble).flatMap(Self.numero)
        }
        let etats = Self.etats([dock, temoin?.id, CGWindowID(fenetre.windowNumber)].compactMap { $0 })
        guard let dock, let d = etats[dock], Self.affichee(d) else {
            if vueEnsemble { arreter(); vueEnsemble = false; complete = false; ferme = false; self.dock = nil; avancement(0); fin() }
            else if t - t0 > 0.4 { arreter() }
            return
        }
        if !vueEnsemble { vueEnsemble = true; complete = false; ferme = false; t0 = t; tImmobile = t; debut() }

        var e: CGFloat?
        if let temoin, let f = etats[temoin.id], Self.affichee(f), let r = Self.cadre(f) { e = min(1, r.width / temoin.largeur) }
        if let e, abs(e - echelle) > 0.002 { echelle = e; tImmobile = t }
        // macOS retire la fenêtre témoin quand la vue d'ensemble est acquise, et la rend au début de la fermeture.
        let acquise = etats[CGWindowID(fenetre.windowNumber)].map { !Self.affichee($0) } ?? false

        if complete {
            if !acquise, !ferme { ferme = true; t0 = t; fermeture() }
            if !ferme { if t - tComplet > 0.4 { arreter() }; return }
        } else if acquise, t - tImmobile > 0.12, t - t0 > 0.25 {
            complete = true; tComplet = t
            if let temoin, let e, e < 0.98 { echellesFinales[temoin.cle] = e; derniereEchelle = e }
            avancement(1)
            return
        }
        if let temoin, let e {
            let finale = echellesFinales[temoin.cle] ?? derniereEchelle
            avancement(min(1, max(0, (1 - e) / (1 - finale))))
        } else {
            // Aucune fenêtre à suivre : même ressort que Mission Control, mesuré à l'écran.
            let x = 26 * (t - t0), p = 1 - (1 + x) * exp(-x)
            avancement(ferme ? 1 - p : p)
        }
        if t - t0 > 20 { arreter() }
    }

    // MARK: Liste publique des fenêtres

    private static func etats(_ ids: [CGWindowID]) -> [CGWindowID: [String: Any]] {
        var p = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        guard let a = CFArrayCreate(nil, &p, p.count, nil), let l = CGWindowListCreateDescriptionFromArray(a) as? [[String: Any]] else { return [:] }
        return Dictionary(l.compactMap { f in numero(f).map { ($0, f) } }) { a, _ in a }
    }
    private static func numero(_ f: [String: Any]) -> CGWindowID? { (f[kCGWindowNumber as String] as? Int).map { CGWindowID($0) } }
    private static func affichee(_ f: [String: Any]) -> Bool { f[kCGWindowIsOnscreen as String] as? Bool ?? false }
    private static func cadre(_ f: [String: Any]) -> CGRect? { (f[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }

    /// Dans la vue d'ensemble, le Dock pose une fenêtre de la taille de l'écran à son niveau.
    private static func estVueEnsemble(_ f: [String: Any]) -> Bool {
        guard f[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.dockWindow)), let r = cadre(f), let e = NSScreen.screens.first?.frame.size,
              r.width >= e.width, r.height >= e.height, let pid = f[kCGWindowOwnerPID as String] as? pid_t else { return false }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock"
    }
}

/// Signal privé du serveur de fenêtres, émis quand l'organisation de l'écran change. Il ne donne aucun contenu.
/// S'il disparaît de macOS, `ecouter` ne fait rien et `Sentinelle` garde son autre signal.
enum SignalFenetres {
    private static let organisation: UInt32 = 1508
    private static var action: () -> Void = {}

    static func ecouter(_ f: @escaping () -> Void) {
        action = f
        typealias Rappel = @convention(c) (UInt32, UnsafeMutableRawPointer?, Int, UnsafeMutableRawPointer?) -> Void
        typealias Inscrire = @convention(c) (Rappel, UInt32, UnsafeMutableRawPointer?) -> Int32
        guard let s = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "SLSRegisterNotifyProc")
                ?? dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY).flatMap({ dlsym($0, "SLSRegisterNotifyProc") }) else { return }
        _ = unsafeBitCast(s, to: Inscrire.self)({ _, _, _, _ in
            if Thread.isMainThread { MainActor.assumeIsolated { SignalFenetres.action() } }
            else { DispatchQueue.main.async { SignalFenetres.action() } }
        }, organisation, nil)
    }
}
