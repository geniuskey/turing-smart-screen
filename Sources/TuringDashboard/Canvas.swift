// Drawing helpers over CoreGraphics / CoreText, with the origin at the top left.
import CoreGraphics
import CoreText
import Foundation
import ImageIO

struct Rect: Equatable { var x0, y0, x1, y1: Int }  // exclusive ends

enum Weight: String { case regular = "Regular", semibold = "SemiBold", bold = "Bold" }

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

final class Canvas {
    let width: Int, height: Int
    private let ctx: CGContext
    private static var fonts: [String: CTFont] = [:]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.setShouldSmoothFonts(false)  // smoothing only thickens the strokes here
    }

    private static func font(_ px: Int, _ w: Weight) -> CTFont {
        let key = "\(w.rawValue)\(px)"
        if let f = fonts[key] { return f }
        let f = CTFontCreateWithName("AppleSDGothicNeo-\(w.rawValue)" as CFString, CGFloat(px), nil)
        fonts[key] = f
        return f
    }

    private static func line(_ s: String, _ px: Int, _ w: Weight, _ color: CGColor) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font(px, w),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
    }

    static func textWidth(_ s: String, _ px: Int, _ w: Weight = .regular) -> Double {
        CTLineGetTypographicBounds(line(s, px, w, rgb(0)), nil, nil, nil)
    }

    /// Text on baseline y, starting at x or (with right: true) ending at x.
    func text(_ s: String, _ x: Double, _ y: Int, _ px: Int, _ color: CGColor, _ w: Weight = .regular, right: Bool = false) {
        let l = Self.line(s, px, w, color)
        let left = right ? x - CTLineGetTypographicBounds(l, nil, nil, nil) : x
        ctx.textPosition = CGPoint(x: left.rounded(), y: Double(y))
        CTLineDraw(l, ctx)
    }

    /// Secondary text: 12 px, regular.
    func text(_ s: String, _ x: Double, _ y: Int, _ color: CGColor, right: Bool = false) {
        text(s, x, y, 12, color, right: right)
    }

    func fill(_ r: Rect, _ color: CGColor, radius: Double = 0) {
        let box = CGRect(x: r.x0, y: r.y0, width: r.x1 - r.x0, height: r.y1 - r.y0)
        ctx.setFillColor(color)
        guard radius > 0 else { return ctx.fill(box) }
        let rad = min(radius, box.width / 2, box.height / 2)
        ctx.addPath(CGPath(roundedRect: box, cornerWidth: rad, cornerHeight: rad, transform: nil))
        ctx.fillPath()
    }

    func warningSign(_ x: Double, _ baseline: Int, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.addLines(between: [CGPoint(x: x, y: Double(baseline)), CGPoint(x: x + 11, y: Double(baseline)),
                               CGPoint(x: x + 5.5, y: Double(baseline - 10))])
        ctx.fillPath()
    }

    /// A grid of cells lit in order, bottom to top and left to right, like a bar ten columns long.
    /// Rows are as many as fit with cells about square.
    func cells(_ r: Rect, _ fraction: Double, _ color: CGColor, _ track: CGColor) {
        let columns = 10, gap = 2
        let w = Double(r.x1 - r.x0 + gap) / Double(columns), rows = max(1, Int(Double(r.y1 - r.y0 + gap) / w))
        let h = Double(r.y1 - r.y0 + gap) / Double(rows), n = columns * rows
        let lit = fraction > 0 ? max(1, Int((min(fraction, 1) * Double(n)).rounded())) : 0
        for i in 0..<n {
            let col = Double(i / rows), row = Double(rows - 1 - i % rows)
            fill(Rect(x0: r.x0 + Int((col * w).rounded()), y0: r.y0 + Int((row * h).rounded()),
                      x1: r.x0 + Int(((col + 1) * w).rounded()) - gap, y1: r.y0 + Int(((row + 1) * h).rounded()) - gap),
                 i < lit ? color : track, radius: 1)
        }
    }

    /// Area sparkline, newest value at the right edge. Missing values stay gaps.
    func spark(_ r: Rect, _ values: [Double?], _ color: CGColor, top: Double? = nil, axis: CGColor) {
        let top = top ?? max(values.compactMap { $0 }.max() ?? 1, 1)
        let w = Double(r.x1 - r.x0), h = Double(r.y1 - r.y0), bottom = Double(r.y1)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: CGRect(x: Double(r.x0), y: Double(r.y0), width: w, height: h))
        let offset = historyLength - values.count
        let points = values.enumerated().map { i, v in
            v.map { CGPoint(x: Double(r.x0) + Double(i + offset) / Double(historyLength - 1) * w,
                            y: bottom - 2 - min($0 / top, 1) * (h - 4)) }
        }
        for run in points.split(separator: nil).map({ $0.compactMap { $0 } }) where run.count > 1 {
            ctx.setFillColor(color.copy(alpha: 0.18)!)
            ctx.addLines(between: [CGPoint(x: run[0].x, y: bottom)] + run + [CGPoint(x: run.last!.x, y: bottom)])
            ctx.fillPath()
            ctx.setStrokeColor(color)
            ctx.setLineWidth(2)
            ctx.setLineJoin(.round)
            ctx.addLines(between: run)
            ctx.strokePath()
        }
        fill(Rect(x0: r.x0, y0: r.y1 - 1, x1: r.x1, y1: r.y1), axis)
    }

    /// Little-endian RGB565 pixels, row by row.
    func rgb565() -> [UInt16] {
        let n = width * height, p = ctx.data!.bindMemory(to: UInt32.self, capacity: n)
        return (0..<n).map { i in
            let v = p[i]
            return UInt16((v >> 8) & 0xF800 | (v >> 5) & 0x07E0 | (v >> 3) & 0x001F).littleEndian
        }
    }

    func savePNG(_ path: String) throws {
        guard let image = ctx.makeImage(),
              let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)
        else { throw DisplayError("cannot write \(path)") }
        CGImageDestinationAddImage(out, image, nil)
        guard CGImageDestinationFinalize(out) else { throw DisplayError("cannot write \(path)") }
    }
}
