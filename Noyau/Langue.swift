import Foundation

/// Textes de l'interface. Le français du code sert de clé, l'anglais est dans `Localizable.xcstrings`.
/// Les vues SwiftUI traduisent seules leurs textes littéraux ; partout où il faut un `String`, passer par `tr`.
nonisolated func tr(_ texte: String.LocalizationValue) -> String { String(localized: texte) }

nonisolated enum Langue: Sendable {
    case francais, anglais
    /// Langue choisie par macOS pour Ledge. Le catalogue traduit « code-langue » par « en » en anglais ;
    /// sans catalogue, comme dans les tests, c'est le français.
    static let courante: Langue = tr("code-langue") == "en" ? .anglais : .francais

    /// Dates et heures. En anglais, elles suivent la région et le format 12 ou 24 heures du Mac.
    var locale: Locale {
        switch self {
        case .francais: return Locale(identifier: "fr_CH")
        case .anglais:
            if Locale.current.language.languageCode == .english { return .autoupdatingCurrent }
            var c = Locale.Components(locale: .current)
            c.languageComponents = .init(languageCode: .english)
            return Locale(components: c)
        }
    }
    var nombres: Locale { Locale(identifier: self == .francais ? "fr_FR" : "en_US") }
}
