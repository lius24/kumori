// Draws Kumori's app icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
// Motif (user's pick, 2026-12-07): a white ring with one dot breaking out at the upper right, on an apricot squircle
// (#F2B08A → #E08A5E). Kept to two shapes so it still reads at 16 px.
import AppKit

let out = URL(filePath: CommandLine.arguments[1])
try? FileManager.default.removeItem(at: out)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
func hex(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
  CGColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
func gradient(_ colors: [CGColor]) -> CGGradient {
  CGGradient(colorsSpace: srgb, colors: colors as CFArray, locations: nil)!
}

/// Continuous-corner squircle (superellipse, n = 5), close to Apple's icon shape.
func squircle(_ r: CGRect) -> CGPath {
  let p = CGMutablePath(), n = 5.0
  for i in 0...720 {
    let t = Double(i) / 720 * 2 * .pi, c = cos(t), s = sin(t)
    let pt = CGPoint(x: r.midX + r.width / 2 * CGFloat(copysign(pow(abs(c), 2 / n), c)),
                     y: r.midY + r.height / 2 * CGFloat(copysign(pow(abs(s), 2 / n), s)))
    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
  }
  p.closeSubpath()
  return p
}

let body = CGRect(x: 100, y: 100, width: 824, height: 824)

/// The apricot background, top (#F2B08A) to bottom (#E08A5E), with a faint glow near the top.
func fillBackground(_ ctx: CGContext) {
  ctx.drawLinearGradient(gradient([hex(0xF2B08A), hex(0xE08A5E)]), start: CGPoint(x: 512, y: body.maxY),
                         end: CGPoint(x: 512, y: body.minY), options: [])
  let g = CGPoint(x: 400, y: 800)
  ctx.drawRadialGradient(gradient([hex(0xFFFFFF, 0.14), hex(0xFFFFFF, 0)]), startCenter: g, startRadius: 0, endCenter: g,
                         endRadius: 520, options: [])
}

func drawIcon(_ ctx: CGContext) {
  let shape = squircle(body)
  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: hex(0x000000, 0.25))
  ctx.addPath(shape); ctx.setFillColor(hex(0xE08A5E)); ctx.fillPath()
  ctx.restoreGState()

  ctx.saveGState(); ctx.addPath(shape); ctx.clip()
  fillBackground(ctx)

  // The ring.
  ctx.setStrokeColor(hex(0xFFFFFF, 0.92)); ctx.setLineWidth(64)
  ctx.strokeEllipse(in: CGRect(x: 312, y: 312, width: 400, height: 400))

  // The gap around the dot: repaint the background inside a slightly larger circle, then the dot.
  let dot = CGPoint(x: 716, y: 716)
  ctx.saveGState()
  ctx.addEllipse(in: CGRect(x: dot.x - 128, y: dot.y - 128, width: 256, height: 256)); ctx.clip()
  fillBackground(ctx)
  ctx.restoreGState()
  ctx.setFillColor(hex(0xFFFFFF)); ctx.fillEllipse(in: CGRect(x: dot.x - 96, y: dot.y - 96, width: 192, height: 192))
  ctx.restoreGState()

  ctx.addPath(squircle(body.insetBy(dx: 1.5, dy: 1.5)))
  ctx.setStrokeColor(hex(0xFFFFFF, 0.16)); ctx.setLineWidth(3); ctx.strokePath()
}

for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
  for scale in scales {
    let px = points * scale
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    drawIcon(ctx)
    let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
    try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
      .write(to: out.appending(path: name))
  }
}
print("wrote \(out.path)")
