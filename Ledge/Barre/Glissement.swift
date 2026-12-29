import AppKit
import QuartzCore

/// Fait apparaître ou disparaître une fenêtre : opacité et position avancent ensemble, au rythme de l'écran.
///
/// Les animations de fenêtre de macOS sautaient parfois directement à l'opacité finale quand elles s'enchaînaient.
/// Celle-ci repart toujours de l'état affiché, et la fenêtre n'est retirée qu'une fois le mouvement terminé.
final class Glissement: NSObject {
    private let fenetre: NSWindow
    private var lien: CADisplayLink?
    private var secours: DispatchWorkItem?
    private var debut = 0.0, duree = 0.0, entree = true
    private var depart = (alpha: CGFloat(0), origine: CGPoint.zero)
    private var arrivee = (alpha: CGFloat(0), origine: CGPoint.zero)
    private var fin: () -> Void = {}
    var enCours: Bool { lien != nil }

    init(_ fenetre: NSWindow) { self.fenetre = fenetre }

    func aller(alpha: CGFloat, origine: CGPoint, duree: Double, entree: Bool, fin: @escaping () -> Void = {}) {
        arreter()
        depart = (fenetre.alphaValue, fenetre.frame.origin); arrivee = (alpha, origine)
        self.duree = duree; self.entree = entree; self.fin = fin
        guard duree > 0, let ecran = fenetre.screen ?? NSScreen.screens.first else { terminer(); return }
        debut = CACurrentMediaTime()
        let l = ecran.displayLink(target: self, selector: #selector(image))
        l.add(to: .main, forMode: .common)
        lien = l
        // Écran éteint ou verrouillé, aucune image n'est demandée : l'état final est posé quand même.
        let t = DispatchWorkItem { [weak self] in self?.terminer() }
        secours = t
        DispatchQueue.main.asyncAfter(deadline: .now() + duree + 0.5, execute: t)
    }

    /// Change la destination sans couper le mouvement.
    func viser(_ origine: CGPoint) { arrivee.origine = origine }

    /// Laisse la fenêtre où elle est : un autre mouvement prend la suite.
    func abandonner() { arreter(); fin = {} }

    @objc private func image(_ l: CADisplayLink) {
        let t = min(1, max(0, (CACurrentMediaTime() - debut) / duree))
        guard t < 1 else { terminer(); return }
        let e = entree ? 1 - (1 - t) * (1 - t) : t * t * (3 - 2 * t)
        fenetre.alphaValue = depart.alpha + (arrivee.alpha - depart.alpha) * e
        fenetre.setFrameOrigin(CGPoint(x: depart.origine.x + (arrivee.origine.x - depart.origine.x) * e,
                                       y: depart.origine.y + (arrivee.origine.y - depart.origine.y) * e))
    }

    private func terminer() {
        arreter()
        fenetre.alphaValue = arrivee.alpha
        fenetre.setFrameOrigin(arrivee.origine)
        let f = fin; fin = {}; f()
    }
    private func arreter() { lien?.invalidate(); lien = nil; secours?.cancel(); secours = nil }
}
