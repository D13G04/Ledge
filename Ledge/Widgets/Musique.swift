import SwiftUI

extension DefinitionWidget {
    static let musique = DefinitionWidget(
        id: "musique", nom: tr("Musique en cours"), categorie: .outils, symbole: "music.note", couleur: .pink,
        resume: tr("Titre et pochette en cours dans Musique ou Spotify, avec les commandes."), exemple: tr("Titre"),
        autorisation: .automatisation,
        options: [.init(id: "pochette", titre: tr("Afficher la pochette"), genre: .bascule(true))], creer: MoteurMusique.init)
}

/// Musique et Spotify annoncent chaque changement de titre : rien à interroger, et aucune autorisation pour lire.
/// L'accord d'automatisation n'est demandé par macOS qu'au premier clic sur une commande.
@Observable final class MoteurMusique: Moteur {
    struct Piste: Equatable { var titre: String, artiste: String, album: String, enLecture: Bool, app: String, id = "" }
    private(set) var piste: Piste?
    private(set) var refus = false
    private(set) var pochette: CGImage?
    /// Musique demande un accord, que macOS ne propose qu'après un clic de l'utilisateur.
    private(set) var pochetteADemander = false
    @ObservationIgnored private var morceau = ""
    @ObservationIgnored private var recherche: Task<Void, Never>?

    override func demarrer() {
        etat = .vide(tr("Rien"))
        for (n, app) in [("com.apple.Music.playerInfo", "Music"), ("com.spotify.client.PlaybackStateChanged", "Spotify")] {
            ecouterDistribue(n, app)
        }
        ecouter(NSWorkspace.didTerminateApplicationNotification, NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self, let p = self.piste, !Self.ouverte(p.app) else { return }
            self.piste = nil; self.etat = .vide(tr("Rien")); self.oublierPochette()
        }
    }
    @ObservationIgnored private var distribues: [any NSObjectProtocol] = []
    private func ecouterDistribue(_ nom: String, _ app: String) {
        distribues.append(DistributedNotificationCenter.default().addObserver(forName: .init(nom), object: nil, queue: .main) { [weak self] n in
            let i = n.userInfo
            let etat = i?["Player State"] as? String, titre = i?["Name"] as? String, artiste = i?["Artist"] as? String, album = i?["Album"] as? String
            let id = i?["Track ID"] as? String
            MainActor.assumeIsolated { self?.recevoir(app, etat, titre, artiste, album, id) }
        })
    }
    override func arreter() { distribues.forEach(DistributedNotificationCenter.default().removeObserver); distribues = []; recherche?.cancel() }
    override func optionsChangees() { oublierPochette(); chercherPochette() }

    func recevoir(_ app: String, _ lecture: String?, _ titre: String?, _ artiste: String?, _ album: String?, _ id: String? = nil) {
        guard lecture != "Stopped", let titre else { piste = nil; etat = .vide(tr("Rien")); oublierPochette(); return }
        piste = Piste(titre: titre, artiste: artiste ?? "", album: album ?? "", enLecture: lecture == "Playing", app: app, id: id ?? "")
        etat = .pret
        chercherPochette()
    }

    private func oublierPochette() {
        recherche?.cancel(); recherche = nil
        morceau = ""; pochette = nil; pochetteADemander = false
    }
    /// Une seule recherche par morceau : une pause ou une reprise ne relance rien.
    private func chercherPochette(demander: Bool = false) {
        guard bascule("pochette"), let p = piste else { return }
        let cle = [p.app, p.id, p.titre, p.album].joined(separator: "|")
        guard cle != morceau || demander else { return }
        oublierPochette()
        morceau = cle
        recherche = Task { [weak self] in
            var image: CGImage?
            if p.app == "Spotify" { image = await Pochettes.spotify(p.id) } else {
                guard Self.ouverte(p.app) else { return }
                let accord = await Pochettes.accordMusique()
                guard !Task.isCancelled else { return }
                if accord == .aDemander, !demander { self?.pochetteADemander = true; return }
                if accord == .oui || demander { image = await Pochettes.musique() }
            }
            // Le morceau a pu changer pendant la recherche.
            guard !Task.isCancelled, let self, self.morceau == cle else { return }
            self.pochette = image
        }
    }
    private static func ouverte(_ app: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app == "Music" ? "com.apple.Music" : "com.spotify.client").isEmpty
    }
    /// N'envoie rien à une app fermée, pour ne pas la lancer par surprise.
    private func commander(_ c: String) {
        guard let app = piste?.app, Self.ouverte(app) else { return }
        Task { refus = await Commande.lire("/usr/bin/osascript", ["-e", "tell application \"\(app)\" to \(c)"]) == nil }
    }
    override var description: String { piste.map { "\($0.titre), \($0.artiste)" } ?? tr("Aucune musique en cours") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Gabarit.titre], legendes: [Gabarit.titre], pochette: bascule("pochette")) }
    override func compact() -> AnyView {
        guard let p = piste else { return AnyView(EmptyView()) }
        guard bascule("pochette") else {
            return AnyView(Compact(symbole: p.enLecture ? fiche.symbole : "pause", valeur: p.titre, legende: p.artiste))
        }
        return AnyView(Compact(pochette: .init(image: pochette, enPause: !p.enLecture), valeur: p.titre, legende: p.artiste))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            if let p = piste {
                HStack(spacing: 12) {
                    if self.bascule("pochette") { VuePochette(image: self.pochette, cote: 84) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.titre).font(.title3.weight(.semibold)).lineLimit(2)
                        Text([p.artiste, p.album].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                if self.pochetteADemander {
                    Button("Afficher la pochette") { self.chercherPochette(demander: true) }
                        .help("macOS demandera si Ledge peut accéder à Musique.")
                }
                HStack(spacing: 22) {
                    Button { self.commander("previous track") } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Titre précédent")
                    Button { self.commander("playpause") } label: { Image(systemName: p.enLecture ? "pause.fill" : "play.fill").font(.title2) }.accessibilityLabel(p.enLecture ? "Pause" : "musique.lecture")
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
