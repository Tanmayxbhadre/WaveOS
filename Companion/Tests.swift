import Foundation
@main struct Tests {
    static func main() {
        for (bytes, expected) in [([0,72],72),([1,44,1],300),([1,44],nil),([0],nil),([],nil),([4,82],nil),([6,82],82),([0,0],nil),([16,60,0,4],60)] as [([UInt8],Int?)] {
            precondition(Packet.pulse(Data(bytes)) == expected)
        }
        precondition(Packet.battery(Data([45])) == 45)
        precondition(Packet.battery(Data([0])) == 0)
        precondition(Packet.battery(Data([100])) == 100)
        precondition(Packet.battery(Data([101])) == nil)
        precondition(Packet.battery(Data()) == nil)
        let w = Watch()
        w.level = 42; w.listening = true; w.signal = -60; w.pulse = 70; w.samples = [70]
        w.stop()
        precondition(w.level == nil && w.signal == nil && w.pulse == nil && w.samples.isEmpty && !w.listening)
        precondition(Packet.measure(true) == Data([1,133,5,0,1]))
        precondition(Packet.measure(false) == Data([1,133,5,0,2]))
        precondition(Packet.decode(Data([129,133,5,0,1])) == .accepted)
        precondition(Packet.decode(Data([129,133,5,0,0])) == .refused)
        precondition(Packet.decode(Data([6,128,9,0,72,255,255,0,0])) == .bpm(72))
        precondition(Packet.decode(Data([6,128,9,0,0,255,255,0,0])) == .waiting)
        precondition(Packet.decode(Data([6,128,9,0,255,255,255,0,0])) == .waiting)
        precondition(Packet.decode(Data([6,128,9,0,72])) == .other)
        precondition(Packet.decode(Data([6,129,9,0,72,0,0,0,0])) == .other)
        let a = Activity.parse(Data([6,129,16,0,91,0,0,0,0,0,128,66,0,0,128,63]))
        precondition(a?.steps == 91)
        precondition(a?.meters == 64)
        precondition(a?.kcal == 1)
        precondition(Activity.parse(Data([6,129,8,0,200,1,0,0]))?.steps == 456)
        precondition(Activity.parse(Data([6,129,8,0,0,0,0,0]))?.meters == nil)
        precondition(Activity.parse(Data([6,129,16,0,1])) == nil)
        precondition(Activity.parse(Data([6,128,9,0,72,0,0,0,0])) == nil)
        precondition(Activity.parse(Data([6,129,8,0,255,255,255,255])) == nil)
        precondition(Activity.parse(Data([129,47,16,0,10,0,0,0,0,0,192,127,0,0,128,63]))?.meters == nil)
        print("All 33 checks passed")
    }
}
