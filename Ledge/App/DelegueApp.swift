import AppKit

final class DelegueApp: NSObject, NSApplicationDelegate {
    private var barre: ControleurBarre?
    private var signaux: [any DispatchSourceSignal] = []
    private(set) var ledge: Ledge!

    func applicationDidFinishLaunching(_ notification: Notification) {
        installerMenu()
        if let dossier = Arguments.captures {
            Task { await Captures.produire(dans: dossier); NSApp.terminate(nil) }
            return
        }
        if Arguments.essais == nil, Arguments.mesure == nil, let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current }) {
            NSApp.terminate(nil); return
        }
        installerSignaux()
        Icones.suivreTheme()
        ledge = Ledge(dossier: Arguments.donnees ?? Ledge.dossierStandard)
        ledge.dock.auLancement()
        if Arguments.donnees == nil {
            Ledge.courant = ledge
            Task { [magasin = ledge.magasin] in await FiltreConcentration.rattraper(magasin) }
        }
        let b = ControleurBarre(ledge: ledge)
        barre = b
        b.demarrer()
        if let sortie = Arguments.mesure { Mesure.lancer(ledge: ledge, vers: sortie) }
        if let sortie = Arguments.essais { Essais.jouer(ledge: ledge, barre: b, sortie: sortie) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard let ledge else { return }
        ledge.widgets.toutArreter()
        ledge.magasin.enregistrer()
        ledge.dock.aLaFermeture()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        ledge?.ouvrirReglages(); return false
    }

    /// Un arrêt demandé par le système ou le terminal passe par la fermeture normale, qui rend le Dock.
    private func installerSignaux() {
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: s, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signaux.append(source)
        }
    }

    /// Menu minimal : nécessaire pour copier, coller et annuler dans les champs de texte.
    private func installerMenu() {
        let barreMenus = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: tr("Quitter Ledge"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edition = NSMenu(title: tr("Édition"))
        edition.addItem(withTitle: tr("menu.annuler"), action: Selector(("undo:")), keyEquivalent: "z")
        edition.addItem(withTitle: tr("Rétablir"), action: Selector(("redo:")), keyEquivalent: "Z")
        edition.addItem(.separator())
        edition.addItem(withTitle: tr("Couper"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edition.addItem(withTitle: tr("Copier"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edition.addItem(withTitle: tr("Coller"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edition.addItem(withTitle: tr("Tout sélectionner"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let fenetre = NSMenu(title: tr("Fenêtre"))
        fenetre.addItem(withTitle: tr("Fermer"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for m in [app, edition, fenetre] {
            let item = NSMenuItem(title: m.title, action: nil, keyEquivalent: ""); item.submenu = m; barreMenus.addItem(item)
        }
        NSApp.mainMenu = barreMenus
    }
}
