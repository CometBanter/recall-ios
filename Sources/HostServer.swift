import Foundation
import Network
import UIKit
import CoreImage

// MARK: - Local Wi-Fi server

final class LocalHTTPServer: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var lastError: String? = nil
    @Published var port: UInt16 = 8080

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "recall.http")
    private var connections: [NWConnection] = []

    var examProvider: () -> [ExamRecord] = { [] }

    func start(preferredPort: UInt16 = 8080) {
        stop()
        port = preferredPort
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: preferredPort) ?? 8080)
            listener.service = NWListener.Service(name: "Recall", type: "_recall._tcp")
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .ready: self?.isRunning = true
                    case .failed(let error):
                        self?.isRunning = false
                        self?.lastError = error.localizedDescription
                    default: break
                    }
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            lastError = error.localizedDescription
            isRunning = false
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        connections.forEach { $0.cancel() }
        connections.removeAll()
        DispatchQueue.main.async { self.isRunning = false }
    }

    // MARK: connection handling

    private func handle(_ connection: NWConnection) {
        connections.append(connection)
        connection.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.drop(connection) }
            if case .cancelled = state { self?.drop(connection) }
        }
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func drop(_ connection: NWConnection) {
        connections.removeAll { $0 === connection }
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var accumulated = buffer
            if let data { accumulated.append(data) }
            if let error {
                connection.cancel()
                self.drop(connection)
                _ = error
                return
            }
            if let headerEnd = accumulated.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: accumulated[..<headerEnd.lowerBound], as: UTF8.self)
                self.respond(to: head, on: connection)
                return
            }
            if isComplete {
                connection.cancel()
                self.drop(connection)
                return
            }
            self.receive(on: connection, buffer: accumulated)
        }
    }

    private func respond(to head: String, on connection: NWConnection) {
        let firstLine = head.components(separatedBy: "\r\n").first ?? ""
        let parts = firstLine.components(separatedBy: " ")
        let path = parts.count > 1 ? parts[1] : "/"

        let body: String
        let contentType: String
        if path == "/" || path.isEmpty {
            body = ExamWeb.index(exams: examProvider())
            contentType = "text/html; charset=utf-8"
        } else if path.hasPrefix("/exam/") {
            let id = String(path.dropFirst("/exam/".count))
            if let record = examProvider().first(where: { $0.id == id }) {
                body = ExamWeb.quizPage(record)
                contentType = "text/html; charset=utf-8"
            } else {
                body = ExamWeb.notFound()
                contentType = "text/html; charset=utf-8"
            }
        } else if path == "/health" {
            body = "ok"
            contentType = "text/plain; charset=utf-8"
        } else {
            body = ExamWeb.notFound()
            contentType = "text/html; charset=utf-8"
        }

        let bodyData = Data(body.utf8)
        var response = Data()
        response.append(Data("HTTP/1.1 200 OK\r\n".utf8))
        response.append(Data("Content-Type: \(contentType)\r\n".utf8))
        response.append(Data("Content-Length: \(bodyData.count)\r\n".utf8))
        response.append(Data("Cache-Control: no-store\r\n".utf8))
        response.append(Data("Connection: close\r\n\r\n".utf8))
        response.append(bodyData)

        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
            self.drop(connection)
        })
    }
}

// MARK: - Local address

enum LocalNetwork {
    static func wifiAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let family = interface.ifa_addr.pointee.sa_family
            guard family == UInt8(AF_INET) else { continue }
            let name = String(cString: interface.ifa_name)
            guard name == "en0" || name == "en1" else { continue }
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let addr = interface.ifa_addr
            if getnameinfo(addr, socklen_t(interface.ifa_addr.pointee.sa_len),
                           &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                address = String(cString: hostname)
            }
        }
        return address
    }

    static func qrCode(_ string: String) -> UIImage? {
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data(string.utf8), forKey: "inputMessage")
        filter?.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter?.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Web pages served over Wi-Fi

enum ExamWeb {
    static func index(exams: [ExamRecord]) -> String {
        let rows = exams.map { record in
            """
            <a class="card" href="/exam/\(record.id)">
              <div class="ico">\(initial(record.title))</div>
              <div class="grow">
                <div class="t">\(escape(record.title))</div>
                <div class="m">\(record.totalQuestions) questions · \(record.answersFound) answers saved</div>
              </div>
              <div class="arrow">›</div>
            </a>
            """
        }.joined(separator: "\n")
        return shell(title: "Recall", body: """
        <header>
          <div class="brand"><span class="dot"></span> Recall</div>
          <div class="tag">offline exam trainer · hosted</div>
        </header>
        <h1>Your exams</h1>
        <p class="sub">Open one to practise on this device. Answers are checked here, no internet needed.</p>
        <div class="list">\(rows.isEmpty ? "<p class='sub'>No exams yet.</p>" : rows)</div>
        """)
    }

    static func quizPage(_ record: ExamRecord) -> String {
        let questions = record.form.questions.map { q in
            let choices = q.choices.map { "\"\(escapeJS($0))\"" }.joined(separator: ",")
            let answers = q.answers.map { "\"\(escapeJS($0))\"" }.joined(separator: ",")
            return "{q:\"\(escapeJS(q.question))\",type:\"\(q.type)\",choices:[\(choices)],answers:[\(answers)],multi:\(q.isMultiSelect)}"
        }.joined(separator: ",")
        let rtl = record.title.range(of: "\\p{Arabic}", options: .regularExpression) != nil
        return shell(title: record.title, rtl: rtl, body: """
        <header>
          <a class="back" href="/">‹</a>
          <div class="brand small"><span class="dot"></span> Recall</div>
        </header>
        <h1>\(escape(record.title))</h1>
        <p class="sub">\(record.totalQuestions) questions · practice offline</p>
        <div id="app"></div>
        <script>
        const DATA = [\(questions)];
        let idx = 0, correct = 0, answered = 0;
        function render() {
          const q = DATA[idx];
          if (!q) { done(); return; }
          const opts = q.choices.map((c, i) => `<button class="opt" data-i="${i}" onclick="pick(${i})">${c}</button>`).join('');
          document.getElementById('app').innerHTML = `
            <div class="progress"><span style="width:${(idx/DATA.length*100).toFixed(1)}%"></span></div>
            <div class="card q">
              <div class="m">Question ${idx+1} of ${DATA.length}</div>
              <div class="qt">${q.q}</div>
              <div class="opts">${opts || '<input id="typed" class="typed" placeholder="Type your answer">'}</div>
              <div id="fb" class="fb"></div>
              <button class="primary" onclick="check()">Check answer</button>
            </div>`;
        }
        function pick(i) {
          document.querySelectorAll('.opt').forEach(el => el.classList.toggle('sel', +el.dataset.i === i));
        }
        function check() {
          const q = DATA[idx];
          const fb = document.getElementById('fb');
          let given = [];
          if (q.choices.length) {
            given = [...document.querySelectorAll('.opt.sel')].map(el => el.textContent);
          } else {
            const t = document.getElementById('typed');
            given = t ? [t.value] : [];
          }
          const norm = s => (s||'').trim().toLowerCase().replace(/\\s+/g,' ');
          const expected = q.answers.map(norm).filter(Boolean);
          const ok = expected.length > 0 && given.map(norm).sort().join('|') === expected.sort().join('|');
          if (ok) correct++;
          answered++;
          fb.innerHTML = expected.length === 0
            ? `<div class="note">No answer saved for this one.</div>`
            : `<div class="note ${ok ? 'ok' : 'bad'}">${ok ? 'Correct' : 'Correct answer: ' + q.answers.join(' · ')}</div>`;
          document.querySelector('.primary').textContent = idx + 1 < DATA.length ? 'Next' : 'See results';
          document.querySelector('.primary').onclick = () => { idx++; render(); };
        }
        function done() {
          const pct = answered ? Math.round(correct / answered * 100) : 0;
          document.getElementById('app').innerHTML = `<div class="card q"><div class="big">${pct}%</div><div class="m">${correct} correct of ${answered}</div><a class="primary" href="/">Back to library</a></div>`;
        }
        render();
        </script>
        """)
    }

    static func notFound() -> String {
        shell(title: "Not found", body: "<h1>Not found</h1><p class='sub'>That page isn't here.</p><a class='primary' href='/'>Back</a>")
    }

    static func shell(title: String, rtl: Bool = false, body: String) -> String {
        """
        <!doctype html>
        <html lang="en" dir="\(rtl ? "rtl" : "ltr")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
        <title>\(escape(title))</title>
        <style>
        :root { --bg:#F8F6F1; --surface:#fff; --ink:#151412; --muted:#6B6860; --outline:#E4E0D6; --violet:#5B3DF5; --lime:#C9F269; --limeInk:#2E4705; --coral:#FCEAE5; --coralInk:#9E2F1B; --soft:#EBE6FF; }
        @media (prefers-color-scheme: dark) { :root { --bg:#111115; --surface:#1B1B22; --ink:#F4F3EE; --muted:#9E9B92; --outline:#2D2D38; --soft:#271F52; --limeInk:#D6F785; --coral:#3A1E19; --coralInk:#FFB4A4; } }
        * { box-sizing:border-box; }
        body { margin:0; padding:20px 18px 60px; background:var(--bg); color:var(--ink); font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Inter,system-ui,sans-serif; }
        header { display:flex; align-items:center; justify-content:space-between; margin-bottom:18px; }
        .brand { display:flex; align-items:center; gap:8px; font-weight:700; font-size:18px; }
        .brand.small { font-size:15px; }
        .dot { width:12px; height:12px; border-radius:4px; background:var(--violet); display:inline-block; }
        .tag { font-size:11px; color:var(--muted); letter-spacing:.04em; text-transform:uppercase; font-family:ui-monospace,SFMono-Regular,monospace; }
        h1 { font-size:30px; letter-spacing:-.02em; margin:0 0 6px; }
        .sub { color:var(--muted); font-size:14px; margin:0 0 18px; line-height:1.45; }
        .list { display:flex; flex-direction:column; gap:10px; }
        .card { display:flex; align-items:center; gap:12px; background:var(--surface); border:1px solid var(--outline); border-radius:22px; padding:14px; text-decoration:none; color:inherit; }
        .card.q { display:block; padding:18px; }
        .ico { width:46px; height:46px; border-radius:14px; background:var(--soft); color:var(--violet); display:grid; place-items:center; font-weight:700; }
        .grow { flex:1; }
        .t { font-weight:600; font-size:15px; }
        .m { color:var(--muted); font-size:12.5px; }
        .arrow { color:var(--muted); font-size:20px; }
        .qt { font-size:21px; font-weight:650; margin:10px 0 14px; line-height:1.35; }
        .opts { display:flex; flex-direction:column; gap:9px; }
        .opt { text-align:start; padding:14px; border-radius:15px; border:1.2px solid var(--outline); background:transparent; color:inherit; font-size:15px; font-family:inherit; }
        .opt.sel { background:var(--soft); border-color:var(--violet); color:var(--violet); font-weight:600; }
        .typed { width:100%; padding:14px; border-radius:15px; border:1.2px solid var(--outline); background:var(--surface); color:inherit; font-size:15px; font-family:inherit; }
        .primary { display:block; width:100%; margin-top:16px; padding:16px; border:none; border-radius:999px; background:var(--violet); color:#fff; font-size:16px; font-weight:600; text-align:center; text-decoration:none; font-family:inherit; }
        .progress { height:6px; background:var(--outline); border-radius:999px; overflow:hidden; margin-bottom:14px; }
        .progress span { display:block; height:100%; background:var(--violet); }
        .fb .note { margin-top:12px; padding:12px 14px; border-radius:14px; font-size:14px; }
        .fb .ok { background:var(--lime); color:var(--limeInk); }
        .fb .bad { background:var(--coral); color:var(--coralInk); }
        .big { font-size:56px; font-weight:700; letter-spacing:-.03em; }
        .back { text-decoration:none; color:var(--muted); font-size:22px; }
        </style>
        </head>
        <body>
        \(body)
        </body>
        </html>
        """
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func escapeJS(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
    }

    static func initial(_ title: String) -> String {
        String(title.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
    }
}
