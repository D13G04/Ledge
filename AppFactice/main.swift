import AppKit

/// Petite app sans données : seule cible permise pour essayer « fermer » et « tout quitter ».
let app = NSApplication.shared
app.setActivationPolicy(.regular)
var fenetres: [NSWindow] = []
for i in 1...3 {
    let f = NSWindow(contentRect: NSRect(x: 80 + 40 * i, y: 500 - 40 * i, width: 260, height: 140),
                     styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    f.title = "Factice \(i)"
    f.isReleasedWhenClosed = false
    f.orderFront(nil)
    fenetres.append(f)
}
app.dockTile.badgeLabel = "5"
/// Avec `--refuse`, elle refuse de quitter, comme une app bloquée : pour essayer « Forcer à quitter ».
final class Refus: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { .terminateCancel }
}
let refus = Refus()
if CommandLine.arguments.contains("--refuse") { app.delegate = refus }
app.run()
