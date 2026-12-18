import AppKit
import Foundation
import CoreGraphics
import ImageIO

enum StudioFace {
    static func cropPhoto(_ url: URL) throws -> Data {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600
        ] as CFDictionary
        let width = 240.0, height = 282.0
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              let photo = CGImageSourceCreateThumbnailAtIndex(source,0,options),
              let context = CGContext(data:nil,width:Int(width),height:Int(height),bitsPerComponent:8,
                                       bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                       bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let scale = max(width/Double(photo.width),height/Double(photo.height))
        let scaledWidth = Double(photo.width)*scale, scaledHeight = Double(photo.height)*scale
        context.setFillColor(gray:0,alpha:1)
        context.fill(CGRect(x:0,y:0,width:width,height:height))
        context.interpolationQuality = .high
        context.draw(photo,in:CGRect(x:(width-scaledWidth)/2,y:(height-scaledHeight)/2,
                                     width:scaledWidth,height:scaledHeight))
        let png = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(png,"public.png" as CFString,1,nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination,image,nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return png as Data
    }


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


enum WatchFaceTemplate {
    private static var savedURL: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("WaveOS",isDirectory:true)
            .appendingPathComponent("SahyadriTemplate.bin")
    }

    private static func read(_ url: URL) throws -> Data {
        guard try url.resourceValues(forKeys:[.fileSizeKey]).fileSize == 227544 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let data = try Data(contentsOf:url)
        guard FaceUpload.isTemplate(data) else { throw CocoaError(.fileReadCorruptFile) }
        return data
    }

    static func loadOrChoose() throws -> Data? {
        if let bundled = Bundle.main.url(forResource:"SahyadriTemplate",withExtension:"bin"),
           let data = try? read(bundled) { return data }
        if let data = try? read(savedURL) { return data }

        let panel = NSOpenPanel()
        panel.message = "Choose the original Sahyadri capture to set up direct watch uploads."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let data = try read(url)
        try FileManager.default.createDirectory(at:savedURL.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:savedURL,options:.atomic)
        return data
    }
}
