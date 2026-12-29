import SwiftUI

extension DefinitionWidget {
    static let corbeille = DefinitionWidget(
        id: "corbeille", nom: tr("Corbeille"), categorie: .outils, symbole: "trash", couleur: .gray,
        resume: tr("Glisse des fichiers dessus pour les jeter, ouvre ou vide la corbeille."), exemple: tr("Corbeille"),
        autorisation: .automatisation, creer: MoteurCorbeille.init)
    static let ejecter = DefinitionWidget(
        id: "ejecter", nom: tr("Disques à éjecter"), categorie: .outils, symbole: "eject", couleur: .gray,
        resume: tr("Disques externes et images disque, à éjecter en un clic."), exemple: tr("1 disque"), creer: MoteurEjecter.init)
}

@Observable final class MoteurCorbeille: Moteur {
    private(set) var confirmer = false
    private(set) var message: String?
    override func demarrer() { etat = .pret }
    override func panneauChange() { confirmer = false; message = nil }
    @discardableResult private func jeter(_ l: [URL]) -> Bool {
        let f = l.filter(\.isFileURL)
        guard !f.isEmpty else { return false }
        NSWorkspace.shared.recycle(f) { [weak self] _, e in
            let t = e == nil ? (f.count == 1 ? tr("1 élément mis à la corbeille.") : tr("\(f.count) éléments mis à la corbeille.")) : tr("Certains éléments n’ont pas pu être jetés.")
            DispatchQueue.main.async { self?.message = t }
        }
        return true
    }
    private func vider() {
        confirmer = false
        Task {
            let ok = await Commande.lire("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"]) != nil
            message = ok ? tr("La corbeille est vide.") : tr("Le Finder n’a pas pu vider la corbeille. macOS doit autoriser Ledge à le commander, ou elle est déjà vide.")
        }
    }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: tr("Corbeille")).dropDestination(for: URL.self) { l, _ in self.jeter(l) })
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            Text("Glisse des fichiers ici pour les jeter.").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 60)
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            if confirmer {
                Text("Vider la corbeille ? Les fichiers seront perdus.")
                HStack { Button("Annuler") { self.confirmer = false }; Button("corbeille.vider") { self.vider() }.buttonStyle(.borderedProminent).tint(.red) }
            } else {
                HStack {
                    Button("Ouvrir") { NSWorkspace.shared.open(URL.homeDirectory.appending(path: ".Trash", directoryHint: .isDirectory)) }
                    Button("Vider…") { self.confirmer = true }
                }
            }
            if let m = message { Text(m).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { l, _ in self.jeter(l) })
    }
}

@Observable final class MoteurEjecter: Moteur {
    struct Volume: Identifiable, Equatable { let url: URL, nom: String, libre: Int64, total: Int64; var id: URL { url } }
    private(set) var volumes: [Volume] = []
    private(set) var echec: String?

    override func demarrer() {
        lire()
        for n in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            ecouter(n, NSWorkspace.shared.notificationCenter) { [weak self] in self?.lire() }
        }
    }
    override func panneauChange() { if panneauOuvert { echec = nil; lire() } }
    private func lire() {
        let cles: Set<URLResourceKey> = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey, .volumeLocalizedNameKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey]
        volumes = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(cles), options: .skipHiddenVolumes) ?? []).compactMap { u in
            guard let v = try? u.resourceValues(forKeys: cles), u.path != "/", v.volumeIsEjectable == true || v.volumeIsRemovable == true || v.volumeIsInternal == false else { return nil }
            return Volume(url: u, nom: v.volumeLocalizedName ?? u.lastPathComponent, libre: Int64(v.volumeAvailableCapacity ?? 0), total: Int64(v.volumeTotalCapacity ?? 0))
        }
        etat = volumes.isEmpty ? .vide(tr("Aucun")) : .pret
    }
    func ejecter(_ v: Volume) {
        FileManager.default.unmountVolume(at: v.url, options: [.allPartitionsAndEjectDisk, .withoutUI]) { [weak self] e in
            let rate = e != nil
            DispatchQueue.main.async { self?.echec = rate ? tr("« \(v.nom) » est encore utilisé par une app.") : nil; self?.lire() }
        }
    }
    override var description: String { volumes.isEmpty ? tr("Aucun disque à éjecter") : volumes.map(\.nom).joined(separator: ", ") }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: fiche.symbole, valeur: volumes.count == 1 ? volumes[0].nom : tr("\(volumes.count) disques"), legende: tr("À éjecter")))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            if volumes.isEmpty { Text("Aucun disque externe ni image disque.").foregroundStyle(.secondary) }
            ForEach(volumes) { v in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(v.nom).lineLimit(1)
                        if v.total > 0 { Text("\(Formats.disque(v.libre)) libres sur \(Formats.disque(v.total))").font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button("Éjecter") { self.ejecter(v) }
                }
            }
            if let e = echec { Text(e).font(.caption).foregroundStyle(.secondary) }
        })
    }
}
