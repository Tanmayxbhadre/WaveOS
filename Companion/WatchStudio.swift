import SwiftUI
import WebKit
import UniformTypeIdentifiers

final class StudioSession: NSObject, ObservableObject, WKUIDelegate, WKNavigationDelegate, WKDownloadDelegate {
    weak var web: WKWebView?
    @Published var message = ""
    @Published var pending: FaceUpload?

    private var templateURL: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("WaveOS",isDirectory:true)
            .appendingPathComponent("SahyadriTemplate.bin")
    }

    private func template() throws -> Data? {
        if let saved = try? readTemplate(templateURL) { return saved }
        let panel = NSOpenPanel()
        panel.message = "Choose sahyadri-captured.bin to set up Studio uploads."
        panel.allowedContentTypes = [.data]
        guard panel.runModal() == .OK, let url=panel.url else { return nil }
        let data = try readTemplate(url)
        try FileManager.default.createDirectory(at:templateURL.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:templateURL,options:.atomic)
        return data
    }

    private func readTemplate(_ url: URL) throws -> Data {
        guard try url.resourceValues(forKeys:[.fileSizeKey]).fileSize == 227544 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let bytes = try Data(contentsOf:url)
        guard FaceUpload.isTemplate(bytes) else { throw CocoaError(.fileReadCorruptFile) }
        return bytes
    }

    func prepare() {
        guard let web else { return }
        message = ""
        web.evaluateJavaScript("window.waveOSBackgroundForUpload?.() ?? null") { [weak self] result,error in
            guard let self else { return }
            let prefix = "data:image/png;base64,"
            guard error == nil, let encoded = result as? String,
                  encoded.hasPrefix(prefix), encoded.utf8.count <= 667_000,
                  let png = Data(base64Encoded:String(encoded.dropFirst(prefix.count))) else {
                self.message = "Wait for the background to load, then try again."
                return
            }
            let original: Data
            do {
                guard let data = try self.template() else { return }
                original = data
            } catch {
                self.message = "Choose the verified Sahyadri capture and make sure WaveOS can save to Application Support."
                return
            }
            do { self.pending = try FaceUpload(template:original,background:png) }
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
        let web = WKWebView()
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
            if let page { StudioWebPage(session:session,page:page) }
            else { Text("Studio is missing from this build.").padding() }
            Divider()
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Button("Apply Background to Watch") { session.prepare() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!watch.canUpload || page == nil || session.pending != nil)
                    if watch.canReadFaces && watch.phase == .online && !watch.canUpload {
                        Button("Refresh faces"){watch.readFaces()}
                    }
                    Spacer()
                    if let page {
                        Button("Open in Browser") { NSWorkspace.shared.open(page) }
                    }
                }
                if let progress = watch.uploadProgress { ProgressView(value:progress) }
                if !session.message.isEmpty { Text(session.message).font(.callout) }
                if !watch.uploadStatus.isEmpty { Text(watch.uploadStatus).font(.callout) }
                if !watch.canUpload && !watch.uploading {
                    Text("Connect your watch and refresh with custom face #16385 active.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("The background replaces the artwork in slot #16385. The watch keeps the template clock and date.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(12)
        }
        .frame(minWidth:640,minHeight:560)
        .confirmationDialog("Replace the active face background?",isPresented:Binding(
            get:{ session.pending != nil },
            set:{ if !$0 { session.pending = nil } }
        ),presenting:session.pending) { upload in
            Button("Apply Background") { watch.startUpload(upload); session.pending=nil }
            Button("Cancel",role:.cancel) { session.pending=nil }
        } message: { _ in
            Text("Keep your watch connected until the Bluetooth transfer completes.")
        }
    }
}
