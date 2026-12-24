/// Tous les widgets proposés, dans l'ordre du catalogue.
enum Catalogue {
    static let tous: [DefinitionWidget] = [
        .processeur,
        .memoire,
        .batterie,
    ]

    static func fiche(_ id: String) -> DefinitionWidget? { tous.first { $0.id == id } }
}
