import Cocoa
import SwiftUI

@NSApplicationMain
final class AppDelegate: NSObject, NSApplicationDelegate {
    var finestra: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        creaMenu()
        let a = Ambiente.condiviso
        let vista = SchermataPrincipale(imp: a.imp, cam: a.cam, reg: a.reg, rele: a.rele)
        finestra = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 900),
                            styleMask: [.titled, .closable, .miniaturizable, .resizable],
                            backing: .buffered, defer: false)
        finestra.title = "Cancello (PROVA)"
        finestra.contentView = NSHostingView(rootView: vista)
        finestra.center()
        finestra.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Menu minimo, così funzionano Cmd+C / Cmd+V / Cmd+Q.
    private func creaMenu() {
        let principale = NSMenu()
        let app = NSMenuItem(); principale.addItem(app)
        let menuApp = NSMenu()
        menuApp.addItem(withTitle: "Esci da Cancello", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        app.submenu = menuApp

        let modifica = NSMenuItem(); principale.addItem(modifica)
        let menuModifica = NSMenu(title: "Modifica")
        menuModifica.addItem(withTitle: "Taglia", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menuModifica.addItem(withTitle: "Copia", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menuModifica.addItem(withTitle: "Incolla", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menuModifica.addItem(withTitle: "Seleziona tutto", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        modifica.submenu = menuModifica
        NSApp.mainMenu = principale
    }
}
