import SwiftUI
import WebKit

@main struct SaveGarageApp: App {
    var body: some Scene { WindowGroup { Home().preferredColorScheme(.dark) } }
}

func localURL(_ value: String) -> URL? {
    let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let c = URLComponents(string: raw.contains("://") ? raw : "http://" + raw),
          let host = c.host, c.user == nil, c.password == nil,
          c.scheme == "http" || c.scheme == "https" else { return nil }
    let p = host.split(separator: ".").compactMap { UInt8($0) }
    guard p.count == 4, p[0] == 10 || (p[0] == 192 && p[1] == 168) || (p[0] == 172 && (16...31).contains(p[1])) else { return nil }
    return c.url
}

struct Home: View {
    @AppStorage("serverAddress") private var address = ""
    @State private var target: URL?
    @State private var error = ""
    @State private var refresh = UUID()
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { target = nil } label: { Image(systemName: "gearshape.fill") }.accessibilityLabel("Settings")
                Spacer(); Text("SAVE GARAGE").font(.headline).tracking(3); Spacer()
                Button { refresh = UUID() } label: { Image(systemName: "arrow.clockwise") }.disabled(target == nil).accessibilityLabel("Reload")
            }.padding().foregroundStyle(Color(red: 0.72, green: 0.54, blue: 1))
            if let target {
                Browser(url: target, error: $error).id(refresh)
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange).padding(8) }
            } else {
                ScrollView { VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "externaldrive.fill.badge.checkmark").font(.system(size: 56)).foregroundStyle(.purple)
                    Text("اتصال بمحرك Save Garage").font(.title2.bold())
                    Text("شغّل المحرك الأصلي على كمبيوترك ثم اتصل به من نفس الشبكة. هذه نسخة واجهة غير رسمية.").foregroundStyle(.secondary)
                    TextField("192.168.1.20:7283", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).padding().background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    Button { if let url = localURL(address) { error = ""; target = url } else { error = "أدخل عنوان IP محلي صحيح للكمبيوتر" } } label: { Text("اتصال / Connect").frame(maxWidth: .infinity).padding() }.buttonStyle(.borderedProminent).tint(.purple)
                    if !error.isEmpty { Text(error).foregroundStyle(.orange) }
                    Link("الموقع الرسمي / Official website", destination: URL(string: "https://savegarage.dev")!)
                }.padding(24) }
            }
        }.background(Color(red: 0.055, green: 0.045, blue: 0.085))
    }
}

struct Browser: UIViewRepresentable {
    let url: URL
    @Binding var error: String
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView(); view.navigationDelegate = context.coordinator; view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url)); return view
    }
    func updateUIView(_ view: WKWebView, context: Context) { context.coordinator.parent = self }
    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        var parent: Browser
        init(_ parent: Browser) { self.parent = parent }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { parent.error = error.localizedDescription }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { parent.error = "" }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.shouldPerformDownload { decisionHandler(.download); return }
            if let u = action.request.url, ["http", "https"].contains(u.scheme ?? ""), u.host != parent.url.host {
                if action.targetFrame?.isMainFrame != false { UIApplication.shared.open(u); decisionHandler(.cancel); return }
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let attachment = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().contains("attachment") ?? false
            decisionHandler(attachment || !response.canShowMIMEType ? .download : .allow)
        }
        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
        private var destinations: [ObjectIdentifier: URL] = [:]
        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); let path = dir.appendingPathComponent((suggestedFilename as NSString).lastPathComponent); destinations[ObjectIdentifier(download)] = path; completionHandler(path) } catch { completionHandler(nil) }
        }
        func downloadDidFinish(_ download: WKDownload) {
            guard let path = destinations.removeValue(forKey: ObjectIdentifier(download)), let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }), var controller = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            while let next = controller.presentedViewController { controller = next }
            let share = UIActivityViewController(activityItems: [path], applicationActivities: nil)
            share.popoverPresentationController?.sourceView = controller.view
            share.popoverPresentationController?.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1, height: 1)
            controller.present(share, animated: true)
        }
        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) { destinations.removeValue(forKey: ObjectIdentifier(download)); parent.error = error.localizedDescription }
    }
}
