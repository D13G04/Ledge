import Foundation

nonisolated struct FamilleUnites: Identifiable, Sendable {
    struct Unite: Identifiable, Sendable { let id: String, nom: String; let unite: Dimension }
    let id: String
    let unites: [Unite]

    static let toutes: [FamilleUnites] = [
        .init(id: "Longueur", unites: [u("km", "Kilomètres", UnitLength.kilometers), u("m", "Mètres", UnitLength.meters), u("cm", "Centimètres", UnitLength.centimeters), u("mm", "Millimètres", UnitLength.millimeters), u("mi", "Miles", UnitLength.miles), u("ft", "Pieds", UnitLength.feet), u("in", "Pouces", UnitLength.inches)]),
        .init(id: "Masse", unites: [u("kg", "Kilogrammes", UnitMass.kilograms), u("g", "Grammes", UnitMass.grams), u("t", "Tonnes", UnitMass.metricTons), u("lb", "Livres", UnitMass.pounds), u("oz", "Onces", UnitMass.ounces)]),
        .init(id: "Température", unites: [u("°C", "Celsius", UnitTemperature.celsius), u("°F", "Fahrenheit", UnitTemperature.fahrenheit), u("K", "Kelvin", UnitTemperature.kelvin)]),
        .init(id: "Volume", unites: [u("l", "Litres", UnitVolume.liters), u("ml", "Millilitres", UnitVolume.milliliters), u("m³", "Mètres cubes", UnitVolume.cubicMeters), u("gal", "Gallons US", UnitVolume.gallons), u("cup", "Tasses US", UnitVolume.cups)]),
        .init(id: "Surface", unites: [u("m²", "Mètres carrés", UnitArea.squareMeters), u("ha", "Hectares", UnitArea.hectares), u("km²", "Kilomètres carrés", UnitArea.squareKilometers), u("ft²", "Pieds carrés", UnitArea.squareFeet)]),
        .init(id: "Vitesse", unites: [u("km/h", "Km/h", UnitSpeed.kilometersPerHour), u("m/s", "Mètres par seconde", UnitSpeed.metersPerSecond), u("mph", "Miles par heure", UnitSpeed.milesPerHour), u("kn", "Nœuds", UnitSpeed.knots)]),
        .init(id: "Données", unites: [u("Mo", "Mégaoctets", UnitInformationStorage.megabytes), u("Go", "Gigaoctets", UnitInformationStorage.gigabytes), u("To", "Téraoctets", UnitInformationStorage.terabytes), u("Mbit", "Mégabits", UnitInformationStorage.megabits), u("Gio", "Gibioctets", UnitInformationStorage.gibibytes)]),
    ]
    private static func u(_ id: String, _ nom: String, _ d: Dimension) -> Unite { Unite(id: id, nom: nom, unite: d) }

    func convertir(_ v: Double, de: String, vers: String) -> Double? {
        guard let a = unites.first(where: { $0.id == de }), let b = unites.first(where: { $0.id == vers }) else { return nil }
        return b.unite.converter.value(fromBaseUnitValue: a.unite.converter.baseUnitValue(fromValue: v))
    }
    /// Accepte « 1 234,5 » comme « 1234.5 ».
    static func lire(_ s: String) -> Double? {
        Double(s.filter { !$0.isWhitespace && $0 != "’" && $0 != "'" }.replacingOccurrences(of: ",", with: "."))
    }
    static func ecrire(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        if v != 0, abs(v) < 0.001 || abs(v) >= 1e12 { return String(format: "%.4g", v).replacingOccurrences(of: ".", with: ",") }
        return Formats.nombre(v, decimales: abs(v) >= 100 ? 2 : 4)
    }
}
