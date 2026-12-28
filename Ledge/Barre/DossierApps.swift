import SwiftUI

/// Apps ouvertes réunies dans une case de la taille d'une icône. Le survol déploie la zone avec toutes les apps.
/// Sa largeur ne dépend pas du nombre d'apps.
struct DossierApps: View {
    let apps: [AppOuverte]
    let taille: CGFloat
    var ouvert = false

    var body: some View {
        let ecart = taille * 0.0625, grande = taille * 0.385
        // Jusqu'à quatre apps, chacune a sa place. Au-delà, la quatrième place réunit les suivantes en réduction.
        let reunies = apps.count > 4
        VStack(spacing: ecart) {
            ForEach(0..<2, id: \.self) { ligne in
                HStack(spacing: ecart) {
                    ForEach(0..<2, id: \.self) { colonne in
                        let i = ligne * 2 + colonne
                        if i == 3, reunies { reduction(grande) } else { icone(i, grande) }
                    }
                }
            }
        }
        .frame(width: taille, height: taille)
        .modifier(MatiereCase(forme: RoundedRectangle(cornerRadius: taille * 0.235, style: .continuous), ouvert: ouvert))
    }

    private func reduction(_ cote: CGFloat) -> some View {
        let ecart = taille * 0.03, petite = (cote - ecart) / 2
        return VStack(spacing: ecart) {
            ForEach(0..<2, id: \.self) { ligne in
                HStack(spacing: ecart) { ForEach(0..<2, id: \.self) { icone(3 + ligne * 2 + $0, petite) } }
            }
        }
    }

    /// Une place vide garde sa taille.
    @ViewBuilder private func icone(_ i: Int, _ cote: CGFloat) -> some View {
        if apps.indices.contains(i) {
            Image(nsImage: Icones.icone(apps[i].url?.path ?? "")).resizable().interpolation(.high).frame(width: cote, height: cote)
        } else { Color.clear.frame(width: cote, height: cote) }
    }
}
