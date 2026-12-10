// appstore_images.swift: draws App Store images from screenshots on the "App Store 1 — Score together"
// artboard (design canvas, project/AS-1-Score.dc.html, #400). Run by scripts/appstore_images.py, which reads the
// config, resolves the palette colors and checks the PNGs; this file only draws.
//
//   swift scripts/appstore_images.swift JOB.json
//
// JOB.json is an array of {"width": 1320, "height": 2868, "background": "#RRGGBB", "headlineColor": "#RRGGBB", "chipBackground": "#RRGGBB",
// "chipText": "#RRGGBB", "chip": "…", "headline": "…", "img": "/abs/screenshot.png", "out": "/abs/out.png"}.
// Every measurement below is the artboard's, in pixels on its 1290 × 2796 canvas. Another size draws the same layout
// scaled to its width (the phone runs off the bottom edge either way), into a bitmap of exactly width × height pixels.
// AppKit and CoreText draw the system font (SF Pro), as the artboard's -apple-system does.

import AppKit
import CoreText
import Foundation

struct Job: Decodable {
    let width, height: Int
    let background, headlineColor, chipBackground, chipText: String
    let chip, headline, img, out: String
}

enum Layout {
    static let canvas = CGSize(width: 1290, height: 2796)
    // The text column: chip, 36 px gap, headline; centered in 1100 px from (95, 130).
    static let textLeft: CGFloat = 95, textTop: CGFloat = 130, textWidth: CGFloat = 1100, textGap: CGFloat = 36
    static let chipSize: CGFloat = 38, chipTracking: CGFloat = 0.04, chipPadding = CGSize(width: 34, height: 14)
    static let headlineSize: CGFloat = 112, headlineLineHeight: CGFloat = 1.02, headlineTracking: CGFloat = -0.03
    // The phone: frame, side buttons (frame-relative), screen (frame-relative) and Dynamic Island (screen-relative).
    static let frame = CGRect(x: 70, y: 620, width: 1150, height: 2428), frameRadius: CGFloat = 172
    static let frameStroke: CGFloat = 3
    static let leftButtons: [(y: CGFloat, height: CGFloat)] = [(291, 73), (461, 134), (643, 134)]
    static let rightButtons: [(y: CGFloat, height: CGFloat)] = [(486, 219)]
    static let buttonWidth: CGFloat = 6, buttonOverhang: CGFloat = 4
    static let screen = CGRect(x: 30, y: 30, width: 1090, height: 2368), screenRadius: CGFloat = 142
    static let island = CGRect(x: 382, y: 31, width: 327, height: 96)
}

func color(_ hex: String, alpha: CGFloat = 1) -> CGColor {
    let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
    return CGColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                   blue: CGFloat(value & 0xFF) / 255, alpha: alpha)
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    let r = min(radius, rect.width / 2, rect.height / 2)
    return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
}

/// A line of text set like CSS: `size` px, `weight`, letter-spacing `tracking` em after every character.
func attributed(_ text: String, size: CGFloat, weight: NSFont.Weight, tracking: CGFloat, color: CGColor) -> NSAttributedString {
    NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                   .kern: tracking * size, .foregroundColor: NSColor(cgColor: color)!])
}

/// The font's content height (ascent + descent), what CSS centers a line box's half-leading around.
func metrics(size: CGFloat, weight: NSFont.Weight) -> (ascent: CGFloat, descent: CGFloat) {
    let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
    return (CTFontGetAscent(font), CTFontGetDescent(font))
}

/// Draws `line` with its baseline at `baseline` in the top-left, y-down context.
func draw(_ line: CTLine, x: CGFloat, baseline: CGFloat, in context: CGContext) {
    context.saveGState()
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = CGPoint(x: x, y: baseline)
    CTLineDraw(line, context)
    context.restoreGState()
}

func lineWidth(_ line: CTLine) -> CGFloat {
    CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) - CGFloat(CTLineGetTrailingWhitespaceWidth(line))
}

/// Chip and headline; returns nothing, the phone's position is fixed.
func drawText(_ job: Job, in context: CGContext) {
    // Chip: an uppercase pill, line height `normal` (ascent + descent) plus its padding.
    let chipFont = metrics(size: Layout.chipSize, weight: .bold)
    let chipLine = CTLineCreateWithAttributedString(attributed(job.chip.uppercased(), size: Layout.chipSize, weight: .bold,
                                                               tracking: Layout.chipTracking, color: color(job.chipText)))
    let chipTextWidth = CGFloat(CTLineGetTypographicBounds(chipLine, nil, nil, nil))
    let chipHeight = chipFont.ascent + chipFont.descent + 2 * Layout.chipPadding.height
    let chipWidth = chipTextWidth + 2 * Layout.chipPadding.width
    let chipRect = CGRect(x: Layout.textLeft + (Layout.textWidth - chipWidth) / 2, y: Layout.textTop,
                          width: chipWidth, height: chipHeight)
    context.addPath(roundedRect(chipRect, chipHeight / 2))
    context.setFillColor(color(job.chipBackground))
    context.fillPath()
    draw(chipLine, x: chipRect.minX + Layout.chipPadding.width,
         baseline: chipRect.minY + Layout.chipPadding.height + chipFont.ascent, in: context)

    // Headline: wrapped at 1100 px, each line centered, CSS line height 1.02 with the half-leading split evenly.
    let headline = attributed(job.headline, size: Layout.headlineSize, weight: .heavy, tracking: Layout.headlineTracking,
                              color: color(job.headlineColor))
    let font = metrics(size: Layout.headlineSize, weight: .heavy)
    let lineHeight = Layout.headlineSize * Layout.headlineLineHeight
    let halfLeading = (lineHeight - font.ascent - font.descent) / 2
    let typesetter = CTTypesetterCreateWithAttributedString(headline)
    var start = 0, top = chipRect.maxY + Layout.textGap
    while start < headline.length {
        let count = CTTypesetterSuggestLineBreak(typesetter, start, Double(Layout.textWidth))
        let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
        draw(line, x: Layout.textLeft + (Layout.textWidth - lineWidth(line)) / 2, baseline: top + halfLeading + font.ascent,
             in: context)
        start += count
        top += lineHeight
    }
}

func drawPhone(screenshot: CGImage, scale artboardScale: CGFloat, in context: CGContext) {
    let frame = Layout.frame, framePath = roundedRect(frame, Layout.frameRadius)
    // Frame with its drop shadow (0 40px 80px rgba(0,0,0,0.28)); shadow offsets are y-up.
    context.saveGState()
    // Shadows ignore the transform, so they're scaled by hand.
    context.setShadow(offset: CGSize(width: 0, height: -40 * artboardScale), blur: 80 * artboardScale,
                      color: CGColor(gray: 0, alpha: 0.28))
    context.addPath(framePath)
    context.setFillColor(color("#111312"))
    context.fillPath()
    context.restoreGState()
    // The inset 3 px edge (inset box-shadow 0 0 0 3px #3A3D3B): a 6 px stroke clipped to the inside.
    context.saveGState()
    context.addPath(framePath)
    context.clip()
    context.addPath(framePath)
    context.setStrokeColor(color("#3A3D3B"))
    context.setLineWidth(2 * Layout.frameStroke)
    context.strokePath()
    context.restoreGState()
    // Side buttons, sticking 4 px out of the frame.
    context.setFillColor(color("#2A2D2B"))
    for button in Layout.leftButtons {
        context.addPath(roundedRect(CGRect(x: frame.minX - Layout.buttonOverhang, y: frame.minY + button.y,
                                           width: Layout.buttonWidth, height: button.height), Layout.buttonWidth / 2))
    }
    for button in Layout.rightButtons {
        context.addPath(roundedRect(CGRect(x: frame.maxX + Layout.buttonOverhang - Layout.buttonWidth, y: frame.minY + button.y,
                                           width: Layout.buttonWidth, height: button.height), Layout.buttonWidth / 2))
    }
    context.fillPath()
    // Screen: the screenshot aspect-filled and clipped to the rounded screen.
    let screen = Layout.screen.offsetBy(dx: frame.minX, dy: frame.minY)
    context.saveGState()
    context.addPath(roundedRect(screen, Layout.screenRadius))
    context.clip()
    context.setFillColor(color("#E8E8ED"))
    context.fill(screen)
    let fill = max(screen.width / CGFloat(screenshot.width), screen.height / CGFloat(screenshot.height))
    let size = CGSize(width: CGFloat(screenshot.width) * fill, height: CGFloat(screenshot.height) * fill)
    let drawn = CGRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height)
    // CGImage draws y-up; flip it locally so the screenshot isn't upside down.
    context.translateBy(x: 0, y: drawn.minY + drawn.maxY)
    context.scaleBy(x: 1, y: -1)
    context.interpolationQuality = .high
    context.draw(screenshot, in: drawn)
    context.restoreGState()
    // Dynamic Island.
    context.addPath(roundedRect(Layout.island.offsetBy(dx: screen.minX, dy: screen.minY), Layout.island.height / 2))
    context.setFillColor(color("#000000"))
    context.fillPath()
}

func render(_ job: Job) throws {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: job.img) as CFURL, nil),
          let screenshot = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw NSError(domain: "appstore_images", code: 1, userInfo: [NSLocalizedDescriptionKey: "can't read \(job.img)"])
    }
    let width = job.width, height = job.height
    // Opaque RGB: App Store Connect refuses screenshots with an alpha channel.
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        throw NSError(domain: "appstore_images", code: 2, userInfo: [NSLocalizedDescriptionKey: "no bitmap context"])
    }
    // Top-left origin, y down, like the artboard's CSS.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    context.setFillColor(color(job.background))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    // The artboard's layout, scaled to the width.
    let scale = CGFloat(width) / Layout.canvas.width
    context.scaleBy(x: scale, y: scale)
    drawPhone(screenshot: screenshot, scale: scale, in: context)
    drawText(job, in: context)
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: job.out) as CFURL, "public.png" as CFString, 1, nil) else {
        throw NSError(domain: "appstore_images", code: 3, userInfo: [NSLocalizedDescriptionKey: "can't write \(job.out)"])
    }
    CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: 72, kCGImagePropertyDPIHeight: 72] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "appstore_images", code: 3, userInfo: [NSLocalizedDescriptionKey: "can't write \(job.out)"])
    }
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift scripts/appstore_images.swift JOB.json\n".utf8))
    exit(64)
}
do {
    let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
    for job in jobs {
        try render(job)
        print("   drew \(job.out)")
    }
} catch {
    FileHandle.standardError.write(Data("✘ \(error.localizedDescription)\n".utf8))
    exit(1)
}
