import SwiftUI

extension DefinitionWidget {
    static let meteo = DefinitionWidget(
        id: "meteo", nom: tr("Météo"), categorie: .organisation, symbole: "cloud.sun", couleur: .blue,
        resume: tr("Temps actuel et prévisions pour la ville choisie."), exemple: "4°",
        periode: (300, 300), creer: MoteurMeteo.init)
}

/// Base des widgets liés à une ville : choix du lieu et rythme des requêtes.
@Observable class MoteurLieu: Moteur {
    private(set) var miseAJour: Date?
    @ObservationIgnored private var essai: Date?
    @ObservationIgnored private var enCours: Task<Void, Never>?

    var lieu: Lieu {
        guard let n = options["ville"]?.texte, let a = options["latitude"]?.nombre, let o = options["longitude"]?.nombre else { return .lausanne }
        return Lieu(nom: n, latitude: a, longitude: o, region: options["region"]?.texte)
    }
    func choisir(_ l: Lieu) {
        enregistrerOptions(["ville": .texte(l.nom), "region": .texte(l.region ?? ""), "latitude": .nombre(l.latitude), "longitude": .nombre(l.longitude)])
    }
    /// À redéfinir : lit et range les données.
    func charger(_ l: Lieu) async throws {}

    override func arreter() { enCours?.cancel() }
    override func activer() { essai = nil }
    override func optionsChangees() { miseAJour = nil; essai = nil; enCours?.cancel(); enCours = nil; etat = .chargement; tic() }
    /// Une requête par demi-heure au plus, ou cinq minutes après un échec.
    override func tic() {
        if let m = miseAJour, Date.now.timeIntervalSince(m) < 1750 { return }
        if let e = essai, Date.now.timeIntervalSince(e) < 240 { return }
        essai = .now
        let l = lieu
        enCours?.cancel()
        enCours = Task {
            do {
                try await charger(l)
                guard !Task.isCancelled else { return }
                miseAJour = .now; etat = .pret
            } catch {
                guard !Task.isCancelled else { return }
                // Des données de moins de trois heures restent utiles.
                if let m = miseAJour, Date.now.timeIntervalSince(m) < 3 * 3600 { return }
                miseAJour = nil
                etat = .erreur(tr("Les données n’ont pas pu être chargées. Vérifie la connexion à Internet."))
            }
        }
    }
}

@Observable final class MoteurMeteo: MoteurLieu {
    private(set) var p: Previsions?
    override func charger(_ l: Lieu) async throws {
        let r = try await Internet.lire(Previsions.self, Previsions.url(l))
        if !Task.isCancelled { p = r }
    }
    private func degres(_ t: Double) -> String { "\(Int(t.rounded()))°" }
    override var description: String {
        p.map { tr("\(lieu.nom) : \(degres($0.current.temperature_2m)), \(CodeMeteo.texte($0.current.weather_code).lowercased())") } ?? tr("Météo")
    }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["-88°"], legendes: [lieu.nom]) }
    override func compact() -> AnyView {
        guard let c = p?.current else { return AnyView(EmptyView()) }
        return AnyView(Compact(symbole: CodeMeteo.symbole(c.weather_code, jour: c.is_day == 1), valeur: degres(c.temperature_2m), legende: lieu.nom))
    }
    override func panneau() -> AnyView { AnyView(Panneau(m: self)) }

    private struct Panneau: View {
        let m: MoteurMeteo
        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                ChoixVille(m: m)
                if let p = m.p {
                    let fuseau = TimeZone(secondsFromGMT: p.utc_offset_seconds) ?? .current
                    HStack(spacing: 12) {
                        Image(systemName: CodeMeteo.symbole(p.current.weather_code, jour: p.current.is_day == 1)).font(.system(size: 28)).foregroundStyle(.secondary)
                        Text(m.degres(p.current.temperature_2m)).font(.system(size: 30, weight: .semibold)).monospacedDigit()
                        VStack(alignment: .leading) {
                            Text(CodeMeteo.texte(p.current.weather_code))
                            Text("Ressenti \(m.degres(p.current.apparent_temperature)), vent \(Int(p.current.wind_speed_10m.rounded())) km/h").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach(p.prochainesHeures(6), id: \.self) { i in
                            VStack(spacing: 4) {
                                Text(Self.heure(p.hourly.time[i], fuseau)).font(.caption).foregroundStyle(.secondary)
                                Image(systemName: CodeMeteo.symbole(p.hourly.weather_code[i])).frame(height: 16)
                                Text(m.degres(p.hourly.temperature_2m[i])).font(.callout).monospacedDigit()
                                Text(p.hourly.precipitation_probability[i].map { $0 >= 10 ? Formats.pourcent($0 / 100) : " " } ?? " ").font(.caption2).foregroundStyle(.blue)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    Divider()
                    ForEach(p.daily.time.indices.dropFirst().prefix(4), id: \.self) { i in
                        HStack {
                            Text(Self.jour(p.daily.time[i], fuseau)).frame(width: 80, alignment: .leading)
                            Image(systemName: CodeMeteo.symbole(p.daily.weather_code[i])).frame(width: 24).foregroundStyle(.secondary)
                            Spacer()
                            Text(m.degres(p.daily.temperature_2m_min[i])).foregroundStyle(.secondary)
                            Text(m.degres(p.daily.temperature_2m_max[i])).frame(width: 34, alignment: .trailing)
                        }.font(.callout).monospacedDigit()
                    }
                }
                if let d = m.miseAJour { Text("Open-Meteo, mis à jour à \(Formats.heure(d))").font(.caption2).foregroundStyle(.secondary) }
            }
        }
        static func heure(_ t: Double, _ f: TimeZone) -> String { format(Langue.courante == .francais ? "HH 'h'" : nil, t, f) }
        static func jour(_ t: Double, _ f: TimeZone) -> String { format("EEEE", t, f).capitalized }
        private static func format(_ m: String?, _ t: Double, _ f: TimeZone) -> String {
            let d = DateFormatter(); d.locale = Langue.courante.locale; d.timeZone = f
            // « j » : l’heure seule, « 3 PM » ou « 15 » selon les réglages du Mac.
            if let m { d.dateFormat = m } else { d.setLocalizedDateFormatFromTemplate("j") }
            return d.string(from: Date(timeIntervalSince1970: t))
        }
    }
}

/// Ligne de la ville avec recherche.
struct ChoixVille: View {
    let m: MoteurLieu
    @State private var ouvert = false
    @State private var texte = ""
    @State private var resultats: [Lieu]?
    @State private var echec = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { ouvert.toggle() } label: {
                HStack(spacing: 4) { Text(m.lieu.nom); Image(systemName: "chevron.down").font(.caption2).rotationEffect(.degrees(ouvert ? 180 : 0)) }
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Changer de ville, actuellement \(m.lieu.nom)")
            if ouvert {
                TextField("Chercher une ville, puis Entrée", text: $texte).textFieldStyle(.roundedBorder).onSubmit {
                    Task {
                        do { resultats = try await Internet.chercherVille(texte); echec = false } catch { echec = true }
                    }
                }
                if echec { Text("Recherche impossible sans connexion.").font(.caption).foregroundStyle(.secondary) }
                if resultats?.isEmpty == true { Text("Aucune ville trouvée.").font(.caption).foregroundStyle(.secondary) }
                ForEach(resultats ?? []) { l in
                    Button { m.choisir(l); ouvert = false } label: {
                        HStack { Text(l.nom); Text(l.region ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1) }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
