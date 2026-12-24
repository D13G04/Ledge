import Foundation

/// Lance un outil fourni par macOS, hors du fil principal, et rend sa sortie.
nonisolated enum Commande {
    @concurrent static func lire(_ chemin: String, _ arguments: [String]) async -> String? {
        let p = Process(), sortie = Pipe()
        p.executableURL = URL(filePath: chemin); p.arguments = arguments
        p.standardOutput = sortie; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let d = sortie.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? String(decoding: d, as: UTF8.self) : nil
    }
    static func json(_ texte: String?) -> [String: Any]? {
        texte.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }
}
