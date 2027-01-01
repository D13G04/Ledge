import AppKit
import SwiftUI

/// Assemble les parties de l'app. Une seule instance, transmise aux vues par l'environnement.
@Observable final class Ledge {
    static let identifiant = Bundle.main.bundleIdentifier ?? "io.github.d13g04.Ledge"
    static var dossierStandard: URL {
        URL.applicationSupportDirectory.appending(path: "Ledge", directoryHint: .isDirectory)
    }

    let magasin: Magasin
    let apps: AppsOuvertes
    let widgets: GestionWidgets
    let dock: DockSysteme
    let pastilles: Pastilles
    let corbeille = Corbeille()
    let ouvertureSession = OuvertureSession()
    let misesAJour: MisesAJour
    /// L'instance ordinaire, pour les demandes venues de macOS. Absente pendant les essais.
    static weak var courant: Ledge?
    let interface = EtatInterface()
    @ObservationIgnored private var reglages: FenetreReglages?

    init(dossier: URL) {
        misesAJour = MisesAJour(active: Arguments.donnees == nil && Arguments.essais == nil && Arguments.mesure == nil && Arguments.captures == nil)
        let m = Magasin(stockage: Stockage(dossier: dossier))
        magasin = m
        apps = AppsOuvertes()
        widgets = GestionWidgets(magasin: m)
        dock = DockSysteme(magasin: m)
        pastilles = Pastilles(apps: apps)
        let suivante = m.apresChangement
        m.apresChangement = { [weak self] in suivante(); self?.pastilles.regler(m.configuration.pastilles); self?.corbeille.regler(m.configuration.corbeille) }
        widgets.synchroniser()
        pastilles.regler(m.configuration.pastilles)
        corbeille.regler(m.configuration.corbeille)
    }

    func ouvrirReglages(_ section: SectionReglages? = nil) {
        if reglages == nil { reglages = FenetreReglages(ledge: self) }
        if let section { interface.section = section }
        reglages?.montrer()
        signalerReglages(ouverts: true)
    }

    /// La barre reste affichée tant que la fenêtre de réglages est à l'écran.
    @ObservationIgnored var surReglages: () -> Void = {}
    func signalerReglages(ouverts: Bool) {
        interface.reglagesOuverts = ouverts
        surReglages()
    }

    /// Choix d'une app dans un sélecteur de fichier.
    func choisirApp() {
        let p = NSOpenPanel()
        p.directoryURL = URL(filePath: "/Applications")
        p.allowedContentTypes = [.applicationBundle]
        p.allowsMultipleSelection = true
        p.prompt = tr("Ajouter")
        p.message = tr("Choisis les apps à épingler dans la barre.")
        NSApp.activate()
        if p.runModal() == .OK { p.urls.forEach { magasin.epingler($0) } }
    }

    var appsNonEpinglees: [AppOuverte] {
        let ids = Set(magasin.profil.apps.map(\.id))
        return apps.liste.filter { !ids.contains($0.id) && $0.id != Ledge.identifiant }
    }
}

/// État passager de l'interface, jamais enregistré.
@Observable final class EtatInterface {
    var edition = false
    var widgetOuvert: UUID?
    var zoneDeployee = false
    /// Sens du dernier défilement d'une pile.
    var pileVersLeHaut = true
    var catalogueOuvert = false
    var confirmerToutQuitter = false
    var reglagesOuverts = false
    var section: SectionReglages = .apps
    /// Réduction appliquée quand la barre est plus large que l'écran.
    var echelle: CGFloat = 1
    /// Largeur visible des widgets quand ils doivent défiler.
    var largeurWidgets: CGFloat?
}
