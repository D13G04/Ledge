import AppKit

/// Bord bas de l'écran : rappelle la barre cachée quand la souris y arrive, avec ou sans fichier en main.
/// Pendant un glissement, macOS n'envoie plus les événements de survol : il faut être une destination de dépôt.
final class VueDeclencheur: NSView {
    var survol: (Bool) -> Void = { _ in }
    var glissement: () -> Void = {}

    init() {
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL, .URL, .string, .png, .tiff] + NSFilePromiseReceiver.readableDraggedTypes.map { .init($0) })
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { survol(true) }
    override func mouseExited(with event: NSEvent) { survol(false) }

    // Le bord signale le passage mais n'accepte rien : le dépôt se fait sur la barre.
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { glissement(); return [] }
}
