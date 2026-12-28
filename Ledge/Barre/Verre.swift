import SwiftUI

/// Liquid Glass d'Apple, partagé par la barre et ses panneaux. Rien n'est posé dessus, sauf dans le style teinté.
struct FondVerre: ViewModifier {
    var rayon: CGFloat
    var apparence: Apparence
    /// Les panneaux de texte gardent un verre plus flou, pour rester lisibles.
    var panneau: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduire
    @Environment(\.enCapture) private var enCapture
    @Environment(\.colorScheme) private var theme

    func body(content: Content) -> some View {
        let forme = RoundedRectangle(cornerRadius: rayon, style: .continuous)
        let fond = Color(nsColor: .windowBackgroundColor)
        if reduire {
            content.background(fond, in: forme).overlay(forme.strokeBorder(.separator))
        } else if enCapture {
            // Le verre ne se rend pas hors écran : simple approximation pour contrôler la mise en page.
            content.background(fond.opacity(0.82), in: forme).overlay(forme.strokeBorder(.white.opacity(0.25)))
        } else {
            switch apparence.verre {
            case .liquide where !panneau && VerreDock.disponible:
                content.background(VerreDock(rayon: rayon))
                    .overlay { if theme != .dark || LisereDock.filtre == nil { Lisere(rayon: rayon) } }
            case .liquide, .givre: content.glassEffect(.regular, in: forme)
            case .teinte:
                content.background(fond.opacity((1 - apparence.transparence) * 0.8), in: forme).glassEffect(.regular, in: forme)
            }
        }
    }
}

extension View {
    func verre(rayon: CGFloat, _ apparence: Apparence, panneau: Bool = true) -> some View {
        modifier(FondVerre(rayon: rayon, apparence: apparence, panneau: panneau))
    }
    /// Suivi de la souris fiable même quand Ledge n'est pas l'app active.
    func survol(_ action: @escaping (Bool) -> Void) -> some View { background(ZoneSurvol(action: action)) }
}

struct ZoneSurvol: NSViewRepresentable {
    let action: (Bool) -> Void
    func makeNSView(context: Context) -> Vue { let v = Vue(); v.action = action; return v }
    func updateNSView(_ v: Vue, context: Context) { v.action = action }

    final class Vue: NSView {
        var action: (Bool) -> Void = { _ in }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }
        override func mouseEntered(with event: NSEvent) { changer(true) }
        override func mouseExited(with event: NSEvent) { changer(false) }
        override func viewDidMoveToWindow() { if window == nil { changer(false) } }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        // Chaque événement est transmis : une fenêtre retirée sous la souris n'annonce pas toujours sa sortie.
        private func changer(_ v: Bool) { action(v) }
    }
}

/// Fenêtre flottante sans bord qui n'active jamais Ledge. Juste au-dessus du Dock d'Apple, qui revient dans la vue d'ensemble.
final class PanneauFlottant: NSPanel {
    var accepteClavier = false
    var surEchap: () -> Void = {}

    init(niveau: NSWindow.Level = .init(Int(CGWindowLevelForKey(.dockWindow)) + 1)) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = niveau
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        isMovable = false
        // Sinon macOS inscrit chaque panneau dans Spotlight, comme autant de fenêtres nommées « Ledge ».
        isExcludedFromWindowsMenu = true
    }
    override var canBecomeKey: Bool { accepteClavier }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { surEchap() }
    // Une barre collée au bord ne doit pas être repoussée par AppKit.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Le premier clic agit tout de suite, sans activer la fenêtre.
final class VueHote<V: View>: NSHostingView<V> {
    required init(rootView: V) {
        super.init(rootView: rootView)
        sizingOptions = []  // le contrôleur fixe lui-même la taille des panneaux
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
