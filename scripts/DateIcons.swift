// Run by Xcode on the Mac. Preserve the existing white, blue and black icon design.
import AppKit

let catalog = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: true)
let info = #"{"author":"xcode","version":1}"#
try Data("{\"info\":\(info)}".utf8).write(to: catalog.appendingPathComponent("Contents.json"))

func draw(_ text: String, size: CGFloat, centerY: CGFloat, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color,
    ]
    let label = text as NSString
    let bounds = label.size(withAttributes: attributes)
    label.draw(
        at: NSPoint(x: (1024 - bounds.width) / 2, y: 1024 - centerY - bounds.height / 2), withAttributes: attributes)
}

func render(_ weekday: String, day: Int) -> Data {
    let context = CGContext(
        data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
    draw("周" + weekday, size: 184, centerY: 195, color: NSColor(srgbRed: 0.22, green: 0.49, blue: 1, alpha: 1))
    draw(String(day), size: 578, centerY: 602, color: NSColor(white: 0.1, alpha: 1))
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let metadata =
    #"{"images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":\#(info)}"#
for (index, weekday) in ["日", "一", "二", "三", "四", "五", "六"].enumerated() {
    for day in 1...31 {
        try autoreleasepool {
            let folder = catalog.appendingPathComponent("DateW\(index)D\(day).appiconset", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(metadata.utf8).write(to: folder.appendingPathComponent("Contents.json"))
            try render(weekday, day: day).write(to: folder.appendingPathComponent("Icon.png"))
        }
    }
}
