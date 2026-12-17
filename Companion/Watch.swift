import Foundation
import CoreBluetooth
import Combine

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
    let target = UserDefaults.standard.string(forKey: "WaveOSTarget") ?? "NEOPLUS_XXXX"
    enum Phase: String { case idle = "Offline", scanning = "Searching", linking = "Connecting", online = "Connected" }
    @Published var phase = Phase.idle
    @Published var hint = "Checking Bluetooth access…"
    @Published var info = [String:String]()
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
        deadline?.invalidate(); poll?.invalidate(); stale?.invalidate(); retry?.invalidate()
        activityTimer?.invalidate(); firstSync = false; stream = false; fetching = false
        pendingWrites = []; activity = nil; activityStatus = "Waiting for watch"
        timeout?.invalidate(); sent = false; rx = nil; tx = nil
        message = "Connect the watch to measure."
        device?.delegate = nil
        device = nil; power = nil; heart = nil
        level = nil; signal = nil; pulse = nil; lastBattery = nil
        samples = []; info = [:]; heartReady = false; listening = false; changing = false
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
        guard phase == .scanning, (a[CBAdvertisementDataLocalNameKey] as? String ?? p.name) == target else { return }
        connect(p)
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
        guard heartReady, let p = device, let tx = tx, !fetching, !listening else { return }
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
        guard heartReady, let p = device, let tx = tx, !changing else { return }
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
        case "2A19":
            level = Packet.battery(d); lastBattery = level == nil ? nil : Date()
        case "2A37":
            if let bpm = Packet.pulse(d) { receive(bpm) }
        case Packet.tx:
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
