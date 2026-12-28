import SwiftUI

extension EnvironmentValues {
    /// Hauteur d'une icône de la barre : toutes les tailles en découlent.
    @Entry var tailleBarre: CGFloat = 40
    @Entry var enCapture = false
    @Entry var gabarit: Gabarit?
    @Entry var couleurWidget: Color?
}

/// Textes les plus larges qu'un widget peut montrer. Ils réservent sa place une fois pour toutes :
/// la barre ne change pas de largeur quand une valeur change.
struct Gabarit {
    var valeurs: [String]
    var legendes: [String] = []
    var pochette = false
    /// Largeur donnée aux titres, dont la longueur est imprévisible.
    static let titre = "Réunion de projet"
}

/// Présentation commune d'un widget dans la barre : symbole, valeur, légende.
struct Compact: View {
    @Environment(\.tailleBarre) private var t
    struct Vignette { var image: CGImage?, enPause = false }
    var pochette: Vignette?
    var symbole: String?
    var valeur: String
    var legende: String?
    var teinte: Color?
    /// Part de 0 à 1, montrée par un anneau autour du symbole.
    var jauge: Double?
    @Environment(\.gabarit) private var gabarit

    var body: some View {
        HStack(spacing: t * 0.2) {
            if let pochette { VuePochette(image: pochette.image, cote: t * 0.74, enPause: pochette.enPause) } else if let symbole {
                Medaillon(symbole: symbole, jauge: jauge, teinte: teinte).frame(width: t * (gabarit?.pochette == true ? 0.74 : 0.64))
            }
            if let gabarit {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack { ForEach(gabarit.valeurs, id: \.self) { ligneValeur($0) } }
                    ZStack { ForEach(gabarit.legendes + ["X"], id: \.self) { ligneLegende($0) } }
                }
                .hidden()
                .overlay(alignment: .leading) { textes }
            } else { textes }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var textes: some View {
        VStack(alignment: .leading, spacing: 0) {
            ligneValeur(court(valeur))
            if let legende { ligneLegende(court(legende)).foregroundStyle(.primary.opacity(0.7)) }
        }
    }
    private func ligneValeur(_ s: String) -> some View { Text(s).font(.system(size: t * 0.33, weight: .semibold)).monospacedDigit() }
    private func ligneLegende(_ s: String) -> some View { Text(s).font(.system(size: max(9, t * 0.235), weight: .medium)).monospacedDigit() }
    /// Un titre long ne doit pas élargir toute la barre.
    private func court(_ s: String) -> String { s.count > 22 ? s.prefix(21).trimmingCharacters(in: .whitespaces) + "…" : s }
}

/// Symbole d'un widget : au centre d'un anneau quand il mesure une part, sinon sur une pastille de sa couleur.
/// Même taille partout, pour un rythme régulier dans la barre.
struct Medaillon: View {
    @Environment(\.tailleBarre) private var t
    @Environment(\.colorScheme) private var theme
    @Environment(\.couleurWidget) private var couleur
    @Environment(\.self) private var environnement
    let symbole: String
    var jauge: Double?
    var teinte: Color?

    var body: some View {
        let sombre = theme == .dark
        let base = teinte ?? couleur ?? .gray
        // Un peu plus soutenue sur fond clair, pour rester lisible.
        let vive = sombre ? base : base.mix(with: .black, by: 0.06)
        ZStack {
            if let jauge {
                let trait = t * 0.075
                Circle().inset(by: trait / 2).stroke(vive.opacity(0.28), lineWidth: trait)
                Circle().inset(by: trait / 2).trim(from: 0, to: jauge.borne(0...1))
                    .stroke(vive, style: StrokeStyle(lineWidth: trait, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: symbole).font(.system(size: t * 0.22, weight: .semibold)).foregroundStyle(.primary.opacity(0.92))
            } else {
                let r = vive.resolve(in: environnement)
                let claire = 0.2126 * r.red + 0.7152 * r.green + 0.0722 * r.blue > 0.72
                Circle().fill(LinearGradient(colors: [vive.mix(with: .white, by: 0.12), vive.mix(with: .black, by: 0.14)], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                Image(systemName: symbole).font(.system(size: t * 0.28, weight: .semibold)).foregroundStyle(claire ? .black.opacity(0.75) : .white)
            }
        }
        .frame(width: t * 0.64, height: t * 0.64)
    }
}

/// Case propre à chaque widget : un creux dans le verre, qui laisse passer le fond.
struct CaseWidget: ViewModifier {
    @Environment(\.tailleBarre) private var t
    @Environment(\.colorScheme) private var theme
    @Environment(\.colorSchemeContrast) private var contraste
    var ouvert = false

    func body(content: Content) -> some View {
        let forme = RoundedRectangle(cornerRadius: t * 0.27, style: .continuous)
        let sombre = theme == .dark
        // Juste assez de matière pour lire le texte devant une fenêtre blanche ou noire.
        let fond = sombre ? Color.black.opacity(ouvert ? 0.12 : 0.28) : Color.white.opacity(ouvert ? 0.6 : 0.36)
        let reflet = Color.white.opacity(sombre ? (ouvert ? 0.2 : 0.07) : 0.3)
        let bord = contraste == .increased ? 0.7 : sombre ? 0.32 : 0.8
        content
            .shadow(color: sombre ? .black.opacity(0.35) : .white.opacity(0.35), radius: 1.5, y: 0.5)
            .frame(height: t)
            .padding(.leading, t * 0.17).padding(.trailing, t * 0.26)
            .background(LinearGradient(colors: [reflet, .clear], startPoint: .top, endPoint: .bottom), in: forme)
            .background(fond.shadow(.inner(color: .black.opacity(sombre ? 0.4 : 0.12), radius: 2.5, y: 1)), in: forme)
            .overlay(forme.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(bord * 0.45), location: 0), .init(color: .white.opacity(bord * 0.2), location: 0.5),
                                                               .init(color: .white.opacity(bord), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
            // Sur fond clair, un trait fin remplace le reflet, qui ne s'y voit pas.
            .overlay(forme.strokeBorder(.black.opacity(sombre ? 0 : contraste == .increased ? 0.5 : 0.09), lineWidth: 0.75))
            .contentShape(forme)
    }
}

/// Vue de la barre selon l'état du widget.
struct CadreCompact: View {
    let moteur: Moteur
    var body: some View { contenu.environment(\.gabarit, moteur.gabarit).environment(\.couleurWidget, moteur.fiche.couleur) }

    @ViewBuilder private var contenu: some View {
        let f = moteur.fiche
        switch moteur.etat {
        case .pret: moteur.compact()
        case .chargement: Compact(symbole: f.symbole, valeur: "…", legende: f.nom)
        case .vide(let t): Compact(symbole: f.symbole, valeur: t, legende: f.nom)
        case .erreur: Compact(symbole: "exclamationmark.triangle", valeur: "—", legende: f.nom, teinte: .orange)
        case .aActiver: Compact(symbole: f.symbole, valeur: "Activer", legende: f.nom)
        case .refuse: Compact(symbole: "lock", valeur: "Refusé", legende: f.nom, teinte: .gray)
        }
    }
}

/// Panneau détaillé : en-tête, contenu selon l'état, options repliées.
struct CadrePanneau: View {
    let moteur: Moteur
    let regler: (String, ValeurOption) -> Void
    @State private var montrerOptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label { Text(moteur.fiche.nom) } icon: { Image(systemName: moteur.fiche.symbole).foregroundStyle(moteur.fiche.couleur) }.font(.headline)
                Spacer()
                if !moteur.fiche.options.isEmpty {
                    Button { montrerOptions.toggle() } label: {
                        Image(systemName: montrerOptions ? "checkmark" : "slider.horizontal.3")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(montrerOptions ? "Terminer" : "Options")
                }
            }
            if montrerOptions { FormulaireOptions(moteur: moteur, regler: regler) } else { contenu }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
    }

    @ViewBuilder private var contenu: some View {
        switch moteur.etat {
        case .pret, .vide: moteur.panneau()
        case .chargement: HStack { ProgressView().controlSize(.small); Text("Lecture en cours").foregroundStyle(.secondary) }
        case .erreur(let t):
            Message(texte: t, bouton: "Réessayer") { moteur.etat = .chargement; moteur.activer(); moteur.tic() }
        case .aActiver(let t): Message(texte: t, bouton: "Activer") { moteur.activer() }
        case .refuse(let t):
            Message(texte: t, bouton: "Ouvrir les Réglages") { ReglagesMac.ouvrir(moteur.fiche.autorisation) }
        }
    }
}

struct Message: View {
    let texte: String
    var bouton: String?
    var action: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(texte).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let bouton { Button(bouton, action: action) }
        }
    }
}

struct FormulaireOptions: View {
    let moteur: Moteur
    let regler: (String, ValeurOption) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(moteur.fiche.options) { o in
                switch o.genre {
                case .bascule:
                    Toggle(o.titre, isOn: Binding(get: { moteur.bascule(o.id) }, set: { regler(o.id, .bool($0)) }))
                case .choix(let liste, _):
                    Picker(o.titre, selection: Binding(get: { moteur.choix(o.id) }, set: { regler(o.id, .texte($0)) })) {
                        ForEach(liste, id: \.valeur) { Text($0.titre).tag($0.valeur) }
                    }
                case .nombre(let r, let pas, _, let unite):
                    Stepper(value: Binding(get: { moteur.nombre(o.id) }, set: { regler(o.id, .nombre($0)) }), in: r, step: pas) {
                        Text("\(o.titre) : \(Formats.nombre(moteur.nombre(o.id))) \(unite)")
                    }
                }
            }
        }
    }
}

/// Ligne « libellé … valeur » des panneaux.
struct Ligne: View {
    let titre: String
    let valeur: String
    var couleur: Color?
    var body: some View {
        HStack(spacing: 6) {
            if let couleur { Circle().fill(couleur).frame(width: 7, height: 7) }
            Text(titre).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(valeur).monospacedDigit().lineLimit(1)
        }
        .font(.callout)
    }
}

/// Barre horizontale à une ou plusieurs parts (0…1).
struct Jauge: View {
    let parts: [(valeur: Double, couleur: Color)]
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 1) {
                ForEach(parts.indices, id: \.self) { i in
                    Rectangle().fill(parts[i].couleur).frame(width: max(0, g.size.width * parts[i].valeur.borne(0...1)))
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 8).background(.quaternary).clipShape(Capsule())
    }
}

/// Courbe d'historique dessinée à la main, sans bibliothèque de graphiques.
struct Courbe: View {
    let valeurs: [Double]
    var maximum: Double?
    var couleur: Color = .accentColor
    var capacite = 60
    var body: some View {
        Canvas { ctx, taille in
            guard valeurs.count > 1 else { return }
            let haut = max(maximum ?? valeurs.max() ?? 1, 0.0001)
            let pas = taille.width / CGFloat(capacite - 1)
            let depart = taille.width - pas * CGFloat(valeurs.count - 1)
            var ligne = Path()
            for (i, v) in valeurs.enumerated() {
                let p = CGPoint(x: depart + CGFloat(i) * pas, y: (taille.height - 1) * (1 - (v / haut).borne(0...1)) + 0.5)
                i == 0 ? ligne.move(to: p) : ligne.addLine(to: p)
            }
            var aire = ligne
            aire.addLine(to: CGPoint(x: taille.width, y: taille.height))
            aire.addLine(to: CGPoint(x: depart, y: taille.height))
            ctx.fill(aire, with: .color(couleur.opacity(0.18)))
            ctx.stroke(ligne, with: .color(couleur), lineWidth: 1.5)
        }
        .frame(height: 56)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}

extension Array {
    /// Ajoute une valeur en gardant les plus récentes.
    mutating func pousser(_ e: Element, max n: Int = 60) { append(e); if count > n { removeFirst(count - n) } }
}
