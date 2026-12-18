import CryptoKit
import Foundation

struct FaceUpload {
    static let slot = 16385
    static func isTemplate(_ bytes: Data) -> Bool {
        bytes.count == 227544 && SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
            == "8feb3a3a6192fbbf8a28d108c96cdcb7cb403d1370c1b8fa52c3d55d7070489a"
    }

    let name: String
    let chunks: [Data]
    var sent = 0
    var acknowledged = -1
    var stage: Stage = .baseline
    var querySent = false

    enum Stage { case baseline, sending, verify }

    init(data: Data) throws {
        guard data.count == 227544 else { throw CocoaError(.fileReadCorruptFile) }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        switch hash {
        case "8feb3a3a6192fbbf8a28d108c96cdcb7cb403d1370c1b8fa52c3d55d7070489a": name = "Sahyadri"
        case "eace7d5b9d03ea1101d1f9333d807a082bdea742f7ef1114ac1b41c430a4d479": name = "Tide"
        default: throw CocoaError(.fileReadCorruptFile)
        }
        chunks = Self.packets(data)
    }

    init(template: Data, background: Data, name: String = "Studio face", appearance: WatchAppearance = .init()) throws {
        self.name = name
        chunks = Self.packets(try StudioFace.replaceBackground(in:template, with:background, appearance:appearance))
    }

    private static func packets(_ bytes: Data) -> [Data] {
        let total = (bytes.count + 14 + 145) / 146
        func word(_ n: Int) -> [UInt8] {
            [UInt8(truncatingIfNeeded: n), UInt8(truncatingIfNeeded: n >> 8)]
        }
        // The control is pinned to the complete file recovered from this watch.
        let first: [UInt8] = [0x7f,0xe2,0,0] + word(total) + [0xe2,0x74,2,0x8e] +
            word(bytes.count + 14) + word(16385) + word(bytes.count) + word(bytes.count >> 16)
        var offset = 0
        return (0..<total).map { index in
            let header = index == 0 ? first : [0x7f,0xe2] + word(index)
            let end = min(offset + 150 - header.count, bytes.count)
            let packet = Data(header) + bytes[offset..<end]
            offset = end
            return packet
        }
    }
}
