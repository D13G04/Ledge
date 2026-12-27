import Foundation

/// Réglages enregistrés par Ledge. Tout le décodage est tolérant : un champ absent ou
/// incompréhensible prend sa valeur de départ au lieu de faire échouer le fichier entier.

enum ModeVisibilite: String, Codable, CaseIterable, Identifiable {
    case toujoursVisible, eviteFenetres, toujoursCachee
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .toujoursVisible: "Toujours visible"
        case .eviteFenetres: "Éviter les fenêtres"
        case .toujoursCachee: "Toujours cachée"
        }
    }
    var explication: String {
        switch self {
        case .toujoursVisible: "La barre reste affichée, sauf quand une app est en plein écran."
        case .eviteFenetres: "La barre se cache quand une fenêtre la touche et revient quand la souris descend en bas de l’écran."
        case .toujoursCachee: "La barre n’apparaît que lorsque la souris descend en bas de l’écran."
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

    init(id: UUID = UUID(), type: String, options: [String: ValeurOption] = [:]) {
        self.id = id; self.type = type; self.options = options
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        options = (try? c.decode([String: ValeurOption].self, forKey: .options)) ?? [:]
    }
}

/// Matière de la barre et de ses panneaux.
enum StyleVerre: String, Codable, CaseIterable, Identifiable {
    case liquide, clair, teinte
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .liquide: "Liquid Glass"
        case .clair: "Liquid Glass clair"
        case .teinte: "Verre teinté"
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
        nom = (try? c.decode(String.self, forKey: .nom)) ?? "Sans nom"
        apps = (try? c.decode(ListeTolerante<AppEpinglee>.self, forKey: .apps))?.elements ?? []
        widgets = (try? c.decode(ListeTolerante<InstanceWidget>.self, forKey: .widgets))?.elements ?? []
        apparence = (try? c.decode(Apparence.self, forKey: .apparence)) ?? Apparence()
    }

    /// Copie indépendante : les widgets reçoivent de nouveaux identifiants.
    func copie(nom: String) -> Profil {
        Profil(nom: nom, apps: apps,
               widgets: widgets.map { InstanceWidget(type: $0.type, options: $0.options) }, apparence: apparence)
    }
}

struct Configuration: Codable, Equatable {
    static let versionActuelle = 1

    var version = Configuration.versionActuelle
    private(set) var profils: [Profil]
    private(set) var profilActif: UUID
    var visibilite: ModeVisibilite = .toujoursVisible
    var masquerDock = true

    init() {
        let p = Profil(nom: "Perso")
        profils = [p]; profilActif = p.id
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var lus = (try? c.decode(ListeTolerante<Profil>.self, forKey: .profils))?.elements ?? []
        if lus.isEmpty { lus = [Profil(nom: "Perso")] }
        profils = lus
        let voulu = try? c.decode(UUID.self, forKey: .profilActif)
        profilActif = lus.contains { $0.id == voulu } ? voulu! : lus[0].id
        visibilite = (try? c.decode(ModeVisibilite.self, forKey: .visibilite)) ?? .toujoursVisible
        masquerDock = (try? c.decode(Bool.self, forKey: .masquerDock)) ?? true
    }

    var actif: Profil {
        get { profils.first { $0.id == profilActif } ?? profils[0] }
        set { if let i = profils.firstIndex(where: { $0.id == profilActif }) { profils[i] = newValue } }
    }
    mutating func activer(_ id: UUID) { if profils.contains(where: { $0.id == id }) { profilActif = id } }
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
