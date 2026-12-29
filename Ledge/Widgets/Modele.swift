import AppKit
import SwiftUI

enum CategorieWidget: String, CaseIterable, Identifiable {
    case stats = "Stats du Mac", organisation = "Organisation", outils = "Outils", systeme = "Système"
    var id: String { rawValue }
    var titre: String { tr(String.LocalizationValue(rawValue)) }
}

enum Autorisation: String, CaseIterable, Identifiable {
    case accessibilite = "Accessibilité", calendrier = "Calendrier", rappels = "Rappels", automatisation = "Automatisation"
    var id: String { rawValue }
    var titre: String { tr(String.LocalizationValue(rawValue)) }
}

/// État d'un widget. Seul `.pret` montre des données.
enum EtatWidget: Equatable {
    case chargement
    case pret
    case vide(String)
    case erreur(String)
    case aActiver(String)
    case refuse(String)
}

struct OptionWidget: Identifiable {
    enum Genre {
        case bascule(Bool)
        case choix([(valeur: String, titre: String)], String)
        case nombre(ClosedRange<Double>, pas: Double, Double, unite: String)
    }
    let id: String
    let titre: String
    let genre: Genre
}

/// Fiche d'un widget. Ajouter un widget : un fichier avec sa fiche et son moteur, une ligne dans `Catalogue.tous`.
struct DefinitionWidget: Identifiable {
    let id: String
    let nom: String
    let categorie: CategorieWidget
    let symbole: String
    /// Couleur de son icône. L'orange et le rouge vif d'une alerte passent devant.
    var couleur: Color = .blue
    let resume: String
    /// Valeur d'exemple montrée dans le catalogue.
    let exemple: String
    /// Secondes entre deux relevés, dans la barre puis panneau ouvert. `nil` : le système prévient.
    var periode: (barre: Double, panneau: Double)?
    var autorisation: Autorisation?
    var options: [OptionWidget] = []
    let creer: @MainActor (InstanceWidget, DefinitionWidget) -> Moteur
}

/// Partie vivante d'un widget. Elle n'existe que si le widget est dans la barre.
@Observable class Moteur {
    let instance: UUID
    @ObservationIgnored let fiche: DefinitionWidget
    var options: [String: ValeurOption]
    var etat: EtatWidget = .chargement
    var panneauOuvert = false { didSet { if panneauOuvert != oldValue { rythmer(); panneauChange() } } }
    /// Faux quand sa pile montre un autre widget : ses relevés s'arrêtent.
    @ObservationIgnored var affiche = true {
        didSet {
            guard affiche != oldValue else { return }
            rythmer()
            if affiche, periode != nil { tic() }
        }
    }
    @ObservationIgnored private var abonnement: UUID?
    @ObservationIgnored private var observateurs: [(NotificationCenter, any NSObjectProtocol)] = []
    /// Permet à un widget de changer ses propres options.
    @ObservationIgnored var enregistrerOptions: ([String: ValeurOption]) -> Void = { _ in }
    final func enregistrerOption(_ cle: String, _ v: ValeurOption) { enregistrerOptions([cle: v]) }
    @ObservationIgnored var attirerAttention: () -> Void = {}
    @ObservationIgnored var stockage: Stockage?

    required init(_ instance: InstanceWidget, _ fiche: DefinitionWidget) {
        self.instance = instance.id; self.fiche = fiche; options = instance.options
    }

    // À redéfinir
    func demarrer() {}
    func arreter() {}
    func tic() {}
    func panneauChange() {}
    func optionsChangees() {}
    func activer() {}
    func compact() -> AnyView { AnyView(EmptyView()) }
    func panneau() -> AnyView { AnyView(EmptyView()) }
    /// À fournir dès que la valeur change toute seule.
    var gabarit: Gabarit? { nil }
    /// Texte lu par VoiceOver et montré dans l'infobulle.
    var description: String { fiche.nom }
    var periode: Double? { fiche.periode.map { panneauOuvert ? $0.panneau : $0.barre } }

    // Fourni
    final func lancer() { demarrer(); if fiche.periode != nil { tic() }; rythmer() }
    final func stopper() {
        Horloge.partagee.annuler(abonnement); abonnement = nil
        observateurs.forEach { $0.0.removeObserver($0.1) }; observateurs = []
        arreter()
    }
    final func rythmer() {
        guard affiche || panneauOuvert, let p = periode else { Horloge.partagee.annuler(abonnement); abonnement = nil; return }
        if let a = abonnement { Horloge.partagee.changer(a, periode: p) }
        else { abonnement = Horloge.partagee.abonner(periode: p) { [weak self] in self?.tic() } }
    }
    final func ecouter(_ nom: Notification.Name, _ centre: NotificationCenter = .default, objet: Any? = nil,
                       _ action: @escaping @MainActor () -> Void) {
        let o = centre.addObserver(forName: nom, object: objet, queue: .main) { _ in MainActor.assumeIsolated { action() } }
        observateurs.append((centre, o))
    }
    final func bascule(_ cle: String) -> Bool {
        if let v = options[cle]?.bool { return v }
        if case .bascule(let d) = fiche.options.first(where: { $0.id == cle })?.genre { return d }
        return false
    }
    final func choix(_ cle: String) -> String {
        guard case .choix(let l, let d) = fiche.options.first(where: { $0.id == cle })?.genre else { return options[cle]?.texte ?? "" }
        let v = options[cle]?.texte
        return l.contains { $0.valeur == v } ? v! : d
    }
    final func nombre(_ cle: String) -> Double {
        guard case .nombre(let r, _, let d, _) = fiche.options.first(where: { $0.id == cle })?.genre else { return options[cle]?.nombre ?? 0 }
        return (options[cle]?.nombre ?? d).borne(r)
    }
    final func lireDonnees<T: Decodable>(_ type: T.Type, _ nom: String) -> T? {
        if case .lu(let v)? = stockage?.lire(type, "donnees-" + nom) { return v }
        return nil
    }
    final func ecrireDonnees<T: Encodable>(_ v: T, _ nom: String) {
        do { try stockage?.ecrire(v, "donnees-" + nom) } catch { etat = .erreur(tr("Enregistrement impossible")) }
    }
}

/// Crée et arrête les moteurs pour suivre exactement les widgets du profil actif.
@Observable final class GestionWidgets {
    private(set) var moteurs: [UUID: Moteur] = [:]
    @ObservationIgnored private let magasin: Magasin
    @ObservationIgnored var attirerAttention: () -> Void = {}

    init(magasin: Magasin) {
        self.magasin = magasin
        magasin.apresChangement = { [weak self] in self?.synchroniser() }
    }

    func synchroniser() {
        let voulus = magasin.profil.widgets
        let montres = Set(magasin.profil.cases.map(\.affiche.id))
        let ids = Set(voulus.map(\.id))
        for (id, m) in moteurs where !ids.contains(id) { m.stopper(); moteurs[id] = nil }
        for w in voulus {
            if let m = moteurs[w.id] {
                m.affiche = montres.contains(w.id)
                if m.options != w.options { m.options = w.options; m.rythmer(); m.optionsChangees() }
            } else if let fiche = Catalogue.fiche(w.type) {
                let m = fiche.creer(w, fiche)
                m.stockage = magasin.stockage
                m.enregistrerOptions = { [weak self] o in self?.magasin.regler(w.id, o) }
                m.attirerAttention = { [weak self] in self?.magasin.modifier { $0.actif.montrerDansPile(w.id) }; self?.attirerAttention() }
                moteurs[w.id] = m
                m.affiche = montres.contains(w.id)
                m.lancer()
            }
        }
    }
    func toutArreter() { moteurs.values.forEach { $0.stopper() }; moteurs = [:] }
}
