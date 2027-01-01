import Foundation

/// Réglages enregistrés par Ledge. Tout le décodage est tolérant : un champ absent ou
/// incompréhensible prend sa valeur de départ au lieu de faire échouer le fichier entier.

enum ModeVisibilite: String, Codable, CaseIterable, Identifiable {
    case toujoursVisible, eviteFenetres, toujoursCachee
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .toujoursVisible: tr("Toujours visible")
        case .eviteFenetres: tr("Éviter les fenêtres")
        case .toujoursCachee: tr("Toujours cachée")
        }
    }
    var explication: String {
        switch self {
        case .toujoursVisible: tr("La barre reste affichée, sauf quand une app est en plein écran.")
        case .eviteFenetres: tr("La barre se cache quand une fenêtre la touche et revient quand la souris descend en bas de l’écran.")
        case .toujoursCachee: tr("La barre n’apparaît que lorsque la souris descend en bas de l’écran.")
        }
    }
}

enum ValeurOption: Codable, Equatable {
    case bool(Bool), nombre(Double), texte(String)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .nombre(n) }
        else { self = .texte(try c.decode(String.self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .bool(let b): try c.encode(b)
        case .nombre(let n): try c.encode(n)
        case .texte(let t): try c.encode(t)
        }
    }
    var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
    var nombre: Double? { if case .nombre(let n) = self { n } else { nil } }
    var texte: String? { if case .texte(let t) = self { t } else { nil } }
}

struct AppEpinglee: Codable, Equatable, Identifiable {
    var id: String        // identifiant de paquet, ou chemin si l'app n'en a pas
    var nom: String
    var chemin: String

    static let finder = AppEpinglee(id: "com.apple.finder", nom: "Finder", chemin: "/System/Library/CoreServices/Finder.app")
    static let safari = AppEpinglee(id: "com.apple.Safari", nom: "Safari", chemin: "/Applications/Safari.app")
}

struct InstanceWidget: Codable, Equatable, Identifiable {
    var id: UUID
    var type: String
    var options: [String: ValeurOption]
    /// Widgets réunis dans une même case : ils portent le même identifiant de pile.
    var pile: UUID?
    /// Celui que la pile montre. À défaut, le premier.
    var devant: Bool?

    init(id: UUID = UUID(), type: String, options: [String: ValeurOption] = [:], pile: UUID? = nil, devant: Bool? = nil) {
        self.id = id; self.type = type; self.options = options; self.pile = pile; self.devant = devant
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        options = (try? c.decode([String: ValeurOption].self, forKey: .options)) ?? [:]
        pile = try? c.decode(UUID.self, forKey: .pile)
        devant = try? c.decode(Bool.self, forKey: .devant)
    }
}

/// Une place dans la barre : un widget seul, ou une pile qui en montre un à la fois.
struct CaseBarre: Equatable, Identifiable {
    let id: UUID
    var membres: [InstanceWidget]
    var affiche: InstanceWidget { membres.first { $0.devant == true } ?? membres[0] }
    var rang: Int { membres.firstIndex { $0.id == affiche.id } ?? 0 }
    var pile: Bool { membres.count > 1 }
}

/// Matière de la barre et de ses panneaux.
enum StyleVerre: String, Codable, CaseIterable, Identifiable {
    case liquide, givre, teinte
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .liquide: tr("Comme le Dock d’Apple")
        case .givre: tr("Plus flou")
        case .teinte: tr("Teinté")
        }
    }
}

struct Apparence: Codable, Equatable {
    var verre: StyleVerre = .liquide
    static let taillesPermises: ClosedRange<Double> = 28...64
    var taille: Double = 40
    /// Ne sert qu'au verre teinté.
    var transparence: Double = 0.7
    var arrondi: Double = 0.6

    init(taille: Double = 40, transparence: Double = 0.7, arrondi: Double = 0.6, verre: StyleVerre = .liquide) {
        self.verre = verre
        self.taille = taille.borne(Self.taillesPermises)
        self.transparence = transparence.borne(0...1)
        self.arrondi = arrondi.borne(0...1)
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(taille: (try? c.decode(Double.self, forKey: .taille)) ?? 40,
                  transparence: (try? c.decode(Double.self, forKey: .transparence)) ?? 0.7,
                  arrondi: (try? c.decode(Double.self, forKey: .arrondi)) ?? 0.6,
                  verre: (try? c.decode(StyleVerre.self, forKey: .verre)) ?? .liquide)
    }
}

struct Profil: Codable, Equatable, Identifiable {
    var id: UUID
    var nom: String
    var apps: [AppEpinglee]
    var widgets: [InstanceWidget]
    var apparence: Apparence

    static let widgetsDeDepart = ["processeur", "memoire", "batterie", "evenement", "meteo"]

    init(id: UUID = UUID(), nom: String, apps: [AppEpinglee] = [.finder, .safari],
         widgets: [InstanceWidget] = Profil.widgetsDeDepart.map { InstanceWidget(type: $0) },
         apparence: Apparence = Apparence()) {
        self.id = id; self.nom = nom; self.apps = apps; self.widgets = widgets; self.apparence = apparence
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        nom = (try? c.decode(String.self, forKey: .nom)) ?? tr("Sans nom")
        apps = (try? c.decode(ListeTolerante<AppEpinglee>.self, forKey: .apps))?.elements ?? []
        widgets = (try? c.decode(ListeTolerante<InstanceWidget>.self, forKey: .widgets))?.elements ?? []
        apparence = (try? c.decode(Apparence.self, forKey: .apparence)) ?? Apparence()
    }

    /// Copie indépendante : les widgets reçoivent de nouveaux identifiants.
    func copie(nom: String) -> Profil {
        Profil(nom: nom, apps: apps,
               widgets: widgets.map { InstanceWidget(type: $0.type, options: $0.options, pile: $0.pile, devant: $0.devant) }, apparence: apparence)
    }
}

// MARK: Piles

extension Profil {
    var cases: [CaseBarre] {
        get {
            var l: [CaseBarre] = []
            for w in widgets {
                if let p = w.pile, let i = l.firstIndex(where: { $0.id == p }) { l[i].membres.append(w) }
                else { l.append(CaseBarre(id: w.pile ?? w.id, membres: [w])) }
            }
            return l
        }
        set {
            widgets = newValue.flatMap { c -> [InstanceWidget] in
                guard c.pile else { return c.membres.map { w in var w = w; w.pile = nil; w.devant = nil; return w } }
                let montre = c.affiche.id
                return c.membres.map { w in var w = w; w.pile = c.id; w.devant = w.id == montre ? true : nil; return w }
            }
        }
    }
    /// Une pile réduite à un widget redevient une case ordinaire.
    mutating func rangerPiles() { let c = cases; cases = c }

    mutating func deplacerCase(_ de: Int, _ vers: Int) {
        var c = cases
        guard c.indices.contains(de), c.indices.contains(vers) else { return }
        c.insert(c.remove(at: de), at: vers); cases = c
    }
    /// Réunit la case `autre` à la case `cible`, qui garde sa place et le widget qu'elle montre.
    mutating func empiler(_ autre: UUID, sur cible: UUID) {
        var c = cases
        guard autre != cible, let a = c.firstIndex(where: { $0.id == autre }), let i = c.firstIndex(where: { $0.id == cible }) else { return }
        let montre = c[i].affiche.id
        let ajoutes = c[a].membres
        c[i].membres = (c[i].membres + ajoutes).map { w in var w = w; w.devant = w.id == montre; return w }
        // Une pile a son propre identifiant, pour ne pas dépendre d'un widget qui peut en sortir.
        if widgets.contains(where: { $0.id == cible }) { c[i] = CaseBarre(id: UUID(), membres: c[i].membres) }
        c.remove(at: a); cases = c
    }
    mutating func sortirDePile(_ id: UUID) {
        var c = cases
        guard let i = c.firstIndex(where: { $0.pile && $0.membres.contains { $0.id == id } }),
              let w = c[i].membres.first(where: { $0.id == id }) else { return }
        c[i].membres.removeAll { $0.id == id }
        c.insert(CaseBarre(id: w.id, membres: [w]), at: i + 1); cases = c
    }
    mutating func separer(_ pile: UUID) {
        cases = cases.flatMap { c in c.id == pile ? c.membres.map { CaseBarre(id: $0.id, membres: [$0]) } : [c] }
    }
    mutating func montrerDansPile(_ id: UUID) {
        guard let p = widgets.first(where: { $0.id == id })?.pile else { return }
        for i in widgets.indices where widgets[i].pile == p { widgets[i].devant = widgets[i].id == id ? true : nil }
    }
    mutating func avancer(_ pile: UUID, de pas: Int) {
        guard let c = cases.first(where: { $0.id == pile }), c.pile else { return }
        let n = c.membres.count
        montrerDansPile(c.membres[((c.rang + pas) % n + n) % n].id)
    }
}

struct Configuration: Codable, Equatable {
    static let versionActuelle = 1

    var version = Configuration.versionActuelle
    private(set) var profils: [Profil]
    private(set) var profilActif: UUID
    var visibilite: ModeVisibilite = .toujoursVisible
    var masquerDock = true
    /// Montre les pastilles de notification sur les apps.
    var pastilles = true
    /// Montre la corbeille au bout de la barre, comme dans le Dock d'Apple.
    var corbeille = true
    /// Mode de concentration en cours : profil qu'il affiche, et profil à retrouver ensuite.
    struct Concentration: Codable, Equatable { var profil: UUID, avant: UUID }
    private(set) var concentration: Concentration?

    init() {
        let p = Profil(nom: tr("Perso"))
        profils = [p]; profilActif = p.id
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var lus = (try? c.decode(ListeTolerante<Profil>.self, forKey: .profils))?.elements ?? []
        if lus.isEmpty { lus = [Profil(nom: tr("Perso"))] }
        profils = lus
        let voulu = try? c.decode(UUID.self, forKey: .profilActif)
        profilActif = lus.contains { $0.id == voulu } ? voulu! : lus[0].id
        visibilite = (try? c.decode(ModeVisibilite.self, forKey: .visibilite)) ?? .toujoursVisible
        masquerDock = (try? c.decode(Bool.self, forKey: .masquerDock)) ?? true
        pastilles = (try? c.decode(Bool.self, forKey: .pastilles)) ?? true
        corbeille = (try? c.decode(Bool.self, forKey: .corbeille)) ?? true
        concentration = try? c.decode(Concentration.self, forKey: .concentration)
    }

    var actif: Profil {
        get { profils.first { $0.id == profilActif } ?? profils[0] }
        set { if let i = profils.firstIndex(where: { $0.id == profilActif }) { profils[i] = newValue } }
    }
    mutating func activer(_ id: UUID) { if profils.contains(where: { $0.id == id }) { profilActif = id } }
    /// `nil` : le mode est terminé. Un profil choisi à la main pendant le mode est respecté.
    mutating func suivreConcentration(_ id: UUID?) {
        if let id, profils.contains(where: { $0.id == id }) {
            guard concentration?.profil != id else { return }
            concentration = Concentration(profil: id, avant: concentration?.avant ?? profilActif)
            activer(id)
        } else if let c = concentration {
            concentration = nil
            if profilActif == c.profil { activer(c.avant) }
        }
    }
    mutating func rangerPiles() { for i in profils.indices { profils[i].rangerPiles() } }
    mutating func ajouter(_ profil: Profil) { profils.append(profil); profilActif = profil.id }
    mutating func renommer(_ id: UUID, en nom: String) {
        let propre = nom.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !propre.isEmpty, let i = profils.firstIndex(where: { $0.id == id }) else { return }
        profils[i].nom = propre
    }
    /// Il reste toujours au moins un profil.
    mutating func supprimerProfil(_ id: UUID) {
        guard profils.count > 1 else { return }
        profils.removeAll { $0.id == id }
        if profilActif == id { profilActif = profils[0].id }
    }
}

/// Décode une liste en ignorant seulement les éléments abîmés.
struct ListeTolerante<T: Decodable>: Decodable {
    var elements: [T] = []
    private struct Ignore: Decodable { init(from decoder: Decoder) throws {} }
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        while !c.isAtEnd {
            if let e = try? c.decode(T.self) { elements.append(e) } else { _ = try c.decode(Ignore.self) }
        }
    }
}

extension Comparable {
    nonisolated func borne(_ r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}
