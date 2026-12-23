// Draws the app icon (1024x1024, opaque PNG): a plain card with a check mark on the lab's green.
//   swift tools/make_icon.swift GreenCardHelper/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// noneSkipLast: no alpha channel (App Store icons must be opaque).
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(rgb(0x2F6B3A))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// The card (y grows upward in CoreGraphics).
let card = CGRect(x: 152, y: 282, width: 720, height: 460)
ctx.setFillColor(rgb(0x1E4A27))
ctx.addPath(CGPath(roundedRect: card.offsetBy(dx: 0, dy: -18), cornerWidth: 64, cornerHeight: 64, transform: nil))
ctx.fillPath()
ctx.setFillColor(rgb(0xFFFDF8))
ctx.addPath(CGPath(roundedRect: card, cornerWidth: 64, cornerHeight: 64, transform: nil))
ctx.fillPath()

// Photo square and text lines.
ctx.setFillColor(rgb(0xE3EEE2))
ctx.addPath(CGPath(roundedRect: CGRect(x: 216, y: 382, width: 200, height: 260), cornerWidth: 28, cornerHeight: 28, transform: nil))
ctx.fillPath()
ctx.setFillColor(rgb(0xDEDAD0))
for (y, w) in [(590, 330), (510, 260), (430, 300)] {
    ctx.addPath(CGPath(roundedRect: CGRect(x: 468, y: y, width: w, height: 40), cornerWidth: 20, cornerHeight: 20, transform: nil))
    ctx.fillPath()
}
// Head and shoulders in the photo square.
ctx.setFillColor(rgb(0x2F6B3A))
ctx.fillEllipse(in: CGRect(x: 272, y: 520, width: 88, height: 88))
ctx.addPath(CGPath(roundedRect: CGRect(x: 246, y: 400, width: 140, height: 104), cornerWidth: 52, cornerHeight: 52, transform: nil))
ctx.fillPath()

// Check badge at the card's lower right.
let badge = CGRect(x: 660, y: 196, width: 240, height: 240)
ctx.setFillColor(rgb(0x2F6B3A))
ctx.fillEllipse(in: badge.insetBy(dx: -22, dy: -22))
ctx.setFillColor(rgb(0xFFFDF8))
ctx.fillEllipse(in: badge)
ctx.setStrokeColor(rgb(0x2F6B3A))
ctx.setLineWidth(40)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: 722, y: 318))
ctx.addLine(to: CGPoint(x: 768, y: 268))
ctx.addLine(to: CGPoint(x: 846, y: 364))
ctx.strokePath()

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest))
