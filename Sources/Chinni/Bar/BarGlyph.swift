import AppKit

/// The icon in the menu bar: a cube of two halves, together while all is well and apart when there is something to say.
/// The only place that knows what it looks like: another icon has to be drawn here and nowhere else.
@MainActor enum BarGlyph {
    static let size: CGFloat = 18
    private static var made: [Bool: NSImage] = [:]

    static func image(isApart: Bool = false) -> NSImage {
        if let i = made[isApart] { return i }
        let i = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: c, rect, isApart: isApart)
            return true
        }
        i.isTemplate = true
        made[isApart] = i
        return i
    }

    /// Counts from the top left corner.
    static func draw(in c: CGContext, _ rect: CGRect, isApart: Bool) {
        let s = rect.width / size, by = 0.05 + (isApart ? 1.7 : 0)
        func half(_ p: [(CGFloat, CGFloat)], _ dy: CGFloat) {
            c.addLines(between: p.map { CGPoint(x: rect.minX + $0.0 * s, y: rect.minY + ($0.1 + dy) * s) })
            c.closePath()
        }
        c.setFillColor(.black)
        half([(9, 1.7), (15.6, 5.3), (15.6, 8.7), (9, 12.3), (2.4, 8.7), (2.4, 5.3)], -by)
        half([(2.4, 9.9), (9, 13.5), (15.6, 9.9), (15.6, 12.7), (9, 16.3), (2.4, 12.7)], by)
        c.fillPath()
    }
}
