import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum SectionReglages: String, CaseIterable, Identifiable {
    case general = "Général", apps = "Apps", widgets = "Widgets", apparence = "Apparence", visibilite = "Visibilité"
    case dock = "Dock et menus", autorisations = "Autorisations", profils = "Profils"
    var id: String { rawValue }
    var titre: String { tr(String.LocalizationValue(rawValue)) }
    var symbole: String {
        switch self {
        case .general: "gearshape"
        case .apps: "square.grid.2x2"
        case .widgets: "square.stack"
        case .apparence: "paintbrush"
        case .visibilite: "eye"
        case .dock: "dock.rectangle"
        case .autorisations: "lock"
        case .profils: "person.2"
        }
    }
}

final class FenetreReglages {
    private let fenetre: NSWindow
    init(ledge: Ledge) {
        fenetre = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 540),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        fenetre.title = tr("Réglages de Ledge")
        fenetre.isReleasedWhenClosed = false
        fenetre.contentMinSize = NSSize(width: 700, height: 460)
        fenetre.contentViewController = NSHostingController(rootView: VueReglages(ledge: ledge))
        fenetre.setContentSize(NSSize(width: 780, height: 540))
        fenetre.center()
        let c = NotificationCenter.default
        for (n, ouverte) in [(NSWindow.willCloseNotification, false), (NSWindow.didMiniaturizeNotification, false),
                             (NSWindow.didDeminiaturizeNotification, true)] {
            c.addObserver(forName: n, object: fenetre, queue: .main) { [weak ledge] _ in
                MainActor.assumeIsolated { ledge?.signalerReglages(ouverts: ouverte) }
            }
        }
    }
    func montrer() {
        // Les essais ne prennent pas le clavier à l'utilisateur.
        if Arguments.essais == nil { NSApp.activate() }
        fenetre.makeKeyAndOrderFront(nil)
    }
}

struct VueReglages: View {
    let ledge: Ledge
    var body: some View {
        @Bindable var i = ledge.interface
        NavigationSplitView {
            List(SectionReglages.allCases, selection: Binding(get: { i.section }, set: { if let s = $0 { i.section = s } })) { s in
                Label(s.titre, systemImage: s.symbole).tag(s)
            }
            .navigationSplitViewColumnWidth(190)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            ContenuReglages(ledge: ledge, section: i.section).navigationTitle(i.section.titre)
        }
    }
}

struct ContenuReglages: View {
    let ledge: Ledge
    let section: SectionReglages
    var body: some View {
        VStack(spacing: 0) {
            if let a = ledge.magasin.avertissement {
                Label(a, systemImage: "exclamationmark.triangle").font(.callout).padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
            switch section {
            case .general: ReglageGeneral(ledge: ledge)
            case .apps: ReglageApps(ledge: ledge)
            case .widgets: VueCatalogue(ledge: ledge).padding(20)
            case .apparence: ReglageApparence(ledge: ledge)
            case .visibilite: ReglageVisibilite(ledge: ledge)
            case .dock: ReglageDock(ledge: ledge)
            case .autorisations: ReglageAutorisations(ledge: ledge)
            case .profils: ReglageProfils(ledge: ledge)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct ReglageGeneral: View {
    let ledge: Ledge
    var body: some View {
        let o = ledge.ouvertureSession
        Form {
            Section {
                Toggle("Ouvrir Ledge au démarrage du Mac", isOn: Binding(get: { o.active }, set: { o.regler($0) })).disabled(!o.possible)
                if o.etat == .requiresApproval {
                    HStack {
                        Text("macOS attend ton accord.").foregroundStyle(.secondary)
                        Spacer()
                        Button("Ouvrir les Réglages…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let e = o.erreur { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            } footer: {
                Text(o.possible ? "Ledge s’ouvre avec ta session." : "Disponible quand Ledge est ouvert depuis le dossier Applications.")
            }
            let u = ledge.misesAJour
            Section {
                LabeledContent("Version", value: MisesAJour.version)
                Toggle("Rechercher chaque jour", isOn: Binding(get: { u.automatique }, set: { u.regler(automatique: $0) })).disabled(!u.possible)
                Button("Rechercher les mises à jour…") { u.rechercher() }.disabled(!u.possible)
            } header: { Text("Mises à jour") } footer: {
                Text("Ledge consulte GitHub pour savoir si une nouvelle version existe. Rien n’est installé sans ton accord.")
            }
        }
        .formStyle(.grouped)
        .onAppear { o.actualiser(); ledge.misesAJour.actualiser() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in o.actualiser(); ledge.misesAJour.actualiser() }
    }
}

private struct ReglageApps: View {
    let ledge: Ledge
    var body: some View {
        Form {
            Section {
                List {
                    ForEach(ledge.magasin.profil.apps) { a in
                        HStack(spacing: 10) {
                            Image(nsImage: Icones.icone(Icones.chemin(a))).resizable().interpolation(.high).frame(width: 28, height: 28)
                            Text(a.nom)
                            Spacer()
                            Button { ledge.magasin.retirerApp(a.id) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("Retirer \(a.nom)")
                        }
                    }
                    .onMove { de, vers in ledge.magasin.modifier { $0.actif.apps.move(fromOffsets: de, toOffset: vers) } }
                }
                if ledge.magasin.profil.apps.isEmpty { Text("Aucune app épinglée").foregroundStyle(.secondary) }
            } header: { Text("Apps épinglées") } footer: {
                Text("Glisse une app depuis le Finder sur cette fenêtre ou sur la barre. Fais glisser une ligne pour changer l’ordre.")
            }
            Button("Ajouter une app…") { ledge.choisirApp() }
            Section {
                Toggle("Montrer les pastilles de notification", isOn: Binding(get: { ledge.magasin.configuration.pastilles },
                                                                             set: { v in ledge.magasin.modifier { $0.pastilles = v } }))
            } footer: { Text("Les mêmes que dans le Dock d’Apple, pour les apps ouvertes.") }
            Section {
                Toggle("Montrer la corbeille", isOn: Binding(get: { ledge.magasin.configuration.corbeille },
                                                              set: { v in ledge.magasin.modifier { $0.corbeille = v } }))
            } footer: { Text("Au bout de la barre. Glisse des fichiers dessus pour les jeter.") }
        }
        .formStyle(.grouped)
        .dropDestination(for: URL.self) { urls, _ in
            let apps = urls.filter { $0.pathExtension == "app" }
            apps.forEach { ledge.magasin.epingler($0) }
            return !apps.isEmpty
        }
    }
}

private struct ReglageApparence: View {
    let ledge: Ledge
    var body: some View {
        let m = ledge.magasin
        Form {
            Section {
                Slider(value: m.apparence(\.taille), in: Apparence.taillesPermises, step: 2) { Text("Taille") } minimumValueLabel: { Text("Petite") } maximumValueLabel: { Text("Grande") }
                Picker("Matière", selection: m.apparence(\.verre)) { ForEach(StyleVerre.allCases) { Text($0.titre).tag($0) } }
                if m.profil.apparence.verre == .teinte {
                    Slider(value: m.apparence(\.transparence), in: 0...1) { Text("Transparence") } minimumValueLabel: { Text("Opaque") } maximumValueLabel: { Text("Claire") }
                }
                Slider(value: m.apparence(\.arrondi), in: 0...1) { Text("Arrondi") } minimumValueLabel: { Text("Droit") } maximumValueLabel: { Text("Rond") }
            } footer: { Text("Ces réglages appartiennent au profil « \(m.profil.nom) ». Le thème clair ou sombre suit celui du Mac.") }
            Button("Revenir à l’apparence de départ") { m.modifier { $0.actif.apparence = Apparence() } }
                .disabled(m.profil.apparence == Apparence())
        }
        .formStyle(.grouped)
    }
}

private struct ReglageVisibilite: View {
    let ledge: Ledge
    var body: some View {
        Form {
            Picker("Comportement", selection: Binding(get: { ledge.magasin.configuration.visibilite },
                                                      set: { v in ledge.magasin.modifier { $0.visibilite = v } })) {
                ForEach(ModeVisibilite.allCases) { m in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.titre)
                        Text(m.explication).font(.callout).foregroundStyle(.secondary)
                    }.tag(m)
                }
            }
            .pickerStyle(.radioGroup)
            Text("La barre reste affichée tant que cette fenêtre est ouverte, pour que tu voies tes changements.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

private struct ReglageDock: View {
    let ledge: Ledge
    var body: some View {
        Form {
            Section {
                Toggle("Masquer le Dock d’Apple pendant que Ledge est ouvert",
                       isOn: Binding(get: { ledge.magasin.configuration.masquerDock }, set: { ledge.dock.regler(masque: $0) }))
                    .disabled(ledge.dock.verrouille)
                if let e = ledge.dock.erreur { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            } footer: {
                Text(ledge.dock.verrouille ? "Ledge a été lancé avec --garder-dock : le Dock n’est pas modifié."
                     : "Le Dock retrouve ses réglages d’origine quand tu quittes Ledge.")
            }
            Section {
                Button("Ouvrir les réglages de la barre des menus…") { ReglagesMac.barreDesMenus() }
            } footer: {
                Text("macOS sait masquer la barre des menus et la montrer au passage de la souris. L’heure disparaît alors aussi.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct ReglageAutorisations: View {
    let ledge: Ledge
    @State private var etats = Self.lire()
    private static func lire() -> [String] { Autorisation.allCases.map(ReglagesMac.etat) }
    private func usage(_ a: Autorisation) -> String {
        switch a {
        case .calendrier: tr("Widgets Prochain événement et Agenda du jour.")
        case .rappels: tr("Widget Rappels.")
        case .automatisation: tr("Widget Musique et vidage de la corbeille.")
        }
    }
    var body: some View {
        Form {
            Section {
                ForEach(Array(zip(Autorisation.allCases, etats)), id: \.0) { a, etat in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.titre)
                            Text(usage(a)).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(etat).foregroundStyle(.secondary)
                        Button("Ouvrir…") { ReglagesMac.ouvrir(a) }
                    }
                }
            } footer: { Text("Ledge demande chaque autorisation au premier usage de la fonction, jamais au démarrage. Sans elle, tout le reste marche.") }
        }
        .formStyle(.grouped)
        // macOS n'annonce pas ces changements : relecture chaque seconde, seulement tant que cette page est à l'écran.
        .task(id: ledge.interface.reglagesOuverts) {
            repeat {
                let e = Self.lire()
                if e != etats { etats = e }
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(300))
            } while !Task.isCancelled && ledge.interface.reglagesOuverts
        }
    }
}

private struct ReglageProfils: View {
    let ledge: Ledge
    @State private var aSupprimer: Profil?
    var body: some View {
        let m = ledge.magasin
        Form {
            Section {
                ForEach(m.configuration.profils) { p in
                    HStack(spacing: 10) {
                        Button { m.modifier { $0.activer(p.id) } } label: {
                            Image(systemName: p.id == m.profil.id ? "largecircle.fill.circle" : "circle")
                        }
                        .buttonStyle(.borderless).accessibilityLabel("Utiliser \(p.nom)")
                        TextField("Nom", text: Binding(get: { p.nom }, set: { n in m.modifier { $0.renommer(p.id, en: n) } }))
                            .labelsHidden().textFieldStyle(.plain)
                        Text("\(p.apps.count) apps, \(p.widgets.count) widgets").foregroundStyle(.secondary).font(.callout)
                        Button { aSupprimer = p } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).disabled(m.configuration.profils.count == 1).accessibilityLabel("Supprimer \(p.nom)")
                    }
                }
            } footer: { Text("Chaque profil garde ses apps, ses widgets et son apparence. Pour changer vite, fais un clic droit sur la barre.") }
            Section {
                Button("Ouvrir les réglages de concentration…") { ReglagesMac.page("com.apple.Focus-Settings.extension") }
            } header: { Text("Modes de concentration") } footer: {
                Text("Dans Réglages Système, choisis un mode, puis Filtres de concentration, Ajouter un filtre, Ledge, et le profil voulu. Ton profil habituel revient quand le mode se termine.")
            }
            HStack {
                Button("Nouveau profil") { m.modifier { $0.ajouter(Profil(nom: tr("Nouveau profil"))) } }
                Button("Dupliquer « \(m.profil.nom) »") { m.modifier { $0.ajouter(m.profil.copie(nom: tr("\(m.profil.nom) copie"))) } }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Supprimer le profil « \(aSupprimer?.nom ?? "") » ?", isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } })) {
            Button("Supprimer", role: .destructive) { if let p = aSupprimer { m.modifier { $0.supprimerProfil(p.id) } } }
        }
    }
}
