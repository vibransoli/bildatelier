import AppKit
import ImageIO

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Assets")
let source = root.appendingPathComponent("Alpenlicht.webp")
guard let input = CGImageSourceCreateWithURL(source as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(input, 0, nil) else { fatalError("Alpenlicht.webp fehlt") }
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = points * scale
        let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        // Fill the entire canvas with the 1168 px blue tile, cropping only the surrounding margin.
        let factor = CGFloat(n) / 1168
        let rect = CGRect(x: CGFloat(n)/2 - 622*factor, y: CGFloat(n)/2 - (CGFloat(image.height)-632)*factor,
                          width: CGFloat(image.width)*factor, height: CGFloat(image.height)*factor)
        ctx.draw(image, in: rect)
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent(name))
    }
}
func length(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).bigEndian) { Data($0) } }
var body = Data()
for (code,name) in [("icp4","16x16"),("ic11","16x16@2x"),("icp5","32x32"),("ic12","32x32@2x"),("ic07","128x128"),("ic13","128x128@2x"),("ic08","256x256"),("ic14","256x256@2x"),("ic09","512x512"),("ic10","512x512@2x")] {
    let png = try Data(contentsOf: folder.appendingPathComponent("icon_" + name + ".png"))
    body.append(Data(code.utf8)); body.append(length(png.count + 8)); body.append(png)
}
try (Data("icns".utf8) + length(body.count + 8) + body).write(to: root.appendingPathComponent("AppIcon.icns"), options: .atomic)
