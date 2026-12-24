import Foundation

/// Lecture et écriture de fichiers JSON lisibles. Un fichier illisible est mis de côté, jamais supprimé.
struct Stockage {
    let dossier: URL

    enum Lecture<T> {
        case absent
        case lu(T)
        case abime(copie: URL?)
    }

    init(dossier: URL) {
        self.dossier = dossier
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
    }

    func url(_ nom: String) -> URL { dossier.appending(path: nom + ".json") }

    func lire<T: Decodable>(_ type: T.Type, _ nom: String) -> Lecture<T> {
        let source = url(nom)
        guard FileManager.default.fileExists(atPath: source.path) else { return .absent }
        if let donnees = try? Data(contentsOf: source) {
            let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
            if let valeur = try? d.decode(T.self, from: donnees) { return .lu(valeur) }
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmmss"
        let copie = dossier.appending(path: "\(nom).abime-\(f.string(from: .now))-\(UUID().uuidString.prefix(4)).json")
        do { try FileManager.default.moveItem(at: source, to: copie); return .abime(copie: copie) }
        catch { return .abime(copie: nil) }
    }

    func ecrire<T: Encodable>(_ valeur: T, _ nom: String) throws {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        try e.encode(valeur).write(to: url(nom), options: .atomic)
    }
}
