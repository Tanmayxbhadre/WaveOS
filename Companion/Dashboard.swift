import SwiftUI
import WebKit
import UniformTypeIdentifiers

struct CollectionPreview: NSViewRepresentable {
    func makeNSView(context:Context) -> WKWebView {
        let web = WKWebView()
        if let url = Bundle.main.url(forResource:"Collection",withExtension:"html") {
            web.loadFileURL(url,allowingReadAccessTo:url)
        } else { web.loadHTMLString("<p>Rebuild with Build.command to include Collection.html.</p>",baseURL:nil) }
        return web
    }
    func updateNSView(_ web:WKWebView,context:Context) {}
}


let mint = Color(red:0.38,green:0.94,blue:0.77)
let coral = Color(red:1,green:0.48,blue:0.55)
let sky = Color(red:0.46,green:0.74,blue:1)
extension View {
    func panel() -> some View {
        self.padding(20).background(Color.white.opacity(0.055),in:RoundedRectangle(cornerRadius:19))
            .overlay(RoundedRectangle(cornerRadius:19).stroke(.white.opacity(0.08)))
    }
}
private struct FaceUploadControls: View {
    @ObservedObject var w: Watch
    private func prepare(_ design: Wallpaper) {
        w.uploadError = ""
        do {
            guard let template = try WatchFaceTemplate.loadOrChoose() else { return }
            if design == .sahyadri {
                w.pendingUpload = try FaceUpload(data:template)
            } else {
                w.pendingUpload = try FaceUpload(template:template,background:design.png(),name:design.rawValue)
            }
        } catch {
            w.uploadError = "Could not load the verified face template."
        }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Divider()
            HStack {
                Text("Custom face #16385").font(.headline)
                Spacer()
                Menu("Apply to Watch") {
                    ForEach(Wallpaper.allCases,id: \.rawValue) { design in
                        Button(design.rawValue) { prepare(design) }
                    }
                }.disabled(!w.canUpload)
            }
            if let progress = w.uploadProgress { ProgressView(value:progress) }
            if !w.uploadError.isEmpty { Text(w.uploadError).font(.callout) }
            if !w.uploadStatus.isEmpty { Text(w.uploadStatus).font(.callout) }
            if !w.canUpload && !w.uploading {
                Text("Requires active face #16385 on WA36V1 firmware 0.00.50.").font(.caption).foregroundStyle(.secondary)
            }
        }
            .confirmationDialog("Replace the active custom face?", isPresented:Binding(
                get:{w.pendingUpload != nil}, set:{if !$0 {w.pendingUpload=nil}}
            ), presenting:w.pendingUpload) { task in
                Button("Apply \(task.name)"){w.startUpload(task);w.pendingUpload=nil}
                Button("Cancel",role:.cancel){w.pendingUpload=nil}
            } message: { task in
                Text("\(task.name) replaces the background in face #16385. Keep the watch connected until it confirms the transfer.")
            }
    }
}

struct Dashboard: View {
    @ObservedObject var w: Watch
    @Environment(\.openWindow) private var openWindow
    var online: Bool { w.phase == .online }
    private func applyPhoto() {
        w.uploadError = ""
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Apply Photo"
        panel.message = "Choose a photo to replace the current custom background."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            guard let template = try WatchFaceTemplate.loadOrChoose() else { return }
            let png = try StudioFace.cropPhoto(url)
            let upload = try FaceUpload(template:template,background:png,name:"Photo")
            w.startUpload(upload)
        } catch {
            w.uploadError = "Could not prepare this photo. Choose a readable image and check the face template."
        }
    }

    func metric(_ title:String, _ value:String?) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value ?? "—").font(.system(size:19,weight:.semibold,design:.rounded)).monospacedDigit()
        }.frame(minWidth:96,alignment:.leading)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:12) {
                Image(systemName:"waveform").font(.title).foregroundStyle(mint)
                Text("WaveOS").font(.system(size:26,weight:.bold,design:.rounded))
                Spacer()
                Button("Collection"){openWindow(id:"collection")}
                Button("Studio") { openWindow(id:"studio") }
                Button("Watch"){w.name=w.target;w.setup=true}
                Button("Faces"){w.faces=true}.disabled(!online)
                Circle().fill(online ? mint : .orange).frame(width:8,height:8)
                Text(w.phase.rawValue).foregroundStyle(.secondary)
                Button(w.phase == .idle ? "Connect" : online ? "Disconnect" : "Cancel") {
                    if w.phase == .idle { w.scan() } else { w.stop() }
                }.controlSize(.large).disabled(w.uploading)
            }
            HStack(spacing:22) {
                ZStack {
                    Circle().stroke(.white.opacity(0.09),lineWidth:9)
                    Circle().trim(from:0,to:Double(w.level ?? 0)/100).stroke(mint,style:StrokeStyle(lineWidth:9,lineCap:.round)).rotationEffect(.degrees(-90))
                    VStack(spacing:2) {
                        Text(w.level.map{"\($0)%"} ?? "—").font(.system(size:29,weight:.bold,design:.rounded))
                        Text("Battery").foregroundStyle(.secondary)
                    }
                }.frame(width:112,height:112).padding(6)
                VStack(alignment:.leading,spacing:9) {
                    Text("boAt Wave Neo Plus").font(.title2.bold())
                    Text(w.hint).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if let date = w.lastBattery {
                        HStack {
                            Text("Battery read at " + date.formatted(date:.omitted,time:.standard)).font(.caption).foregroundStyle(mint)
                            Button { w.refresh() } label:{ Image(systemName:"arrow.clockwise") }.buttonStyle(.plain).help("Refresh battery")
                        }
                    }
                }
                Spacer()
                VStack(alignment:.trailing,spacing:8) {
                    Image(systemName:"antenna.radiowaves.left.and.right").font(.title2).foregroundStyle(sky)
                    Text(w.signal.map{"\($0) dBm"} ?? "—").font(.headline.monospacedDigit())
                    Text("Signal").foregroundStyle(.secondary)
                }
            }.panel()
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Button("Apply Photo to Watch",action:applyPhoto)
                        .buttonStyle(.borderedProminent)
                        .disabled(!w.canUpload)
                    Spacer()
                    if w.uploading { Text("Keep the watch nearby.").font(.caption) }
                }
                if let progress = w.uploadProgress { ProgressView(value:progress) }
                if !w.uploadError.isEmpty { Text(w.uploadError).font(.callout) }
                else if !w.uploadStatus.isEmpty { Text(w.uploadStatus).font(.callout) }
            }.panel()
            HStack(spacing:22) {
                VStack(alignment:.leading,spacing:6) {
                    Label("Today on watch",systemImage:"figure.walk").foregroundStyle(mint).font(.headline)
                    Text(w.listening ? "Sync paused during pulse" : w.activityStatus).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                metric("Steps",w.activity.map { $0.steps.formatted() })
                metric("Distance",w.activity?.meters.map { String(format:"%.0f m",Double($0)) })
                metric("Energy",w.activity?.kcal.map { String(format:"%.1f kcal",Double($0)) })
                Button { w.syncActivity() } label: { Image(systemName:"arrow.triangle.2.circlepath") }
                    .disabled(!w.heartReady || w.fetching || w.listening).help("Sync activity")
            }.panel()
            HStack(alignment:.top,spacing:16) {
                VStack(alignment:.leading,spacing:12) {
                    HStack {
                        Label("Heart rate",systemImage:"heart.fill").foregroundStyle(coral).font(.headline)
                        Spacer()
                        Button(w.listening ? "Stop" : "Listen"){w.toggleHeart()}.disabled(!w.heartReady || w.changing)
                    }
                    HStack {
                        Text(w.pulse.map(String.init) ?? "—").font(.system(size:34,weight:.bold,design:.rounded))
                        Text("bpm").foregroundStyle(.secondary)
                        Spacer()
                        GeometryReader { box in
                            Path { path in
                                let data = w.samples
                                guard data.count > 1, let lo = data.min(),let hi = data.max() else { return }
                                for (i,n) in data.enumerated() {
                                    let point = CGPoint(x:box.size.width * CGFloat(i)/CGFloat(data.count-1),y:box.size.height * CGFloat(hi-n+2)/CGFloat(hi-lo+4))
                                    if i == 0 {path.move(to:point)} else {path.addLine(to:point)}
                                }
                            }.stroke(coral,lineWidth:2)
                        }.frame(height:38)
                    }
                    Text(w.message)
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                }.frame(maxWidth:.infinity).panel()
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        Label("Device details",systemImage:"applewatch").font(.headline)
                        Spacer()
                        Menu("Hardware report") {
                            Button("Read extra identifiers") { w.readHardwareIdentifiers() }
                                .disabled(!w.canReadFaces)
                            Button("Copy report") {
                                let clipboard = NSPasteboard.general
                                clipboard.clearContents()
                                if clipboard.setString(w.hardwareReport,forType:.string) { w.log("Hardware report copied.") }
                            }
                        }.disabled(w.info["2A24"] == nil)
                    }.padding(.bottom,3)
                    ForEach(["2A24","2A26","2A27","2A29"],id:\.self) { key in
                        HStack {
                            Text(["2A24":"Model","2A26":"Firmware","2A27":"Hardware","2A29":"Manufacturer"][key]!).foregroundStyle(.secondary)
                            Spacer()
                            Text(w.info[key] ?? "—").monospacedDigit().lineLimit(1).textSelection(.enabled)
                        }
                    }
                    Text(HardwareReport.family(w.hardwareFamilyCode)).font(.caption)
                        .foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength:0)
                }.frame(maxWidth:.infinity).panel()
            }.frame(height:198)
            HStack {
                Text("Connection log").font(.headline)
                Spacer()
                Button("Clear"){w.events = []}.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:8) {
                    ForEach(w.events) { e in
                        HStack(alignment:.top,spacing:14) {
                            Text(e.time.formatted(date:.omitted,time:.standard)).foregroundStyle(.secondary).monospacedDigit()
                            Text(e.text).textSelection(.enabled)
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.frame(minHeight:72)
        }.padding(18).frame(minWidth:740,minHeight:710)
        .background(LinearGradient(colors:[Color(red:0.06,green:0.13,blue:0.16),Color(red:0.04,green:0.05,blue:0.08)],startPoint:.topLeading,endPoint:.bottomTrailing))
        .preferredColorScheme(.dark)
        .onAppear { if w.target.isEmpty {w.setup=true} }
        .sheet(isPresented:$w.setup) {
            VStack(alignment:.leading,spacing:16){
                Text("Connect your watch").font(.title2.bold())
                Text("Enter the Bluetooth name shown in Settings → About.")
                TextField("NEOPLUS_XXXX",text:$w.name).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Cancel"){w.setup=false}
                    Spacer()
                    Button("Connect"){w.setup=false;w.configure(w.name)}.keyboardShortcut(.defaultAction)
                        .disabled(w.name.uppercased().range(of:"^NEOPLUS_[0-9A-F]{4}$",options:.regularExpression)==nil)
                }
            }.padding(24).frame(width:440)
        }
        .sheet(isPresented:$w.faces) {
            VStack(alignment:.leading,spacing:18){
                HStack {
                    Text("Watch faces").font(.title.bold())
                    Spacer()
                    Button("Done"){w.faces=false}.keyboardShortcut(.cancelAction)
                }
                Text(w.activeFace.map{"Current face  #\($0)"} ?? "Current face unknown").foregroundStyle(mint)
                Text(w.listening ? "Stop heart rate before reading faces." : w.fetching ? "Waiting for activity sync…" : w.faceStatus)
                if !w.faceIDs.isEmpty {
                    ScrollView {
                        LazyVGrid(columns:[GridItem(.adaptive(minimum:98))],spacing:10){
                            ForEach(w.faceIDs,id:\.self){ id in
                                Button(w.activeFace==id ? "✓ #\(id)" : "Face #\(id)") {w.selection=id}
                                    .controlSize(.large).disabled(!w.canSelectFace(id))
                            }
                        }
                    }.frame(height:105)
                }
                Divider()
                HStack {
                    Text("Image storage").font(.headline)
                    Spacer()
                    Button("Read backgrounds"){w.readBackgrounds()}
                        .disabled(!w.canReadFaces)
                    Button("Read image IDs"){w.readImages()}
                        .disabled(!w.canReadFaces)
                }
                if let ids=w.imageIDs {
                    ScrollView {
                        Text(ids.isEmpty ? "No image IDs reported" : ids.map{String($0)}.joined(separator:", "))
                            .font(.body.monospacedDigit()).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(height:32)
                }
                if !w.backgroundResult.isEmpty && w.backgroundResult != w.faceStatus {
                    Text(w.backgroundResult).font(.callout).textSelection(.enabled)
                }
                if let pairs=w.backgrounds, !pairs.isEmpty {
                    ScrollView {
                        Text(pairs.map(\.label).joined(separator:"\n"))
                            .font(.body.monospacedDigit()).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(height:min(140,CGFloat(pairs.count)*20))
                }
                Text("Read only • A mapping does not mean an image can be replaced.").font(.caption).foregroundStyle(.secondary)
                FaceUploadControls(w:w)
                HStack {
                    Button("Refresh faces"){w.readFaces()}.disabled(!w.canReadFaces)
                    if w.faceBusy {ProgressView().controlSize(.small)}
                    Spacer()
                    Button("Preview on Mac"){w.faces=false;openWindow(id:"collection")}.foregroundStyle(.secondary)
                }
            }.padding(24).frame(width:490)
            .task(id:w.heartReady && !w.listening && !w.changing && !w.fetching) {
                if w.faces && w.canReadFaces { w.readFaces() }
            }
            .alert("Switch to face #\(w.selection ?? 0)?",isPresented:Binding(get:{w.selection != nil},set:{if !$0 {w.selection=nil}}),presenting:w.selection){ id in
                Button("Switch"){w.selectFace(id)}
                Button("Cancel",role:.cancel){}
            } message: { _ in
                Text(w.knownCurrent ? "The watch will switch to the selected installed face." : "The current face could not be matched. You may need to switch back on the watch.")
            }
        }
    }
}
@main
struct WaveOS: App {
    @StateObject var watch = Watch()
    var body: some Scene {
        Window("WaveOS Companion",id:"watch") {
            Dashboard(w:watch).onAppear { NSApp.activate(ignoringOtherApps:true); watch.start() }
                .onDisappear { watch.stop() }.onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in watch.stop() }
        }.windowResizability(.contentMinSize).defaultSize(width:790,height:730)
        Window("WaveOS Watch Studio",id:"studio") {
            WatchStudio(watch:watch)
        }.defaultSize(width:1000,height:850)
        Window("WaveOS • First Light",id:"collection") {
            VStack(spacing:0) {
                CollectionPreview()
                Divider()
                HStack {
                    Text("Clock-free PNG for Crest • Add the time in Crest.").font(.callout)
                    Spacer()
                    Menu("Save background") {
                        ForEach(Wallpaper.allCases,id: \.rawValue) { design in
                            Button(design.rawValue) {
                                let panel=NSSavePanel()
                                panel.allowedContentTypes=[.png]
                                panel.nameFieldStringValue=design.rawValue+".png"
                                if panel.runModal() == .OK, let url=panel.url {
                                    do { try design.png().write(to:url,options:.atomic) }
                                    catch { NSAlert(error:error).runModal() }
                                }
                            }
                        }
                    }.fixedSize()
                }.padding(12)
            }.frame(minWidth:580,minHeight:500)
        }.defaultSize(width:750,height:710)
    }
}
