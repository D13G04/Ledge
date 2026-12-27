import IOKit.ps
import SwiftUI

extension DefinitionWidget {
    static let batterie = DefinitionWidget(
        id: "batterie", nom: "Batterie", categorie: .stats, symbole: "battery.75percent",
        resume: "Niveau, temps restant et état de santé.", exemple: "73 %", creer: MoteurBatterie.init)
}

nonisolated struct ReleveBatterie: Equatable, Sendable {
    var niveau = 0.0, enCharge = false, chargee = false, surSecteur = false
    /// Minutes, ou nil tant que macOS calcule.
    var restant: Int?
    var cycles: Int?, puissance: Double?

    static func relever() -> ReleveBatterie? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for s in sources {
            guard let d = IOPSGetPowerSourceDescription(info, s)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let niveau = d[kIOPSCurrentCapacityKey] as? Int, let maxi = d[kIOPSMaxCapacityKey] as? Int, maxi > 0 else { continue }
            var r = ReleveBatterie()
            r.niveau = Double(niveau) / Double(maxi)
            r.enCharge = d[kIOPSIsChargingKey] as? Bool ?? false
            r.chargee = d[kIOPSIsChargedKey] as? Bool ?? false
            r.surSecteur = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let m = d[r.enCharge ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
            r.restant = m > 0 ? m : nil
            r.completer()
            return r
        }
        return nil
    }

    /// Détails lus dans le registre matériel ; chacun reste absent si le Mac ne le fournit pas.
    private mutating func completer() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        func v(_ cle: String) -> Any? { IORegistryEntryCreateCFProperty(service, cle as CFString, nil, 0)?.takeRetainedValue() }
        cycles = v("CycleCount") as? Int
        if let a = v("Amperage") as? Int64, let u = v("Voltage") as? Double { puissance = Double(a) * u / 1_000_000 }
    }
}

@Observable final class MoteurBatterie: Moteur {
    private(set) var releve = ReleveBatterie()
    /// Capacité maximale telle que macOS l'affiche, lue une fois à l'ouverture du panneau.
    private(set) var sante: String?
    @ObservationIgnored private var source: CFRunLoopSource?

    override func demarrer() {
        lire()
        // macOS prévient à chaque changement : aucun relevé périodique.
        let contexte = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ c in
            guard let c else { return }
            let m = Unmanaged<MoteurBatterie>.fromOpaque(c).takeUnretainedValue()
            MainActor.assumeIsolated { m.lire() }
        }, contexte)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }
    override func arreter() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
    }
    override func panneauChange() {
        guard panneauOuvert else { return }
        lire()
        guard sante == nil else { return }
        Task {
            let j = Commande.json(await Commande.lire("/usr/sbin/system_profiler", ["SPPowerDataType", "-json"]))
            for d in j?["SPPowerDataType"] as? [[String: Any]] ?? [] {
                if let h = d["sppower_battery_health_info"] as? [String: Any], let m = h["sppower_battery_health_maximum_capacity"] as? String {
                    sante = m.replacingOccurrences(of: "%", with: " %")
                }
            }
        }
    }
    override func tic() { lire() }

    private func lire() {
        guard let r = ReleveBatterie.relever() else { etat = .vide("Aucune"); return }
        releve = r; etat = .pret
    }

    private var symbole: String {
        if releve.surSecteur { return "battery.100percent.bolt" }
        return switch releve.niveau { case ..<0.13: "battery.0percent"; case ..<0.38: "battery.25percent"; case ..<0.63: "battery.50percent"; case ..<0.88: "battery.75percent"; default: "battery.100percent" }
    }
    private var statut: String {
        if releve.chargee { return "Chargée" }
        if releve.enCharge { return releve.restant.map { "Pleine dans \(Formats.duree(Double($0) * 60))" } ?? "En charge" }
        if releve.surSecteur { return "Sur secteur, charge en pause" }
        return releve.restant.map { "Encore \(Formats.duree(Double($0) * 60))" } ?? "Temps restant en calcul"
    }
    override var description: String { "Batterie : \(Formats.pourcent(releve.niveau)). \(statut)" }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["100 %"], legendes: ["Batterie"], symboles: ["battery.100percent", "battery.100percent.bolt"]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: symbole, valeur: Formats.pourcent(releve.niveau), legende: "Batterie",
                        teinte: releve.niveau < 0.15 && !releve.surSecteur ? .red : nil))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurBatterie
        var body: some View {
            let r = m.releve
            VStack(alignment: .leading, spacing: 8) {
                if case .vide = m.etat { Text("Ce Mac n’a pas de batterie.").foregroundStyle(.secondary) } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Formats.pourcent(r.niveau)).font(.system(size: 30, weight: .semibold)).monospacedDigit()
                        Text(m.statut).foregroundStyle(.secondary)
                    }
                    Jauge(parts: [(r.niveau, r.niveau < 0.15 ? .red : .green)])
                    Ligne(titre: "Alimentation", valeur: r.surSecteur ? "Secteur" : "Batterie")
                    if let p = r.puissance, abs(p) > 0.05 { Ligne(titre: p >= 0 ? "Puissance de charge" : "Consommation", valeur: "\(Formats.nombre(abs(p))) W") }
                    if let s = m.sante { Ligne(titre: "Capacité maximale", valeur: s) }
                    if let c = r.cycles { Ligne(titre: "Cycles", valeur: "\(c)") }
                }
            }
        }
    }
}
