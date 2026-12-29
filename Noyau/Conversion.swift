import Foundation

nonisolated struct FamilleUnites: Identifiable, Sendable {
    struct Unite: Identifiable, Sendable { let id: String, nom: String; let unite: Dimension }
    let id: String
    let unites: [Unite]
    /// Nom affiché ; l'identifiant, lui, est enregistré dans les réglages.
    var nom: String { tr(String.LocalizationValue(id)) }

    static let toutes: [FamilleUnites] = [
        .init(id: "Longueur", unites: [u("km", tr("Kilomètres"), UnitLength.kilometers), u("m", tr("Mètres"), UnitLength.meters), u("cm", tr("Centimètres"), UnitLength.centimeters), u("mm", tr("Millimètres"), UnitLength.millimeters), u("mi", tr("Miles"), UnitLength.miles), u("ft", tr("Pieds"), UnitLength.feet), u("in", tr("Pouces"), UnitLength.inches)]),
        .init(id: "Masse", unites: [u("kg", tr("Kilogrammes"), UnitMass.kilograms), u("g", tr("Grammes"), UnitMass.grams), u("t", tr("Tonnes"), UnitMass.metricTons), u("lb", tr("Livres"), UnitMass.pounds), u("oz", tr("Onces"), UnitMass.ounces)]),
        .init(id: "Température", unites: [u("°C", tr("Celsius"), UnitTemperature.celsius), u("°F", tr("Fahrenheit"), UnitTemperature.fahrenheit), u("K", tr("Kelvin"), UnitTemperature.kelvin)]),
        .init(id: "Volume", unites: [u("l", tr("Litres"), UnitVolume.liters), u("ml", tr("Millilitres"), UnitVolume.milliliters), u("m³", tr("Mètres cubes"), UnitVolume.cubicMeters), u("gal", tr("Gallons US"), UnitVolume.gallons), u("cup", tr("Tasses US"), UnitVolume.cups)]),
        .init(id: "Surface", unites: [u("m²", tr("Mètres carrés"), UnitArea.squareMeters), u("ha", tr("Hectares"), UnitArea.hectares), u("km²", tr("Kilomètres carrés"), UnitArea.squareKilometers), u("ft²", tr("Pieds carrés"), UnitArea.squareFeet)]),
        .init(id: "Vitesse", unites: [u("km/h", tr("Km/h"), UnitSpeed.kilometersPerHour), u("m/s", tr("Mètres par seconde"), UnitSpeed.metersPerSecond), u("mph", tr("Miles par heure"), UnitSpeed.milesPerHour), u("kn", tr("Nœuds"), UnitSpeed.knots)]),
        .init(id: "Données", unites: [u("Mo", tr("Mégaoctets"), UnitInformationStorage.megabytes), u("Go", tr("Gigaoctets"), UnitInformationStorage.gigabytes), u("To", tr("Téraoctets"), UnitInformationStorage.terabytes), u("Mbit", tr("Mégabits"), UnitInformationStorage.megabits), u("Gio", tr("Gibioctets"), UnitInformationStorage.gibibytes)]),
    ]
    private static func u(_ id: String, _ nom: String, _ d: Dimension) -> Unite { Unite(id: id, nom: nom, unite: d) }

    func convertir(_ v: Double, de: String, vers: String) -> Double? {
        guard let a = unites.first(where: { $0.id == de }), let b = unites.first(where: { $0.id == vers }) else { return nil }
        return b.unite.converter.value(fromBaseUnitValue: a.unite.converter.baseUnitValue(fromValue: v))
    }
    /// Accepte « 1 234,5 » comme « 1234.5 ». En anglais, la virgule sépare les milliers dans « 1,234.5 » et « 1,234 ».
    static func lire(_ s: String, _ l: Langue = .courante) -> Double? {
        let propre = s.filter { !$0.isWhitespace && $0 != "’" && $0 != "'" }
        if l == .anglais, propre.wholeMatch(of: /-?\d{1,3}(,\d{3})+(\.\d*)?/) != nil { return Double(propre.replacingOccurrences(of: ",", with: "")) }
        return Double(propre.replacingOccurrences(of: ",", with: "."))
    }
    static func ecrire(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        if v != 0, abs(v) < 0.001 || abs(v) >= 1e12 {
            let s = String(format: "%.4g", v)
            return Langue.courante == .francais ? s.replacingOccurrences(of: ".", with: ",") : s
        }
        return Formats.nombre(v, decimales: abs(v) >= 100 ? 2 : 4)
    }
}
