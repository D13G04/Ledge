import IOKit
import SwiftUI

extension DefinitionWidget {
    static let disque = DefinitionWidget(
        id: "disque", nom: tr("Disque"), categorie: .stats, symbole: "internaldrive", couleur: .gray,
        resume: tr("Espace libre du disque de démarrage et activité."), exemple: Formats.disque(235_000_000_000),
        periode: (60, 2), creer: MoteurDisque.init)
}

@Observable final class MoteurDisque: Moteur {
    private(set) var libre: Int64 = 0
    private(set) var total: Int64 = 0
    /// Partie de l'espace libre que macOS libère à la demande (caches, copies locales).
    private(set) var recuperable: Int64 = 0
    private(set) var lecture = 0.0
    private(set) var ecriture = 0.0
    @ObservationIgnored private var avant: (l: UInt64, e: UInt64, t: Date)?

    override func tic() {
        // Même valeur que le Finder : elle compte l'espace que macOS peut libérer.
        guard let v = try? URL(filePath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey]),
              let l = v.volumeAvailableCapacityForImportantUsage, let t = v.volumeTotalCapacity else {
            etat = .erreur(tr("L’espace du disque n’a pas pu être lu.")); return
        }
        libre = l; recuperable = max(0, l - Int64(v.volumeAvailableCapacity ?? Int(l))); total = Int64(t); etat = .pret
        guard panneauOuvert, let (a, b) = Self.octets() else { avant = nil; return }
        if let p = avant {
            let s = Date.now.timeIntervalSince(p.t)
            guard s > 0.5 else { return }
            lecture = Calculs.debit(avant: p.l, apres: a, secondes: s)
            ecriture = Calculs.debit(avant: p.e, apres: b, secondes: s)
        }
        avant = (a, b, .now)
    }
    override func panneauChange() { if panneauOuvert { lecture = 0; ecriture = 0; tic() } }

    /// Octets lus et écrits depuis le démarrage, tous disques physiques confondus.
    private static func octets() -> (UInt64, UInt64)? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        var l: UInt64 = 0, e: UInt64 = 0
        while case let s = IOIteratorNext(it), s != 0 {
            if let d = IORegistryEntryCreateCFProperty(s, "Statistics" as CFString, nil, 0)?.takeRetainedValue() as? [String: Any] {
                l += (d["Bytes (Read)"] as? UInt64) ?? 0; e += (d["Bytes (Write)"] as? UInt64) ?? 0
            }
            IOObjectRelease(s)
        }
        return (l, e)
    }

    override var description: String { tr("Disque : \(Formats.disque(libre)) libres sur \(Formats.disque(total))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Formats.disque(88_800_000_000), Formats.disque(888_000_000_000)], legendes: [tr("Libres")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: Formats.disque(libre), legende: tr("Libres"),
                        teinte: total > 0 && Double(libre) / Double(total) < 0.05 ? .orange : nil, jauge: total > 0 ? 1 - Double(libre) / Double(total) : nil))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurDisque
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Formats.disque(m.libre)).font(.system(size: 30, weight: .semibold)).monospacedDigit()
                    Text("libres sur \(Formats.disque(m.total))").foregroundStyle(.secondary)
                }
                Jauge(parts: [(Double(m.total - m.libre) / Double(max(m.total, 1)), .blue)])
                Ligne(titre: tr("Utilisé"), valeur: Formats.disque(m.total - m.libre), couleur: .blue)
                if m.recuperable > 0 { Ligne(titre: tr("Libres dont récupérables"), valeur: Formats.disque(m.recuperable)) }
                Divider()
                Ligne(titre: tr("Lecture"), valeur: Formats.debit(m.lecture))
                Ligne(titre: tr("Écriture"), valeur: Formats.debit(m.ecriture))
                Button("Gérer le stockage…") {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") { NSWorkspace.shared.open(u) }
                }
            }
        }
    }
}
