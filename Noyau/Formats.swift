import Foundation

nonisolated enum Formats {
    static func pourcent(_ x: Double, _ l: Langue = .courante) -> String {
        "\(Int((x * 100).rounded()))" + (l == .francais ? " %" : "%")
    }

    static func nombre(_ x: Double, decimales: Int = 1, _ l: Langue = .courante) -> String {
        x.formatted(.number.precision(.fractionLength(0...decimales)).grouping(.automatic).locale(l.nombres))
    }

    /// Mémoire, en unités binaires comme le Moniteur d'activité.
    static func memoire(_ octets: UInt64, _ l: Langue = .courante) -> String { taille(Double(octets), base: 1024, l) }
    /// Disque, en unités décimales comme le Finder.
    static func disque(_ octets: Int64, _ l: Langue = .courante) -> String { taille(Double(octets), base: 1000, l) }

    private static func taille(_ o: Double, base: Double, _ l: Langue) -> String {
        let unites = l == .francais ? ["o", "Ko", "Mo", "Go", "To"] : ["B", "KB", "MB", "GB", "TB"]
        var v = o, i = 0
        while i < unites.count - 1, v >= base { v /= base; i += 1 }
        return "\(nombre(v, decimales: i >= 3 && v < 100 ? 1 : 0, l)) \(unites[i])"
    }

    /// Débit compact pour la barre.
    static func debit(_ octetsParSeconde: Double, _ l: Langue = .courante) -> String {
        let lettre = l == .francais ? "o" : "B"
        if octetsParSeconde < 1_000_000 { return "\(Int(max(0, octetsParSeconde) / 1000)) K\(lettre)/s" }
        let mo = octetsParSeconde / 1_000_000
        return "\(nombre(mo, decimales: mo < 10 ? 1 : 0, l)) M\(lettre)/s"
    }

    /// 1:05, 12:30 ou 1:02:03.
    static func chrono(_ secondes: Int) -> String {
        let s = max(0, secondes)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// « 3 j 4 h », « 2 h 05 », « 12 min » ; en anglais « 3d 4h », « 2h 05m », « 12 min ».
    static func duree(_ secondes: Double, _ l: Langue = .courante) -> String {
        let m = Int(max(0, secondes) / 60)
        if l == .anglais, m >= 60 {
            return m >= 1440 ? "\(m / 1440)d \(m % 1440 / 60)h" : "\(m / 60)h " + String(format: "%02dm", m % 60)
        }
        if m >= 1440 { return "\(m / 1440) j \(m % 1440 / 60) h" }
        if m >= 60 { return "\(m / 60) h " + String(format: "%02d", m % 60) }
        return "\(m) min"
    }

    static func heure(_ d: Date, _ l: Langue = .courante) -> String {
        l == .francais ? d.formatted(Date.FormatStyle(locale: l.locale).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                       : d.formatted(Date.FormatStyle(locale: l.locale).hour().minute())
    }
    /// Heures les plus larges à écrire, le matin et le soir, pour réserver leur place.
    static var heuresLarges: [String] {
        [10, 22].compactMap { Calendar.current.date(bySettingHour: $0, minute: 58, second: 0, of: .now).map { heure($0) } }
    }
}
