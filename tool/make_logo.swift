// Vẽ logo wifiMaster: sóng Wi-Fi + ổ khoá. Chạy: swift tool/make_logo.swift
import AppKit
func draw(_ px: Int, _ out: String, rounded: Bool) {
  let cs = CGColorSpace(name: CGColorSpace.sRGB)!
  let info = rounded ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast // iOS không cho icon có alpha
  let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: info.rawValue)!
  let k = CGFloat(px) / 72
  c.translateBy(x: 0, y: CGFloat(px)); c.scaleBy(x: k, y: -k); c.translateBy(x: -18, y: -18)
  if rounded { c.addPath(CGPath(roundedRect: CGRect(x: 18, y: 18, width: 72, height: 72), cornerWidth: 17, cornerHeight: 17, transform: nil)); c.clip() }
  func col(_ h: Int) -> CGColor { CGColor(colorSpace: cs, components: [CGFloat(h >> 16 & 255)/255, CGFloat(h >> 8 & 255)/255, CGFloat(h & 255)/255, 1])! }
  c.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [col(0x12B5A5), col(0x0B3B5C)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 18, y: 18), end: CGPoint(x: 90, y: 90), options: [])
  c.setStrokeColor(col(0xFFFFFF)); c.setLineWidth(6.5); c.setLineCap(.round)
  for r in [30.0, 19.0] { c.beginPath(); c.addArc(center: CGPoint(x: 54, y: 66), radius: r, startAngle: -.pi * 3/4, endAngle: -.pi / 4, clockwise: false); c.strokePath() }
  c.setFillColor(col(0xFFC24B)); c.fillEllipse(in: CGRect(x: 47.5, y: 54.5, width: 13, height: 13))
  c.beginPath(); c.move(to: CGPoint(x: 51.5, y: 65)); c.addLine(to: CGPoint(x: 56.5, y: 65)); c.addLine(to: CGPoint(x: 59, y: 77)); c.addLine(to: CGPoint(x: 49, y: 77)); c.closePath(); c.fillPath()
  let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
}
draw(512, "assets/logo.png", rounded: true)
let ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset/"
for f in try! FileManager.default.contentsOfDirectory(atPath: ios) where f.hasSuffix(".png") {
  let p = f.replacingOccurrences(of: "Icon-App-", with: "").replacingOccurrences(of: "x.png", with: "").components(separatedBy: "@")
  draw(Int((Double(p[0].components(separatedBy: "x")[0])! * Double(p[1])!).rounded()), ios + f, rounded: false)
}
for (d, n) in [("mdpi",48),("hdpi",72),("xhdpi",96),("xxhdpi",144),("xxxhdpi",192)] { draw(n, "android/app/src/main/res/mipmap-\(d)/ic_launcher.png", rounded: true) }
