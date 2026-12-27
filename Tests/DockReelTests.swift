import Foundation
import Testing

/// Vraies préférences et vrai script, mais sur un domaine d'essai : le Dock de l'utilisateur n'est jamais touché.
@Suite(.serialized) struct DockReelTests {
    private let racine = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func essai(_ origine: [String: Any], _ restaurer: (GardienDock, String) throws -> Void) throws {
        let domaine = "local.ledge.essai-dock"
        let dossier = URL.temporaryDirectory.appending(path: domaine)
        try? FileManager.default.removeItem(at: dossier)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let p = PreferencesDockReelles(domaine: domaine, relancer: false)
        defer {
            GardienDock.cles.forEach { p.ecrire($0, nil) }; _ = p.appliquer()
            try? FileManager.default.removeItem(at: dossier)
            try? FileManager.default.removeItem(at: URL.libraryDirectory.appending(path: "Preferences/\(domaine).plist"))
        }
        origine.forEach { p.ecrire($0.key, $0.value) }
        _ = p.appliquer()
        let g = GardienDock(dossier: dossier, preferences: p)
        try g.masquer()
        #expect((p.lire("autohide-delay") as? NSNumber)?.doubleValue == GardienDock.delaiLedge)
        #expect((p.lire("tilesize") as? NSNumber)?.intValue == GardienDock.tailleLedge)
        try restaurer(g, domaine)
        let lues = GardienDock.cles.reduce(into: [String: Any]()) { $0[$1] = p.lire($1) }
        #expect(NSDictionary(dictionary: lues).isEqual(to: origine), "\(lues)")
        #expect(!g.estMasque)
    }

    private func script(_ g: GardienDock, _ domaine: String) throws {
        let s = Process()
        s.executableURL = racine.appending(path: "restaurer-dock.sh")
        s.environment = ["LEDGE_DOSSIER": g.dossier.path, "LEDGE_DOMAINE": domaine, "PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory()]
        s.standardOutput = FileHandle.nullDevice
        try s.run(); s.waitUntilExit()
        #expect(s.terminationStatus == 0)
    }

    @Test(arguments: [0, 1, 2]) func parLApp(_ i: Int) throws { try essai(Self.cas[i]) { g, _ in try g.restaurer() } }
    @Test(arguments: [0, 1, 2]) func parLeScript(_ i: Int) throws { try essai(Self.cas[i], script) }

    static let cas: [[String: Any]] = [[:], ["autohide": true, "autohide-delay": 0.0, "autohide-time-modifier": 0.5, "tilesize": 55], ["autohide": false, "autohide-time-modifier": 1, "tilesize": 48.5]]
}
