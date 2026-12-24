import AppKit
import ApplicationServices

/// Fenêtre d'une app, lue par l'API publique d'accessibilité.
nonisolated struct FenetreApp: Identifiable, @unchecked Sendable {
    let id: Int
    let titre: String
    fileprivate let element: AXUIElement
}

/// Toutes les lectures se font hors du fil principal : une app bloquée ne doit pas figer la barre.
nonisolated enum Fenetres {
    static var autorise: Bool { AXIsProcessTrusted() }

    /// Affiche la demande de macOS. Appelé seulement quand l'utilisateur se sert de la fonction.
    static func demanderAutorisation() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    @concurrent static func liste(pid: pid_t) async -> [FenetreApp] { lire(pid) }

    private static func lire(_ pid: pid_t) -> [FenetreApp] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        var fenetres = (attribut(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).filter {
            let sousRole = attribut($0, kAXSubroleAttribute) as? String
            return sousRole == kAXStandardWindowSubrole || sousRole == kAXDialogSubrole
        }
        // La fenêtre utilisée en dernier passe en tête : c'est elle que la croix ferme.
        for cle in [kAXMainWindowAttribute, kAXFocusedWindowAttribute] {
            guard let v = attribut(app, cle), CFGetTypeID(v) == AXUIElementGetTypeID(),
                  let i = fenetres.firstIndex(where: { CFEqual($0, v) }) else { continue }
            fenetres.insert(fenetres.remove(at: i), at: 0)
        }
        return fenetres.enumerated().map { i, f in
            let t = attribut(f, kAXTitleAttribute) as? String ?? ""
            return FenetreApp(id: i, titre: t.isEmpty ? "Fenêtre sans titre" : t, element: f)
        }
    }

    /// Ferme la fenêtre la plus récente par son propre bouton, pour que l'app puisse proposer d'enregistrer.
    @concurrent static func fermerPlusRecente(pid: pid_t) async -> Bool { fermer(pid) }

    static func fermer(_ pid: pid_t) -> Bool {
        guard let f = lire(pid).first, let b = attribut(f.element, kAXCloseButtonAttribute),
              CFGetTypeID(b) == AXUIElementGetTypeID() else { return false }
        return AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString) == .success
    }

    @concurrent static func montrer(_ f: FenetreApp) async {
        AXUIElementSetAttributeValue(f.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementSetAttributeValue(f.element, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(f.element, kAXRaiseAction as CFString)
    }

    private static func attribut(_ e: AXUIElement, _ nom: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, nom as CFString, &v) == .success ? v : nil
    }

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
