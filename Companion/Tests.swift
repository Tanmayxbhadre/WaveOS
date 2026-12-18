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
        precondition(Faces.current(Data([130,15,6,0,5,1])) == 261)
        precondition(Faces.current(Data([130,15,6,0,5])) == nil)
        precondition(Faces.current(Data([130,143,5,0,1])) == nil)
        precondition(Faces.list(Data([130,13,9,0,2,1,0,7,1])) == [1,263])
        precondition(Faces.list(Data([130,13,9,0,2,1,0,1,0])) == nil)
        precondition(Faces.list(Data([130,13,7,0,2,1,0])) == nil)
        precondition(Faces.list(Data([130,13,5,0,0])) == [])
        precondition(Faces.list(Data([130,13,7,0,1,1])) == nil)
        precondition(Faces.select(4,from:[4,5]) == Data([2,143,6,0,4,0]))
        precondition(Faces.select(3,from:[4,5]) == nil)
        precondition(Faces.select(256,from:[256]) == nil)
        precondition(Faces.select(-1,from:[-1]) == nil)
        w.faceIDs=[1,2];w.activeFace=2;w.clear()
        precondition(w.faceIDs.isEmpty && w.activeFace == nil && !w.faceBusy)
        precondition(Faces.images(Data([130,19,5,0,0])) == [])
        let reply=Data([130,19,9,0,2,1,0,2,1])
        precondition(Faces.images(reply) == [1,258])
        precondition(Faces.list(reply) == nil)
        precondition(Faces.images(reply.dropLast()) == nil)
        precondition(Faces.images(Data([130,19,9,0,2,1,0,1,0])) == nil)
        precondition(Faces.images(Data([130,19,5,0,1])) == nil)
        precondition(Faces.images(Data([130,13,5,0,0])) == nil)
        w.imageIDs=[3]; w.clear()
        precondition(w.imageIDs == nil)
        let mappings=Data([130,22,13,0,2,6,0,229,3,1,1,2,0])
        precondition(Faces.backgrounds(mappings) == [.init(face:6,image:997),.init(face:257,image:2)])
        precondition(Faces.backgrounds(Data([130,22,5,0,0])) == [])
        precondition(Faces.backgrounds(Data([130,22,5,0,1])) == nil)
        precondition(Faces.backgrounds(Data([130,19,5,0,0])) == nil)
        precondition(Faces.backgrounds(Data([130,22,5,1,0])) == nil)
        precondition(Faces.backgrounds(mappings.dropLast()) == nil)
        precondition(Faces.backgrounds(Data()) == nil)
        precondition(Faces.images(mappings) == nil)
        w.backgrounds=Faces.backgrounds(mappings); w.clear()
        precondition(w.backgrounds == nil)
        var check=BackgroundCheck()
        check.observe(Data([130,13]))
        precondition(check.headers.isEmpty && check.timeout.contains("never sent"))
        check.sent=true
        precondition(check.timeout.contains("No write acknowledgement"))
        check.acknowledged=true
        precondition(check.timeout.contains("write acknowledged"))
        for frame in [[130,22],[130],[],[129,47,99],[129,47,17]] as [[UInt8]] { check.observe(Data(frame)) }
        precondition(check.headers == ["81 2F"])
        for n in UInt8(1)...10 { check.observe(Data([130,n])) }
        precondition(check.headers.count==4)
        w.backgroundResult="test"; w.clear()
        precondition(w.backgroundResult.isEmpty && !w.canReadFaces)
        w.heartReady=true
        precondition(w.canReadFaces)
        w.fetching=true
        precondition(!w.canReadFaces)
        w.fetching=false
        w.faceIDs=[0,1,6,256]
        w.activeFace=nil
        precondition(w.canSelectFace(0))
        w.activeFace=65535
        precondition(!w.knownCurrent && w.canSelectFace(6))
        precondition(!w.canSelectFace(2))
        precondition(!w.canSelectFace(256))
        w.activeFace=6
        precondition(w.knownCurrent && !w.canSelectFace(6))
        precondition(w.canSelectFace(1))
        w.faceBusy=true
        precondition(!w.canSelectFace(1))
        w.faceBusy=false; w.listening=true
        precondition(!w.canSelectFace(1))
        w.listening=false; w.selection=1; w.clear()
        precondition(w.selection == nil && !w.canSelectFace(1))
        precondition(StudioFace.layoutChecksum(Data("123456789".utf8)) == 0x29b1)
        print("All 81 checks passed")
    }
}
