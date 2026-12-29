import SwiftUI

extension DefinitionWidget {
    static let gourmandes = DefinitionWidget(
        id: "gourmandes", nom: tr("Apps gourmandes"), categorie: .stats, symbole: "flame", couleur: .orange,
        resume: tr("Les apps qui utilisent le plus le processeur et la mémoire."), exemple: "Safari",
        periode: (10, 3), creer: MoteurGourmandes.init)
}

nonisolated struct UsageApp: Identifiable, Equatable, Sendable {
    var id: String { nom }
    let nom: String
    var processeur: Double, memoire: UInt64
}

/// Relève les processus de l'utilisateur. Ceux du système ne sont pas lisibles sans droits d'administrateur.
actor SondeProcessus {
    private var avant: [pid_t: UInt64] = [:]
    private var noms: [pid_t: String] = [:]
    private var date: UInt64 = 0

    func relever() -> [UsageApp] {
        var pids = [pid_t](repeating: 0, count: 4096)
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard n > 0 else { return [] }
        let maintenant = mach_absolute_time()
        let ecart = Double(maintenant - date)
        var temps: [pid_t: UInt64] = [:], apps: [String: UsageApp] = [:]
        for pid in pids.prefix(n) where pid > 0 {
            var i = rusage_info_v2()
            let ok = withUnsafeMutablePointer(to: &i) { p in
                p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) == 0 }
            }
            guard ok else { continue }
            let t = i.ri_user_time + i.ri_system_time   // en unités de mach_absolute_time
            temps[pid] = t
            let nom = noms[pid] ?? Self.nom(pid)
            noms[pid] = nom
            var a = apps[nom] ?? UsageApp(nom: nom, processeur: 0, memoire: 0)
            if date > 0, let v = avant[pid], t >= v { a.processeur += Double(t - v) / ecart }
            a.memoire += i.ri_phys_footprint
            apps[nom] = a
        }
        let premier = date == 0
        avant = temps; date = maintenant
        noms = noms.filter { temps[$0.key] != nil }
        return premier ? [] : Array(apps.values)
    }
    /// Regroupe les processus auxiliaires sous leur app.
    private static func nom(_ pid: pid_t) -> String {
        var t = [UInt8](repeating: 0, count: 4096)
        let n = proc_pidpath(pid, &t, UInt32(t.count))
        guard n > 0 else { return tr("Processus \(pid)") }
        let parties = String(decoding: t.prefix(Int(n)), as: UTF8.self).split(separator: "/")
        let app = parties.first { $0.hasSuffix(".app") }
        return app.map { String($0.dropLast(4)) } ?? String(parties.last ?? "")
    }
}

@Observable final class MoteurGourmandes: Moteur {
    private(set) var parProcesseur: [UsageApp] = []
    private(set) var parMemoire: [UsageApp] = []
    @ObservationIgnored private let sonde = SondeProcessus()

    override func demarrer() { _ = Horloge.partagee.alarme(.now + 2) { [weak self] in self?.tic() } }
    override func tic() {
        Task {
            let l = await sonde.relever()
            guard !l.isEmpty else { return }
            parProcesseur = Array(l.sorted { $0.processeur > $1.processeur }.prefix(5))
            parMemoire = Array(l.sorted { $0.memoire > $1.memoire }.prefix(5))
            etat = .pret
        }
    }
    override var description: String { parProcesseur.first.map { tr("La plus gourmande : \($0.nom), \(Formats.pourcent($0.processeur))") } ?? fiche.nom }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Gabarit.titre]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: parProcesseur.first?.nom ?? "—", legende: parProcesseur.first.map { Formats.pourcent($0.processeur) }))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text("Processeur").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(parProcesseur) { Ligne(titre: $0.nom, valeur: Formats.pourcent($0.processeur)) }
            Divider()
            Text("Mémoire").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(parMemoire) { Ligne(titre: $0.nom, valeur: Formats.memoire($0.memoire)) }
            Text("100 % correspond à un cœur entier. Les processus du système ne sont pas comptés.").font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        })
    }
}
