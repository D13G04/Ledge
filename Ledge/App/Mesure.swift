import AppKit

/// `--mesure fichier` : relève la consommation réelle de l'app au repos pendant 45 s, puis quitte.
enum Mesure {
    static func lancer(ledge: Ledge, vers sortie: URL) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            let c0 = processeur(), r0 = Horloge.partagee.reveils, t0 = Date.now
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
                let s = Date.now.timeIntervalSince(t0)
                let texte = String(format: "processeur moyen %.2f %% d'un cœur, mémoire %.0f Mo, %d réveils du minuteur en %.0f s, relevés actifs : %@, fenêtre réellement à l'écran : %@\nwidgets : %@\n",
                                   (processeur() - c0) / s * 100, memoire() / 1_048_576, Horloge.partagee.reveils - r0, s,
                                   Horloge.partagee.suspendue ? "non" : "oui",
                                   NSApp.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) } ? "oui" : "non",
                                   ledge.magasin.profil.widgets.compactMap { ledge.widgets.moteurs[$0.id]?.description }.joined(separator: " ; "))
                try? texte.write(to: sortie, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
        }
    }
    private static func processeur() -> Double {
        var u = rusage(); getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
    }
    /// Même mesure que la colonne « Mémoire » du Moniteur d'activité.
    private static func memoire() -> Double {
        var i = task_vm_info_data_t()
        var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return r == KERN_SUCCESS ? Double(i.phys_footprint) : 0
    }
}
