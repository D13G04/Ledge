import AppKit
import SwiftUI

/// Le verre du Dock d'Apple : il floute peu, assombrit les blancs, avive les couleurs, et ses bords renvoient l'image.
///
/// Aucun style public ne le donne. Cette vue publique (`NSGlassEffectView`) est donc réglée par des points privés,
/// tous isolés ici : la variante « Dock », les valeurs du filtre de verre, et le filtre du liseré. Si macOS les retire,
/// `disponible` devient faux, ou le réglage reste sans effet, et la barre garde le Liquid Glass public.
struct VerreDock: NSViewRepresentable {
    let rayon: CGFloat

    private static let choisir = NSSelectorFromString("set_variant:")
    static let disponible = NSGlassEffectView.instancesRespond(to: choisir)

    func makeNSView(context: Context) -> Vue { Vue() }
    func updateNSView(_ v: Vue, context: Context) { v.verre.cornerRadius = rayon; v.needsLayout = true }

    final class Vue: NSView {
        /// Mesurées sur deux captures du Dock d'Apple en thème sombre (29 décembre 2026) : flou, renvoi des bords, couleurs.
        static let clair = ["BlurRadius": 1.1, "InnerRefractionAmount": -31.2, "InnerRefractionHeight": 13]
        static let sombre = clair.merging(["FaceColorMatrixWhite": 0.755, "FaceColorMatrixBlack": 0.02, "FaceColorMatrixSaturation": 1.22]) { $1 }
        static let voile = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.045)
        let verre = NSGlassEffectView()
        private let lisere = LisereDock()
        private var estSombre: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
        private var valeurs: [String: Double] { estSombre ? Self.sombre : Self.clair }

        init() {
            super.init(frame: .zero)
            typealias Reglage = @convention(c) (AnyObject, Selector, Int) -> Void
            if VerreDock.disponible { unsafeBitCast(verre.method(for: choisir), to: Reglage.self)(verre, choisir, 2) }
            verre.contentView = NSView()
            verre.autoresizingMask = [.width, .height]
            addSubview(verre)
            lisere.autoresizingMask = [.width, .height]
            addSubview(lisere)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        // macOS recrée ses calques quand la taille, le thème ou la fenêtre change.
        override func layout() { super.layout(); verre.frame = bounds; lisere.frame = bounds; lisere.rayon = verre.cornerRadius; affiner() }
        override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); affiner() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); affiner() }

        private var prevu = false
        private func affiner() {
            lisere.isHidden = !estSombre
            regler()
            guard !prevu else { return }
            prevu = true
            // Une seconde fois quand macOS a fini sa propre mise en page.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.prevu = false; self?.regler() }
        }
        private func regler() {
            for l in fonds() where !estRegle(l) {
                for (cle, v) in valeurs { l.setValue(v, forKeyPath: "filters.glassBackground.input" + cle) }
                if estSombre { l.setValue(Self.voile, forKeyPath: "filters.glassBackground.inputFaceColorMatrixFillColor") }
            }
        }
        private func estRegle(_ l: CALayer) -> Bool {
            valeurs.allSatisfy { cle, v in
                (l.value(forKeyPath: "filters.glassBackground.input" + cle) as? Double).map { abs($0 - v) < 0.001 } ?? false
            }
        }
        /// Vrai si macOS a bien gardé nos valeurs (essais).
        var regle: Bool { let f = fonds(); return !f.isEmpty && f.allSatisfy(estRegle) }

        private func fonds() -> [CALayer] {
            func chercher(_ l: CALayer) -> [CALayer] {
                let ici = (l.filters ?? []).contains { ($0 as? NSObject)?.value(forKey: "name") as? String == "glassBackground" }
                return (ici ? [l] : []) + (l.sublayers ?? []).flatMap(chercher)
            }
            return verre.layer.map(chercher) ?? []
        }
    }
}

/// Reflet du bord, qui prend la couleur de ce qu'il y a derrière : plus clair et plus vif, jamais blanc.
/// Un seul calque et un seul filtre, dessinés une fois par taille.
final class LisereDock: NSView {
    var rayon: CGFloat = 0 { didSet { if rayon != oldValue { needsDisplay = true } } }
    static let filtre: NSObject? = {
        let nommer = NSSelectorFromString("filterWithName:")
        guard let classe = NSClassFromString("CAFilter") as? NSObject.Type, classe.responds(to: nommer),
              let f = classe.perform(nommer, with: "vibrantColorMatrix")?.takeUnretainedValue() as? NSObject else { return nil }
        // Luminance réduite puis relevée, saturation augmentée.
        let l: [Float] = [0.2126, 0.7152, 0.0722], gain: Float = 0.55, saturation: Float = 1.3, base: Float = 108 / 255
        var m = [Float](repeating: 0, count: 20)
        for a in 0..<3 {
            for b in 0..<3 { m[a * 5 + b] = (gain - saturation) * l[b] + (a == b ? saturation : 0) }
            m[a * 5 + 4] = base
        }
        m[18] = 1
        f.setValue(m.withUnsafeBytes { NSValue(bytes: $0.baseAddress!, objCType: "{CAColorMatrix=ffffffffffffffffffff}") }, forKey: "inputColorMatrix")
        return f
    }()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        if let f = Self.filtre { layer?.filters = [f] }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard Self.filtre != nil, let c = NSGraphicsContext.current?.cgContext, bounds.height > 0 else { return }
        for (i, force) in [1, 0.57, 0.2, 0.14, 0.1, 0.08, 0.06, 0.04].enumerated() {
            let retrait = 0.25 + CGFloat(i) * 0.5
            c.setStrokeColor(CGColor(gray: 1, alpha: force))
            c.setLineWidth(0.5)
            c.addPath(RoundedRectangle(cornerRadius: max(0, rayon - retrait), style: .continuous).path(in: bounds.insetBy(dx: retrait, dy: retrait)).cgPath)
            c.strokePath()
        }
        // Fort en haut et en bas, éteint sur les côtés.
        let fin = min(0.5, rayon * 0.8 / bounds.height)
        let degrade = CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [0, 1, 0, 0.6, 0, 0, 0, 0, 0, 0.6, 0, 1],
                                 locations: [0, fin * 0.45, fin, 1 - fin, 1 - fin * 0.45, 1], count: 6)!
        c.setBlendMode(.destinationIn)
        c.drawLinearGradient(degrade, start: .zero, end: CGPoint(x: 0, y: bounds.height), options: [])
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
