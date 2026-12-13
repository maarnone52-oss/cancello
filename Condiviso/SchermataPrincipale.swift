import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

func immagineDa(_ d: Data) -> Image? {
    #if os(macOS)
    return NSImage(data: d).map { Image(nsImage: $0) }
    #else
    return UIImage(data: d).map { Image(uiImage: $0) }
    #endif
}

func copiaNegliAppunti(_ s: String) {
    #if os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
    #else
    UIPasteboard.general.string = s
    #endif
}

struct SchermataPrincipale: View {
    @ObservedObject var imp: Impostazioni
    @ObservedObject var cam: Telecamera
    @ObservedObject var reg: Registro
    let rele: Rele

    @State private var premuto = false
    @State private var bloccoFino = Date.distantPast
    @State private var ora = Date()
    @State private var esito = ""
    @State private var esitoOK = true
    @State private var mostraImpostazioni = false
    @State private var mostraRegistro = true
    @State private var indirizzoIncollato = ""

    private let orologio = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    private var secondiBlocco: Int { max(0, Int(ceil(bloccoFino.timeIntervalSince(ora)))) }
    private var bloccato: Bool { secondiBlocco > 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Cancello").font(.system(size: 22, weight: .bold))
                    + Text("  PROVA").font(.system(size: 13, weight: .bold)).foregroundColor(.orange)

                // Immagine della telecamera
                ZStack {
                    Rectangle().fill(Color.black)
                    if let d = cam.immagine, let img = immagineDa(d) {
                        img.resizable().aspectRatio(contentMode: .fit)
                    } else {
                        Text(imp.camUtente.isEmpty
                             ? "Apri Impostazioni e incolla l'indirizzo dell'immagine della telecamera"
                             : cam.stato)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .padding(12)
                    }
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .cornerRadius(10)

                Text(cam.stato).font(.system(size: 12)).foregroundColor(.secondary)

                // Pulsante unico, sotto l'immagine
                pulsante

                if !esito.isEmpty {
                    Text(esito).font(.system(size: 14, weight: .semibold))
                        .foregroundColor(esitoOK ? .green : .red)
                }

                Divider()

                Button(mostraImpostazioni ? "Nascondi impostazioni" : "Impostazioni") {
                    mostraImpostazioni.toggle()
                }
                if mostraImpostazioni { impostazioni }

                Button(mostraRegistro ? "Nascondi registro" : "Mostra registro") { mostraRegistro.toggle() }
                if mostraRegistro { registro }
            }
            .padding(16)
        }
        .onAppear { cam.avvia() }
        .onDisappear { cam.ferma() }
        .onReceive(orologio) { ora = $0 }
    }

    private var pulsante: some View {
        let colore: Color = bloccato ? .gray : (premuto ? .orange : .blue)
        let testo: String = bloccato ? "Attendi \(secondiBlocco) s"
            : (premuto ? "Continua a tenere premuto…" : "TIENI PREMUTO\nApri / Chiudi")
        return ZStack {
            RoundedRectangle(cornerRadius: 18).fill(colore)
            Text(testo)
                .multilineTextAlignment(.center)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(height: 110)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 1.0, maximumDistance: 30, pressing: { p in
            premuto = p && !bloccato
        }, perform: {
            premuto = false
            invia()
        })
    }

    private func invia() {
        guard !bloccato else { return }
        bloccoFino = Date().addingTimeInterval(imp.bloccoSecondi)
        esito = "Invio…"
        esitoOK = true
        rele.impulso(imp: imp) { ok, msg in
            DispatchQueue.main.async {
                esito = msg
                esitoOK = ok
                if !ok { bloccoFino = Date() }
            }
        }
    }

    private var impostazioni: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Telecamera").font(.headline)
            Text("Incolla qui l'indirizzo completo dell'immagine (quello con user= e pwd=) e premi Invio:")
                .font(.system(size: 12)).foregroundColor(.secondary)
            TextField("http://192.168.1.116:85/snapshot.cgi?user=…&pwd=…", text: $indirizzoIncollato, onCommit: usaIndirizzo)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            Button("Usa questo indirizzo") { usaIndirizzo() }
            campo("Indirizzo (IP:porta)", $imp.camHost)
            campo("Utente", $imp.camUtente)
            campo("Password", $imp.camPassword)
            campo("Percorso immagine (vuoto = cerca da sola)", $imp.camPercorso)
            Button("Ricollega telecamera") { cam.riavvia() }

            Text("Relè del cancello").font(.headline).padding(.top, 8)
            campo("Indirizzo IP del relè", $imp.releIP)
            Text("Modalità").font(.system(size: 12)).foregroundColor(.secondary)
            HStack(spacing: 6) {
                sceltaModo("Automatica", 0)
                sceltaModo("DIY", 1)
                sceltaModo("eWeLink cifrata", 2)
            }
            campo("ID dispositivo eWeLink (10 caratteri)", $imp.releDeviceID)
            campo("Chiave dispositivo (devicekey)", $imp.releChiave)
            Button("Controlla il relè (diagnosi)") {
                rele.diagnosi(ip: imp.releIP, deviceID: imp.releDeviceID)
            }
            Text("Blocco pulsante dopo l'impulso: \(Int(imp.bloccoSecondi)) s").font(.system(size: 13))
            Slider(value: $imp.bloccoSecondi, in: 5...20, step: 1)
        }
        .padding(12)
        .background(Color.gray.opacity(0.12))
        .cornerRadius(10)
    }

    private func sceltaModo(_ titolo: String, _ valore: Int) -> some View {
        Button(action: { imp.releModo = valore }) {
            Text(titolo)
                .font(.system(size: 13, weight: imp.releModo == valore ? .bold : .regular))
                .foregroundColor(imp.releModo == valore ? .white : .primary)
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(imp.releModo == valore ? Color.blue : Color.gray.opacity(0.25))
                .cornerRadius(6)
        }
        .buttonStyle(PlainButtonStyle())
    }

    /// Ricava indirizzo, utente e password da un indirizzo completo incollato.
    private func usaIndirizzo() {
        let t = indirizzoIncollato.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let c = URLComponents(string: t), let host = c.host else {
            reg.scrivi("Indirizzo incollato non valido"); return
        }
        imp.camHost = c.port.map { "\(host):\($0)" } ?? host
        let q = c.queryItems ?? []
        let u = q.first { ["user", "usr", "username"].contains($0.name.lowercased()) }?.value
        let p = q.first { ["pwd", "pass", "password"].contains($0.name.lowercased()) }?.value
        if let u = u { imp.camUtente = u }
        if let p = p { imp.camPassword = p }
        if u != nil || p != nil {
            imp.camPercorso = "\(c.path)?user={U}&pwd={P}"
        } else {
            imp.camPercorso = c.path
        }
        reg.scrivi("Telecamera: indirizzo impostato (\(imp.camHost)\(c.path))")
        indirizzoIncollato = ""
        cam.riavvia()
    }

    private func campo(_ titolo: String, _ valore: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titolo).font(.system(size: 12)).foregroundColor(.secondary)
            TextField(titolo, text: valore)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .disableAutocorrection(true)
        }
    }

    private var registro: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Registro").font(.headline)
                Spacer()
                Button(action: { copiaNegliAppunti(reg.testo) }) { Text("Copia") }
                Button(action: { reg.svuota() }) { Text("Svuota") }
            }
            ScrollView {
                Text(reg.testo.isEmpty ? "—" : reg.testo)
                    .font(.system(size: 11, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 200)
            .padding(6)
            .background(Color.gray.opacity(0.12))
            .cornerRadius(8)
        }
    }
}
