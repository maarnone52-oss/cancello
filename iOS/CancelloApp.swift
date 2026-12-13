import SwiftUI

@main
struct CancelloApp: App {
    private let a = Ambiente.condiviso
    var body: some Scene {
        WindowGroup {
            SchermataPrincipale(imp: a.imp, cam: a.cam, reg: a.reg, rele: a.rele)
        }
    }
}
