import AppKit

let app = NSApplication.shared
let delegue = DelegueApp()
app.delegate = delegue
app.setActivationPolicy(.accessory)
app.run()
