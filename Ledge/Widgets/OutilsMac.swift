import IOKit.pwr_mgt
import SwiftUI

extension DefinitionWidget {
    static let capture = DefinitionWidget(
        id: "capture", nom: tr("Capture d’écran"), categorie: .outils, symbole: "camera.viewfinder", couleur: .gray,
        resume: tr("Ouvre l’outil de capture de macOS."), exemple: tr("Capturer"), creer: MoteurCapture.init)
    static let raccourcis = DefinitionWidget(
        id: "raccourcis", nom: tr("Raccourcis Apple"), categorie: .outils, symbole: "square.2.layers.3d", couleur: .indigo,
        resume: tr("Lance tes raccourcis depuis la barre."), exemple: tr("14 raccourcis"), creer: MoteurRaccourcis.init)
    static let antiVeille = DefinitionWidget(
        id: "anti-veille", nom: tr("Anti-veille"), categorie: .outils, symbole: "cup.and.heat.waves", couleur: .gray,
        resume: tr("Empêche le Mac de s’endormir, pour un temps ou jusqu’à nouvel ordre."), exemple: tr("Inactif"),
        options: [OptionWidget(id: "ecran", titre: tr("Garder aussi l’écran allumé"), genre: .bascule(true))], creer: MoteurAntiVeille.init)
    static let pipette = DefinitionWidget(
        id: "pipette", nom: tr("Pipette de couleur"), categorie: .outils, symbole: "eyedropper", couleur: .gray,
        resume: tr("Relève une couleur à l’écran et copie son code."), exemple: "#3A7BD5", creer: MoteurPipette.init)
}

@Observable final class MoteurCapture: Moteur {
    override func demarrer() { etat = .pret }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: tr("Capturer"), legende: tr("Écran"))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            Text("L’outil de macOS prend une fenêtre, une zone, tout l’écran ou une vidéo.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Ouvrir l’outil de capture") { AppsOuvertes.ouvrir(URL(filePath: "/System/Applications/Utilities/Screenshot.app")) }.buttonStyle(.borderedProminent)
            Text("Au clavier : ⇧⌘5").font(.caption).foregroundStyle(.secondary)
        })
    }
}

@Observable final class MoteurRaccourcis: Moteur {
    private(set) var noms: [String] = []
    private(set) var enCours: String?
    private(set) var echec: String?
    private static let outil = "/usr/bin/shortcuts"

    override func demarrer() { lire() }
    override func activer() { lire() }
    override func panneauChange() { if panneauOuvert { echec = nil; lire() } }
    private func lire() {
        Task {
            guard let s = await Commande.lire(Self.outil, ["list"]) else { etat = .erreur(tr("La liste des raccourcis n’a pas pu être lue.")); return }
            noms = s.split(whereSeparator: \.isNewline).map(String.init)
            etat = noms.isEmpty ? .vide(tr("Aucun")) : .pret
        }
    }
    private func lancer(_ n: String) {
        enCours = n; echec = nil
        Task { let r = await Commande.lire(Self.outil, ["run", n]); if r == nil { echec = n }; enCours = nil }
    }
    override var description: String { tr("\(noms.count) raccourcis") }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: enCours ?? tr("\(noms.count) raccourcis"), legende: enCours == nil ? tr("Raccourcis") : tr("En cours"))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if noms.isEmpty { Text("Tu n’as encore aucun raccourci.").foregroundStyle(.secondary) } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(noms, id: \.self) { n in
                            Button { self.lancer(n) } label: {
                                HStack { Text(n).lineLimit(1); Spacer(); if self.enCours == n { ProgressView().controlSize(.small) } else { Image(systemName: "play").foregroundStyle(.secondary) } }
                                    .padding(.vertical, 4).contentShape(Rectangle())
                            }.buttonStyle(.plain).disabled(self.enCours != nil)
                        }
                    }
                }.frame(height: min(260, CGFloat(noms.count) * 27))
            }
            if let e = echec { Text("« \(e) » s’est arrêté avant la fin.").font(.caption).foregroundStyle(.secondary) }
            Button("Ouvrir Raccourcis") { AppsOuvertes.ouvrir(URL(filePath: "/System/Applications/Shortcuts.app")) }
        })
    }
}

@Observable final class MoteurAntiVeille: Moteur {
    private(set) var actif = false
    private(set) var fin: Date?
    @ObservationIgnored private var assertion: IOPMAssertionID = 0
    @ObservationIgnored private var alarme: UUID?

    override func demarrer() { etat = .pret }
    override func arreter() { couper() }
    override func optionsChangees() { if actif { let f = fin; couper(); activer(jusqua: f) } }
    func activer(jusqua f: Date?) {
        couper()
        let type = bascule("ecran") ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        guard IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Ledge : anti-veille" as CFString, &assertion) == kIOReturnSuccess else {
            etat = .erreur(tr("macOS a refusé de bloquer la veille.")); return
        }
        actif = true; fin = f
        if let f { alarme = Horloge.partagee.alarme(f) { [weak self] in self?.couper() } }
    }
    func couper() {
        Horloge.partagee.annuler(alarme); alarme = nil
        if actif { IOPMAssertionRelease(assertion) }
        actif = false; fin = nil
    }
    private var texte: String { !actif ? tr("Inactif") : fin.map { tr("Jusqu’à \(Formats.heure($0))") } ?? tr("Actif") }
    override var description: String { tr("Anti-veille : \(texte.lowercased())") }
    override var gabarit: Gabarit? { Gabarit(valeurs: Formats.heuresLarges.map { tr("Jusqu’à \($0)") }, legendes: [tr("Anti-veille")]) }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: texte, legende: tr("Anti-veille"), teinte: actif ? .orange : nil)) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            Text(actif ? "Le Mac reste éveillé. \(fin == nil ? tr("Pense à l’arrêter sur batterie.") : texte + ".")" : "Le Mac s’endort normalement.").foregroundStyle(.secondary)
            HStack {
                if actif { Button("Arrêter") { self.couper() }.buttonStyle(.borderedProminent) } else {
                    Button("1 h") { self.activer(jusqua: .now + 3600) }
                    Button("2 h") { self.activer(jusqua: .now + 7200) }
                    Button("Sans limite") { self.activer(jusqua: nil) }
                }
            }
        })
    }
}

@Observable final class MoteurPipette: Moteur {
    private(set) var codes: [String] = []
    @ObservationIgnored private var sonde: NSColorSampler?
    override func demarrer() { codes = lireDonnees([String].self, "couleurs") ?? []; etat = .pret }
    private func relever() {
        let s = NSColorSampler(); sonde = s
        s.show { [weak self] c in
            let code = c?.usingColorSpace(.sRGB).map { c in
                String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
            }
            DispatchQueue.main.async { self?.recevoir(code) }
        }
    }
    func recevoir(_ code: String?) {
        sonde = nil
        guard let code else { return }
        codes = Array(([code] + codes.filter { $0 != code }).prefix(8))
        ecrireDonnees(codes, "couleurs"); copier(code)
    }
    private func copier(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string) }
    static func couleur(_ code: String) -> Color {
        let v = Int(code.dropFirst(), radix: 16) ?? 0
        return Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: codes.first ?? tr("Relever"), legende: tr("Couleur"), teinte: codes.first.map(Self.couleur))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Button("Relever une couleur") { self.relever() }.buttonStyle(.borderedProminent)
            ForEach(codes, id: \.self) { c in
                Button { self.copier(c) } label: {
                    HStack { RoundedRectangle(cornerRadius: 5).fill(Self.couleur(c)).frame(width: 34, height: 18); Text(c).monospaced(); Spacer(); Image(systemName: "doc.on.doc").foregroundStyle(.secondary) }.contentShape(Rectangle())
                }.buttonStyle(.plain).help("Copier")
            }
            if codes.isEmpty { Text("Le code de la couleur est copié tout de suite.").font(.caption).foregroundStyle(.secondary) }
        })
    }
}
