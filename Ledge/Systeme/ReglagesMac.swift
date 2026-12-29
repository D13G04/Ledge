import AppKit
import EventKit

/// Ouvre la bonne page de Réglages Système. Ledge ne change rien lui-même.
enum ReglagesMac {
    static func ouvrir(_ a: Autorisation?) {
        let page = switch a {
        case .calendrier: "Privacy_Calendars"
        case .rappels: "Privacy_Reminders"
        case .automatisation: "Privacy_Automation"
        case nil: "Privacy"
        }
        ouvrir("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(page)")
    }
    static func barreDesMenus() { ouvrir("x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") }
    static func page(_ id: String) { ouvrir("x-apple.systempreferences:\(id)") }
    private static func ouvrir(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }

    static func etat(_ a: Autorisation) -> String {
        func ek(_ t: EKEntityType) -> String {
            switch EKEventStore.authorizationStatus(for: t) {
            case .fullAccess: tr("Accordée")
            case .notDetermined: tr("Pas encore demandée")
            default: tr("Refusée")
            }
        }
        return switch a {
        case .calendrier: ek(.event)
        case .rappels: ek(.reminder)
        case .automatisation: tr("Gérée app par app")
        }
    }
}
