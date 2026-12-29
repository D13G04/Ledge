import SwiftUI
import SystemConfiguration

extension DefinitionWidget {
    static let reseau = DefinitionWidget(
        id: "reseau", nom: tr("Réseau"), categorie: .stats, symbole: "arrow.up.arrow.down", couleur: .blue,
        resume: tr("Débit reçu et envoyé en direct."), exemple: "↓ \(Formats.debit(1_200_000))",
        periode: (4, 1.5), creer: MoteurReseau.init)
}

nonisolated struct ReleveReseau: Equatable, Sendable {
    var recus: UInt64 = 0, envoyes: UInt64 = 0

    /// Additionne les interfaces physiques (Wi-Fi, Ethernet). Les tunnels VPN repassent par elles : les compter doublerait le débit.
    static func relever() -> ReleveReseau? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var taille = 0
        guard sysctl(&mib, 6, nil, &taille, nil, 0) == 0 else { return nil }
        var tampon = [UInt8](repeating: 0, count: taille)
        guard sysctl(&mib, 6, &tampon, &taille, nil, 0) == 0 else { return nil }
        var r = ReleveReseau()
        tampon.withUnsafeBytes { b in
            var i = 0
            while i + MemoryLayout<if_msghdr>.size <= taille {
                let h = b.loadUnaligned(fromByteOffset: i, as: if_msghdr.self)
                guard h.ifm_msglen > 0 else { break }
                if Int32(h.ifm_type) == RTM_IFINFO2, i + MemoryLayout<if_msghdr2>.size <= taille {
                    let h2 = b.loadUnaligned(fromByteOffset: i, as: if_msghdr2.self)
                    var nom = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(h2.ifm_index), &nom) != nil, nom[0] == 101, nom[1] == 110 { // « en »
                        r.recus += h2.ifm_data.ifi_ibytes; r.envoyes += h2.ifm_data.ifi_obytes
                    }
                }
                i += Int(h.ifm_msglen)
            }
        }
        return r
    }

    /// Interface principale et son adresse locale.
    static func principale() -> (nom: String, adresse: String?)? {
        guard let d = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
              let nom = d["PrimaryInterface"] as? String else { return nil }
        var liste: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&liste) == 0 else { return (nom, nil) }
        defer { freeifaddrs(liste) }
        var p = liste
        while let a = p?.pointee {
            if let s = a.ifa_addr, s.pointee.sa_family == UInt8(AF_INET), String(cString: a.ifa_name) == nom {
                var h = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(s, socklen_t(s.pointee.sa_len), &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST)
                return (nom, String(decoding: h.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self))
            }
            p = a.ifa_next
        }
        return (nom, nil)
    }
}

@Observable final class MoteurReseau: Moteur {
    private(set) var recu = 0.0
    private(set) var envoye = 0.0
    private(set) var histoRecu: [Double] = []
    private(set) var histoEnvoye: [Double] = []
    private(set) var totalRecu: UInt64 = 0
    private(set) var totalEnvoye: UInt64 = 0
    private(set) var liaison: (nom: String, adresse: String?)?
    @ObservationIgnored private var avant: (r: ReleveReseau, t: Date)?

    override func demarrer() { _ = Horloge.partagee.alarme(.now + 1.2) { [weak self] in self?.tic() } }
    override func tic() {
        guard let r = ReleveReseau.relever() else { etat = .erreur(tr("Le système n’a pas donné les compteurs réseau.")); return }
        let t = Date.now
        defer { avant = (r, t) }
        guard let a = avant, t.timeIntervalSince(a.t) > 0.5 else { return }
        let s = t.timeIntervalSince(a.t)
        recu = Calculs.debit(avant: a.r.recus, apres: r.recus, secondes: s)
        envoye = Calculs.debit(avant: a.r.envoyes, apres: r.envoyes, secondes: s)
        if r.recus >= a.r.recus { totalRecu += r.recus - a.r.recus }
        if r.envoyes >= a.r.envoyes { totalEnvoye += r.envoyes - a.r.envoyes }
        histoRecu.pousser(recu); histoEnvoye.pousser(envoye)
        if panneauOuvert { liaison = ReleveReseau.principale() }
        etat = .pret
    }
    override func panneauChange() { if panneauOuvert { liaison = ReleveReseau.principale() } }
    override var description: String { tr("Réseau : reçu \(Formats.debit(recu)), envoyé \(Formats.debit(envoye))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["↓ \(Formats.debit(888e6))"], legendes: ["↑ \(Formats.debit(888e6))"]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: "↓ \(Formats.debit(recu))", legende: "↑ \(Formats.debit(envoye))"))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurReseau
        var body: some View {
            let haut = max(m.histoRecu.max() ?? 0, m.histoEnvoye.max() ?? 0, 100_000)
            VStack(alignment: .leading, spacing: 8) {
                Ligne(titre: tr("Reçu"), valeur: Formats.debit(m.recu), couleur: .blue)
                Courbe(valeurs: m.histoRecu, maximum: haut, couleur: .blue)
                Ligne(titre: tr("Envoyé"), valeur: Formats.debit(m.envoye), couleur: .orange)
                Courbe(valeurs: m.histoEnvoye, maximum: haut, couleur: .orange)
                Divider()
                Ligne(titre: tr("Depuis l’ajout du widget"), valeur: "↓ \(Formats.disque(Int64(m.totalRecu)))  ↑ \(Formats.disque(Int64(m.totalEnvoye)))")
                if let l = m.liaison { Ligne(titre: tr("Adresse locale (\(l.nom))"), valeur: l.adresse ?? tr("Aucune")) }
                else { Text("Pas de connexion au réseau").font(.callout).foregroundStyle(.secondary) }
            }
        }
    }
}
