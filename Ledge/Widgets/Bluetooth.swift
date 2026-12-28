import SwiftUI

extension DefinitionWidget {
    static let accessoires = DefinitionWidget(
        id: "accessoires", nom: "Batterie des accessoires", categorie: .stats, symbole: "airpods", couleur: .green,
        resume: "Niveau des écouteurs, claviers et souris connectés.", exemple: "82 %",
        periode: (600, 60), creer: MoteurAccessoires.init)
    static let bluetooth = DefinitionWidget(
        id: "bluetooth", nom: "Bluetooth", categorie: .systeme, symbole: "dot.radiowaves.left.and.right", couleur: .blue,
        resume: "État du Bluetooth et appareils connectés.", exemple: "Activé",
        periode: (300, 30), creer: MoteurBluetooth.init)
}

nonisolated struct Accessoire: Identifiable, Equatable, Sendable {
    let nom: String, genre: String?, niveaux: [Niveau]
    struct Niveau: Equatable, Sendable { let titre: String, part: Double }
    var id: String { nom }
    var plusBas: Double? { niveaux.map(\.part).min() }
    var symbole: String {
        switch genre?.lowercased() ?? "" {
        case let g where g.contains("headphone") || g.contains("headset"): "headphones"
        case let g where g.contains("mouse"): "computermouse"
        case let g where g.contains("keyboard"): "keyboard"
        case let g where g.contains("gamepad"): "gamecontroller"
        case let g where g.contains("speaker"): "hifispeaker"
        default: "dot.radiowaves.left.and.right"
        }
    }

    /// Outil d'inventaire de macOS : aucune autorisation Bluetooth nécessaire.
    static func lire() async -> (actif: Bool, connectes: [Accessoire])? {
        guard let j = Commande.json(await Commande.lire("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"])),
              let r = (j["SPBluetoothDataType"] as? [[String: Any]])?.first else { return nil }
        let actif = (r["controller_properties"] as? [String: Any])?["controller_state"] as? String == "attrib_on"
        return (actif, (r["device_connected"] as? [[String: Any]] ?? []).flatMap { $0 }.map { nom, v in
            let d = v as? [String: Any] ?? [:]
            let cles = [("device_batteryLevelMain", "Batterie"), ("device_batteryLevel", "Batterie"), ("device_batteryLevelLeft", "Gauche"),
                        ("device_batteryLevelRight", "Droite"), ("device_batteryLevelCase", "Boîtier")]
            return Accessoire(nom: nom, genre: d["device_minorType"] as? String, niveaux: cles.compactMap { c, t in
                (d[c] as? String).flatMap { Double($0.filter(\.isNumber)) }.map { Niveau(titre: t, part: $0 / 100) }
            })
        }.sorted { $0.nom < $1.nom })
    }
}

@Observable class MoteurListeBluetooth: Moteur {
    private(set) var actif = false
    private(set) var appareils: [Accessoire] = []
    override func panneauChange() { if panneauOuvert { tic() } }
    override func tic() {
        Task {
            guard let r = await Accessoire.lire() else { etat = .erreur("L’état du Bluetooth n’a pas pu être lu."); return }
            actif = r.actif; appareils = r.connectes; ranger()
        }
    }
    func ranger() { etat = .pret }
}

@Observable final class MoteurAccessoires: MoteurListeBluetooth {
    private var avecBatterie: [Accessoire] { appareils.filter { !$0.niveaux.isEmpty } }
    override func ranger() { etat = avecBatterie.isEmpty ? .vide("Aucun") : .pret }
    override var description: String { avecBatterie.map { "\($0.nom) : \(Formats.pourcent($0.plusBas ?? 0))" }.joined(separator: ", ").siVide("Aucun accessoire connecté") }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["100 %"], legendes: [Gabarit.titre]) }
    override func compact() -> AnyView {
        guard let a = avecBatterie.min(by: { $0.plusBas! < $1.plusBas! }) else { return AnyView(EmptyView()) }
        return AnyView(Compact(symbole: a.symbole, valeur: Formats.pourcent(a.plusBas!), legende: a.nom, teinte: a.plusBas! < 0.15 ? .red : nil, jauge: a.plusBas!))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            if avecBatterie.isEmpty { Text("Aucun accessoire connecté n’indique sa batterie.").foregroundStyle(.secondary) }
            ForEach(avecBatterie) { a in
                Label(a.nom, systemImage: a.symbole)
                ForEach(a.niveaux, id: \.titre) { n in Ligne(titre: n.titre, valeur: Formats.pourcent(n.part)); Jauge(parts: [(n.part, n.part < 0.15 ? .red : .green)]) }
            }
        })
    }
}

@Observable final class MoteurBluetooth: MoteurListeBluetooth {
    override var description: String { actif ? "Bluetooth activé, \(appareils.count) appareils connectés" : "Bluetooth désactivé" }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["Désactivé", "8 appareils"], legendes: ["Bluetooth"]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: !actif ? "Désactivé" : appareils.isEmpty ? "Activé" : appareils.count == 1 ? "1 appareil" : "\(appareils.count) appareils", legende: "Bluetooth"))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            Text(actif ? (appareils.isEmpty ? "Activé, aucun appareil connecté" : "Appareils connectés") : "Désactivé").foregroundStyle(.secondary)
            ForEach(appareils) { Label($0.nom, systemImage: $0.symbole) }
            Button("Réglages Bluetooth…") { ReglagesMac.page("com.apple.BluetoothSettings") }
        })
    }
}

extension String { func siVide(_ s: String) -> String { isEmpty ? s : self } }
