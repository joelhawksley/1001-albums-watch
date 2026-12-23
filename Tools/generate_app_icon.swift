import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().deletingLastPathComponent()
let iconSet = root.appendingPathComponent("Apps/Watch/Assets.xcassets/AppIcon.appiconset")
let size = 1024
let center = CGPoint(x: 512, y: 512)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func circle(_ radius: CGFloat) -> CGRect {
    CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
}

guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                              space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("Could not create the icon canvas.") }

context.setFillColor(color(0xFF7A00))
context.fill(CGRect(x: 0, y: 0, width: size, height: size))

// The record spans 80% of the canvas so an orange ring remains inside the circular watch mask.
let recordRadius: CGFloat = 410
context.setFillColor(color(0x0D0D0D))
context.fillEllipse(in: circle(recordRadius))

context.saveGState()
context.addEllipse(in: circle(recordRadius))
context.clip()
// Overlapping low-alpha wedges approximate a soft reflection across opposite quadrants.
for base in [CGFloat.pi * 3 / 4, -CGFloat.pi / 4] {
    for step in 0..<10 {
        let spread = CGFloat(10 - step) * 0.028
        let wedge = CGMutablePath()
        wedge.move(to: center)
        wedge.addArc(center: center, radius: recordRadius, startAngle: base - spread, endAngle: base + spread, clockwise: false)
        wedge.closeSubpath()
        context.addPath(wedge)
        context.setFillColor(color(0xFFFFFF, alpha: 0.022))
        context.fillPath()
    }
}
context.restoreGState()

context.setLineWidth(3)
context.setStrokeColor(color(0x5A5A5A, alpha: 0.32))
for radius in stride(from: CGFloat(390), through: 165, by: -17) {
    context.strokeEllipse(in: circle(radius))
}

let labelRadius: CGFloat = 123
context.setFillColor(color(0xF8EED5))
context.fillEllipse(in: circle(labelRadius))

let star = CGMutablePath()
for point in 0..<10 {
    let radius: CGFloat = point.isMultiple(of: 2) ? 96 : 40
    let angle = CGFloat.pi / 2 + CGFloat(point) * .pi / 5
    let position = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius - 6)
    point == 0 ? star.move(to: position) : star.addLine(to: position)
}
star.closeSubpath()
context.addPath(star)
context.setFillColor(color(0xFFC400))
context.fillPath()
context.addPath(star)
context.setLineJoin(.round)
context.setLineWidth(5)
context.setStrokeColor(color(0xD98E00))
context.strokePath()

guard let image = context.makeImage() else { fatalError("Could not render the icon.") }

func write(_ image: CGImage, to url: URL) {
    guard let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("Could not create \(url.path).") }
    CGImageDestinationAddImage(output, image, nil)
    guard CGImageDestinationFinalize(output) else { fatalError("Could not save \(url.path).") }
}

try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
write(image, to: iconSet.appendingPathComponent("AppIcon.png"))
try Data("""
{
  "images" : [
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "platform" : "watchos",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

""".utf8).write(to: iconSet.appendingPathComponent("Contents.json"))
try Data("""
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

""".utf8).write(to: iconSet.deletingLastPathComponent().appendingPathComponent("Contents.json"))

if CommandLine.arguments.count == 3 {
    let previewSize = Int(CommandLine.arguments[2])!
    guard let preview = CGContext(data: nil, width: previewSize, height: previewSize, bitsPerComponent: 8,
                                  bytesPerRow: previewSize * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fatalError("Could not create the preview canvas.") }
    let bounds = CGRect(x: 0, y: 0, width: previewSize, height: previewSize)
    preview.interpolationQuality = .high
    preview.addEllipse(in: bounds)
    preview.clip()
    preview.draw(image, in: bounds)
    write(preview.makeImage()!, to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
