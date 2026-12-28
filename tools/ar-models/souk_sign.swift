// Draws the painted wooden sign of Souk Jara (Blender cannot shape Arabic letters).
//   swift tools/ar-models/souk_sign.swift out.png
import AppKit

let size = NSSize(width: 1024, height: 560)
let bitmap = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 560, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
var random = SystemRandomNumberGenerator()
for plank in 0..<4 {
  let shade = 0.1 + 0.015 * Double(plank % 3)
  NSColor(red: shade * 1.15, green: shade, blue: shade * 0.9, alpha: 1).setFill()
  NSRect(x: 0, y: plank * 140, width: 1024, height: 138).fill()
  for _ in 0..<70 {
    let light = Double.random(in: 0.05...0.2, using: &random)
    NSColor(red: light * 1.2, green: light, blue: light * 0.85, alpha: 0.35).setFill()
    NSRect(
      x: Double.random(in: -100...900, using: &random), y: Double(plank * 140) + Double.random(in: 0...134, using: &random),
      width: Double.random(in: 120...500, using: &random), height: Double.random(in: 1...3, using: &random)).fill()
  }
}
let center = NSMutableParagraphStyle()
center.alignment = .center
for (text, font, y) in [("SOUK JARA", "ChalkboardSE-Bold", 300.0), ("سوق جارا", "GeezaPro-Bold", 60.0)] {
  let look: [NSAttributedString.Key: Any] = [
    .font: NSFont(name: font, size: 150)!, .foregroundColor: NSColor(white: 0.93, alpha: 1), .paragraphStyle: center,
  ]
  (text as NSString).draw(in: NSRect(x: 0, y: y, width: 1024, height: 210), withAttributes: look)
}
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
