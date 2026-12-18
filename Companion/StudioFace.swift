import Foundation
import CoreGraphics
import ImageIO

enum StudioFace {
    static func replaceBackground(in original: Data, with png: Data) throws -> Data {
        guard FaceUpload.isTemplate(original) else { throw CocoaError(.fileReadCorruptFile) }
        let width = 240, height = 282, start = 49_748
        guard png.count <= 500_000,
              let source = CGImageSourceCreateWithData(png as CFData,nil),
              CGImageSourceGetType(source) == "public.png" as CFString,
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              properties[kCGImagePropertyPixelWidth] as? Int == width,
              properties[kCGImagePropertyPixelHeight] as? Int == height,
              let art = CGImageSourceCreateImageAtIndex(source,0,nil),
              let context = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,
                                      bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                      bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue),
              let pointer = context.data else { throw CocoaError(.fileReadCorruptFile) }
        context.setFillColor(gray:0,alpha:1)
        context.fill(CGRect(x:0,y:0,width:width,height:height))
        context.draw(art,in:CGRect(x:0,y:0,width:width,height:height))
        let rgba=pointer.assumingMemoryBound(to: UInt8.self)
        var result=original
        func greenAt(_ x:Int,_ y:Int)->Int {
            let i=start+(y*width+x)*2
            return ((Int(original[i])<<8 | Int(original[i+1]))>>5)&63
        }
        for y in 0..<height {
            for x in 0..<width {
                let pixel=y*width+x, idx=pixel*4
                var red=Int(rgba[idx]),green=Int(rgba[idx+1]),blue=Int(rgba[idx+2])
                if (120...131).contains(x), (50...71).contains(y) {
                    let base=greenAt(119,y)
                    let alpha=Double(max(0,greenAt(x,y)-base))/Double(max(1,63-base))
                    func blend(_ component:Int)->Int { Int((Double(component)*(1-alpha)+255*alpha).rounded()) }
                    red=blend(red);green=blend(green);blue=blend(blue)
                }
                let word=(red>>3)<<11 | (green>>2)<<5 | (blue>>3)
                result[start+pixel*2]=UInt8(word>>8)
                result[start+pixel*2+1]=UInt8(word&255)
            }
        }
        return result
    }
}
