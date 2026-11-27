import CoreGraphics
import ImageIO
import Foundation
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c.setShadow(offset: CGSize(width: 0, height: -11), blur: 29, color: CGColor(gray: 0, alpha: 0.25))
c.addPath(CGPath(roundedRect: CGRect(x: 99, y: 99, width: 826, height: 826), cornerWidth: 176, cornerHeight: 176, transform: nil))
c.setFillColor(CGColor(red: 0.08, green: 0.34, blue: 0.34, alpha: 1))
c.fillPath()
c.setShadow(offset: .zero, blur: 0, color: nil)
c.setStrokeColor(CGColor(red: 0.86, green: 0.99, blue: 0.94, alpha: 1))
c.setLineWidth(54)
c.setLineCap(.round)
c.setLineJoin(.round)
c.move(to: CGPoint(x: 512, y: 708))
c.addLine(to: CGPoint(x: 512, y: 455))
c.move(to: CGPoint(x: 413, y: 546))
c.addLine(to: CGPoint(x: 512, y: 446))
c.addLine(to: CGPoint(x: 611, y: 546))
c.move(to: CGPoint(x: 327, y: 438))
c.addLine(to: CGPoint(x: 327, y: 345))
c.addQuadCurve(to: CGPoint(x: 360, y: 312), control: CGPoint(x: 327, y: 312))
c.addLine(to: CGPoint(x: 664, y: 312))
c.addQuadCurve(to: CGPoint(x: 697, y: 345), control: CGPoint(x: 697, y: 312))
c.addLine(to: CGPoint(x: 697, y: 438))
c.strokePath()
let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(out, c.makeImage()!, nil)
precondition(CGImageDestinationFinalize(out))
