import SwiftUI

extension DefinitionWidget {
    static let memoire = DefinitionWidget(
        id: "memoire", nom: tr("Mémoire"), categorie: .stats, symbole: "memorychip", couleur: .indigo,
        resume: tr("Mémoire utilisée, compressée et fichier d’échange."), exemple: Formats.pourcent(0.61),
        periode: (5, 2),
        options: [OptionWidget(id: "unite", titre: tr("Afficher"), genre: .choix([("pourcent", tr("Pourcentage")), ("go", tr("Gigaoctets"))], "pourcent"))],
        creer: MoteurMemoire.init)
}

/// Même découpage que le Moniteur d'activité.
nonisolated struct ReleveMemoire: Equatable, Sendable {
    var totale: UInt64 = 0, apps: UInt64 = 0, residente: UInt64 = 0, compressee: UInt64 = 0, cache: UInt64 = 0, echange: UInt64 = 0
    var utilisee: UInt64 { apps + residente + compressee }
    var part: Double { totale > 0 ? Double(utilisee) / Double(totale) : 0 }

    static func relever() -> ReleveMemoire? {
        var s = vm_statistics64()
        var n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let hote = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, hote) }
        let r = withUnsafeMutablePointer(to: &s) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(hote, HOST_VM_INFO64, $0, &n) }
        }
        guard r == KERN_SUCCESS else { return nil }
        let page = UInt64(getpagesize())
        var e = xsw_usage(), t = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &e, &t, nil, 0)
        let interne = UInt64(s.internal_page_count), purgeable = UInt64(s.purgeable_count)
        return ReleveMemoire(totale: ProcessInfo.processInfo.physicalMemory,
                             apps: (interne > purgeable ? interne - purgeable : 0) * page,
                             residente: UInt64(s.wire_count) * page,
                             compressee: UInt64(s.compressor_page_count) * page,
                             cache: (UInt64(s.external_page_count) + purgeable) * page,
                             echange: e.xsu_used)
    }
}

@Observable final class MoteurMemoire: Moteur {
    private(set) var releve = ReleveMemoire()
    private(set) var historique: [Double] = []
    private(set) var pression = 1

    override func tic() {
        guard let r = ReleveMemoire.relever() else { etat = .erreur(tr("Le système n’a pas donné l’état de la mémoire.")); return }
        releve = r
        historique.pousser(r.part)
        var p: Int32 = 1, t = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &p, &t, nil, 0) == 0 { pression = Int(p) }
        etat = .pret
    }
    private var textePression: String { pression >= 4 ? tr("Critique") : pression >= 2 ? tr("Élevée") : tr("Normale") }
    private var teinte: Color? { pression >= 4 ? .red : pression >= 2 ? .orange : nil }
    private var valeur: String { choix("unite") == "go" ? Formats.memoire(releve.utilisee) : Formats.pourcent(releve.part) }
    override var description: String { tr("Mémoire : \(Formats.memoire(releve.utilisee)) sur \(Formats.memoire(releve.totale))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: choix("unite") == "go" ? [Formats.memoire(95_348_273_971), Formats.memoire(1023 << 20)] : [Formats.pourcent(1)], legendes: [tr("Mémoire")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: valeur, legende: tr("Mémoire"), teinte: teinte, jauge: releve.part)) }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurMemoire
        var body: some View {
            let r = m.releve, t = Double(max(r.totale, 1))
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Formats.memoire(r.utilisee)).font(.system(size: 30, weight: .semibold)).monospacedDigit()
                    Text("sur \(Formats.memoire(r.totale))").foregroundStyle(.secondary)
                }
                Jauge(parts: [(Double(r.apps) / t, .blue), (Double(r.residente) / t, .orange), (Double(r.compressee) / t, .purple)])
                Ligne(titre: "Apps", valeur: Formats.memoire(r.apps), couleur: .blue)
                Ligne(titre: tr("Réservée au système"), valeur: Formats.memoire(r.residente), couleur: .orange)
                Ligne(titre: tr("Compressée"), valeur: Formats.memoire(r.compressee), couleur: .purple)
                Ligne(titre: tr("Fichiers en cache"), valeur: Formats.memoire(r.cache))
                Divider()
                Ligne(titre: tr("Fichier d’échange"), valeur: Formats.memoire(r.echange))
                Ligne(titre: tr("Pression"), valeur: m.textePression)
                Courbe(valeurs: m.historique, maximum: 1)
            }
        }
    }
}
