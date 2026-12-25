/// Tous les widgets proposés, dans l'ordre du catalogue.
enum Catalogue {
    static let tous: [DefinitionWidget] = [
        .processeur,
        .memoire,
        .batterie,
        .reseau,
        .disque,
        .evenement,
        .meteo,
        .pressePapiers,
        .minuteur,
        .notes,
    ]

    static func fiche(_ id: String) -> DefinitionWidget? { tous.first { $0.id == id } }
}
