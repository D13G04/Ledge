import Foundation

nonisolated enum Formats {
    static let fr = Locale(identifier: "fr_CH")

    static func pourcent(_ x: Double) -> String { "\(Int((x * 100).rounded())) %" }

    static func nombre(_ x: Double, decimales: Int = 1) -> String {
        x.formatted(.number.precision(.fractionLength(0...decimales)).grouping(.automatic).locale(Locale(identifier: "fr_FR")))
    }

    /// Mémoire, en unités binaires comme le Moniteur d'activité.
    static func memoire(_ octets: UInt64) -> String { taille(Double(octets), base: 1024) }
    /// Disque, en unités décimales comme le Finder.
    static func disque(_ octets: Int64) -> String { taille(Double(octets), base: 1000) }

    private static func taille(_ o: Double, base: Double) -> String {
        let unites = ["o", "Ko", "Mo", "Go", "To"]
        var v = o, i = 0
        while i < unites.count - 1, v >= base { v /= base; i += 1 }
        return "\(nombre(v, decimales: i >= 3 && v < 100 ? 1 : 0)) \(unites[i])"
    }

    /// Débit compact pour la barre.
    static func debit(_ octetsParSeconde: Double) -> String {
        if octetsParSeconde < 1000 { return "0 Ko/s" }
        if octetsParSeconde < 1_000_000 { return "\(Int(octetsParSeconde / 1000)) Ko/s" }
        let mo = octetsParSeconde / 1_000_000
        return "\(nombre(mo, decimales: mo < 10 ? 1 : 0)) Mo/s"
    }

    /// 1:05, 12:30 ou 1:02:03.
    static func chrono(_ secondes: Int) -> String {
        let s = max(0, secondes)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// « 3 j 4 h », « 2 h 05 », « 12 min ».
    static func duree(_ secondes: Double) -> String {
        let m = Int(max(0, secondes) / 60)
        if m >= 1440 { return "\(m / 1440) j \(m % 1440 / 60) h" }
        if m >= 60 { return "\(m / 60) h " + String(format: "%02d", m % 60) }
        return "\(m) min"
    }

    static func heure(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(locale: fr).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }
}
