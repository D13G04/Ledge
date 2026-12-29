import AppKit

/// Repère l'ouverture de la vue d'ensemble des fenêtres (Mission Control), que macOS n'annonce pas.
/// Une fenêtre minuscule de type « passager » y est retirée par le système : sa disparition sert de signal,
/// sans relevé périodique ni autorisation.
final class Sentinelle {
    private let fenetre = PanneauFlottant()
    private(set) var vueEnsemble = false { didSet { if vueEnsemble != oldValue { change() } } }
    var change: () -> Void = {}

    func demarrer() {
        fenetre.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        fenetre.backgroundColor = NSColor.black.withAlphaComponent(0.005)
        fenetre.ignoresMouseEvents = true
        placer()
        fenetre.orderFrontRegardless()
        let c = NotificationCenter.default
        c.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: fenetre, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.verifier() }
        }
        c.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.placer() }
        }
    }

    private func placer() {
        guard let e = NSScreen.screens.first?.frame else { return }
        fenetre.setFrame(NSRect(x: e.minX, y: e.midY, width: 2, height: 2), display: true)
    }

    private func verifier(encore: Bool = true) {
        guard !fenetre.occlusionState.contains(.visible) else { attendreFin(); return }
        // Écran éteint ou verrouillé : la fenêtre disparaît aussi, mais le Dock n'occupe pas l'écran.
        if Self.dockDeploye() { vueEnsemble = true }
        else if encore { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.verifier(encore: false) } }
    }

    /// La fenêtre témoin revient dès le début de la fermeture. La fin réelle est celle où le Dock rend l'écran :
    /// une demi-seconde plus tard environ, suivie de près puis abandonnée après deux secondes.
    private func attendreFin(_ reste: Int = 40) {
        guard vueEnsemble, fenetre.occlusionState.contains(.visible) else { return }
        guard reste > 0, Self.dockDeploye() else { vueEnsemble = false; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.attendreFin(reste - 1) }
    }

    private static func dockDeploye() -> Bool {
        guard let e = NSScreen.screens.first?.frame.size else { return false }
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
        let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return l.contains { f in
            guard f[kCGWindowOwnerPID as String] as? pid_t == dock, f[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.dockWindow)),
                  let b = f[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
            return r.width >= e.width && r.height >= e.height
        }
    }
}
