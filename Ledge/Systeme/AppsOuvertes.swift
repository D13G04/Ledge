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
    /// Fenêtres connues, relevées quand la zone se déploie.
    private(set) var fenetres: [pid_t: [FenetreApp]] = [:]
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
        if nouvelle != liste {
            liste = nouvelle
            let pids = Set(nouvelle.map(\.pid))
            fenetres = fenetres.filter { pids.contains($0.key) }
        }
        let d = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if d != devant { devant = d }
    }

    func estOuverte(_ id: String) -> Bool { liste.contains { $0.id == id } }

    func releverFenetres(_ apps: [AppOuverte]) {
        guard Fenetres.autorise else { fenetres = [:]; return }
        for a in apps {
            Task { let f = await Fenetres.liste(pid: a.pid); self.fenetres[a.pid] = f }
        }
    }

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

    func fermerFenetre(_ app: AppOuverte) {
        guard permise(app.id) else { return }
        guard Fenetres.autorise else { Fenetres.demanderAutorisation(); return }
        Task {
            _ = await Fenetres.fermerPlusRecente(pid: app.pid)
            try? await Task.sleep(for: .milliseconds(350))
            self.fenetres[app.pid] = await Fenetres.liste(pid: app.pid)
        }
    }
    func montrer(_ f: FenetreApp, de app: AppOuverte) {
        Task { await Fenetres.montrer(f); self.activer(app) }
    }
    /// Demande polie : l'app peut refuser ou proposer d'enregistrer. Jamais d'arrêt forcé.
    func quitter(_ id: String) {
        guard permise(id), id != "com.apple.finder", let a = liste.first(where: { $0.id == id }) else { return }
        NSRunningApplication(processIdentifier: a.pid)?.terminate()
    }
    func toutQuitter(epinglees: [String]) {
        Calculs.ciblesToutQuitter(ouvertes: liste.map(\.id), epinglees: epinglees,
                                  ledge: Ledge.identifiant, autorisees: Arguments.cibles).forEach(quitter)
    }
}

/// Icônes gardées en mémoire à la taille utile, pas en pleine résolution.
enum Icones {
    private static var cache: [String: NSImage] = [:]
    static func icone(_ chemin: String) -> NSImage {
        if let i = cache[chemin] { return i }
        let source = NSWorkspace.shared.icon(forFile: chemin)
        let cote = 64.0
        let petite = NSImage(size: NSSize(width: cote, height: cote))
        for e in [1.0, 2.0] {
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(cote * e), pixelsHigh: Int(cote * e),
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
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
    static func chemin(_ app: AppEpinglee) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id)?.path ?? app.chemin
    }
}
