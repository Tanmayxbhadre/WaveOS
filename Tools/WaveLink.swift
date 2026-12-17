import Foundation
import CoreBluetooth
class Link:NSObject,CBCentralManagerDelegate,CBPeripheralDelegate {
 var central:CBCentralManager!
 var watch:CBPeripheral?
 var timer:Timer?
 let name=ProcessInfo.processInfo.environment["WAVEOS_TARGET"] ?? "NEOPLUS_XXXX"
 let fields=["2A19":"Battery","2A24":"Model","2A26":"Firmware"]
 let services=["180A","180F"].map{CBUUID(string:$0)}
 func show(_ line:String){ print(line) }
 func start(){
 show("Checking Bluetooth access…")
 central=CBCentralManager(delegate:self,queue:nil)
 }
 func centralManagerDidUpdateState(_ c:CBCentralManager){
 switch c.state {
 case .poweredOn:
 show("Looking for "+name+"…")
 if let p=c.retrieveConnectedPeripherals(withServices:services).first(where:{$0.name==name}) {connect(p)}
 else {c.scanForPeripherals(withServices:nil)}
 timer=Timer.scheduledTimer(withTimeInterval:22,repeats:false){[weak self] _ in
 guard let s=self else{return}
 defer { exit(1) }
 c.stopScan()
 if let p=s.watch {if p.state != .connected {s.show("Connection timed out.");c.cancelPeripheralConnection(p)}}
 else {s.show("No match. Turn off phone Bluetooth, wake the watch and retry.")}
 }
  return
 case .unauthorized:show("Allow Terminal in Privacy & Security → Bluetooth, then retry.")
 case .unsupported:show("Bluetooth unavailable to this process.")
 case .poweredOff:show("Turn on Mac Bluetooth and retry.")
 default:return
 }
 exit(1)
 }
 func centralManager(_ c:CBCentralManager,didDiscover p:CBPeripheral,advertisementData a:[String:Any],rssi:NSNumber){
 if watch==nil && (a[CBAdvertisementDataLocalNameKey] as? String ?? p.name)==name {connect(p)}
 }
 func connect(_ p:CBPeripheral){central.stopScan();watch=p;p.delegate=self;show("Found watch. Connecting…");central.connect(p)}
 func centralManager(_ c:CBCentralManager,didConnect p:CBPeripheral){timer?.invalidate(); Timer.scheduledTimer(withTimeInterval:8,repeats:false){_ in exit(0)};show("Connected over Bluetooth LE");p.discoverServices(services)}
 func centralManager(_ c:CBCentralManager,didFailToConnect p:CBPeripheral,error:Error?){timer?.invalidate();show(error?.localizedDescription ?? "Connection failed");exit(1)}
 func centralManager(_ c:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?){show(error?.localizedDescription ?? "Disconnected");exit(1)}
 func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?){
 if let e=error {show(e.localizedDescription);return}
 if p.services?.isEmpty != false {show("No battery or device information service visible.")}
 for s in p.services ?? [] {p.discoverCharacteristics(fields.keys.map{CBUUID(string:$0)},for:s)}
 }
 func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor s:CBService,error:Error?){
 if let e=error {show(e.localizedDescription);return}
 for ch in s.characteristics ?? [] where fields[ch.uuid.uuidString] != nil && ch.properties.contains(.read){p.readValue(for:ch)}
 }
 func peripheral(_ p:CBPeripheral,didUpdateValueFor ch:CBCharacteristic,error:Error?){
 let k=ch.uuid.uuidString
 guard let title=fields[k] else{return}
 guard let d=ch.value,!d.isEmpty,error==nil else{show(title+" unavailable");return}
 show(title+"   "+(k=="2A19" ? String(d[0])+"%" : String(decoding:d,as:UTF8.self)))
 }
}
let link=Link()
link.start()
RunLoop.main.run(until:Date().addingTimeInterval(55))
print("Timed out. Check Bluetooth permissions and retry.")
