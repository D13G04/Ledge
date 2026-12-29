import AppKit

/// Pastilles de notification des apps ouvertes, les mêmes que dans le Dock d'Apple.
///
/// macOS n'offre pas de lecture publique : `LecturePastilles` interroge le registre des apps en cours, sans autorisation.
/// Il ne prévient pas non plus d'un changement. La lecture passe donc par le minuteur partagé, arrêté quand la barre est cachée.
@Observable final class Pastilles {
    private(set) var textes: [String: String] = [:]
    @ObservationIgnored private var abonnement: UUID?
    @ObservationIgnored private var enCours = false
    @ObservationIgnored private let apps: AppsOuvertes
    static let periode = 4.0

    init(apps: AppsOuvertes) { self.apps = apps }

    func regler(_ actives: Bool) {
        if actives, abonnement == nil {
            abonnement = Horloge.partagee.abonner(periode: Self.periode) { [weak self] in self?.relever() }
            relever()
        } else if !actives, abonnement != nil {
            Horloge.partagee.annuler(abonnement); abonnement = nil; textes = [:]
        }
    }

    /// Pastilles fictives, pour les captures seulement.
    func exemple(_ t: [String: String]) { regler(false); textes = t }

    func relever() {
        guard !enCours else { return }
        enCours = true
        let cibles = apps.liste.map { ($0.id, $0.pid) }
        Task {
            let lues = await Task.detached(priority: .utility) {
                Dictionary(cibles.compactMap { c in LecturePastilles.texte(c.1).map { (c.0, $0) } }) { a, _ in a }
            }.value
            enCours = false
            if abonnement != nil, lues != textes { textes = lues }
        }
    }
}

/// Fonctions privées de LaunchServices, en lecture seule. Si elles disparaissent, aucune pastille n'est montrée.
nonisolated enum LecturePastilles {
    private typealias Lire = @convention(c) (Int32, CFTypeRef, CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias Designer = @convention(c) (CFAllocator?, pid_t) -> Unmanaged<CFTypeRef>?
    private static let fonctions: (lire: Lire, designer: Designer)? = {
        guard let b = dlopen("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices", RTLD_LAZY),
              let l = dlsym(b, "_LSCopyApplicationInformationItem"), let d = dlsym(b, "_LSASNCreateWithPid") else { return nil }
        return (unsafeBitCast(l, to: Lire.self), unsafeBitCast(d, to: Designer.self))
    }()
    static var disponible: Bool { fonctions != nil }

    static func texte(_ pid: pid_t) -> String? {
        guard let f = fonctions, let app = f.designer(nil, pid)?.takeRetainedValue(),
              let d = f.lire(-2, app, "StatusLabel" as CFString)?.takeRetainedValue() as? [String: Any],
              let t = (d["label"] as? String) ?? (d["label"] as? NSNumber)?.stringValue, !t.isEmpty else { return nil }
        return t
    }
}
