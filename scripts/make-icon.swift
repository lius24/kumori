// Draws Orbit's app icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
// Motif: a centre dot with glass bubbles orbiting it, on a deep slate-teal squircle.
import AppKit

let out = URL(filePath: CommandLine.arguments[1])
try? FileManager.default.removeItem(at: out)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
  CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
          blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func drawIcon(_ ctx: CGContext, side s: CGFloat) {
  let k = s / 1024
  ctx.scaleBy(x: k, y: k)
  // macOS icon grid: 824 pt body centred in 1024, continuous-ish corners.
  let body = CGRect(x: 100, y: 100, width: 824, height: 824)
  let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: rgb(0x000000, 0.35))
  ctx.addPath(shape); ctx.setFillColor(rgb(0x0E2F37)); ctx.fillPath()
  ctx.restoreGState()

  ctx.saveGState()
  ctx.addPath(shape); ctx.clip()
  let bg = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [rgb(0x1F5E68), rgb(0x0B262D)] as CFArray,
                      locations: [0, 1])!
  ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
  let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [rgb(0x9FE0D4, 0.22), rgb(0x9FE0D4, 0)] as CFArray,
                        locations: [0, 1])!
  ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 400, y: 700), startRadius: 0,
                         endCenter: CGPoint(x: 400, y: 700), endRadius: 520, options: [])

  let c = CGPoint(x: 512, y: 512), r: CGFloat = 250
  ctx.setStrokeColor(rgb(0xFFFFFF, 0.16)); ctx.setLineWidth(6)
  ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))

  // Bubbles: index 0 at top, clockwise; the one at the upper right is "selected".
  let angles: [CGFloat] = [90, 0, -90, 180].map { $0 * .pi / 180 }
  for (i, a) in angles.enumerated() {
    let p = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
    let br: CGFloat = i == 1 ? 92 : 74
    let rect = CGRect(x: p.x - br, y: p.y - br, width: 2 * br, height: 2 * br)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgb(0x000000, 0.28))
    ctx.setFillColor(i == 1 ? rgb(0x8FDCCB) : rgb(0xF4F1EA, 0.86))
    ctx.fillEllipse(in: rect)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: rect); ctx.clip()
    let sheen = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [rgb(0xFFFFFF, 0.55), rgb(0xFFFFFF, 0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: p.x, y: p.y + br), end: CGPoint(x: p.x, y: p.y), options: [])
    ctx.restoreGState()
  }
  ctx.setFillColor(rgb(0xF4F1EA))
  ctx.fillEllipse(in: CGRect(x: c.x - 44, y: c.y - 44, width: 88, height: 88))
  ctx.restoreGState()
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
  let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  drawIcon(ctx, side: CGFloat(px))
  let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
  try! rep.representation(using: .png, properties: [:])!.write(to: out.appending(path: "icon_\(name).png"))
}
print("wrote \(out.path)")
