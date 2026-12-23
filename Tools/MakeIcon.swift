// Run from the project root with: source Tools/macos-sdk.sh && swift -sdk "$SDKROOT" Tools/MakeIcon.swift
import AppKit

private let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
private func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let components = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: rgb, components: components + [alpha])!
}

private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

// Continuous corners with long, tangent shoulders.
private func tilePath(inset: CGFloat) -> CGMutablePath {
    let result = CGMutablePath()
    let r = 512 - inset
    result.move(to: p(512, inset))
    for i in 0..<4 {
        let transform = CGAffineTransform(translationX: 512, y: 512)
            .rotated(by: CGFloat(i) * .pi / 2).scaledBy(x: r, y: r)
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { p(x,y).applying(transform) }
        result.addLine(to: q(0.32,-1))
        result.addCurve(to: q(0.883,-0.883), control1: q(0.633,-1), control2: q(0.77,-0.996))
        result.addCurve(to: q(1,-0.32), control1: q(0.996,-0.77), control2: q(1,-0.633))
    }
    result.closeSubpath()
    return result
}

private func leafPath(pixels: Int) -> CGMutablePath {
    let path = CGMutablePath()
    path.move(to: p(297,674))
    path.addCurve(to: p(448,327), control1: p(222,530), control2: p(278,372))
    path.addCurve(to: p(718,231), control1: p(554,299), control2: p(631,313))
    path.addCurve(to: p(753,239), control1: p(730,220), control2: p(748,223))
    path.addCurve(to: p(687,676), control1: p(805,399), control2: p(783,576))
    path.addCurve(to: p(333,706), control1: p(594,773), control2: p(447,788))
    path.addCurve(to: p(277,777), control1: p(310,726), control2: p(293,750))
    path.addCurve(to: p(232,749), control1: p(259,808), control2: p(213,781))
    path.addCurve(to: p(297,674), control1: p(251,717), control2: p(271,695))
    path.closeSubpath()

    // Widen and snap the apertures to the pixel grid at Finder's smallest sizes.
    let width: CGFloat = pixels == 16 ? 64 : pixels <= 32 ? 74 : 70
    let height: CGFloat = pixels == 16 ? 256 : pixels == 32 ? 224 : 208
    let offset: CGFloat = pixels == 16 ? 96 : 65
    for x in [512 - offset, 512 + offset] {
        path.addRoundedRect(in: CGRect(x: x - width/2, y: 512 - height/2, width: width, height: height),
                            cornerWidth: width/2, cornerHeight: width/2)
    }
    return path
}

private func render(_ pixels: Int) -> Data {
    let scale = CGFloat(pixels) / 1024
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)
    func gradient(_ colors: [CGColor], from a: CGPoint, to b: CGPoint) {
        let ramp = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(ramp, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func shadow(_ path: CGPath, dy: CGFloat, blur: CGFloat, opacity: CGFloat) {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -dy * scale),
                          blur: blur * scale, color: color(0x002D22, opacity))
        context.addPath(path)
        context.setFillColor(color(0x087D56))
        context.fillPath(using: .evenOdd)
        context.restoreGState()
    }
    let tile = tilePath(inset: pixels <= 32 ? 64 : 100)
    shadow(tile, dy: 12, blur: 21, opacity: 0.24)
    context.addPath(tile)
    context.clip()
    gradient([color(0x48CE90),color(0x0AA16E),color(0x02714F)], from: p(345,100), to: p(652,924))

    if pixels >= 64 {
        context.saveGState()
        context.addPath(tile)
        context.setLineWidth(13)
        context.replacePathWithStrokedPath()
        context.clip()
        gradient([color(0xD7FFE2,0.49),color(0xD7FFE2,0.08),color(0x003723,0.35)],
                 from: p(512,100), to: p(512,924))
        context.restoreGState()
    }

    let leaf = leafPath(pixels: pixels)
    shadow(leaf, dy: 15, blur: 27, opacity: 0.26)
    shadow(leaf, dy: 3, blur: 5, opacity: 0.14)
    context.addPath(leaf)
    context.clip(using: .evenOdd)
    gradient([color(0xFFFEF3), color(0xFAFCE5), color(0xDFEFC9)], from: p(412,313), to: p(609,782))
    if pixels >= 64 {
        // A single curved fold sweeps from the stem into the pointed tip.
        let fold = CGMutablePath()
        fold.move(to: p(206,780))
        fold.addCurve(to: p(752,218), control1: p(363,589), control2: p(733,842))
        fold.addLine(to: p(859,805))
        fold.addLine(to: p(206,850))
        fold.closeSubpath()
        context.addPath(fold)
        context.clip()
        gradient([color(0xA3D9AA,0.25), color(0xB4DCAC,0.87)], from: p(621,365), to: p(688,756))
    }
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

private func buildIcon() throws {
    let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Assets", isDirectory: true)
    let files = FileManager.default
    let set = assets.appendingPathComponent(UUID().uuidString + ".iconset", isDirectory: true)
    try files.createDirectory(at: set, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: set) }
    for size in [16,32,128,256,512] {
        for factor in [1,2] {
            let tag = factor == 2 ? "@2x" : ""
            let data = render(size * factor)
            try data.write(to: set.appendingPathComponent("icon_\(size)x\(size)\(tag).png"))
            if size * factor == 1024 {
                try data.write(to: assets.appendingPathComponent("Icon.png"), options: .atomic)
            }
        }
    }
    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", set.path, "-o", assets.appendingPathComponent("AppIcon.icns").path]
    try iconutil.run()
    iconutil.waitUntilExit()
    if iconutil.terminationStatus != 0 { exit(iconutil.terminationStatus) }
}

try buildIcon()
