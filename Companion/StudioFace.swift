import AppKit
import Foundation
import CoreGraphics
import CoreText
import ImageIO

struct WatchAppearance: Codable {
    var clockX = 0
    var clockY = 0
    var dateX = 0
    var dateY = 0
    var clockStyle = "original"
    var clockScale = 100
    var digitSpacing = 0
    var clockColour = "#ffffff"
    var dateColour = "#ffffff"
    var showDate = true

    var valid: Bool {
        (-40...40).contains(clockX) && (-28...120).contains(clockY) &&
        (-40...40).contains(dateX) && (-45...140).contains(dateY) &&
        ["original","serif","mono","rounded"].contains(clockStyle) && (65...100).contains(clockScale) && (0...8).contains(digitSpacing) &&
        Self.rgb(clockColour) != nil && Self.rgb(dateColour) != nil
    }

    static func rgb(_ hex: String) -> Int? {
        guard hex.utf8.count == 7, hex.hasPrefix("#") else { return nil }
        return Int(hex.dropFirst(),radix:16)
    }
}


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


    static func replaceBackground(in original: Data, with png: Data, appearance: WatchAppearance = .init()) throws -> Data {
        guard FaceUpload.isTemplate(original), appearance.valid else { throw CocoaError(.fileReadCorruptFile) }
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
        let tint = WatchAppearance.rgb(appearance.clockColour)!
        let tintRed = (tint >> 16) & 255
        let tintGreen = (tint >> 8) & 255
        let tintBlue = tint & 255
        var result=original
        func greenAt(_ x:Int,_ y:Int)->Int {
            let i=start+(y*width+x)*2
            return ((Int(original[i])<<8 | Int(original[i+1]))>>5)&63
        }
        for y in 0..<height {
            for x in 0..<width {
                let pixel=y*width+x, idx=pixel*4
                var red=Int(rgba[idx]),green=Int(rgba[idx+1]),blue=Int(rgba[idx+2])
                let templateX = x - appearance.clockX
                let clockScale = Double(appearance.clockScale)/100
                let templateY = 60 + Int((Double(y - appearance.clockY - 60)/clockScale).rounded())
                if (120...131).contains(templateX), (50...71).contains(templateY) {
                    let base = greenAt(119,templateY)
                    let alpha = Double(max(0,greenAt(templateX,templateY)-base))/Double(max(1,63-base))
                    func blend(_ component:Int,_ tint:Int)->Int {
                        Int((Double(component)*(1-alpha)+Double(tint)*alpha).rounded())
                    }
                    red=blend(red,tintRed);green=blend(green,tintGreen);blue=blend(blue,tintBlue)
                }
                let word=(red>>3)<<11 | (green>>2)<<5 | (blue>>3)
                result[start+pixel*2]=UInt8(word>>8)
                result[start+pixel*2+1]=UInt8(word&255)
            }
        }
        applyAppearance(appearance, to:&result)
        // The header stores CRC-16/CCITT-FALSE over the descriptor and layout table.
        let checksum = layoutChecksum(result[10..<692])
        result[6] = UInt8(truncatingIfNeeded:checksum)
        result[7] = UInt8(checksum >> 8)
        return result
    }

    static func layoutChecksum(_ data: Data) -> UInt16 {
        var crc: UInt16 = 0xffff
        for byte in data {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                crc = (crc & 0x8000) == 0 ? crc << 1 : (crc << 1) ^ 0x1021
            }
        }
        return crc
    }

    private static func applyAppearance(_ appearance: WatchAppearance, to face: inout Data) {
        func word(_ offset: Int) -> Int {
            Int(face[offset]) | Int(face[offset+1]) << 8
        }
        func position(_ value: Int,_ offset: Int) {
            face[offset]=UInt8(truncatingIfNeeded:value)
            face[offset+1]=UInt8(truncatingIfNeeded:value >> 8)
        }
        func shift(_ records: [Int],_ x: Int,_ y: Int) {
            for record in records {
                position(word(record+2)+x,record+2)
                position(word(record+4)+y,record+4)
            }
        }
        // Four live time digits, then weekday, two day digits and month.
        let clockRecords = [0x21f,0x232,0x245,0x258]
        for (record,multiplier) in zip(clockRecords,[-2,-1,1,2]) {
            shift([record],appearance.clockX + multiplier * appearance.digitSpacing,appearance.clockY)
        }
        shift([0x26b,0x27a,0x28d,0x2a0],appearance.dateX,appearance.dateY)
        func recolour(_ descriptors: ClosedRange<Int>,_ hex: String,_ visible: Bool) {
            guard let rgb = WatchAppearance.rgb(hex), rgb != 0xffffff || !visible else { return }
            let colour = ((rgb >> 19) & 31) << 11 | ((rgb >> 10) & 63) << 5 | ((rgb >> 3) & 31)
            for index in descriptors {
                let descriptor = 12 + index*12
                let start = word(descriptor) | word(descriptor+2) << 16
                let pixelCount = word(descriptor+4)*word(descriptor+6)
                // Each glyph pixel stores alpha followed by two RGB565 bytes.
                for offset in stride(from:start,to:start+pixelCount*3,by:3) {
                    if !visible { face[offset]=0 }
                    else if face[offset] != 0 {
                        face[offset+1]=UInt8(colour >> 8)
                        face[offset+2]=UInt8(colour & 255)
                    }
                }
            }
        }
        if appearance.clockStyle != "original" || appearance.clockScale != 100 {
            for index in 2...11 {
                let descriptor = 12 + index*12
                let start = word(descriptor) | word(descriptor+2) << 16
                let width = word(descriptor+4), height = word(descriptor+6)
                let existing = (0..<width*height).map { face[start+3*$0] }
                if let mask = clockMask(index-2,width:width,height:height,appearance:appearance,original:existing) {
                    for (pixel,alpha) in mask.enumerated() {
                        let i=start+pixel*3
                        face[i]=alpha
                        face[i+1]=255
                        face[i+2]=255
                    }
                }
            }
        }
        recolour(2...12,appearance.clockColour,true)
        recolour(13...42,appearance.dateColour,appearance.showDate)
    }

    private static func clockMask(_ digit: Int,width: Int,height: Int,
                                  appearance: WatchAppearance,original: [UInt8]) -> [UInt8]? {
        let scale = Double(appearance.clockScale)/100
        if appearance.clockStyle == "original" {
            let centreX = Double(width-1)/2, centreY = Double(height-1)/2
            return (0..<width*height).map { i in
                let x = Int((centreX+(Double(i%width)-centreX)/scale).rounded())
                let y = Int((centreY+(Double(i/width)-centreY)/scale).rounded())
                guard x>=0, x<width, y>=0, y<height else { return 0 }
                return original[y*width+x]
            }
        }
        guard let context = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,
                                      bytesPerRow:width,space:CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo:CGImageAlphaInfo.none.rawValue),
              let pixels = context.data else { return nil }
        context.setFillColor(gray:0,alpha:1)
        context.fill(CGRect(x:0,y:0,width:width,height:height))
        let families = ["serif":"Georgia-Bold", "mono":"Menlo-Bold", "rounded":"AvenirNext-DemiBold"]
        guard let family = families[appearance.clockStyle] else { return nil }
        let font = CTFontCreateWithName(family as CFString,32,nil)
        let text = NSAttributedString(string:String(digit),attributes:[
            NSAttributedString.Key(kCTFontAttributeName as String):font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):CGColor(gray:1,alpha:1)
        ])
        let line = CTLineCreateWithAttributedString(text)
        let bounds = CTLineGetImageBounds(line,context)
        guard !bounds.isEmpty else { return nil }
        let fit = min(Double(width-2)/bounds.width,Double(height-2)/bounds.height)*scale
        context.translateBy(x:Double(width)/2,y:Double(height)/2)
        context.scaleBy(x:fit,y:fit)
        context.textPosition = CGPoint(x:-bounds.midX,y:-bounds.midY)
        CTLineDraw(line,context)
        return Array(UnsafeBufferPointer(start:pixels.assumingMemoryBound(to:UInt8.self),count:width*height))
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
