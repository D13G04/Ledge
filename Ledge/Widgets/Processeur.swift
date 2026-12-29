import SwiftUI

extension DefinitionWidget {
    static let processeur = DefinitionWidget(
        id: "processeur", nom: tr("Processeur"), categorie: .stats, symbole: "cpu", couleur: .blue,
        resume: tr("Charge totale du processeur et son évolution."), exemple: Formats.pourcent(0.12),
        periode: (4, 1.5), creer: MoteurProcesseur.init)
}

/// Compteurs du noyau, un relevé par cœur.
nonisolated enum SondeProcesseur {
    static func releverCoeurs() -> [TicsProcesseur]? {
        var nombre: natural_t = 0, info: processor_info_array_t?, taille: mach_msg_type_number_t = 0
        let hote = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, hote) }
        guard host_processor_info(hote, PROCESSOR_CPU_LOAD_INFO, &nombre, &info, &taille) == KERN_SUCCESS, let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(taille) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        return (0..<Int(nombre)).map { c in
            func v(_ e: Int32) -> UInt64 { UInt64(UInt32(bitPattern: info[c * Int(CPU_STATE_MAX) + Int(e)])) }
            return TicsProcesseur(utilisateur: v(CPU_STATE_USER), systeme: v(CPU_STATE_SYSTEM), inactif: v(CPU_STATE_IDLE), nice: v(CPU_STATE_NICE))
        }
    }
    static func entier(_ nom: String) -> Int? {
        var v = 0, t = MemoryLayout<Int>.size
        return sysctlbyname(nom, &v, &t, nil, 0) == 0 ? v : nil
    }
    static func texte(_ nom: String) -> String? {
        var t = 0
        guard sysctlbyname(nom, nil, &t, nil, 0) == 0, t > 1 else { return nil }
        var tampon = [UInt8](repeating: 0, count: t)
        guard sysctlbyname(nom, &tampon, &t, nil, 0) == 0 else { return nil }
        return String(decoding: tampon.prefix { $0 != 0 }, as: UTF8.self)
    }
    static func chargeMoyenne() -> [Double] {
        var l = [0.0, 0.0, 0.0]
        return getloadavg(&l, 3) == 3 ? l : []
    }
}

@Observable final class MoteurProcesseur: Moteur {
    private(set) var charge = ChargeProcesseur()
    private(set) var historique: [Double] = []
    @ObservationIgnored private var avant: [TicsProcesseur] = []

    override func demarrer() {
        avant = SondeProcesseur.releverCoeurs() ?? []
        // Premier vrai chiffre dès une seconde, sans attendre le rythme normal.
        _ = Horloge.partagee.alarme(.now + 1) { [weak self] in self?.tic() }
    }
    override func tic() {
        guard let apres = SondeProcesseur.releverCoeurs() else { etat = .erreur(tr("Le système n’a pas donné la charge.")); return }
        defer { avant = apres }
        guard avant.count == apres.count, avant != apres else { return }
        charge = .moyenne(zip(avant, apres).map { ChargeProcesseur(avant: $0, apres: $1) })
        historique.pousser(charge.total)
        etat = .pret
    }
    override var description: String { tr("Processeur : \(Formats.pourcent(charge.total))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Formats.pourcent(1)], legendes: [tr("Processeur")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: Formats.pourcent(charge.total), legende: tr("Processeur"), jauge: charge.total))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurProcesseur
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(Formats.pourcent(m.charge.total)).font(.system(size: 30, weight: .semibold)).monospacedDigit()
                Courbe(valeurs: m.historique, maximum: 1)
                Ligne(titre: "Apps", valeur: Formats.pourcent(m.charge.utilisateur))
                Ligne(titre: tr("Système"), valeur: Formats.pourcent(m.charge.systeme))
                let l = SondeProcesseur.chargeMoyenne()
                if l.count == 3 {
                    Ligne(titre: tr("Charge 1, 5 et 15 min"), valeur: l.map { String(format: "%.1f", $0) }.joined(separator: "  "))
                }
                Divider()
                Text([SondeProcesseur.texte("machdep.cpu.brand_string"), tr("\(ProcessInfo.processInfo.processorCount) cœurs")].compactMap(\.self).joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
