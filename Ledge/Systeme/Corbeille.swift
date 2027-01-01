import AppKit

/// La corbeille du Mac, au bout de la barre comme dans le Dock d'Apple.
///
/// Son contenu reste interdit sans accès complet au disque. Ledge compte seulement ses éléments, ce que macOS
/// laisse lire sans autorisation, pour choisir l'icône vide ou pleine. Celles des disques externes ne sont pas comptées.
@Observable final class Corbeille {
    private(set) var pleine = false
    @ObservationIgnored private var abonnement: UUID?
    private static let dossier = URL.homeDirectory.appending(path: ".Trash", directoryHint: .isDirectory)
    private static let dossierICloud = URL.homeDirectory.appending(path: "Library/Mobile Documents/.Trash", directoryHint: .isDirectory)

    func regler(_ active: Bool) {
        if active, abonnement == nil {
            // Même rythme que les pastilles : aucun réveil de plus, et rien quand la barre est cachée.
            abonnement = Horloge.partagee.abonner(periode: Pastilles.periode) { [weak self] in self?.relever() }
            relever()
        } else if !active, abonnement != nil { Horloge.partagee.annuler(abonnement); abonnement = nil }
    }
    func relever() {
        let p = [Self.dossier, Self.dossierICloud].contains { Self.nombre($0) > 0 }
        if p != pleine { pleine = p }
    }
    /// Pour les captures seulement.
    func exemple(_ p: Bool) { regler(false); pleine = p }

    /// Éléments d'un dossier d'après son nombre de liens, sans lire sa liste. Le fichier de rangement du Finder ne compte pas.
    nonisolated static func nombre(_ d: URL) -> Int {
        var s = stat(), rangement = stat()
        guard stat(d.path, &s) == 0 else { return 0 }
        return max(0, Int(s.st_nlink) - 2 - (stat(d.appending(path: ".DS_Store").path, &rangement) == 0 ? 1 : 0))
    }

    static func ouvrir() { NSWorkspace.shared.open(dossier) }

    /// Met des fichiers à la corbeille, d'où ils restent récupérables. Un disque déposé est éjecté, comme dans le Dock.
    @discardableResult static func jeter(_ l: [URL], fin: @escaping @MainActor (Bool) -> Void) -> Bool {
        let fichiers = l.filter(\.isFileURL)
        guard !fichiers.isEmpty else { return false }
        let disques = fichiers.filter { (try? $0.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true }
        for d in disques {
            FileManager.default.unmountVolume(at: d, options: [.allPartitionsAndEjectDisk, .withoutUI]) { e in
                let ok = e == nil
                DispatchQueue.main.async { fin(ok) }
            }
        }
        let reste = fichiers.filter { !disques.contains($0) }
        if !reste.isEmpty {
            NSWorkspace.shared.recycle(reste) { _, e in
                let ok = e == nil
                DispatchQueue.main.async { fin(ok) }
            }
        }
        return true
    }

    /// Demande au Finder de vider la corbeille. Jamais pendant les essais.
    static func vider() async -> Bool {
        guard Arguments.essais == nil else { return false }
        return await Commande.lire("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"]) != nil
    }

    // MARK: Depuis la barre

    func deposer(_ l: [URL]) -> Bool {
        Self.jeter(l) { [weak self] ok in
            self?.relever()
            if !ok { Self.prevenir(tr("Certains éléments n’ont pas pu être jetés ou éjectés.")) }
        }
    }
    func demanderVidage() {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = tr("Vider la corbeille ? Les fichiers seront perdus.")
        a.addButton(withTitle: tr("corbeille.vider")).hasDestructiveAction = true
        a.addButton(withTitle: tr("Annuler")).keyEquivalent = "\u{1b}"
        // Entrée ne vide pas la corbeille par mégarde.
        a.buttons[0].keyEquivalent = ""
        NSApp.activate()
        guard a.runModal() == .alertFirstButtonReturn else { return }
        Task {
            if await !Self.vider() { Self.prevenir(tr("Le Finder n’a pas pu vider la corbeille. macOS doit autoriser Ledge à le commander, ou elle est déjà vide.")) }
            relever()
        }
    }
    private static func prevenir(_ t: String) {
        guard Arguments.essais == nil else { return }
        let a = NSAlert(); a.messageText = t; NSApp.activate(); a.runModal()
    }
}
