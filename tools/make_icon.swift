// Draws the opaque 1024x1024 app icon PNG:
//   swift tools/make_icon.swift GreenCardHelper/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let size = 1024
// noneSkipLast: App Store icons must be opaque (no alpha channel).
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func fillRect(_ rect: CGRect, radius: CGFloat, _ hex: UInt32) {
    ctx.setFillColor(rgb(hex))
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.fillPath()
}

ctx.setFillColor(rgb(0x2F6B3A))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

let card = CGRect(x: 152, y: 282, width: 720, height: 460)
fillRect(card.offsetBy(dx: 0, dy: -18), radius: 64, 0x1E4A27)
fillRect(card, radius: 64, 0xFFFDF8)
fillRect(CGRect(x: 216, y: 382, width: 200, height: 260), radius: 28, 0xE3EEE2)
for (y, w) in [(590, 330), (510, 260), (430, 300)] { fillRect(CGRect(x: 468, y: y, width: w, height: 40), radius: 20, 0xDEDAD0) }

ctx.setFillColor(rgb(0x2F6B3A))
ctx.fillEllipse(in: CGRect(x: 272, y: 520, width: 88, height: 88))
fillRect(CGRect(x: 246, y: 400, width: 140, height: 104), radius: 52, 0x2F6B3A)

let badge = CGRect(x: 660, y: 196, width: 240, height: 240)
ctx.setFillColor(rgb(0x2F6B3A)); ctx.fillEllipse(in: badge.insetBy(dx: -22, dy: -22))
ctx.setFillColor(rgb(0xFFFDF8)); ctx.fillEllipse(in: badge)
ctx.setStrokeColor(rgb(0x2F6B3A)); ctx.setLineWidth(40); ctx.setLineCap(.round); ctx.setLineJoin(.round)
ctx.addLines(between: [CGPoint(x: 722, y: 318), CGPoint(x: 768, y: 268), CGPoint(x: 846, y: 364)])
ctx.strokePath()

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest))
