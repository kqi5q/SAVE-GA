import SwiftUI
import WebKit
import Network
import UIKit

@main struct SaveGarageApp: App {
    var body: some Scene {
        WindowGroup { Home().preferredColorScheme(.dark) }
    }
}

final class LocalFiles: ObservableObject {
    @Published private(set) var url: URL?
    @Published private(set) var failure: String?
    private let queue = DispatchQueue(label: "dev.savegarage.loopback")
    private var listener: NWListener?
    private let root = Bundle.main.url(forResource: "Web", withExtension: nil)

    func start() {
        guard listener == nil else { return }
        guard let root = root, FileManager.default.fileExists(atPath: root.appendingPathComponent("index.html").path) else {
            failure = "Missing bundled editor resources"; return
        }
        do {
            let p = NWParameters.tcp
            p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            let l = try NWListener(using: p)
            listener = l
            l.stateUpdateHandler = { [weak self, weak l] state in
                DispatchQueue.main.async {
                    switch state {
                    case .ready:
                        if let port = l?.port?.rawValue {
                            self?.url = URL(string: "http://127.0.0.1:\(port)/")
                        } else { self?.failure = "Local engine port unavailable" }
                    case .failed(let e): self?.failure = e.localizedDescription
                    default: break
                    }
                }
            }
            l.newConnectionHandler = { [weak self] c in
                guard let self = self else { c.cancel(); return }
                c.start(queue: self.queue)
                self.receive(c, Data())
            }
            l.start(queue: queue)
        } catch { failure = error.localizedDescription }
    }
    deinit { listener?.cancel() }

    private func receive(_ c: NWConnection, _ prior: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, done, error in
            guard let self = self, error == nil else { c.cancel(); return }
            var bytes = prior
            if let data = data { bytes.append(data) }
            guard bytes.count <= 32768 else { c.cancel(); return }
            if bytes.range(of: Data([13,10,13,10])) != nil {
                self.serve(c, bytes)
            } else if done { c.cancel() }
            else { self.receive(c, bytes) }
        }
    }
    private func serve(_ c: NWConnection, _ bytes: Data) {
        guard let text = String(data: bytes, encoding: .utf8),
              let line = text.components(separatedBy: "\r\n").first else { c.cancel(); return }
        let pieces = line.split(separator: " ")
        guard pieces.count == 3, pieces[0] == "GET",
              let raw = pieces[1].split(separator: "?", maxSplits: 1).first,
              let path = String(raw).removingPercentEncoding, path.hasPrefix("/"),
              !path.contains("\\"), let root = root else {
            send(c, status: "400 Bad Request", type: "text/plain", data: Data()); return
        }
        let parts = path.split(separator: "/")
        guard !parts.contains(where: { $0 == "." || $0 == ".." }) else {
            send(c, status: "403 Forbidden", type: "text/plain", data: Data()); return
        }
        let relative = parts.isEmpty ? "index.html" : parts.joined(separator: "/")
        let file = root.appendingPathComponent(relative).standardizedFileURL
        guard file.path.hasPrefix(root.standardizedFileURL.path + "/"),
              let contents = try? Data(contentsOf: file) else {
            send(c, status: "404 Not Found", type: "text/plain", data: Data()); return
        }
        let types = ["html":"text/html; charset=utf-8", "js":"text/javascript; charset=utf-8",
                     "mjs":"text/javascript; charset=utf-8", "css":"text/css; charset=utf-8",
                     "json":"application/json", "wasm":"application/wasm", "zip":"application/zip",
                     "py":"text/plain; charset=utf-8", "txt":"text/plain; charset=utf-8"]
        send(c, status: "200 OK", type: types[file.pathExtension] ?? "application/octet-stream", data: contents)
    }
    private func send(_ c: NWConnection, status: String, type: String, data: Data) {
        let headers = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(data.count)\r\nConnection: close\r\nX-Content-Type-Options: nosniff\r\nCache-Control: no-store\r\nContent-Security-Policy: default-src 'none'; script-src 'self' 'unsafe-eval' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; worker-src 'self' blob:; font-src 'self'; base-uri 'none'; form-action 'none'\r\n\r\n"
        var response = Data(headers.utf8)
        response.append(data)
        c.send(content: response, completion: .contentProcessed { _ in c.cancel() })
    }
}

struct Home: View {
    @StateObject private var server = LocalFiles()
    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.045, blue: 0.085).ignoresSafeArea()
            if let url = server.url {
                LocalEditor(url: url)
            } else if let error = server.failure {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                    Text("تعذر تشغيل المحرك").font(.headline)
                    Text(error).font(.caption)
                }.padding()
            } else {
                VStack(spacing: 18) {
                    ProgressView().tint(.purple)
                    Text("جاري تشغيل المحرك المحلي")
                }
            }
        }.onAppear { server.start() }
    }
}

struct LocalEditor: UIViewRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "exportSave")
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.055, green: 0.045, blue: 0.085, alpha: 1)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "exportSave")
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let url: URL
        init(url: URL) { self.url = url }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let u = action.request.url
            decisionHandler(u?.scheme == "http" && u?.host == url.host && u?.port == url.port ? .allow : .cancel)
        }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "exportSave", message.frameInfo.isMainFrame,
                  message.frameInfo.securityOrigin.host == "127.0.0.1",
                  message.frameInfo.securityOrigin.port == (url.port ?? 0),
                  let b64 = message.body as? String, b64.count <= 24000000,
                  let bytes = Data(base64Encoded: b64), bytes.count <= 16 * 1024 * 1024,
                  bytes.prefix(4) == Data("JSAV".utf8) else { return }
            do {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let path = folder.appendingPathComponent("edited-save.jsav")
                try bytes.write(to: path, options: .atomic)
                DispatchQueue.main.async {
                    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
                          var vc = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
                    while let next = vc.presentedViewController { vc = next }
                    let share = UIActivityViewController(activityItems: [path], applicationActivities: nil)
                    share.popoverPresentationController?.sourceView = vc.view
                    share.popoverPresentationController?.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 1, height: 1)
                    share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: folder) }
                    vc.present(share, animated: true)
                }
            } catch { print("Export error: \(error.localizedDescription)") }
        }
    }
}
