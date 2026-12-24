import Foundation

/// Le seul minuteur de l'app. Les réveils proches sont regroupés, et rien ne tourne sans abonné
/// ou quand la barre n'est pas visible. Les alarmes (fin d'un minuteur) sonnent dans tous les cas.
final class Horloge {
    static let partagee = Horloge()

    private struct Abonne { var periode: Double; var prochain: Date; let action: () -> Void }
    private var abonnes: [UUID: Abonne] = [:]
    private var alarmes: [UUID: (date: Date, action: () -> Void)] = [:]
    private var minuteur: Timer?
    private(set) var reveils = 0

    var suspendue = false {
        didSet {
            guard suspendue != oldValue else { return }
            if !suspendue { for k in abonnes.keys { abonnes[k]!.prochain = .now } }
            reprogrammer()
        }
    }

    func abonner(periode: Double, _ action: @escaping () -> Void) -> UUID {
        let id = UUID()
        abonnes[id] = Abonne(periode: periode, prochain: .now + periode, action: action)
        reprogrammer()
        return id
    }
    func changer(_ id: UUID, periode: Double) {
        guard abonnes[id] != nil, abonnes[id]!.periode != periode else { return }
        abonnes[id]!.periode = periode
        abonnes[id]!.prochain = .now + periode
        reprogrammer()
    }
    func alarme(_ date: Date, _ action: @escaping () -> Void) -> UUID {
        let id = UUID(); alarmes[id] = (date, action); reprogrammer(); return id
    }
    func annuler(_ id: UUID?) {
        guard let id else { return }
        abonnes[id] = nil; alarmes[id] = nil; reprogrammer()
    }

    private func reprogrammer() {
        minuteur?.invalidate(); minuteur = nil
        let actifs = suspendue ? [] : Array(abonnes.values)
        let dates = actifs.map(\.prochain) + alarmes.values.map(\.date)
        guard let prochaine = dates.min() else { return }
        let t = Timer(fire: max(prochaine, .now), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.sonner() }
        }
        let courte = actifs.map(\.periode).min() ?? 10
        t.tolerance = alarmes.values.contains { $0.date <= prochaine } ? 0.1 : min(1, courte * 0.15)
        RunLoop.main.add(t, forMode: .common)
        minuteur = t
    }

    private func sonner() {
        reveils += 1
        let maintenant = Date.now
        var actions: [() -> Void] = []
        if !suspendue {
            for (k, a) in abonnes where a.prochain <= maintenant + a.periode * 0.25 {
                abonnes[k]!.prochain = maintenant + a.periode
                actions.append(a.action)
            }
        }
        for (k, a) in alarmes where a.date <= maintenant { alarmes[k] = nil; actions.append(a.action) }
        actions.forEach { $0() }
        reprogrammer()
    }
}
