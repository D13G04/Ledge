import CoreWLAN
import SwiftUI

extension DefinitionWidget {
    static let wifi = DefinitionWidget(
        id: "wifi", nom: tr("Wi-Fi"), categorie: .systeme, symbole: "wifi", couleur: .blue,
        resume: tr("Qualité du signal et vitesse de la liaison."), exemple: tr("Très bon"), periode: (30, 3), creer: MoteurWifi.init)
    static let heure = DefinitionWidget(
        id: "heure", nom: tr("Heure"), categorie: .systeme, symbole: "clock", couleur: .gray,
        resume: tr("Heure et date, utile si la barre des menus est masquée."), exemple: "14:30", periode: (60, 60), creer: MoteurHeure.init)
}

@Observable final class MoteurWifi: Moteur {
    private(set) var signal = 0
    private(set) var bruit = 0
    private(set) var vitesse = 0.0
    private(set) var canal: String?
    override func tic() {
        guard let i = CWWiFiClient.shared().interface() else { etat = .erreur(tr("Ce Mac n’a pas de Wi-Fi.")); return }
        guard i.powerOn() else { etat = .vide(tr("Désactivé")); return }
        signal = i.rssiValue(); bruit = i.noiseMeasurement(); vitesse = i.transmitRate()
        canal = i.wlanChannel().map { c in
            "\(c.channelNumber)" + (c.channelBand == .band2GHz ? tr(", \(Formats.nombre(2.4)) GHz") : c.channelBand == .band5GHz ? tr(", 5 GHz") : c.channelBand == .band6GHz ? tr(", 6 GHz") : "")
        }
        etat = signal == 0 ? .vide(tr("Déconnecté")) : .pret
    }
    private var qualite: String { switch signal { case (-55)...: tr("Très bon"); case (-67)...: tr("Bon"); case (-75)...: tr("wifi.moyen"); default: tr("Faible") } }
    override var description: String { tr("Wi-Fi : signal \(qualite.lowercased())") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [tr("Très bon"), tr("Faible")], legendes: [tr("Wi-Fi")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: qualite, legende: tr("Wi-Fi"))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if case .vide(let t) = etat { Text(t).foregroundStyle(.secondary) } else {
                Text(qualite).font(.system(size: 26, weight: .semibold))
                Ligne(titre: tr("Signal"), valeur: tr("\(signal) dBm"))
                Ligne(titre: tr("Bruit"), valeur: tr("\(bruit) dBm"))
                Ligne(titre: tr("Vitesse de liaison"), valeur: tr("\(Int(vitesse)) Mbit/s"))
                if let c = canal { Ligne(titre: tr("Canal"), valeur: c) }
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
    private func ecrire(_ s: Date.FormatStyle) -> String { date.formatted(s.locale(Langue.courante.locale)) }
    override var description: String { ecrire(.dateTime.weekday(.wide).day().month(.wide).hour().minute()) }
    override func compact() -> AnyView { AnyView(Compact(valeur: Formats.heure(date), legende: ecrire(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(Formats.heure(date)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
            Text(ecrire(.dateTime.weekday(.wide).day().month(.wide).year())).foregroundStyle(.secondary)
            Ligne(titre: tr("Semaine"), valeur: "\(Calendar(identifier: .iso8601).component(.weekOfYear, from: date))")
        })
    }
}
