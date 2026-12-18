import Foundation
import CoreBluetooth
import Combine

struct BackgroundCheck {
    var sent=false
    var acknowledged=false
    private(set) var headers=[String]()
    mutating func observe(_ d:Data) {
        guard sent, d.count>=2, !d.starts(with:[130,22]) else { return }
        let header=d.prefix(2).map{String(format:"%02X",$0)}.joined(separator:" ")
        guard headers.count<4, !headers.contains(header) else { return }
        headers.append(header)
    }
    var timeout:String {
        guard sent else { return "Background request was never sent. Reconnect." }
        let delivery=acknowledged ? "Bluetooth write acknowledged." : "No write acknowledgement."
        let traffic=headers.isEmpty ? "No other headers seen." : "Other headers: "+headers.joined(separator:", ")
        return delivery+" No matching reply. "+traffic
    }
}

enum HardwareReport {
    static let vendorService = "0000D0FF-3C17-D293-8E48-14FE2E4DA212"
    static let infoCharacteristic = "FFF1"

    static func family(_ code: UInt8?) -> String {
        guard let code else { return "Not reported" }
        let value = String(format:"0x%02X",code)
        return code == 11 ? "BB2 update family (\(value))" : "Unknown update family (\(value))"
    }

    static func plugAndPlay(_ value: Data) -> String? {
        let bytes = Array(value)
        guard bytes.count == 7, bytes[0] == 1 || bytes[0] == 2 else { return nil }
        func word(_ index: Int) -> Int { Int(bytes[index]) | Int(bytes[index+1]) << 8 }
        return String(format:"%@ vendor 0x%04X, product 0x%04X, version 0x%04X",
                      bytes[0] == 1 ? "Bluetooth SIG" : "USB-IF", word(1),word(3),word(5))
    }

    static func text(info: [String:String], familyCode: UInt8?, pnp: String?) -> String {
        let fields = [("Model","2A24"),("Hardware revision","2A27"),("Firmware","2A26"),("Manufacturer","2A29")]
        let identity = fields.map { label,key in "\(label) — \(info[key] ?? "Not reported")" }
        return (["WaveOS hardware report"] + identity + [
            "Vendor update family — \(family(familyCode))",
            "Plug and Play ID — \(pnp ?? "Not reported")",
            "Exact processor, display and touch controller — Unverified"
        ]).joined(separator:"\n")
    }
}

enum Faces {
    static func current(_ d:Data) -> Int? {
        let b=Array(d)
        guard b.count==6, b.starts(with:[130,15,6,0]) else { return nil }
        return Int(b[4])+256*Int(b[5])
    }
    static func list(_ d:Data) -> [Int]? { ids(d,command:13) }
    static func images(_ d:Data) -> [Int]? { ids(d,command:19) }
    private static func ids(_ d:Data,command:UInt8) -> [Int]? {
        let b=Array(d)
        guard b.count>=5, b.starts(with:[130,command]), b.count==Int(b[2])+256*Int(b[3]),
              b.count==5+2*Int(b[4]) else { return nil }
        let ids=stride(from:5,to:b.count,by:2).map{Int(b[$0])+256*Int(b[$0+1])}
        return Set(ids).count==ids.count ? ids : nil
    }
    struct Background: Equatable {
        let face:Int
        let image:Int
        var label:String { "Face #\(face) → Image ID \(image)" }
    }

    static func backgrounds(_ data:Data) -> [Background]? {
        let b=Array(data)
        guard b.count>=5, b.starts(with:[130,22]),
              b.count==Int(b[2])+256*Int(b[3]), b.count==5+4*Int(b[4]) else { return nil }
        func word(_ i:Int) -> Int { Int(b[i]) + 256*Int(b[i+1]) }
        return stride(from:5,to:b.count,by:4).map { Background(face:word($0),image:word($0+2)) }
    }

    static func select(_ id:Int,from ids:[Int]) -> Data? {
        guard ids.contains(id), (0...255).contains(id) else {return nil}
        return Data([2,143,6,0,UInt8(id),0])
    }
}


struct Activity {
    let steps: Int
    let meters: Float?
    let kcal: Float?

    static func parse(_ data:Data) -> Activity? {
        let b = Array(data)
        guard b.count >= 8, b.count == Int(b[2])+256*Int(b[3]) else { return nil }
        func word(_ i:Int) -> UInt32 {
            var n:UInt32 = 0
            for j in 0..<4 { n |= UInt32(b[i+j]) << (8*j) }
            return n
        }
        if b[0] == 0x81 && b[1] == 0 && b.count == 9 {
            let count = word(5)
            guard count != UInt32.max else { return nil }
            return Activity(steps:Int(count),meters:nil,kcal:nil)
        }
        guard (b.starts(with:[6,129]) || b.starts(with:[129,47])), [8,16].contains(b.count), word(4) != UInt32.max else { return nil }
        if b.count == 8 { return Activity(steps:Int(word(4)),meters:nil,kcal:nil) }
        func metric(_ i:Int) -> Float? {
            let v = Float(bitPattern:word(i))
            return v.isFinite && v >= 0 && v < 1_000_000 ? v : nil
        }
        return Activity(steps:Int(word(4)),meters:metric(8),kcal:metric(12))
    }
}

enum Packet {
    static let uart = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"
    static let rx = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"
    static let tx = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"
    static func measure(_ on: Bool) -> Data { Data([1,0x85,5,0,on ? 1 : 2]) }
    enum Reply: Equatable { case accepted, refused, bpm(Int), waiting, other }
    static func decode(_ data: Data) -> Reply {
        let b = Array(data)
        guard b.count >= 5, b.count == Int(b[2]) + 256 * Int(b[3]) else { return .other }
        if b.starts(with:[0x81,0x85,5,0]) {
            if b[4] == 1 { return .accepted }
            if b[4] == 0 { return .refused }
        }
        guard b.starts(with:[6,0x80,9,0]) else { return .other }
        return b[4] == 0 || b[4] == 255 ? .waiting : .bpm(Int(b[4]))
    }

    static func pulse(_ data: Data) -> Int? {
        let b = Array(data)
        guard b.count >= 2, b[0] & 6 != 4 else { return nil }
        var value = Int(b[1])
        if b[0] & 1 == 1 {
            guard b.count >= 3 else { return nil }
            value += Int(b[2]) << 8
        }
        return value > 0 ? value : nil
    }

    static func battery(_ d: Data) -> Int? {
        guard d.count == 1, let value = d.first, value <= 100 else { return nil }
        return Int(value)
    }
}

struct Entry: Identifiable {
    let id = UUID()
    let time = Date()
    let text: String
}

final class Watch: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var faces=false
    @Published var setup=false
    @Published var name=""
    @Published var selection:Int?
    @Published var target = UserDefaults.standard.string(forKey: "WaveOSTarget") ?? ""
    @Published var faceIDs:[Int] = []
    @Published var activeFace:Int?
    @Published var faceStatus = "Read the installed faces from your watch."
    @Published var faceBusy = false
    private var faceTimer:Timer?
    private var expected:UInt8 = 0
    private var requestedFace:Int?
    func configure(_ name:String) {
        let n = name.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
        guard n.range(of:"^NEOPLUS_[0-9A-F]{4}$",options:.regularExpression) != nil else { return }
        stop()
        target = n
        UserDefaults.standard.set(n,forKey:"WaveOSTarget")
        scan()
    }
    @Published var imageIDs:[Int]?
    @Published var backgrounds:[Faces.Background]?
    @Published var backgroundResult=""
    private var check=BackgroundCheck()
    private var faceSerial=0
    @Published var pendingUpload: FaceUpload?
    @Published var uploadError = ""
    private var upload: FaceUpload?
    private var uploadTimer: Timer?
    @Published private(set) var uploadStatus = ""
    @Published private(set) var uploadProgress: Double?
    var uploading: Bool { uploadProgress != nil }
    var canUpload: Bool {
        canReadFaces && phase == .online &&
        ["v0.00.50","0.00.50"].contains(info["2A26"] ?? "")
    }

    func startUpload(_ file: FaceUpload) {
        guard canUpload, let device, let rx, let tx else {
            uploadStatus = "Connect a WA36V1 watch with firmware 0.00.50 and wait for sync to finish."
            return
        }
        guard rx.properties.contains(.writeWithoutResponse), tx.properties.contains(.notify),
              device.maximumWriteValueLength(for: .withoutResponse) >= 150 else {
            uploadStatus = "The Bluetooth link cannot send the required 150-byte packets."
            return
        }
        stopSteps()
        activityStatus = "Paused for face upload"
        upload = file
        uploadProgress = 0
        uploadStatus = "Checking active face…"
        armUploadTimeout()
        if tx.isNotifying { pumpUpload() }
        else { device.setNotifyValue(true, for:tx) }
    }

    private func armUploadTimeout() {
        uploadTimer?.invalidate()
        uploadTimer = Timer.scheduledTimer(withTimeInterval:12,repeats:false) { [weak self] _ in
            self?.finishUpload("Watch reply timed out. Check the watch before retrying.")
        }
    }

    private func finishUpload(_ status: String) {
        uploadTimer?.invalidate()
        upload = nil
        uploadProgress = nil
        uploadStatus = status
        log(status)
    }

    private func pumpUpload() {
        guard let device, let rx, tx?.isNotifying == true, var task = upload else { return }
        if task.stage == .sending {
            while task.sent < task.chunks.count && task.sent <= task.acknowledged + 15 && device.canSendWriteWithoutResponse {
                device.writeValue(task.chunks[task.sent], for:rx, type:.withoutResponse)
                task.sent += 1
            }
        } else if !task.querySent && device.canSendWriteWithoutResponse {
            task.querySent = true
            device.writeValue(Data([2,15,4,0]), for:rx, type:.withoutResponse)
        }
        upload = task
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        if peripheral === device { pumpUpload() }
    }

    private func uploadReply(_ data: Data) {
        guard var task = upload else { return }
        if task.stage == .sending {
            guard data.starts(with:[130,142]) else { return }
            let bytes = Array(data)
            guard bytes.count == 7, bytes[2] == 7, bytes[3] == 0, bytes[6] == 1 else {
                finishUpload("The watch rejected the transfer. Check the watch before retrying.")
                return
            }
            let index = Int(bytes[4]) | Int(bytes[5]) << 8
            guard index < task.sent else { finishUpload("Unexpected acknowledgement. Transfer stopped."); return }
            guard index > task.acknowledged else { return }
            task.acknowledged = index
            uploadProgress = Double(index + 1) / Double(task.chunks.count)
            if index == task.chunks.count - 1 {
                task.stage = .verify
                task.querySent = false
                uploadStatus = "Upload acknowledged. Reading active face…"
            }
        } else {
            guard data.starts(with:[130,15]) else { return }
            let current = Faces.current(data)
            activeFace = current
            if task.stage == .verify {
                if current == FaceUpload.slot {
                    finishUpload("\(task.name) transfer acknowledged. Check the watch display.")
                } else {
                    finishUpload("Upload acknowledged. Select the custom face in the watch’s face picker.")
                }
                syncActivity()
                return
            }
            guard FaceUpload.acceptsBaseline(current,restoringOriginal:task.isOriginal) else {
                let reported = current.map { "The watch reported face #\($0)." } ?? "The active face could not be read."
                finishUpload(reported + " Select the custom face or use Restore Sahyadri.")
                return
            }
            task.stage = .sending
            uploadStatus = "Sending \(task.name)…"
        }
        upload = task
        armUploadTimeout()
        pumpUpload()
    }

    var canReadFaces:Bool { heartReady && !listening && !changing && !fetching && !faceBusy && !uploading }
    func readBackgrounds() {
        guard canReadFaces, device != nil, rx != nil, tx != nil else { return }
        backgrounds=nil
        backgroundResult=""
        check=BackgroundCheck()
        askFace(22)
    }
    func readImages() {
        guard canReadFaces, device != nil, rx != nil, tx != nil else { return }
        imageIDs=nil
        askFace(19)
    }
    func readFaces() {
        guard canReadFaces else { return }
        faceIDs = []; activeFace = nil; requestedFace = nil
        askFace(15)
    }
    var knownCurrent:Bool {
        guard let id=activeFace else { return false }
        return faceIDs.contains(id)
    }
    func canSelectFace(_ id:Int) -> Bool {
        canReadFaces && id != activeFace && Faces.select(id,from:faceIDs) != nil
    }
    func selectFace(_ id:Int) {
        guard canSelectFace(id) else { return }
        requestedFace = id
        askFace(143)
    }
    private func askFace(_ cmd:UInt8) {
        guard let tx = tx, let p = device else { endFaces("Reconnect and retry."); return }
        faceTimer?.invalidate()
        faceSerial += 1; expected = cmd; faceBusy = true
        faceStatus = cmd == 22 ? "Reading backgrounds…" : cmd == 19 ? "Reading image IDs…" : cmd == 13 ? "Reading installed faces…" : cmd == 15 ? "Checking current face…" : "Switching face…"
        faceTimer = Timer.scheduledTimer(withTimeInterval:cmd == 22 ? 12 : 6,repeats:false){ [weak self] _ in
            guard let self else { return }
            if self.expected == 143 { self.askFace(15) }
            else if self.expected == 22 { self.endFaces(self.check.timeout) }
            else if self.expected == 19 { self.endFaces("No image list received. This firmware may not support the request.") }
            else if self.expected == 15 && self.requestedFace == nil { self.askFace(13) }
            else if self.expected == 15 { self.endFaces("Change unconfirmed. Check the watch and refresh.") }
            else { self.endFaces("No reply. Wake the watch and refresh.") }
        }
        if tx.isNotifying { sendFaceRequest() } else { p.setNotifyValue(true,for:tx) }
    }
    private func sendFaceRequest() {
        guard let rx = rx, let p = device, faceBusy else { return }
        var data=Data([2,expected,4,0])
        if expected == 143 {
            guard let id=requestedFace, let packet=Faces.select(id,from:faceIDs) else { endFaces("Unavailable face"); return }
            activeFace=nil
            data=packet
        }
        if expected == 22 { check.sent=true }
        pendingWrites.append("face-\(faceSerial)")
        p.writeValue(data,for:rx,type:.withResponse)
    }
    private func endFaces(_ text:String) {
        if expected == 22 { backgroundResult=text }
        faceTimer?.invalidate(); expected=0; faceBusy=false; requestedFace=nil
        faceStatus=text; log(text)
    }
    private func faceReply(_ d:Data) {
        let b=Array(d)
        guard b.count>=4, b.count==Int(b[2])+256*Int(b[3]) else { endFaces("Incomplete face response. Refresh to retry."); return }
        switch expected {
        case 22:
            guard let pairs=Faces.backgrounds(d) else {
                endFaces("Unknown background reply (\(b.count) bytes, first field \(b.dropFirst(4).first.map{String($0)} ?? "absent")).")
                return
            }
            backgrounds=pairs
            endFaces(pairs.isEmpty ? "No background mappings reported." : "Watch reported \(pairs.count) background mappings.")
        case 19:
            guard let images=Faces.images(d) else { endFaces("Unrecognized image list. No changes made."); return }
            imageIDs=images
            endFaces("Watch reported \(images.count) image IDs.")
        case 143: askFace(15)
        case 15:
            activeFace=Faces.current(d)
            if let id=requestedFace { endFaces(activeFace == id ? "Face #\(id) confirmed by watch." : "Change unconfirmed. Refresh to check.") }
            else { askFace(13) }
        case 13:
            guard let ids=Faces.list(d) else { endFaces("Watch returned an unfamiliar face list.");return }
            faceIDs=ids
            if let id=activeFace, ids.contains(id) { endFaces("Watch reports \(ids.count) installed faces.") }
            else if ids.isEmpty { endFaces("No installed faces reported.") }
            else if let id=activeFace { endFaces("Current ID \(id) is outside the installed list. Choose a listed face.") }
            else { endFaces("Current face unknown. Choose a listed face to switch.") }
        default:break
        }
    }
    enum Phase: String { case idle = "Offline", scanning = "Searching", linking = "Connecting", online = "Connected" }
    @Published var phase = Phase.idle
    @Published var hint = "Checking Bluetooth access…"
    @Published var info = [String:String]()
    @Published private(set) var hardwareFamilyCode: UInt8?
    @Published private(set) var plugAndPlayID: String?
    var hardwareReport: String {
        HardwareReport.text(info:info,familyCode:hardwareFamilyCode,pnp:plugAndPlayID)
    }
    @Published var level: Int?
    @Published var signal: Int?
    @Published var pulse: Int?
    @Published var samples = [Int]()
    @Published var events = [Entry]()
    @Published var listening = false
    @Published var changing = false
    @Published var heartReady = false
    @Published var lastBattery: Date?
    private var radio: CBCentralManager!
    private var device: CBPeripheral?
    @Published var message = "Connect the watch to measure."
    private var rx, tx: CBCharacteristic?
    @Published var activity: Activity?
    @Published var activityStatus = "Waiting for watch"
    @Published var fetching = false
    private var activityTimer:Timer?
    private var firstSync = false
    private var stream = false
    private var pendingWrites = [String]()
    private var sent = false
    private var timeout: Timer?
    private var power, heart: CBCharacteristic?
    private var deadline, poll, stale, retry: Timer?
    private var wantsLink = true
    private var attempts = 0
    private let profile = [Packet.uart:[Packet.rx,Packet.tx],"180A":["2A29","2A24","2A27","2A26"], "180F":["2A19"], "180D":["2A37"]]
    private var discoveringHardware = false

    func readHardwareIdentifiers() {
        guard phase == .online, canReadFaces, let device, !discoveringHardware else { return }
        discoveringHardware = true
        log("Reading optional hardware identifiers…")
        if let deviceInfo = device.services?.first(where:{$0.uuid.uuidString == "180A"}) {
            device.discoverCharacteristics([CBUUID(string:"2A50")],for:deviceInfo)
        }
        device.discoverServices([CBUUID(string:HardwareReport.vendorService)])
    }
    func log(_ message: String) {
        events.insert(Entry(text:message), at:0)
        events = Array(events.prefix(60))
        print(message)
    }
    func start() {
        guard radio == nil else { return }
        radio = CBCentralManager(delegate:self, queue:.main)
    }
    func clear() {
        if uploading { finishUpload("Connection closed during upload. Check the watch before retrying.") }
        uploadTimer?.invalidate()
        pendingUpload=nil; uploadError=""
        faceTimer?.invalidate(); faceBusy=false; expected=0; requestedFace=nil
        selection=nil; backgroundResult=""; check=BackgroundCheck(); backgrounds=nil; imageIDs=nil; faceIDs=[]; activeFace=nil; faceStatus="Read the installed faces from your watch."
        deadline?.invalidate(); poll?.invalidate(); stale?.invalidate(); retry?.invalidate()
        activityTimer?.invalidate(); firstSync = false; stream = false; fetching = false
        discoveringHardware = false
        pendingWrites = []; activity = nil; activityStatus = "Waiting for watch"
        timeout?.invalidate(); sent = false; rx = nil; tx = nil
        message = "Connect the watch to measure."
        device?.delegate = nil
        device = nil; power = nil; heart = nil
        level = nil; signal = nil; pulse = nil; lastBattery = nil
        samples = []; info = [:]; hardwareFamilyCode = nil; plugAndPlayID = nil; heartReady = false; listening = false; changing = false
        phase = .idle
    }
    func stop(_ reason: String = "Disconnected") {
        wantsLink = false
        if listening { finish("Stopped") }
        stopSteps()
        wantsLink = false
        if radio?.state == .poweredOn {
            radio.stopScan()
            if let p = device { radio.cancelPeripheralConnection(p) }
        }
        clear(); hint = reason; log(reason)
    }
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn {
            if wantsLink { scan() }
            return
        }
        clear()
        switch c.state {
        case .poweredOff: hint = "Turn on Bluetooth on your Mac."
        case .unauthorized: hint = "Allow Bluetooth in System Settings → Privacy & Security, then reopen WaveOS."
        case .unsupported: hint = "Bluetooth is unavailable in this session. Open WaveOS on your Mac."
        default: hint = "Waiting for Bluetooth…"
        }
        log(hint)
    }
    func scan() {
        guard phase == .idle else { return }
        guard !target.isEmpty else { hint="Choose Watch to enter your Bluetooth name.";return }
        wantsLink = true; retry?.invalidate()
        guard radio != nil else { start(); return }
        guard radio.state == .poweredOn else { centralManagerDidUpdateState(radio); return }
        phase = .scanning; hint = "Wake the watch and keep it near this Mac."
        log("Looking for " + target)
        let services = profile.keys.map { CBUUID(string:$0) }
        if let p = radio.retrieveConnectedPeripherals(withServices:services).first(where:{$0.name == target}) {
            connect(p); return
        }
        radio.scanForPeripherals(withServices:nil)
        deadline = Timer.scheduledTimer(withTimeInterval:22,repeats:false) { [weak self] _ in
            self?.stop("Watch not found. Pause Bluetooth on your phone, wake the watch and retry.")
        }
    }
    func centralManager(_ c:CBCentralManager, didDiscover p:CBPeripheral, advertisementData a:[String:Any], rssi:NSNumber) {
        guard phase == .scanning, matchesWatchName(cached:p.name,advertised:a[CBAdvertisementDataLocalNameKey] as? String) else { return }
        connect(p)
    }
    func matchesWatchName(cached: String?, advertised: String?) -> Bool {
        !target.isEmpty && (cached == target || advertised == target)
    }
    private func connect(_ p: CBPeripheral) {
        deadline?.invalidate(); radio.stopScan()
        phase = .linking; device = p; p.delegate = self
        hint = "Opening a Bluetooth LE connection…"; log(hint)
        radio.connect(p)
        deadline = Timer.scheduledTimer(withTimeInterval:18,repeats:false) { [weak self] _ in
            self?.stop("Connection timed out. Disconnect other clients and retry.")
        }
    }
    func centralManager(_ c:CBCentralManager,didConnect p:CBPeripheral) {
        guard p === device, phase == .linking else { return }
        deadline?.invalidate(); phase = .online
        hint = "Bluetooth LE • Reading watch details…"; log("Connected to " + target)
        p.discoverServices(profile.keys.map { CBUUID(string:$0) })
        p.readRSSI()
        var ticks = 0
        poll = Timer.scheduledTimer(withTimeInterval:5,repeats:true) { [weak self] _ in
            guard let s = self else { return }
            ticks += 1
            s.device?.readRSSI()
            if ticks == 6 { s.attempts = 0; s.refresh(); ticks = 0; if !s.listening && !s.stream { s.syncActivity() } }
        }
    }
    func centralManager(_ c:CBCentralManager,didFailToConnect p:CBPeripheral,error:Error?) {
        if p === device { stop(error?.localizedDescription ?? "Connection failed. Retry when the watch is awake.") }
    }
    func centralManager(_ c:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?) {
        guard p === device else { return }
        clear(); log(error?.localizedDescription ?? "Connection lost")
        guard wantsLink, attempts < 2 else { stop("Disconnected. Wake your watch and reconnect."); return }
        attempts += 1; hint = "Connection lost. Retrying in 3 seconds…"
        retry = Timer.scheduledTimer(withTimeInterval:3,repeats:false) { [weak self] _ in self?.scan() }
    }
    func refresh() {
        if let b = power, b.properties.contains(.read) { device?.readValue(for:b) }
    }
    func peripheral(_ p:CBPeripheral,didReadRSSI rssi:NSNumber,error:Error?) {
        guard p === device else { return }
        signal = error == nil && rssi.intValue != 127 ? rssi.intValue : nil
    }
    func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?) {
        guard p === device else { return }
        if discoveringHardware {
            discoveringHardware = false
            if let error {
                log("Hardware service unavailable. " + error.localizedDescription)
            } else if let service = p.services?.first(where:{$0.uuid.uuidString == HardwareReport.vendorService}) {
                p.discoverCharacteristics([CBUUID(string:HardwareReport.infoCharacteristic)],for:service)
            } else {
                log("Watch did not expose the optional hardware service.")
            }
            return
        }
        if let e = error { hint = e.localizedDescription; log(hint); return }
        hint = "Bluetooth LE • " + target
        for s in p.services ?? [] {
            if let ids = profile[s.uuid.uuidString] {
                p.discoverCharacteristics(ids.map { CBUUID(string:$0) },for:s)
            }
        }
        if p.services?.isEmpty != false { hint = "Connected, but no supported services appeared."; log(hint) }
    }
    func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor s:CBService,error:Error?) {
        guard p === device else { return }
        if let e = error { log(e.localizedDescription); return }
        for ch in s.characteristics ?? [] {
            let key = ch.uuid.uuidString
            let hardwareInfo = s.uuid.uuidString == HardwareReport.vendorService && key == HardwareReport.infoCharacteristic
            let plugAndPlay = s.uuid.uuidString == "180A" && key == "2A50"
            if hardwareInfo || plugAndPlay {
                if ch.properties.contains(.read) { p.readValue(for:ch) }
                continue
            }
            guard profile[s.uuid.uuidString]?.contains(key) == true else { continue }
            if key == Packet.rx && ch.properties.contains(.write) {
                rx = ch
            } else if key == Packet.tx && ch.properties.contains(.notify) {
                tx = ch
            } else if key == "2A37" {
                heart = ch
            } else if ch.properties.contains(.read) {
                if key == "2A19" { power = ch }
                p.readValue(for:ch)
            }
        }
        heartReady = rx != nil && tx != nil && info["2A24"] == "WA36V1"
        autoSync()
        if heartReady && !listening { message = "Wear your watch and click Listen to start measuring." }
    }
    private func autoSync() {
        if heartReady && !firstSync { firstSync = true; syncActivity() }
    }
    func syncActivity() {
        guard !uploading, !faceBusy, heartReady, let p = device, let tx = tx, !fetching, !listening else { return }
        fetching = true; activityStatus = "Syncing…"
        if tx.isNotifying { requestActivity() }
        else {
            p.setNotifyValue(true,for:tx)
            activityTimer = Timer.scheduledTimer(withTimeInterval:6,repeats:false) { [weak self] _ in self?.endSync(nil) }
        }
    }
    private func requestActivity() {
        guard fetching, let rx = rx, let p = device else { return }
        activityTimer?.invalidate()
        pendingWrites.append("activity")
        if !stream {
            stream = true
            log("Requesting live steps")
            p.writeValue(Data([1,147,5,0,1]),for:rx,type:.withResponse)
        } else {
            p.writeValue(Data([1,47,4,0]),for:rx,type:.withResponse)
        }
        activityTimer = Timer.scheduledTimer(withTimeInterval:8,repeats:false) { [weak self] _ in
            guard let s = self else { return }
            s.fetching = false
            s.activityStatus = s.activity == nil ? "Waiting for movement" : "No new update"
        }
    }
    private func stopSteps() {
        if stream, let rx = rx {
            pendingWrites.append("activity")
            device?.writeValue(Data([1,147,5,0,2]),for:rx,type:.withResponse)
        }
        stream = false; fetching = false; activityTimer?.invalidate()
    }
    private func endSync(_ result:Activity?) {
        activityTimer?.invalidate(); fetching = false
        if result != nil && activity == nil { log("Activity received from watch") }
        activity = result
        activityStatus = result == nil ? "No data • Retry" : "Synced " + Date().formatted(date:.omitted,time:.standard)
    }
    func toggleHeart() {
        if listening { finish("Stopped. Click Listen to measure again."); return }
        guard !uploading, !faceBusy, heartReady, let p = device, let tx = tx, !changing else { return }
        stopSteps(); activityStatus = "Sync paused"
        listening = true; pulse = nil; samples = []
        message = "Opening the heart rate channel…"; log(message)
        if let h = heart, h.properties.contains(.notify), !h.isNotifying { p.setNotifyValue(true,for:h) }
        timeout?.invalidate()
        timeout = Timer.scheduledTimer(withTimeInterval:10,repeats:false) { [weak self] _ in
            self?.finish("Could not open the heart rate channel. Reconnect and retry.")
        }
        if tx.isNotifying { begin() } else { p.setNotifyValue(true,for:tx) }
    }
    private func begin() {
        guard listening, !sent, let rx = rx, let p = device else { return }
        sent = true
        pendingWrites.append("start")
        p.writeValue(Packet.measure(true),for:rx,type:.withResponse)
        message = "Start requested. Keep your wrist still."; log(message)
        timeout?.invalidate()
        timeout = Timer.scheduledTimer(withTimeInterval:45,repeats:false) { [weak self] _ in
            self?.finish("No reading in 45 seconds. Check watch fit and retry.")
        }
    }
    private func finish(_ reason: String) {
        timeout?.invalidate(); stale?.invalidate()
        if sent, let rx = rx { pendingWrites.append("stop"); device?.writeValue(Packet.measure(false),for:rx,type:.withResponse) }
        sent = false; listening = false; pulse = nil; samples = []
        if let ch = heart, ch.isNotifying { device?.setNotifyValue(false,for:ch) }
        message = reason; log(reason)
        if wantsLink { syncActivity() }
    }
    func peripheral(_ p:CBPeripheral,didUpdateNotificationStateFor ch:CBCharacteristic,error:Error?) {
        guard p === device else { return }
        if ch === tx && uploading {
            if ch.isNotifying && error == nil { pumpUpload() }
            else { finishUpload("Could not subscribe to the watch upload channel.") }
            return
        }
        if ch === tx && faceBusy {
            if ch.isNotifying && error == nil { sendFaceRequest() } else { endFaces("Could not open the face channel.") }
            return
        }
        if ch === tx && fetching {
            if error != nil || !ch.isNotifying { endSync(nil) } else { requestActivity() }
            return
        }
        if !listening {
            if ch === tx { return }
            if ch.isNotifying && error == nil { p.setNotifyValue(false,for:ch) }
            return
        }
        if ch === tx {
            if let e = error { finish(e.localizedDescription) }
            else if ch.isNotifying { begin() }
            else if sent { finish("Heart rate channel closed. Retry.") }
        }
    }
    func peripheral(_ p:CBPeripheral,didWriteValueFor ch:CBCharacteristic,error:Error?) {
        guard p === device, ch === rx else { return }
        guard !pendingWrites.isEmpty else { return }
        let kind = pendingWrites.removeFirst()
        if kind.hasPrefix("face-") {
            guard faceBusy, kind == "face-\(faceSerial)" else { return }
            if let e=error { endFaces(e.localizedDescription) }
            else if expected == 22 { check.acknowledged=true }
            return
        }
        if kind == "activity" { if let e = error, fetching { log(e.localizedDescription); endSync(nil) } else { log("Activity request delivered") }; return }
        if let e = error {
            if kind == "start" && listening { finish("Start failed. " + e.localizedDescription) }
            else { log("Stop failed. " + e.localizedDescription) }
        } else { log(kind == "start" ? "Start delivered" : "Stop delivered") }
    }
    private func receive(_ bpm: Int) {
        guard listening && sent else { return }
        if samples.isEmpty { log("First heart rate sample received") }
        timeout?.invalidate()
        pulse = bpm; samples = Array((samples + [bpm]).suffix(40))
        message = "Live • " + Date().formatted(date:.omitted,time:.standard)
        stale?.invalidate()
        stale = Timer.scheduledTimer(withTimeInterval:15,repeats:false) { [weak self] _ in
            self?.pulse = nil; self?.message = "Signal paused. Waiting for another reading…"
        }
        timeout = Timer.scheduledTimer(withTimeInterval:45,repeats:false) { [weak self] _ in
            self?.finish("No new reading for 45 seconds. Click Listen to retry.")
        }
    }
    func peripheral(_ p:CBPeripheral,didUpdateValueFor ch:CBCharacteristic,error:Error?) {
        guard p === device else { return }
        let key = ch.uuid.uuidString
        if let e = error { log(key + " • " + e.localizedDescription); if key == "2A19" { level = nil; lastBattery = nil }; return }
        guard let d = ch.value else { return }
        switch key {
        case HardwareReport.infoCharacteristic:
            guard ch.service?.uuid.uuidString == HardwareReport.vendorService else { return }
            hardwareFamilyCode = d.first
            log("Hardware family read. Copy the report from Device details.")
        case "2A50":
            plugAndPlayID = HardwareReport.plugAndPlay(d)
            if plugAndPlayID != nil { log("Plug and Play ID read.") }
        case "2A19":
            level = Packet.battery(d); lastBattery = level == nil ? nil : Date()
        case "2A37":
            if let bpm = Packet.pulse(d) { receive(bpm) }
        case Packet.tx:
            if uploading { uploadReply(d); return }
            if faceBusy && expected == 22 { check.observe(d) }
            if faceBusy && d.starts(with:[130,expected]) { faceReply(d);return }
            if stream {
                if let total = Activity.parse(d) { endSync(total) }
                if d.starts(with:[129,147,5,0,1]) { log("Live steps accepted") }
                if d.starts(with:[129,147,5,0,0]) { stream = false; endSync(nil); log("Live steps declined") }
                return
            }
            guard sent && listening else { return }
            switch Packet.decode(d) {
            case .accepted:
                if samples.isEmpty { message = "Watch accepted. Keep your wrist still."; log(message) }
            case .refused: sent = false; finish("Watch declined. End any other measurement and retry.")
            case .bpm(let value): receive(value)
            case .waiting: if pulse == nil { message = "Finding your pulse. Keep your wrist still." }
            case .other: break
            }
        default:
            info[key] = String(decoding:d.prefix(64),as:UTF8.self).trimmingCharacters(in:.controlCharacters)
            if key == "2A24" {
                heartReady = rx != nil && tx != nil && info[key] == "WA36V1"
                autoSync()
                if !listening { message = heartReady ? "Wear your watch and click Listen to start measuring." : "Waiting for compatible watch controls." }
            }
        }
    }
}
