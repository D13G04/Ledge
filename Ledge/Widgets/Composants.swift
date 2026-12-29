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
        HStack(spacing: t * 0.18) {
            if let pochette { VuePochette(image: pochette.image, cote: t * 0.62, enPause: pochette.enPause).frame(width: t * Medaillon.part) } else if let symbole {
                Medaillon(symbole: symbole, jauge: jauge, teinte: teinte)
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
        .padding(.leading, pochette == nil && symbole == nil ? t * 0.14 : 0)
        .lineLimit(1)
        .fixedSize()
    }

    private var textes: some View {
        VStack(alignment: .leading, spacing: 0) {
            ligneValeur(court(valeur))
            if let legende { ligneLegende(court(legende)).foregroundStyle(.primary.opacity(0.65)) }
        }
    }
    private func ligneValeur(_ s: String) -> some View { Text(s).font(.system(size: t * 0.33, weight: .semibold)).monospacedDigit() }
    private func ligneLegende(_ s: String) -> some View { Text(s).font(.system(size: max(9, t * 0.245))).monospacedDigit() }
    /// Un titre long ne doit pas élargir toute la barre.
    private func court(_ s: String) -> String { s.count > 22 ? s.prefix(21).trimmingCharacters(in: .whitespaces) + "…" : s }
}

/// Symbole d'un widget : au centre d'un anneau quand il mesure une part, sinon sur une pastille de sa couleur.
/// Même taille partout, pour un rythme régulier dans la barre.
struct Medaillon: View {
    @Environment(\.tailleBarre) private var t
    @Environment(\.couleurWidget) private var couleur
    @Environment(\.self) private var environnement
    /// Diamètre, en part de la hauteur de la case.
    static let part = 0.74
    let symbole: String
    var jauge: Double?
    var teinte: Color?

    var body: some View {
        let vive = teinte ?? couleur ?? .gray
        ZStack {
            if let jauge {
                let trait = t * 0.085
                Circle().inset(by: trait / 2).stroke(vive.opacity(0.25), lineWidth: trait)
                Circle().inset(by: trait / 2).trim(from: 0, to: jauge.borne(0...1))
                    .stroke(vive, style: StrokeStyle(lineWidth: trait, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: symbole).font(.system(size: t * 0.26, weight: .medium)).foregroundStyle(.primary)
            } else {
                let r = vive.resolve(in: environnement)
                let claire = 0.2126 * r.red + 0.7152 * r.green + 0.0722 * r.blue > 0.72
                Circle().fill(vive.gradient)
                Image(systemName: symbole).font(.system(size: t * 0.34, weight: .medium)).foregroundStyle(claire ? .black.opacity(0.8) : .white)
            }
        }
        .symbolVariant(.fill)
        .frame(width: t * Medaillon.part, height: t * Medaillon.part)
    }
}

/// Case propre à chaque widget, comme un module du Centre de contrôle : une capsule de matière unie, sans contour ni relief.
struct CaseWidget: ViewModifier {
    @Environment(\.tailleBarre) private var t
    var ouvert = false

    func body(content: Content) -> some View {
        content
            .frame(height: t)
            .padding(.leading, t * (1 - Medaillon.part) / 2).padding(.trailing, t * 0.34)
            .modifier(MatiereCase(forme: Capsule(), ouvert: ouvert))
    }
}

/// Matière commune aux cases de la barre : widgets et dossier des apps ouvertes.
struct MatiereCase<Forme: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var theme
    @Environment(\.colorSchemeContrast) private var contraste
    let forme: Forme
    var ouvert = false

    func body(content: Content) -> some View {
        let sombre = theme == .dark
        content
            // Le voile noir garde le texte lisible devant une page blanche, le blanc détache la case.
            .background(.white.opacity(sombre ? (ouvert ? 0.26 : 0.12) : 0.4), in: forme)
            .background(.black.opacity(sombre ? (ouvert ? 0.3 : 0.44) : ouvert ? 0.24 : 0.11), in: forme)
            .overlay { if contraste == .increased { forme.strokeBorder(.primary.opacity(0.6), lineWidth: 1) } }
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
        case .aActiver: Compact(symbole: f.symbole, valeur: tr("Activer"), legende: f.nom)
        case .refuse: Compact(symbole: "lock", valeur: tr("Refusé"), legende: f.nom, teinte: .gray)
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
                Medaillon(symbole: moteur.fiche.symbole).environment(\.tailleBarre, 36).accessibilityHidden(true)
                Text(moteur.fiche.nom).font(.headline)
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
        .environment(\.couleurWidget, moteur.fiche.couleur)
    }

    @ViewBuilder private var contenu: some View {
        switch moteur.etat {
        case .pret, .vide: moteur.panneau()
        case .chargement: HStack { ProgressView().controlSize(.small); Text("Lecture en cours").foregroundStyle(.secondary) }
        case .erreur(let t):
            Message(texte: t, bouton: tr("Réessayer")) { moteur.etat = .chargement; moteur.activer(); moteur.tic() }
        case .aActiver(let t): Message(texte: t, bouton: tr("Activer")) { moteur.activer() }
        case .refuse(let t):
            Message(texte: t, bouton: tr("Ouvrir les Réglages")) { ReglagesMac.ouvrir(moteur.fiche.autorisation) }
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
    var couleur: Color?
    @Environment(\.couleurWidget) private var couleurWidget
    var capacite = 60
    var body: some View {
        let couleur = couleur ?? couleurWidget ?? .accentColor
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
