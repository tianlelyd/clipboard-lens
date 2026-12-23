import AppKit
import SwiftUI

@main enum MakeIcon {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        for side in [16, 32, 128, 256, 512] {
            for factor in [1, 2] {
                let n = CGFloat(side * factor)
                let mark = LensMark().frame(width: n * 0.825, height: n * 0.825)
                    .shadow(color: .black.opacity(0.20), radius: n * 0.02, y: n * 0.018)
                    .frame(width: n, height: n)
                let renderer = ImageRenderer(content: mark)
                guard let bitmap = renderer.cgImage,
                    let png = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:])
                else { throw CocoaError(.fileWriteUnknown) }
                let suffix = factor == 2 ? "@2x" : ""
                try png.write(to: dir.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
            }
        }
    }
}
