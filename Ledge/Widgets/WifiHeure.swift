import CoreWLAN
import SwiftUI

extension DefinitionWidget {
    static let wifi = DefinitionWidget(
        id: "wifi", nom: "Wi-Fi", categorie: .systeme, symbole: "wifi", couleur: .blue,
        resume: "Qualité du signal et vitesse de la liaison.", exemple: "Très bon", periode: (30, 3), creer: MoteurWifi.init)
    static let heure = DefinitionWidget(
        id: "heure", nom: "Heure", categorie: .systeme, symbole: "clock", couleur: .gray,
        resume: "Heure et date, utile si la barre des menus est masquée.", exemple: "14:30", periode: (60, 60), creer: MoteurHeure.init)
}

@Observable final class MoteurWifi: Moteur {
    private(set) var signal = 0
    private(set) var bruit = 0
    private(set) var vitesse = 0.0
    private(set) var canal: String?
    override func tic() {
        guard let i = CWWiFiClient.shared().interface() else { etat = .erreur("Ce Mac n’a pas de Wi-Fi."); return }
        guard i.powerOn() else { etat = .vide("Désactivé"); return }
        signal = i.rssiValue(); bruit = i.noiseMeasurement(); vitesse = i.transmitRate()
        canal = i.wlanChannel().map { c in
            "\(c.channelNumber)" + (c.channelBand == .band2GHz ? ", 2,4 GHz" : c.channelBand == .band5GHz ? ", 5 GHz" : c.channelBand == .band6GHz ? ", 6 GHz" : "")
        }
        etat = signal == 0 ? .vide("Déconnecté") : .pret
    }
    private var qualite: String { switch signal { case (-55)...: "Très bon"; case (-67)...: "Bon"; case (-75)...: "Moyen"; default: "Faible" } }
    override var description: String { "Wi-Fi : signal \(qualite.lowercased())" }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["Très bon", "Faible"], legendes: ["Wi-Fi"]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: qualite, legende: "Wi-Fi")) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if case .vide(let t) = etat { Text(t).foregroundStyle(.secondary) } else {
                Text(qualite).font(.system(size: 26, weight: .semibold))
                Ligne(titre: "Signal", valeur: "\(signal) dBm")
                Ligne(titre: "Bruit", valeur: "\(bruit) dBm")
                Ligne(titre: "Vitesse de liaison", valeur: "\(Int(vitesse)) Mbit/s")
                if let c = canal { Ligne(titre: "Canal", valeur: c) }
                Text("macOS ne donne le nom du réseau qu’avec la localisation, que Ledge ne demande pas.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Button("Réglages Wi-Fi…") { ReglagesMac.page("com.apple.wifi-settings-extension") }
        })
    }
}

@Observable final class MoteurHeure: Moteur {
    private(set) var date = Date.now
    /// Réveil calé sur le changement de minute.
    override var periode: Double? { 60 - Date.now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60) + 0.05 }
    override func tic() { date = .now; etat = .pret; rythmer() }
    private func ecrire(_ s: Date.FormatStyle) -> String { date.formatted(s.locale(Formats.fr)) }
    override var description: String { ecrire(.dateTime.weekday(.wide).day().month(.wide).hour().minute()) }
    override func compact() -> AnyView { AnyView(Compact(valeur: Formats.heure(date), legende: ecrire(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(Formats.heure(date)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
            Text(ecrire(.dateTime.weekday(.wide).day().month(.wide).year())).foregroundStyle(.secondary)
            Ligne(titre: "Semaine", valeur: "\(Calendar(identifier: .iso8601).component(.weekOfYear, from: date))")
        })
    }
}
