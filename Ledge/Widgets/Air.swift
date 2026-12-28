import SwiftUI

extension DefinitionWidget {
    static let air = DefinitionWidget(
        id: "air", nom: "Qualité de l’air", categorie: .organisation, symbole: "aqi.medium", couleur: .mint,
        resume: "Indice européen et polluants pour la ville choisie.", exemple: "Bon", periode: (300, 300), creer: MoteurAir.init)
}

nonisolated struct ReleveAir: Decodable, Equatable, Sendable {
    struct Actuel: Decodable, Equatable, Sendable { var european_aqi: Double?, pm2_5: Double?, pm10: Double?, ozone: Double?, nitrogen_dioxide: Double? }
    var current: Actuel
}

@Observable final class MoteurAir: MoteurLieu {
    private(set) var r: ReleveAir?
    override func charger(_ l: Lieu) async throws {
        let u = URL(string: "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=\(l.latitude)&longitude=\(l.longitude)&current=european_aqi,pm2_5,pm10,ozone,nitrogen_dioxide")!
        let n = try await Internet.lire(ReleveAir.self, u)
        guard n.current.european_aqi != nil else { throw URLError(.cannotParseResponse) }
        if !Task.isCancelled { r = n }
    }
    /// Paliers de l'indice européen.
    static func palier(_ i: Double) -> (String, Color) {
        switch i {
        case ..<20: ("Bon", .green)
        case ..<40: ("Correct", .green)
        case ..<60: ("Moyen", .yellow)
        case ..<80: ("Mauvais", .orange)
        case ..<100: ("Très mauvais", .red)
        default: ("Extrême", .purple)
        }
    }
    private var indice: Double { r?.current.european_aqi ?? 0 }
    override var description: String { "Air à \(lieu.nom) : \(Self.palier(indice).0.lowercased())" }
    override var gabarit: Gabarit? { Gabarit(valeurs: ["Très mauvais"], legendes: ["Air, \(lieu.nom)"]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: Self.palier(indice).0, legende: "Air, \(lieu.nom)", teinte: indice >= 60 ? Self.palier(indice).1 : nil))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            ChoixVille(m: self)
            HStack(alignment: .firstTextBaseline) {
                Text(Self.palier(indice).0).font(.system(size: 26, weight: .semibold))
                Text("indice \(Int(indice))").foregroundStyle(.secondary)
            }
            Jauge(parts: [(indice / 100, Self.palier(indice).1)])
            ForEach([("Particules fines PM2,5", r?.current.pm2_5), ("Particules PM10", r?.current.pm10), ("Ozone", r?.current.ozone), ("Dioxyde d’azote", r?.current.nitrogen_dioxide)], id: \.0) { n, v in
                if let v { Ligne(titre: n, valeur: "\(Formats.nombre(v)) µg/m³") }
            }
            if let d = miseAJour { Text("Open-Meteo, mis à jour à \(Formats.heure(d))").font(.caption2).foregroundStyle(.secondary) }
        })
    }
}
