import AppKit
import ServiceManagement

/// Ouverture de Ledge avec la session. Rien n'est inscrit tant que l'utilisateur n'a pas activé l'interrupteur.
@Observable final class OuvertureSession {
    private(set) var etat = SMAppService.mainApp.status
    private(set) var erreur: String?
    /// Une copie de développement ne doit pas s'inscrire à la place de l'app installée.
    let possible = Bundle.main.bundlePath.hasPrefix("/Applications/")

    var active: Bool { etat == .enabled || etat == .requiresApproval }
    func actualiser() { etat = SMAppService.mainApp.status }
    func regler(_ oui: Bool) {
        guard possible else { return }
        erreur = nil
        do { try oui ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
        catch { erreur = tr("macOS a refusé : \(error.localizedDescription)") }
        actualiser()
    }
}
