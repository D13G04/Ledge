import AppIntents

/// Profil de barre proposé dans Réglages Système, comme filtre d'un mode de concentration.
nonisolated struct ProfilConcentration: AppEntity {
    let id: UUID
    let nom: String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Profil de barre"
    static let defaultQuery = RechercheProfils()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(nom)") }
}

nonisolated struct RechercheProfils: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [ProfilConcentration] { await Self.tous().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [ProfilConcentration] { await Self.tous() }
    @MainActor private static func tous() -> [ProfilConcentration] {
        (Ledge.courant?.magasin.configuration.profils ?? []).map { ProfilConcentration(id: $0.id, nom: $0.nom) }
    }
}

/// macOS exécute ce filtre quand le mode commence, avec le profil choisi, puis quand il se termine, sans profil.
struct FiltreConcentration: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Choisir un profil de barre"
    static let description: IntentDescription? = "Affiche un profil de Ledge pendant ce mode de concentration."
    @Parameter(title: "Profil") var profil: ProfilConcentration?
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "Profil de barre", subtitle: "\(profil?.nom ?? tr("Aucun"))") }

    func perform() async throws -> some IntentResult {
        let id = profil?.id
        await MainActor.run { Ledge.courant?.magasin.modifier { $0.suivreConcentration(id) } }
        return .result()
    }

    /// Au lancement : le mode a pu commencer ou finir pendant que Ledge était fermé.
    @MainActor static func rattraper(_ m: Magasin) async {
        do {
            let id = try await FiltreConcentration.current.profil?.id
            m.modifier { $0.suivreConcentration(id) }
        } catch SetFocusFilterIntentError.notFound { m.modifier { $0.suivreConcentration(nil) } } catch {}
    }
}
