import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Static layers of First Light. Crest supplies the live time and date.
enum Wallpaper:String, CaseIterable {
    case sahyadri="Sahyadri", tide="Tide"

    func png() throws -> Data {
        let space=CGColorSpace(name:CGColorSpace.sRGB)!
        guard let c=CGContext(data:nil,width:240,height:282,bitsPerComponent:8,bytesPerRow:0,
            space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        c.translateBy(x:0,y:282)
        c.scaleBy(x:1,y:-1)
        func color(_ rgb:Int,_ a:CGFloat=1)->CGColor {
            CGColor(colorSpace:space,components:[CGFloat(rgb>>16)/255,CGFloat(rgb>>8&255)/255,CGFloat(rgb&255)/255,a])!
        }
        let sky = self == .sahyadri
        let colors = sky ? [color(0x351c48),color(0xff9067)] : [color(0x002d42),color(0x009397)]
        let gradient=CGGradient(colorsSpace:space,colors:colors as CFArray,locations:nil)!
        c.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:0,y:sky ? 180:282),options:.drawsAfterEndLocation)
        if sky {
            c.setFillColor(color(0xffda86))
            c.fillEllipse(in:CGRect(x:133,y:132,width:64,height:64))
            let peaks=[[0,140,50,165,94,149,123,175,193,143,240,154],
                       [0,153,40,180,89,165,143,190,200,162,240,183],
                       [0,183,70,206,126,197,173,214,240,181],
                       [0,205,55,215,117,236,186,211,240,205]]
            for (p,tint) in zip(peaks,[0xbd5963,0x813963,0x412851,0x1b1933]) {
                c.move(to:CGPoint(x:0,y:282))
                for j in stride(from:0,to:p.count,by:2) { c.addLine(to:CGPoint(x:p[j],y:p[j+1])) }
                c.addLine(to:CGPoint(x:240,y:282))
                c.setFillColor(color(tint))
                c.fillPath()
            }
        } else {
            for i in 0..<26 {
                let n=Double(i)
                for x in stride(from:0.0,through:240.0,by:2.0) {
                    let y=182+5*n+16*sin(x/44+n*0.16)+6*cos(x/28+n*0.25)
                    let p=CGPoint(x:x,y:y)
                    if x==0 { c.move(to:p) } else { c.addLine(to:p) }
                }
                c.setStrokeColor(i%5==0 ? color(0xc5fff1):color(0x76e5da,0.6))
                c.setLineWidth(i%5==0 ? 1.8:1)
                c.strokePath()
            }
        }
        let data=NSMutableData()
        guard let image=c.makeImage(), let out=CGImageDestinationCreateWithData(data,UTType.png.identifier as CFString,1,nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(out,image,nil)
        guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}
