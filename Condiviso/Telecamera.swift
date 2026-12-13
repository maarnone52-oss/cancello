import Foundation
import Combine

/// Scarica di continuo l'immagine JPEG della telecamera.
final class Telecamera: NSObject, ObservableObject, URLSessionTaskDelegate {
    @Published var immagine: Data?
    @Published var stato = "In attesa"

    private let imp: Impostazioni
    private let reg: Registro
    private var attivo = false
    private var generazione = 0
    private var utente = ""
    private var password = ""
    private var ultimoErrore = ""

    private lazy var sessione: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 5
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()

    /// Percorsi provati nella ricerca automatica. {U} e {P} = utente e password.
    static let candidati = [
        "/snapshot.cgi?user={U}&pwd={P}",
        "/tmpfs/auto.jpg",
        "/tmpfs/snap.jpg",
        "/web/tmpfs/auto.jpg",
        "/cgi-bin/hi3510/snap.cgi?&-getstream&-chn=1",
        "/snapshot.jpg",
        "/image.jpg",
        "/cgi-bin/snapshot.cgi",
    ]

    init(imp: Impostazioni, reg: Registro) {
        self.imp = imp
        self.reg = reg
    }

    func avvia() {
        DispatchQueue.main.async {
            self.generazione += 1
            self.attivo = true
            let g = self.generazione
            if self.imp.camPercorso.trimmingCharacters(in: .whitespaces).isEmpty {
                self.reg.scrivi("Telecamera: ricerca automatica dell'indirizzo immagine")
                self.cerca(0, g)
            } else {
                self.ciclo(g)
            }
        }
    }

    func ferma() {
        DispatchQueue.main.async { self.attivo = false; self.generazione += 1 }
    }

    func riavvia() { ferma(); avvia() }

    private func url(_ percorso: String) -> URL? {
        let u = imp.camUtente.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let p = imp.camPassword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        var s = percorso.replacingOccurrences(of: "{U}", with: u).replacingOccurrences(of: "{P}", with: p)
        // numero casuale per non ricevere immagini vecchie dalla cache
        s += (s.contains("?") ? "&" : "?") + "_t=\(Int(Date().timeIntervalSince1970 * 1000))"
        let host = imp.camHost.trimmingCharacters(in: .whitespaces)
        return URL(string: "http://\(host)\(s.hasPrefix("/") ? s : "/" + s)")
    }

    private func scarica(_ percorso: String, _ fine: @escaping (Data?, String) -> Void) {
        guard let u = url(percorso) else { fine(nil, "indirizzo non valido"); return }
        utente = imp.camUtente
        password = imp.camPassword
        var r = URLRequest(url: u)
        if !utente.isEmpty {
            let cred = Data("\(utente):\(password)".utf8).base64EncodedString()
            r.setValue("Basic \(cred)", forHTTPHeaderField: "Authorization")
        }
        sessione.dataTask(with: r) { data, risp, err in
            if let err = err { fine(nil, err.localizedDescription); return }
            let codice = (risp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data = data, codice == 200 else { fine(nil, "risposta HTTP \(codice)"); return }
            if data.count > 3, data[0] == 0xFF, data[1] == 0xD8 { fine(data, "") }
            else { fine(nil, "non è un'immagine JPEG (\(data.count) byte)") }
        }.resume()
    }

    private func cerca(_ i: Int, _ g: Int) {
        guard attivo, g == generazione else { return }
        if i >= Self.candidati.count {
            stato = "Immagine non trovata: controlla indirizzo, utente e password"
            reg.scrivi("Telecamera: nessun indirizzo immagine funziona. Riprovo tra 10 s")
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.cerca(0, g) }
            return
        }
        let p = Self.candidati[i]
        stato = "Cerco l'immagine… (\(i + 1)/\(Self.candidati.count))"
        scarica(p) { data, errore in
            DispatchQueue.main.async {
                if let data = data {
                    self.reg.scrivi("Telecamera: TROVATO \(p)")
                    self.imp.camPercorso = p
                    self.immagine = data
                    self.ciclo(g)
                } else {
                    self.reg.scrivi("Telecamera: \(p) → \(errore)")
                    self.cerca(i + 1, g)
                }
            }
        }
    }

    private func ciclo(_ g: Int) {
        guard attivo, g == generazione else { return }
        scarica(imp.camPercorso) { data, errore in
            DispatchQueue.main.async {
                guard self.attivo, g == self.generazione else { return }
                if let data = data {
                    self.immagine = data
                    self.stato = "Telecamera collegata"
                    self.ultimoErrore = ""
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.ciclo(g) }
                } else {
                    self.stato = "Telecamera non raggiungibile: \(errore)"
                    if errore != self.ultimoErrore { self.reg.scrivi("Telecamera: \(errore)") }
                    self.ultimoErrore = errore
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.ciclo(g) }
                }
            }
        }
    }

    // Autenticazione Basic/Digest se la telecamera la chiede
    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let m = challenge.protectionSpace.authenticationMethod
        if (m == NSURLAuthenticationMethodHTTPBasic || m == NSURLAuthenticationMethodHTTPDigest),
           challenge.previousFailureCount == 0, !utente.isEmpty {
            completionHandler(.useCredential, URLCredential(user: utente, password: password, persistence: .forSession))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}
