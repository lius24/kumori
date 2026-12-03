// Draws Orbit's app icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
// Motif: the ring as it looks in use — five cream bubbles around a small centre, the upper-right one magnified
// Dock-style — on a Dark Lava (#47423A) squircle. Five bubbles, not more, so it still reads at 16–32 px.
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

/// A bubble: soft drop shadow, vertical body gradient, specular sheen, thin rim light.
func bubble(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, top: UInt32, bottom: UInt32) {
  let rect = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -r * 0.14), blur: r * 0.42, color: hex(0x000000, 0.34))
  ctx.setFillColor(hex(bottom)); ctx.fillEllipse(in: rect)
  ctx.restoreGState()
  ctx.saveGState(); ctx.addEllipse(in: rect); ctx.clip()
  ctx.drawLinearGradient(gradient([hex(top), hex(bottom)]), start: CGPoint(x: c.x, y: c.y + r), end: CGPoint(x: c.x, y: c.y - r), options: [])
  let s = CGPoint(x: c.x - r * 0.28, y: c.y + r * 0.42)
  ctx.drawRadialGradient(gradient([hex(0xFFFFFF, 0.6), hex(0xFFFFFF, 0)]), startCenter: s, startRadius: 0, endCenter: s,
                         endRadius: r * 0.78, options: [])
  ctx.restoreGState()
  ctx.setStrokeColor(hex(0xFFFFFF, 0.5)); ctx.setLineWidth(max(1, r * 0.04))
  ctx.strokeEllipse(in: rect.insetBy(dx: r * 0.03, dy: r * 0.03))
}

func drawIcon(_ ctx: CGContext) {
  let body = CGRect(x: 100, y: 100, width: 824, height: 824), shape = squircle(body)
  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: hex(0x000000, 0.30))
  ctx.addPath(shape); ctx.setFillColor(hex(0x332F29)); ctx.fillPath()
  ctx.restoreGState()

  ctx.saveGState(); ctx.addPath(shape); ctx.clip()
  ctx.drawLinearGradient(gradient([hex(0x5C564C), hex(0x332F29)]), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
  let g = CGPoint(x: 380, y: 760)
  ctx.drawRadialGradient(gradient([hex(0xFFF1DC, 0.10), hex(0xFFF1DC, 0)]), startCenter: g, startRadius: 0, endCenter: g,
                         endRadius: 560, options: [])

  // Five bubbles, Dock-style magnification towards 18° (upper right); the magnified one is pushed outward.
  let c = CGPoint(x: 500, y: 500), ringR: CGFloat = 228, base: CGFloat = 64, peak: CGFloat = 128, focus = 18.0
  var items: [(CGPoint, CGFloat, Bool)] = []
  for i in 0..<5 {
    let a = 90 - Double(i) * 72
    let d = abs(remainder(a - focus, 360)) / 72
    let r = base + (peak - base) * CGFloat(max(0, 1 - d / 1.5))
    let rad = a * .pi / 180, push = (r - base) * 0.55
    items.append((CGPoint(x: c.x + (ringR + push) * cos(rad), y: c.y + (ringR + push) * sin(rad)), r, d < 0.01))
  }
  for (p, r, chosen) in items.sorted(by: { $0.1 < $1.1 }) {
    chosen ? bubble(ctx, p, r, top: 0xFBF7F0, bottom: 0xE2D8C7) : bubble(ctx, p, r, top: 0xE9E2D6, bottom: 0xC9BEAD)
  }
  bubble(ctx, c, 46, top: 0xD9CDB9, bottom: 0xB5A893)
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
