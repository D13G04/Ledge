import IOKit
import SwiftUI

extension DefinitionWidget {
    static let coeurs = DefinitionWidget(
        id: "coeurs", nom: tr("Processeur par cœur"), categorie: .stats, symbole: "chart.bar", couleur: .blue,
        resume: tr("La charge de chaque cœur, côte à côte."), exemple: tr("14 cœurs"),
        periode: (4, 1.5), creer: MoteurCoeurs.init)
}

@Observable final class MoteurCoeurs: Moteur {
    private(set) var charges: [Double] = []
    private(set) var types: [Character?] = []
    @ObservationIgnored private var avant: [TicsProcesseur] = []

    override func demarrer() {
        types = Self.lireTypes()
        avant = SondeProcesseur.releverCoeurs() ?? []
        _ = Horloge.partagee.alarme(.now + 1) { [weak self] in self?.tic() }
    }
    override func tic() {
        guard let apres = SondeProcesseur.releverCoeurs() else { etat = .erreur(tr("Le système n’a pas donné la charge.")); return }
        defer { avant = apres }
        guard avant.count == apres.count, avant != apres else { return }
        charges = zip(avant, apres).map { ChargeProcesseur(avant: $0, apres: $1).total }
        etat = .pret
    }
    /// « E » pour économe, « P » pour performant, lu dans la description matérielle du Mac.
    private static func lireTypes() -> [Character?] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [] }
        defer { IOObjectRelease(cpus) }
        var it: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, "IODeviceTree", &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var l: [(Int, Character?)] = []
        while case let c = IOIteratorNext(it), c != 0 {
            let t = IORegistryEntryCreateCFProperty(c, "cluster-type" as CFString, nil, 0)?.takeRetainedValue() as? Data
            var nom = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(c, &nom)
            let n = Int(String(decoding: nom.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self).filter(\.isNumber)) ?? l.count
            l.append((n, t?.first.map { Character(UnicodeScalar($0)) }))
            IOObjectRelease(c)
        }
        return l.sorted { $0.0 < $1.0 }.map(\.1)
    }
    private func nom(_ i: Int) -> String {
        guard types.count == charges.count, let t = types[i] else { return tr("Cœur \(i + 1)") }
        return tr("Cœur \(i + 1), \(t == "E" ? tr("économe") : tr("performant"))")
    }
    override var description: String { tr("Processeur par cœur, le plus chargé à \(Formats.pourcent(charges.max() ?? 0))") }
    override func compact() -> AnyView { AnyView(Barres(valeurs: charges)) }
    override func panneau() -> AnyView {
        AnyView(VStack(spacing: 7) {
            ForEach(charges.indices, id: \.self) { i in
                HStack {
                    Text(self.nom(i)).font(.callout).foregroundStyle(.secondary).frame(width: 140, alignment: .leading)
                    Jauge(parts: [(self.charges[i], self.fiche.couleur)])
                    Text(Formats.pourcent(self.charges[i])).font(.callout).monospacedDigit().frame(width: 46, alignment: .trailing)
                }
            }
        })
    }
    private struct Barres: View {
        @Environment(\.tailleBarre) private var t
        @Environment(\.couleurWidget) private var couleur
        let valeurs: [Double]
        var body: some View {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(valeurs.indices, id: \.self) { i in
                    Capsule().fill(.primary.opacity(0.15)).frame(width: t * 0.09, height: t * 0.6)
                        .overlay(alignment: .bottom) { Capsule().fill(couleur ?? .primary).frame(height: max(2, t * 0.6 * valeurs[i])) }
                }
            }
            .padding(.leading, t * 0.14)
        }
    }
}
