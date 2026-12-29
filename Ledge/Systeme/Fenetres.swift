import AppKit

/// Place des fenêtres à l'écran, pour que la barre les évite. Ledge ne lit pas leur contenu et ne les commande pas.
nonisolated enum Fenetres {
    /// Cadres des fenêtres ordinaires visibles, sans titre ni contenu : aucune autorisation requise.
    static func cadresVisibles(sauf pid: pid_t) -> [CGRect] {
        let liste = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return liste.compactMap { f in
            guard (f[kCGWindowLayer as String] as? Int) == 0,
                  (f[kCGWindowOwnerPID as String] as? pid_t) != pid,
                  (f[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let b = f[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b), r.width > 60, r.height > 60 else { return nil }
            return r
        }
    }
}
