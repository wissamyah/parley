// Cleans up the app icon artwork for the .icns.
// The source PNG has a soft glow and a ragged transparent fringe around its rounded square.
// This crops the square, places it on Apple's macOS icon grid (an 824 px body centred on a 1024 canvas),
// clips it to a continuous corner and adds the standard soft drop shadow.
// Usage: swift scripts/clean-icon.swift <source.png> <output.png>
import AppKit
import SwiftUI

let args = CommandLine.arguments
guard args.count == 3, let source = NSImage(contentsOfFile: args[1]),
      let src = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write("usage: clean-icon.swift <source.png> <output.png>\n".data(using: .utf8)!)
    exit(1)
}

// Where the rounded square sits in the artwork, measured on the 1024 px source:
// x 101–922, y 104–919. Crop a few pixels inside it so none of the fringe comes along.
let scale = CGFloat(src.width) / 1024
let cropSide: CGFloat = 812
let crop = CGRect(x: (511.5 - cropSide / 2) * scale, y: (511.5 - cropSide / 2) * scale,
                  width: cropSide * scale, height: cropSide * scale)
guard let body = src.cropping(to: crop) else { exit(1) }

// Apple's grid: 1024 canvas, 824 body at (100, 100), continuous corner of 185.4.
// The artwork's own corner is a little rounder, so the radius grows until the clip
// sits fully inside the artwork's corner and none of its transparent edge shows.
let canvas: CGFloat = 1024, side: CGFloat = 824, origin: CGFloat = 100
let artCornerInset: CGFloat = (61 - 4.5) * side / cropSide + 2   // diagonal inset of the art's corner, in canvas px, plus margin
func diagonalInset(_ r: CGFloat) -> CGFloat {
    let path = RoundedRectangle(cornerRadius: r, style: .continuous).path(in: CGRect(x: 0, y: 0, width: side, height: side)).cgPath
    var t: CGFloat = 0
    while !path.contains(CGPoint(x: t + 0.5, y: t + 0.5)) { t += 0.25 }
    return t
}
var radius: CGFloat = 185.4
while diagonalInset(radius) < artCornerInset { radius += 1 }
print(String(format: "corner radius %.1f px (%.4f of the body)", radius, radius / side))

let px = Int(canvas)
guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
ctx.interpolationQuality = .high
let rect = CGRect(x: origin, y: origin, width: side, height: side)
let shape = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath

// Soft shadow under the body, as in Apple's icon template.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.3).cgColor)
ctx.addPath(shape)
ctx.setFillColor(NSColor.black.cgColor)
ctx.fillPath()
ctx.restoreGState()

ctx.addPath(shape)
ctx.clip()
ctx.draw(body, in: rect)

guard let out = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: args[2]))
