import AppKit
import SwiftUI

/// Le verre du Dock d'Apple : presque net, avec les bords qui dévient l'image.
///
/// Aucun style public ne le donne. Cette vue publique (`NSGlassEffectView`) est donc réglée par deux points privés,
/// tous isolés ici : le choix de la variante « Dock », puis un flou plus léger. Si macOS les retire, `disponible`
/// devient faux, ou le réglage reste sans effet, et la barre garde le Liquid Glass public.
struct VerreDock: NSViewRepresentable {
    let rayon: CGFloat

    private static let choisir = NSSelectorFromString("set_variant:")
    static let disponible = NSGlassEffectView.instancesRespond(to: choisir)

    func makeNSView(context: Context) -> Vue { Vue() }
    func updateNSView(_ v: Vue, context: Context) { v.verre.cornerRadius = rayon; v.needsLayout = true }

    final class Vue: NSView {
        static let flou = 1.2
        let verre = NSGlassEffectView()

        init() {
            super.init(frame: .zero)
            typealias Reglage = @convention(c) (AnyObject, Selector, Int) -> Void
            if VerreDock.disponible { unsafeBitCast(verre.method(for: choisir), to: Reglage.self)(verre, choisir, 2) }
            verre.contentView = NSView()
            verre.autoresizingMask = [.width, .height]
            addSubview(verre)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        // macOS recrée ses calques quand la taille, le thème ou la fenêtre change.
        override func layout() { super.layout(); verre.frame = bounds; affiner() }
        override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); affiner() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); affiner() }

        private var prevu = false
        private func affiner() {
            regler()
            guard !prevu else { return }
            prevu = true
            // Une seconde fois quand macOS a fini sa propre mise en page.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.prevu = false; self?.regler() }
        }
        private func regler() {
            for l in fonds() where flou(l) != Self.flou { l.setValue(Self.flou, forKeyPath: "filters.glassBackground.inputBlurRadius") }
        }
        private func flou(_ l: CALayer) -> Double? { l.value(forKeyPath: "filters.glassBackground.inputBlurRadius") as? Double }
        /// Flou réellement appliqué (essais).
        var flouActuel: Double? { fonds().first.flatMap(flou) }

        private func fonds() -> [CALayer] {
            func chercher(_ l: CALayer) -> [CALayer] {
                let ici = (l.filters ?? []).contains { ($0 as? NSObject)?.value(forKey: "name") as? String == "glassBackground" }
                return (ici ? [l] : []) + (l.sublayers ?? []).flatMap(chercher)
            }
            return verre.layer.map(chercher) ?? []
        }
    }
}

/// Liseré lumineux du verre, plus vif en haut et en bas.
struct Lisere: View {
    let rayon: CGFloat
    @Environment(\.colorScheme) private var theme
    var body: some View {
        let fort = Color.white.opacity(theme == .dark ? 0.42 : 0.85), doux = Color.white.opacity(theme == .dark ? 0.16 : 0.4)
        RoundedRectangle(cornerRadius: rayon, style: .continuous)
            .strokeBorder(LinearGradient(stops: [.init(color: fort, location: 0), .init(color: doux, location: 0.35),
                                                 .init(color: doux, location: 0.65), .init(color: fort, location: 1)],
                                         startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            .allowsHitTesting(false)
    }
}
