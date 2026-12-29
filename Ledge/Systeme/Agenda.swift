import EventKit
import SwiftUI

/// Accès au calendrier et aux rappels, créé seulement après l'accord de l'utilisateur.
enum Agenda {
    private static var magasin: EKEventStore?
    static var store: EKEventStore { if let m = magasin { return m }; let m = EKEventStore(); magasin = m; return m }

    static func etat(_ t: EKEntityType) -> EtatWidget? {
        let quoi = t == .event ? tr("ton calendrier") : tr("tes rappels")
        return switch EKEventStore.authorizationStatus(for: t) {
        case .fullAccess: nil
        case .notDetermined: .aActiver(tr("Ledge a besoin de ton accord pour lire \(quoi). Rien ne quitte ton Mac."))
        default: .refuse(tr("L’accès à \(quoi) est refusé. Tu peux le changer dans les réglages de confidentialité."))
        }
    }
    static func demander(_ t: EKEntityType) async {
        _ = try? await (t == .event ? store.requestFullAccessToEvents() : store.requestFullAccessToReminders())
        magasin = nil  // un magasin créé avant l'accord ne voit pas les données
    }
    static func evenements(jusqua fin: Date) -> [Evenement] {
        let p = store.predicateForEvents(withStart: .now, end: fin, calendars: nil)
        return store.events(matching: p).filter { $0.status != .canceled }.map(Evenement.init).sorted { $0.debut < $1.debut }
    }
}

struct Evenement: Identifiable, Equatable {
    let id: String, titre: String, debut: Date, fin: Date, jourEntier: Bool, lieu: String?, couleur: Color

    init(_ e: EKEvent) {
        self.init(id: "\(e.calendarItemIdentifier)-\(e.startDate.timeIntervalSince1970)", titre: e.title ?? tr("Sans titre"), debut: e.startDate, fin: e.endDate,
                  jourEntier: e.isAllDay, lieu: e.location?.isEmpty == false ? e.location : nil, couleur: Color(nsColor: e.calendar?.color ?? .systemBlue))
    }
    init(id: String, titre: String, debut: Date, fin: Date, jourEntier: Bool = false, lieu: String? = nil, couleur: Color = .blue) {
        self.id = id; self.titre = titre; self.debut = debut; self.fin = fin; self.jourEntier = jourEntier; self.lieu = lieu; self.couleur = couleur
    }

    func quand(_ maintenant: Date = .now) -> String {
        if jourEntier { return Calendar.current.isDate(debut, inSameDayAs: maintenant) || debut < maintenant ? tr("Toute la journée") : Self.jour(debut) }
        if debut <= maintenant { return tr("Jusqu’à \(Formats.heure(fin))") }
        let s = debut.timeIntervalSince(maintenant)
        if s < 3600 { return tr("Dans \(max(1, Int((s / 60).rounded(.up)))) min") }
        if Calendar.current.isDate(debut, inSameDayAs: maintenant) { return Formats.heure(debut) }
        return "\(Self.jour(debut)) \(Formats.heure(debut))"
    }
    static func jour(_ d: Date) -> String {
        Calendar.current.isDateInTomorrow(d) ? tr("Demain") : d.formatted(Date.FormatStyle(locale: Langue.courante.locale).weekday(.abbreviated).day())
    }
}

struct LigneEvenement: View {
    let e: Evenement
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Capsule().fill(e.couleur).frame(width: 3, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.titre).lineLimit(1)
                Text([e.jourEntier ? tr("Toute la journée") : tr("\(Formats.heure(e.debut)) à \(Formats.heure(e.fin))"), e.lieu].compactMap(\.self).joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
