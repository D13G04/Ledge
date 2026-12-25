import AppKit
import SwiftUI

/// Réglages en mémoire et leur enregistrement.
@Observable final class Magasin {
    @ObservationIgnored let stockage: Stockage
    private(set) var configuration: Configuration
    /// Message affiché dans les réglages si le fichier était illisible.
    private(set) var avertissement: String?
    @ObservationIgnored var apresChangement: () -> Void = {}
    @ObservationIgnored private var attente: DispatchWorkItem?

    init(stockage: Stockage) {
        self.stockage = stockage
        switch stockage.lire(Configuration.self, "reglages") {
        case .absent: configuration = Configuration()
        case .lu(let c): configuration = c
        case .abime(let copie):
            configuration = Configuration()
            avertissement = "Le fichier de réglages était illisible. Ledge est reparti des réglages de départ"
                + (copie.map { " et a gardé l’ancien fichier sous le nom \($0.lastPathComponent)." } ?? ".")
        }
    }

    var profil: Profil { configuration.actif }

    func modifier(_ changement: (inout Configuration) -> Void) {
        var c = configuration
        changement(&c)
        guard c != configuration else { return }
        configuration = c
        apresChangement()
        attente?.cancel()
        let t = DispatchWorkItem { [weak self] in self?.enregistrer() }
        attente = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: t)
    }

    func enregistrer() {
        attente?.cancel(); attente = nil
        do { try stockage.ecrire(configuration, "reglages") }
        catch { avertissement = "Les réglages n’ont pas pu être enregistrés : \(error.localizedDescription)" }
    }

    // MARK: Apps

    func epingler(_ url: URL, a index: Int? = nil) {
        guard url.pathExtension == "app" else { return }
        let id = Bundle(url: url)?.bundleIdentifier ?? url.path
        let nom = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        modifier { c in
            guard !c.actif.apps.contains(where: { $0.id == id }) else { return }
            c.actif.apps.insert(AppEpinglee(id: id, nom: nom, chemin: url.path), at: min(index ?? .max, c.actif.apps.count))
        }
    }
    func retirerApp(_ id: String) { modifier { $0.actif.apps.removeAll { $0.id == id } } }
    func deplacerApp(_ de: Int, _ vers: Int) {
        modifier { c in
            guard c.actif.apps.indices.contains(de), c.actif.apps.indices.contains(vers) else { return }
            c.actif.apps.insert(c.actif.apps.remove(at: de), at: vers)
        }
    }

    // MARK: Widgets

    func ajouterWidget(_ type: String) { modifier { $0.actif.widgets.append(InstanceWidget(type: type)) } }
    func retirerWidget(_ id: UUID) { modifier { $0.actif.widgets.removeAll { $0.id == id } } }
    func retirerType(_ type: String) { modifier { $0.actif.widgets.removeAll { $0.type == type } } }
    func deplacerWidget(_ de: Int, _ vers: Int) {
        modifier { c in
            guard c.actif.widgets.indices.contains(de), c.actif.widgets.indices.contains(vers) else { return }
            c.actif.widgets.insert(c.actif.widgets.remove(at: de), at: vers)
        }
    }
    func regler(_ id: UUID, _ options: [String: ValeurOption]) {
        modifier { c in
            guard let i = c.actif.widgets.firstIndex(where: { $0.id == id }) else { return }
            c.actif.widgets[i].options.merge(options) { $1 }
        }
    }

    /// Liaison directe vers un réglage de l'apparence du profil actif.
    func apparence(_ chemin: WritableKeyPath<Apparence, Double>) -> Binding<Double> {
        Binding(get: { self.profil.apparence[keyPath: chemin] },
                set: { v in self.modifier { $0.actif.apparence[keyPath: chemin] = v } })
    }
}
