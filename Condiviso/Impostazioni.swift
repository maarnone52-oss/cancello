import Foundation
import Combine

/// Impostazioni salvate sul dispositivo.
final class Impostazioni: ObservableObject {
    private let d = UserDefaults.standard

    @Published var camHost: String { didSet { d.set(camHost, forKey: "camHost") } }
    @Published var camUtente: String { didSet { d.set(camUtente, forKey: "camUtente") } }
    @Published var camPassword: String { didSet { d.set(camPassword, forKey: "camPassword") } }
    /// Percorso dell'immagine; vuoto = ricerca automatica.
    @Published var camPercorso: String { didSet { d.set(camPercorso, forKey: "camPercorso") } }

    @Published var releIP: String { didSet { d.set(releIP, forKey: "releIP") } }
    /// 0 = automatico, 1 = DIY (senza chiave), 2 = eWeLink LAN cifrato
    @Published var releModo: Int { didSet { d.set(releModo, forKey: "releModo") } }
    @Published var releDeviceID: String { didSet { d.set(releDeviceID, forKey: "releDeviceID") } }
    @Published var releChiave: String { didSet { d.set(releChiave, forKey: "releChiave") } }
    /// Secondi di blocco del pulsante dopo ogni impulso.
    @Published var bloccoSecondi: Double { didSet { d.set(bloccoSecondi, forKey: "bloccoSecondi") } }

    init() {
        camHost = d.string(forKey: "camHost") ?? "192.168.1.116:85"
        camUtente = d.string(forKey: "camUtente") ?? ""
        camPassword = d.string(forKey: "camPassword") ?? ""
        camPercorso = d.string(forKey: "camPercorso") ?? "/snapshot.cgi?user={U}&pwd={P}"
        releIP = d.string(forKey: "releIP") ?? "192.168.1.209"
        releModo = d.object(forKey: "releModo") as? Int ?? 0
        releDeviceID = d.string(forKey: "releDeviceID") ?? "1000be5cdf"
        releChiave = d.string(forKey: "releChiave") ?? ""
        bloccoSecondi = d.object(forKey: "bloccoSecondi") as? Double ?? 7
    }
}

/// Registro dei messaggi, da copiare e incollare a Claude.
final class Registro: ObservableObject {
    @Published private(set) var righe: [String] = []
    private let f: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f }()

    func scrivi(_ s: String) {
        let riga = "\(f.string(from: Date()))  \(s)"
        DispatchQueue.main.async {
            self.righe.append(riga)
            if self.righe.count > 300 { self.righe.removeFirst(self.righe.count - 300) }
        }
    }
    var testo: String { righe.joined(separator: "\n") }
    func svuota() { righe.removeAll() }
}

/// Oggetti condivisi dall'app.
final class Ambiente {
    static let condiviso = Ambiente()
    let imp = Impostazioni()
    let reg = Registro()
    lazy var cam = Telecamera(imp: imp, reg: reg)
    lazy var rele = Rele(reg: reg)
}
