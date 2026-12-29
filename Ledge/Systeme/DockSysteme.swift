import AppKit
import SwiftUI

@Observable final class DockSysteme {
    @ObservationIgnored private let magasin: Magasin
    @ObservationIgnored private let gardien: GardienDock
    private(set) var masque: Bool
    private(set) var erreur: String?

    init(magasin: Magasin, gardien: GardienDock? = nil) {
        self.magasin = magasin
        let g = gardien ?? GardienDock(dossier: magasin.stockage.dossier, preferences: PreferencesDockReelles())
        self.gardien = g
        masque = g.estMasque
    }

    var verrouille: Bool { Arguments.garderDock }

    func auLancement() {
        guard !verrouille else { return }
        if gardien.estMasque, magasin.configuration.masquerDock {
            // Le dernier arrêt n'a pas rendu le Dock : plantage ou coupure.
            let a = NSAlert()
            a.messageText = tr("Le Dock d’Apple est resté masqué")
            a.informativeText = tr("Ledge s’est arrêté sans pouvoir le remettre. Tu peux continuer avec Ledge, ou retrouver ton Dock tel qu’il était.")
            a.addButton(withTitle: tr("Continuer avec Ledge"))
            a.addButton(withTitle: tr("Remettre le Dock"))
            NSApp.activate()
            if a.runModal() == .alertSecondButtonReturn { regler(masque: false); return }
        }
        magasin.configuration.masquerDock ? masquer() : restaurer()
    }

    func aLaFermeture() { if !verrouille { restaurer() } }

    /// Interrupteur des réglages.
    func regler(masque voulu: Bool) {
        magasin.modifier { $0.masquerDock = voulu }
        guard !verrouille else { return }
        voulu ? masquer() : restaurer()
    }

    private func masquer() { essayer { try gardien.masquer() } }
    private func restaurer() { essayer { try gardien.restaurer() } }
    private func essayer(_ action: () throws -> Void) {
        do { try action(); erreur = nil }
        catch { erreur = tr("Le Dock d’Apple n’a pas répondu comme prévu (\(String(describing: error))). Le script restaurer-dock.sh permet de le remettre.") }
        masque = gardien.estMasque
    }
}
