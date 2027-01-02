import AppKit
import SwiftUI

struct AppOuverte: Identifiable, Equatable {
    let id: String
    let pid: pid_t
    let nom: String
    let url: URL?
}

/// Apps ordinaires en cours, tenues à jour par les notifications du système.
@Observable final class AppsOuvertes {
    private(set) var liste: [AppOuverte] = []
    private(set) var devant: String?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init() {
        actualiser()
        devant = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let c = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                  NSWorkspace.didActivateApplicationNotification] {
            c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.actualiser() }
            }
        }
        observation = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            DispatchQueue.main.async { self?.actualiser() }
        }
    }

    private func actualiser() {
        var vus = Set<String>()
        let nouvelle = NSWorkspace.shared.runningApplications.compactMap { a -> AppOuverte? in
            guard a.activationPolicy == .regular, !a.isTerminated else { return nil }
            let id = a.bundleIdentifier ?? a.bundleURL?.path ?? "pid.\(a.processIdentifier)"
            guard vus.insert(id).inserted else { return nil }
            return AppOuverte(id: id, pid: a.processIdentifier, nom: a.localizedName ?? "App", url: a.bundleURL)
        }
        if nouvelle != liste { liste = nouvelle }
        let d = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if d != devant { devant = d }
    }

    func estOuverte(_ id: String) -> Bool { liste.contains { $0.id == id } }

    // MARK: Actions

    /// Comme un clic dans le Dock : l'app passe devant et rouvre une fenêtre si elle n'en a plus.
    static func ouvrir(_ url: URL) {
        let c = NSWorkspace.OpenConfiguration(); c.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: c)
    }
    func activer(_ app: AppOuverte) {
        if let u = app.url { Self.ouvrir(u) } else { NSRunningApplication(processIdentifier: app.pid)?.activate() }
    }

    private func permise(_ id: String) -> Bool { Arguments.cibles?.contains(id) ?? true }

    /// Demande polie : l'app peut refuser ou proposer d'enregistrer.
    func quitter(_ id: String) {
        guard permise(id), id != "com.apple.finder", let a = liste.first(where: { $0.id == id }) else { return }
        NSRunningApplication(processIdentifier: a.pid)?.terminate()
    }
    func peutForcer(_ id: String) -> Bool { id != "com.apple.finder" && id != Ledge.identifiant && estOuverte(id) }
    /// Arrêt immédiat, sans enregistrement : pour une seule app bloquée, jamais depuis « Tout quitter ».
    @discardableResult func forcer(_ id: String) -> Bool {
        // L'app a pu se fermer entre-temps et son numéro être repris par une autre : son identité est revérifiée.
        guard permise(id), peutForcer(id), let a = liste.first(where: { $0.id == id }),
              let app = NSRunningApplication(processIdentifier: a.pid), !app.isTerminated, app.bundleURL == a.url else { return false }
        return app.forceTerminate()
    }
    func demanderForcer(_ id: String, _ nom: String) {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = tr("Forcer \(nom) à quitter ?")
        a.informativeText = tr("Ce qui n’est pas enregistré sera perdu.")
        a.addButton(withTitle: tr("Forcer à quitter")).hasDestructiveAction = true
        a.addButton(withTitle: tr("Annuler")).keyEquivalent = "\u{1b}"
        // Entrée ne force rien par mégarde.
        a.buttons[0].keyEquivalent = ""
        NSApp.activate()
        if a.runModal() == .alertFirstButtonReturn { forcer(id) }
    }
    func toutQuitter(epinglees: [String]) {
        Calculs.ciblesToutQuitter(ouvertes: liste.map(\.id), epinglees: epinglees,
                                  ledge: Ledge.identifiant, autorisees: Arguments.cibles).forEach(quitter)
    }
}

/// Icônes gardées en mémoire à la taille utile, pas en pleine résolution.
enum Icones {
    /// Change quand le thème change : les vues relisent alors leurs icônes.
    @Observable final class Version { fileprivate(set) var numero = 0 }
    private static let version = Version()
    private static var cache: [String: NSImage] = [:]
    private static var suivis: [NSKeyValueObservation] = []
    private static var suiviReglage: SuiviReglage?

    static func icone(_ chemin: String) -> NSImage {
        _ = version.numero
        if let i = cache[chemin] { return i }
        let source = NSWorkspace.shared.icon(forFile: chemin)
        let cote = 64.0
        let petite = NSImage(size: NSSize(width: cote, height: cote))
        // Une seule version, en haute résolution, même pour les petites icônes : macOS garde pour certaines apps
        // (Word, par exemple) des petits formats clairs qui ignorent le thème sombre.
        if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(cote * 2), pixelsHigh: Int(cote * 2),
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            rep.size = petite.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSGraphicsContext.current?.imageInterpolation = .high
            source.draw(in: NSRect(origin: .zero, size: petite.size))
            NSGraphicsContext.restoreGraphicsState()
            petite.addRepresentation(rep)
        }
        cache[chemin] = petite
        return petite
    }

    /// Suit le thème du Mac et le style d'icônes choisi dans Réglages Système.
    static func suivreTheme() {
        suivis = [NSApp.observe(\.effectiveAppearance) { _, _ in DispatchQueue.main.async { renouveler() } }]
        suiviReglage = SuiviReglage(cle: "AppleIconAppearanceTheme") { renouveler() }
    }
    private static func renouveler() {
        cache = [:]; version.numero += 1
        // macOS prépare parfois les nouvelles icônes avec un léger retard.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { cache = [:]; version.numero += 1 }
    }

    /// Observe un réglage global par sa clé, sans relevé périodique.
    private final class SuiviReglage: NSObject {
        private let cle: String
        private let action: @MainActor () -> Void
        init(cle: String, action: @escaping @MainActor () -> Void) {
            self.cle = cle; self.action = action
            super.init()
            UserDefaults.standard.addObserver(self, forKeyPath: cle, context: nil)
        }
        nonisolated override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
            DispatchQueue.main.async { self.action() }
        }
    }

    static func chemin(_ app: AppEpinglee) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id)?.path ?? app.chemin
    }
}
