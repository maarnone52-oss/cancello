import Foundation
import CommonCrypto
import Security

/// Comando del relè eWeLink in rete locale (porta 8081, protocollo "zeroconf").
final class Rele {
    private let reg: Registro
    private let sessione: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 5
        return URLSession(configuration: c)
    }()

    init(reg: Registro) { self.reg = reg }

    // MARK: richiesta HTTP

    private func invia(_ ip: String, _ percorso: String, _ corpo: [String: Any],
                       _ fine: @escaping (_ codice: Int, _ testo: String, _ errore: String?) -> Void) {
        guard let url = URL(string: "http://\(ip.trimmingCharacters(in: .whitespaces)):8081\(percorso)"),
              let dati = try? JSONSerialization.data(withJSONObject: corpo) else {
            fine(0, "", "indirizzo non valido"); return
        }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.httpBody = dati
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("close", forHTTPHeaderField: "Connection")
        sessione.dataTask(with: r) { data, risp, err in
            let codice = (risp as? HTTPURLResponse)?.statusCode ?? 0
            let testo = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            fine(codice, testo, err?.localizedDescription)
        }.resume()
    }

    // MARK: diagnosi

    /// Controlla come risponde la scheda e scrive tutto nel registro.
    func diagnosi(ip: String, deviceID: String) {
        reg.scrivi("Relè: diagnosi su \(ip):8081 …")
        invia(ip, "/zeroconf/info", ["deviceid": deviceID, "data": [String: Any]()]) { codice, testo, errore in
            if let errore = errore {
                self.reg.scrivi("Relè: nessuna risposta sulla porta 8081 (\(errore)). La scheda forse non accetta comandi locali, oppure l'IP è cambiato.")
                return
            }
            self.reg.scrivi("Relè: /zeroconf/info → HTTP \(codice): \(testo.prefix(400))")
            if codice == 200, testo.contains("\"error\":0") || testo.contains("\"error\": 0") {
                self.reg.scrivi("Relè: risponde in modalità DIY (senza chiave) ✔︎")
            } else if codice == 200 {
                self.reg.scrivi("Relè: la porta è aperta. Probabile modalità eWeLink cifrata: serviranno ID dispositivo e chiave.")
            }
        }
    }

    // MARK: impulso

    /// Manda il comando "acceso"; la scheda in modalità inching si spegne da sola dopo 5 s.
    func impulso(imp: Impostazioni, _ fine: @escaping (_ ok: Bool, _ messaggio: String) -> Void) {
        let ip = imp.releIP
        let id = imp.releDeviceID.trimmingCharacters(in: .whitespaces)
        let chiave = imp.releChiave.trimmingCharacters(in: .whitespaces)
        let cifrato = imp.releModo == 2 || (imp.releModo == 0 && !chiave.isEmpty)

        let corpo: [String: Any]
        if cifrato {
            guard !id.isEmpty, !chiave.isEmpty else {
                fine(false, "Per la modalità cifrata servono ID dispositivo e chiave"); return
            }
            guard let c = Self.cifra(#"{"switch":"on"}"#, chiave: chiave) else {
                fine(false, "Errore di cifratura"); return
            }
            corpo = [
                "sequence": String(Int(Date().timeIntervalSince1970 * 1000)),
                "deviceid": id,
                "selfApikey": "123",
                "iv": c.iv,
                "encrypt": true,
                "data": c.dati,
            ]
        } else {
            corpo = ["deviceid": id, "data": ["switch": "on"]]
        }
        reg.scrivi("Relè: invio impulso (\(cifrato ? "cifrato" : "DIY")) a \(ip)")
        invia(ip, "/zeroconf/switch", corpo) { codice, testo, errore in
            if let errore = errore {
                self.reg.scrivi("Relè: errore \(errore)")
                fine(false, "Relè non raggiungibile"); return
            }
            self.reg.scrivi("Relè: HTTP \(codice): \(testo.prefix(300))")
            let ok = codice == 200 && (testo.contains("\"error\":0") || testo.contains("\"error\": 0"))
            fine(ok, ok ? "Impulso inviato" : "Il relè ha rifiutato il comando (vedi registro)")
        }
    }

    // MARK: cifratura eWeLink LAN (AES-128-CBC, chiave = MD5 della device key)

    static func cifra(_ testo: String, chiave: String) -> (iv: String, dati: String)? {
        var md5 = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        let k = Array(chiave.utf8)
        _ = CC_MD5(k, CC_LONG(k.count), &md5)

        var iv = [UInt8](repeating: 0, count: kCCBlockSizeAES128)
        guard SecRandomCopyBytes(kSecRandomDefault, iv.count, &iv) == errSecSuccess else { return nil }

        let ingresso = Array(testo.utf8)
        var uscita = [UInt8](repeating: 0, count: ingresso.count + kCCBlockSizeAES128)
        var scritti = 0
        let esito = CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                            md5, kCCKeySizeAES128, iv, ingresso, ingresso.count,
                            &uscita, uscita.count, &scritti)
        guard esito == CCCryptorStatus(kCCSuccess) else { return nil }
        return (Data(iv).base64EncodedString(), Data(uscita.prefix(scritti)).base64EncodedString())
    }
}
