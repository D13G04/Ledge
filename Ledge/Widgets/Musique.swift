import SwiftUI

extension DefinitionWidget {
    static let musique = DefinitionWidget(
        id: "musique", nom: "Musique en cours", categorie: .outils, symbole: "music.note",
        resume: "Titre en cours dans Musique ou Spotify, avec les commandes.", exemple: "Titre",
        autorisation: .automatisation, creer: MoteurMusique.init)
}

/// Musique et Spotify annoncent chaque changement de titre : rien à interroger, et aucune autorisation pour lire.
/// L'accord d'automatisation n'est demandé par macOS qu'au premier clic sur une commande.
@Observable final class MoteurMusique: Moteur {
    struct Piste: Equatable { var titre: String, artiste: String, album: String, enLecture: Bool, app: String }
    private(set) var piste: Piste?
    private(set) var refus = false

    override func demarrer() {
        etat = .vide("Rien")
        for (n, app) in [("com.apple.Music.playerInfo", "Music"), ("com.spotify.client.PlaybackStateChanged", "Spotify")] {
            ecouterDistribue(n, app)
        }
        ecouter(NSWorkspace.didTerminateApplicationNotification, NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self, let p = self.piste, !Self.ouverte(p.app) else { return }
            self.piste = nil; self.etat = .vide("Rien")
        }
    }
    @ObservationIgnored private var distribues: [any NSObjectProtocol] = []
    private func ecouterDistribue(_ nom: String, _ app: String) {
        distribues.append(DistributedNotificationCenter.default().addObserver(forName: .init(nom), object: nil, queue: .main) { [weak self] n in
            let i = n.userInfo
            let etat = i?["Player State"] as? String, titre = i?["Name"] as? String, artiste = i?["Artist"] as? String, album = i?["Album"] as? String
            MainActor.assumeIsolated { self?.recevoir(app, etat, titre, artiste, album) }
        })
    }
    override func arreter() { distribues.forEach(DistributedNotificationCenter.default().removeObserver); distribues = [] }

    func recevoir(_ app: String, _ lecture: String?, _ titre: String?, _ artiste: String?, _ album: String?) {
        guard lecture != "Stopped", let titre else { piste = nil; etat = .vide("Rien"); return }
        piste = Piste(titre: titre, artiste: artiste ?? "", album: album ?? "", enLecture: lecture == "Playing", app: app)
        etat = .pret
    }
    private static func ouverte(_ app: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app == "Music" ? "com.apple.Music" : "com.spotify.client").isEmpty
    }
    /// N'envoie rien à une app fermée, pour ne pas la lancer par surprise.
    private func commander(_ c: String) {
        guard let app = piste?.app, Self.ouverte(app) else { return }
        Task { refus = await Commande.lire("/usr/bin/osascript", ["-e", "tell application \"\(app)\" to \(c)"]) == nil }
    }
    override var description: String { piste.map { "\($0.titre), \($0.artiste)" } ?? "Aucune musique en cours" }
    override func compact() -> AnyView {
        guard let p = piste else { return AnyView(EmptyView()) }
        return AnyView(Compact(symbole: p.enLecture ? fiche.symbole : "pause", valeur: p.titre, legende: p.artiste))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            if let p = piste {
                Text(p.titre).font(.title3.weight(.semibold)).lineLimit(2)
                Text([p.artiste, p.album].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(.secondary).lineLimit(2)
                HStack(spacing: 22) {
                    Button { self.commander("previous track") } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Titre précédent")
                    Button { self.commander("playpause") } label: { Image(systemName: p.enLecture ? "pause.fill" : "play.fill").font(.title2) }.accessibilityLabel(p.enLecture ? "Pause" : "Lecture")
                    Button { self.commander("next track") } label: { Image(systemName: "forward.fill") }.accessibilityLabel("Titre suivant")
                }.buttonStyle(.borderless).frame(maxWidth: .infinity)
                if refus {
                    Text("\(p.app) n’a pas répondu. macOS doit autoriser Ledge à la commander.").font(.caption).foregroundStyle(.secondary)
                    Button("Ouvrir les Réglages") { ReglagesMac.ouvrir(.automatisation) }
                }
            } else {
                Text("Le titre apparaîtra au prochain changement dans Musique ou Spotify.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        })
    }
}
