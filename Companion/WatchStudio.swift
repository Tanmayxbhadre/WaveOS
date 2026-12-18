import SwiftUI
import WebKit
import UniformTypeIdentifiers

final class StudioSession: NSObject, ObservableObject, WKUIDelegate, WKNavigationDelegate, WKDownloadDelegate {
    weak var web: WKWebView?
    @Published var message = ""
    @Published var preparing = false

    func restore(on watch: Watch) {
        guard watch.canUpload, !preparing else { return }
        message = ""
        do {
            guard let template = try WatchFaceTemplate.loadOrChoose() else { return }
            watch.startUpload(try FaceUpload(data:template))
        } catch {
            message = "The verified Sahyadri recovery file could not be loaded."
        }
    }

    func apply(to watch: Watch) {
        guard let web, !preparing, watch.canUpload else { return }
        preparing = true
        message = ""
        web.evaluateJavaScript("window.waveOSFaceForUpload?.() ?? null") { [weak self] result,error in
            guard let self else { return }
            defer { self.preparing = false }
            let prefix = "data:image/png;base64,"
            guard error == nil, let payload = result as? [String:Any],
                  let encoded = payload["png"] as? String,
                  let settings = payload["appearance"] as? [String:Any],
                  let settingsJSON = try? JSONSerialization.data(withJSONObject:settings),
                  let appearance = try? JSONDecoder().decode(WatchAppearance.self,from:settingsJSON),
                  encoded.hasPrefix(prefix), encoded.utf8.count <= 667_000,
                  let png = Data(base64Encoded:String(encoded.dropFirst(prefix.count))) else {
                self.message = "Wait for the background to load, then try again."
                return
            }
            let original: Data
            do {
                guard let data = try WatchFaceTemplate.loadOrChoose() else { return }
                original = data
            } catch {
                self.message = "Choose the verified Sahyadri capture and make sure WaveOS can save to Application Support."
                return
            }
            do { watch.startUpload(try FaceUpload(template:original,background:png,appearance:appearance)) }
            catch { self.message = "WaveOS could not prepare this background." }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download) }
        else { decisionHandler(action.request.url?.isFileURL == true ? .allow : .cancel) }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedFilename
        completionHandler(panel.runModal() == .OK ? panel.url : nil)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        message = "Could not save the file. Choose a different name or location and try again."
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        completionHandler(panel.runModal() == .OK ? panel.urls : nil)
    }
}

private struct StudioWebPage: NSViewRepresentable {
    let session: StudioSession
    let page: URL
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let embedded = WKUserScript(source:"document.documentElement.classList.add('companion');",
                                    injectionTime:.atDocumentEnd,forMainFrameOnly:true)
        config.userContentController.addUserScript(embedded)
        let web = WKWebView(frame:.zero,configuration:config)
        web.uiDelegate = session
        web.navigationDelegate = session
        session.web = web
        web.loadFileURL(page,allowingReadAccessTo:page)
        return web
    }
    func updateNSView(_ web: WKWebView, context: Context) {}
}

struct WatchStudio: View {
    @ObservedObject var watch: Watch
    @StateObject private var session = StudioSession()
    private let page = Bundle.main.url(forResource:"WaveOS-Watch-Studio",withExtension:"html")

    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Button("Apply to Watch") { session.apply(to:watch) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!watch.canUpload || page == nil || session.preparing)
                    Text("Updates the design in custom face #16385.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore Sahyadri") { session.restore(on:watch) }
                        .disabled(!watch.canUpload || session.preparing)
                }
                if let progress = watch.uploadProgress { ProgressView(value:progress) }
                if !session.message.isEmpty { Text(session.message).font(.callout) }
                else if !watch.uploadStatus.isEmpty { Text(watch.uploadStatus).font(.callout) }
            }.padding(12)
            Divider()
            if let page { StudioWebPage(session:session,page:page) }
            else { Text("Studio is missing from this build.").padding() }
        }
        .frame(minWidth:640,minHeight:560)
    }
}
