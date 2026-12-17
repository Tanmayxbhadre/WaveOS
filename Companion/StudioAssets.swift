import Foundation

@main struct StudioAssets {
    static func main() throws {
        let template=try String(contentsOfFile:"Studio.html",encoding:.utf8)
        var images=[String:String]()
        for design in Wallpaper.allCases {
            images[design.rawValue]="data:image/png;base64," + (try design.png()).base64EncodedString()
        }
        let json=try JSONSerialization.data(withJSONObject:images,options:[.sortedKeys,.withoutEscapingSlashes])
        let page=template.replacingOccurrences(of:"/* PRESETS */ {}",with:String(decoding:json,as:UTF8.self))
        try page.write(toFile:CommandLine.arguments[1],atomically:true,encoding:.utf8)
    }
}
