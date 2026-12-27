import Foundation

nonisolated struct Lieu: Codable, Equatable, Sendable, Identifiable {
    var nom: String, latitude: Double, longitude: Double, region: String?
    var id: String { "\(latitude),\(longitude)" }
    static let lausanne = Lieu(nom: "Lausanne", latitude: 46.516, longitude: 6.63282, region: "Vaud, Suisse")
}

/// Réponse d'Open-Meteo, limitée aux champs demandés.
nonisolated struct Previsions: Codable, Equatable, Sendable {
    struct Actuel: Codable, Equatable, Sendable {
        var temperature_2m: Double, apparent_temperature: Double, weather_code: Int, is_day: Int, wind_speed_10m: Double, relative_humidity_2m: Double
    }
    struct Heures: Codable, Equatable, Sendable { var time: [Double], temperature_2m: [Double], weather_code: [Int], precipitation_probability: [Double?] }
    struct Jours: Codable, Equatable, Sendable { var time: [Double], weather_code: [Int], temperature_2m_max: [Double], temperature_2m_min: [Double] }
    var utc_offset_seconds: Int
    var current: Actuel, hourly: Heures, daily: Jours

    static func url(_ l: Lieu) -> URL {
        URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(l.latitude)&longitude=\(l.longitude)"
            + "&current=temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,relative_humidity_2m"
            + "&hourly=temperature_2m,weather_code,precipitation_probability&daily=weather_code,temperature_2m_max,temperature_2m_min"
            + "&timezone=auto&timeformat=unixtime&forecast_days=6")!
    }
    /// Indices des prochaines heures à partir de l'heure en cours.
    func prochainesHeures(_ n: Int, _ maintenant: Date = .now) -> [Int] {
        Array(hourly.time.indices.filter { hourly.time[$0] + 3600 > maintenant.timeIntervalSince1970 }.prefix(n))
    }
}

/// Codes météo de l'OMM.
nonisolated enum CodeMeteo {
    static func texte(_ c: Int) -> String {
        switch c {
        case 0: "Dégagé"
        case 1: "Plutôt dégagé"
        case 2: "Partiellement nuageux"
        case 3: "Couvert"
        case 45, 48: "Brouillard"
        case 51, 53, 55: "Bruine"
        case 56, 57: "Bruine verglaçante"
        case 61: "Pluie faible"
        case 63: "Pluie"
        case 65: "Forte pluie"
        case 66, 67: "Pluie verglaçante"
        case 71, 73, 75, 77: "Neige"
        case 80, 81, 82: "Averses"
        case 85, 86: "Averses de neige"
        case 95, 96, 99: "Orage"
        default: "Inconnu"
        }
    }
    static let tousSymboles = Array(Set((0...99).flatMap { [symbole($0), symbole($0, jour: false)] })).sorted()
    static func symbole(_ c: Int, jour: Bool = true) -> String {
        switch c {
        case 0: jour ? "sun.max" : "moon.stars"
        case 1, 2: jour ? "cloud.sun" : "cloud.moon"
        case 3: "cloud"
        case 45, 48: "cloud.fog"
        case 51...57: "cloud.drizzle"
        case 61, 63, 80, 81: "cloud.rain"
        case 65, 82: "cloud.heavyrain"
        case 66, 67: "cloud.sleet"
        case 71...77, 85, 86: "cloud.snow"
        case 95...99: "cloud.bolt.rain"
        default: "cloud"
        }
    }
}
