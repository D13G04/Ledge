import AppKit
import ImageIO
import SwiftUI

/// Cherche la pochette du morceau annoncé par Spotify ou Musique.
nonisolated enum Pochettes {
    enum Accord { case oui, aDemander, non }

    /// Spotify : son service public donne l'image d'un morceau, sans compte ni autorisation.
    static func spotify(_ identifiant: String) async -> CGImage? {
        let p = identifiant.split(separator: ":")
        guard p.count == 3, p[0] == "spotify", p[1] == "track", p[2].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        guard let d = await Internet.pochetteSpotify(morceau: String(p[2])) else { return nil }
        return await reduire(d)
    }

    /// Musique garde ses pochettes pour elle : il faut l'accord d'automatisation.
    static func musique() async -> CGImage? {
        let f = URL.temporaryDirectory.appending(path: "ledge-pochette-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: f) }
        let script = ["on run a", "tell application \"Music\" to set d to raw data of artwork 1 of current track",
                      "set f to open for access POSIX file (item 1 of a) with write permission", "write d to f", "close access f", "end run"]
        guard await Commande.lire("/usr/bin/osascript", script.flatMap { ["-e", $0] } + [f.path]) != nil,
              let d = try? Data(contentsOf: f) else { return nil }
        return await reduire(d)
    }

    /// Lit l'accord déjà donné ou refusé, sans rien demander à l'utilisateur.
    @concurrent static func accordMusique() async -> Accord {
        let cible = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Music")
        guard let desc = cible.aeDesc else { return .non }
        return switch AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false) {
        case noErr: .oui
        case OSStatus(errAEEventWouldRequireUserConsent): .aDemander
        default: .non
        }
    }

    /// Une pochette peut peser plusieurs Mo : seule une petite version reste en mémoire.
    @concurrent private static func reduire(_ d: Data) async -> CGImage? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                         kCGImageSourceCreateThumbnailWithTransform: true,
                                                         kCGImageSourceThumbnailMaxPixelSize: 256] as CFDictionary)
    }
}

/// Carré de la pochette. Sans image, il garde sa place pour que la barre ne change pas de largeur.
struct VuePochette: View {
    let image: CGImage?
    let cote: CGFloat
    var enPause = false
    var body: some View {
        let forme = RoundedRectangle(cornerRadius: cote * 0.18, style: .continuous)
        ZStack {
            if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill() }
            else { Rectangle().fill(.primary.opacity(0.1)) }
            if enPause, image != nil { Color.black.opacity(0.45) }
            if enPause || image == nil {
                Image(systemName: enPause ? "pause.fill" : "music.note").font(.system(size: cote * 0.4))
                    .foregroundStyle(image == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
            }
        }
        .frame(width: cote, height: cote)
        .clipShape(forme)
        .overlay(forme.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
