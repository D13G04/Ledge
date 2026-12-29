import AppKit
import QuartzCore

/// Suit la vue d'ensemble des fenêtres (Mission Control), que macOS n'annonce pas, pour que la barre bouge avec elle.
///
/// - Début : un signal du serveur de fenêtres (`ServeurFenetres`, privé). Sans lui, une fenêtre témoin que macOS retire
///   dans la vue d'ensemble sert de signal, un peu plus tard.
/// - Avancement : chaque fenêtre rétrécit entre sa vraie taille et sa taille affichée. Les deux se lisent à tout moment,
///   donc un départ remarqué en retard, un geste lent, arrêté ou annulé sont suivis comme le reste.
/// - Rattrapage : si la position lue saute, la barre la rejoint en douceur. Elle n'apparaît et ne disparaît jamais d'un coup.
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
    private var mouvement: MouvementFenetres?
    private var dernier: CGFloat = 0
    private var suivi = SuiviDoux()
    /// Amplitude du mouvement complet, apprise pour chaque disposition de fenêtres.
    private var amplitudes: [Int: CGFloat] = [:]
    private var amplitudeCourante: CGFloat = 1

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
        ServeurFenetres.ecouter { [weak self] in
            guard let self else { return }
            if self.retardEssai > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + self.retardEssai) { self.suivre() } } else { self.suivre() }
        }
    }
    /// Retarde le signal du début, pour essayer un départ manqué.
    var retardEssai = 0.0

    private func placer() {
        guard let e = NSScreen.screens.first?.frame else { return }
        fenetre.setFrame(NSRect(x: e.minX, y: e.midY, width: 2, height: 2), display: true)
    }

    // MARK: Suivi

    private func suivre() {
        // Un nouveau signal prolonge un suivi en cours.
        if lien != nil { if !vueEnsemble { t0 = CACurrentMediaTime() } else if complete, !ferme { tComplet = CACurrentMediaTime() }; return }
        guard let ecran = NSScreen.screens.first else { return }
        t0 = CACurrentMediaTime(); tImmobile = t0
        if vueEnsemble { tComplet = t0 }
        let l = ecran.displayLink(target: self, selector: #selector(image))
        l.add(to: .main, forMode: .common)
        lien = l
        image(l)
    }
    private func arreter() { lien?.invalidate(); lien = nil }
    private func montrer(_ cible: CGFloat, _ t: Double) { avancement(suivi.suivre(cible, t)) }

    @objc private func image(_ l: CADisplayLink) {
        let t = CACurrentMediaTime()
        if dock == nil { dock = Self.liste().first(where: Self.estVueEnsemble).flatMap(Self.numero) }
        let etats = Self.etats([dock].compactMap { $0 } + (mouvement?.ids ?? []) + [CGWindowID(fenetre.windowNumber)])
        guard let dock, let d = etats[dock], Self.affichee(d) else {
            guard vueEnsemble else { if t - t0 > 0.4 { arreter() }; return }
            // Terminé pour macOS : la barre finit son propre mouvement s'il lui en reste.
            let reste = suivi.suivre(0, t)
            avancement(reste)
            guard reste < 0.005 else { return }
            arreter(); vueEnsemble = false; complete = false; ferme = false; self.dock = nil; mouvement = nil
            fin()
            return
        }
        if !vueEnsemble {
            vueEnsemble = true; complete = false; ferme = false; t0 = t; tImmobile = t; dernier = 0; suivi = SuiviDoux(t)
            let m = MouvementFenetres(Self.liste())
            mouvement = m
            amplitudeCourante = m.flatMap { amplitudes[$0.disposition] } ?? 0
            debut()
        }

        let lu = mouvement?.mesurer(etats.isEmpty ? [:] : etats.compactMapValues { Self.affichee($0) ? Self.cadre($0) : nil })
        if let lu, abs(lu - dernier) > 0.002 { dernier = lu; tImmobile = t }
        // macOS retire la fenêtre témoin quand la vue d'ensemble est acquise, et la rend au début de la fermeture.
        let acquise = etats[CGWindowID(fenetre.windowNumber)].map { !Self.affichee($0) } ?? false

        if complete {
            if !acquise, !ferme { ferme = true; t0 = t; fermeture() }
            if !ferme {
                montrer(1, t)
                if t - tComplet > 0.4, suivi.pose { arreter() }
                return
            }
            // Rouverte pendant sa fermeture
            if acquise, t - tImmobile > 0.12, t - t0 > 0.25 { ferme = false; tComplet = t; return }
        } else if acquise, t - tImmobile > 0.12, t - t0 > 0.25 {
            complete = true; tComplet = t
            if let lu, let m = mouvement, lu > MouvementFenetres.minimum { amplitudeCourante = lu; amplitudes[m.disposition] = lu }
            montrer(1, t)
            return
        }

        let x = 26 * (t - t0), ressort = 1 - (1 + x) * exp(-x)
        if let lu, amplitudeCourante > MouvementFenetres.minimum || (!ferme && !complete && lu > MouvementFenetres.minimum) {
            // Disposition nouvelle : son amplitude s'estime d'après le mouvement déjà fait et la durée habituelle.
            let amplitude = amplitudeCourante > MouvementFenetres.minimum ? amplitudeCourante : max(lu, mouvement?.estimee ?? lu)
            montrer(min(1, lu / amplitude), t)
        } else {
            // Aucune fenêtre qui bouge : même ressort que Mission Control, mesuré à l'écran.
            montrer(ferme ? 1 - ressort : ressort, t)
        }
        if t - t0 > 20 { arreter() }
    }

    // MARK: Liste publique des fenêtres

    private static func liste() -> [[String: Any]] { CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] }

    private static func etats(_ ids: [CGWindowID]) -> [CGWindowID: [String: Any]] {
        var p = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        guard let a = CFArrayCreate(nil, &p, p.count, nil), let l = CGWindowListCreateDescriptionFromArray(a) as? [[String: Any]] else { return [:] }
        return Dictionary(l.compactMap { f in numero(f).map { ($0, f) } }) { a, _ in a }
    }
    static func numero(_ f: [String: Any]) -> CGWindowID? { (f[kCGWindowNumber as String] as? Int).map { CGWindowID($0) } }
    private static func affichee(_ f: [String: Any]) -> Bool { f[kCGWindowIsOnscreen as String] as? Bool ?? false }
    static func cadre(_ f: [String: Any]) -> CGRect? { (f[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }

    /// Dans la vue d'ensemble, le Dock pose une fenêtre de la taille de l'écran à son niveau.
    private static func estVueEnsemble(_ f: [String: Any]) -> Bool {
        guard f[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.dockWindow)), let r = cadre(f), let e = NSScreen.screens.first?.frame.size,
              r.width >= e.width, r.height >= e.height, let pid = f[kCGWindowOwnerPID as String] as? pid_t else { return false }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock"
    }
}

/// Fenêtres ordinaires suivies pendant la vue d'ensemble : distance entre leur vraie place et leur place affichée.
struct MouvementFenetres {
    /// En dessous, en points, le mouvement est trop faible pour servir de guide.
    static let minimum: CGFloat = 24
    let vrais: [CGWindowID: CGRect]
    let disposition: Int
    /// Amplitude probable pour une disposition jamais vue : les fenêtres rejoignent des vignettes plus petites.
    let estimee: CGFloat
    var ids: [CGWindowID] { Array(vrais.keys) }

    init?(_ liste: [[String: Any]]) {
        var v: [CGWindowID: CGRect] = [:]
        for f in liste where f[kCGWindowLayer as String] as? Int == 0 && (f[kCGWindowAlpha as String] as? Double ?? 0) > 0.05 {
            guard f[kCGWindowOwnerPID as String] as? pid_t != getpid(), f[kCGWindowOwnerName as String] as? String != "WindowManager",
                  let n = Sentinelle.numero(f), let r = ServeurFenetres.vraiCadre(n), r.width > 100, r.height > 60 else { continue }
            v[n] = r
        }
        // Les plus grandes suffisent, et la lecture reste rapide.
        let gardees = v.sorted { $0.value.width * $0.value.height > $1.value.width * $1.value.height }.prefix(4)
        guard !gardees.isEmpty else { return nil }
        vrais = Dictionary(uniqueKeysWithValues: gardees.map { ($0.key, $0.value) })
        var h = Hasher()
        h.combine(v.count)
        for (n, r) in v.sorted(by: { $0.key < $1.key }) { h.combine(n); h.combine(Int(r.minX)); h.combine(Int(r.minY)); h.combine(Int(r.width)); h.combine(Int(r.height)) }
        disposition = h.finalize()
        let part: CGFloat = v.count == 1 ? 0.25 : v.count < 5 ? 0.5 : 0.68
        estimee = (gardees.first?.value.width ?? 1000) * part
    }

    /// Plus grand écart entre taille ou place réelles et affichées.
    func mesurer(_ cadres: [CGWindowID: CGRect]) -> CGFloat? {
        let l = vrais.compactMap { n, v in cadres[n].map { Self.ecart(v, $0) } }
        return l.max()
    }
    static func ecart(_ a: CGRect, _ b: CGRect) -> CGFloat { max(abs(a.width - b.width), hypot(a.midX - b.midX, a.midY - b.midY)) }
}

/// Fonctions privées du serveur de fenêtres, en lecture seule. Elles ne donnent aucun contenu.
/// Si elles disparaissent de macOS, `Sentinelle` garde la fenêtre témoin et une durée fixe.
enum ServeurFenetres {
    /// Émis quand l'organisation de l'écran change.
    private static let organisation: UInt32 = 1508
    private static var action: () -> Void = {}
    private static let bibliotheque = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static func fonction<T>(_ nom: String, _ type: T.Type) -> T? { bibliotheque.flatMap { dlsym($0, nom) }.map { unsafeBitCast($0, to: type) } }

    private typealias Connexion = @convention(c) () -> Int32
    private typealias Cadre = @convention(c) (Int32, UInt32, UnsafeMutablePointer<CGRect>) -> Int32
    private static let connexion = fonction("SLSMainConnectionID", Connexion.self)?()
    private static let lireCadre = fonction("SLSGetWindowBounds", Cadre.self)

    /// Cadre d'une fenêtre sans la réduction appliquée par la vue d'ensemble.
    static func vraiCadre(_ n: CGWindowID) -> CGRect? {
        guard let connexion, let lireCadre else { return nil }
        var r = CGRect.zero
        return lireCadre(connexion, n, &r) == 0 && r.width > 0 ? r : nil
    }

    static func ecouter(_ f: @escaping () -> Void) {
        action = f
        typealias Rappel = @convention(c) (UInt32, UnsafeMutableRawPointer?, Int, UnsafeMutableRawPointer?) -> Void
        typealias Inscrire = @convention(c) (Rappel, UInt32, UnsafeMutableRawPointer?) -> Int32
        _ = fonction("SLSRegisterNotifyProc", Inscrire.self)?({ _, _, _, _ in
            if Thread.isMainThread { MainActor.assumeIsolated { ServeurFenetres.action() } }
            else { DispatchQueue.main.async { ServeurFenetres.action() } }
        }, organisation, nil)
    }
}
