import Foundation

/// Seul point de sortie vers Internet : Open-Meteo, sans clé, sans cookie ni identifiant.
nonisolated enum Internet {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.httpCookieStorage = nil
        c.httpAdditionalHeaders = ["User-Agent": "Ledge"]
        return URLSession(configuration: c)
    }()
    @concurrent static func lire<T: Decodable & Sendable>(_ t: T.Type, _ u: URL) async throws -> T {
        let (d, r) = try await session.data(from: u)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(t, from: d)
    }

    nonisolated private struct Villes: Decodable, Sendable {
        nonisolated struct V: Decodable, Sendable { var name: String, latitude: Double, longitude: Double, admin1: String?, country: String? }
        var results: [V]?
    }
    static func chercherVille(_ nom: String) async throws -> [Lieu] {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [.init(name: "name", value: nom), .init(name: "count", value: "6"), .init(name: "language", value: "fr")]
        return try await lire(Villes.self, c.url!).results?.map {
            Lieu(nom: $0.name, latitude: $0.latitude, longitude: $0.longitude, region: [$0.admin1, $0.country].compactMap(\.self).joined(separator: ", "))
        } ?? []
    }
}
