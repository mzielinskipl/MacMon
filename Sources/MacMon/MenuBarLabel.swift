import AppKit
import SwiftUI

/// The layouts the menu bar item can use. Chosen in the menu bar panel.
enum MenuBarStyle: String, CaseIterable, Identifiable {
    case cpuGraph
    case twinGauges
    case rings
    case stackedText
    case dualSparkline
    case iconsAndNumbers
    case inlineText

    static let `default`: MenuBarStyle = .dualSparkline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpuGraph: "CPU graph (CPU only)"
        case .twinGauges: "Twin gauges"
        case .rings: "Rings"
        case .stackedText: "Stacked text"
        case .dualSparkline: "Dual sparkline"
        case .iconsAndNumbers: "Icons and numbers"
        case .inlineText: "Inline text"
        }
    }
}

/// What the menu bar item shows: recent CPU and memory use, oldest first, each 0...1.
struct MenuBarReading {
    var cpu: [Double]
    var memory: [Double]

    var cpuNow: Double { cpu.last ?? 0 }
    var memoryNow: Double { memory.last ?? 0 }
}

/// Menu bar item, drawn in the style picked in the settings.
///
/// Everything is drawn into one fixed-width template image. The menu bar ignores SwiftUI font
/// and frame modifiers on a plain Text label, so a text label changes width as the digits change.
struct MenuBarLabel: View {
    let app: AppDelegate

    var body: some View {
        let reading = MenuBarReading(cpu: app.monitor.cpu.map(\.total), memory: app.monitor.memoryUsed)
        Image(nsImage: MenuBarRenderer.image(app.settings.menuBarStyle, reading))
            .accessibilityLabel("CPU \(Fmt.pct(reading.cpuNow)), memory \(Fmt.pct(reading.memoryNow))")
    }
}

enum MenuBarRenderer {
    static let height: CGFloat = 18
    /// Bars in the graphs: one per second.
    static let bars = 14

    private static let textFont = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
    private static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    private static let smallFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .semibold)
    private static let labelFont = NSFont.systemFont(ofSize: 9, weight: .bold)
    private static let ringFont = NSFont.systemFont(ofSize: 7, weight: .bold)

    // Room for the widest readings, so the item never resizes.
    private static let textPctWidth = width("100%", textFont)
    private static let smallPctWidth = width("100%", smallFont)
    private static let smallNumWidth = width("100", smallFont)
    private static let numberWidth = width("100", numberFont)
    private static let smallLabelWidth = max(width("CPU", smallFont), width("MEM", smallFont))

    static func image(_ style: MenuBarStyle, _ reading: MenuBarReading) -> NSImage {
        let size = NSSize(width: ceil(width(of: style)), height: height)
        let image = NSImage(size: size, flipped: false) { _ in
            switch style {
            case .cpuGraph: drawCPUGraph(reading)
            case .twinGauges: drawTwinGauges(reading)
            case .rings: drawRings(reading)
            case .stackedText: drawStackedText(reading)
            case .dualSparkline: drawDualSparkline(reading)
            case .iconsAndNumbers: drawIconsAndNumbers(reading)
            case .inlineText: drawInlineText(reading, size: size)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func width(of style: MenuBarStyle) -> CGFloat {
        switch style {
        case .cpuGraph: 28 + 4 + textPctWidth
        case .twinGauges: 4 + 3 + 4 + 3 + smallNumWidth
        case .rings: 35
        case .stackedText: smallLabelWidth + 4 + smallPctWidth
        case .dualSparkline: 28 + 3 + smallPctWidth
        case .iconsAndNumbers: 12 + 2 + numberWidth + 4 + 14 + 2 + numberWidth
        case .inlineText:
            width("CPU", labelFont) + 4 + textPctWidth + 5 + width("MEM", labelFont) + 4 + textPctWidth
        }
    }

    // MARK: Styles

    /// A 14-second CPU bar graph plus the current percentage.
    private static func drawCPUGraph(_ r: MenuBarReading) {
        ink(0.25).setFill()
        NSRect(x: 0, y: 2, width: 28, height: 0.5).fill()
        barGraph(r.cpu, x: 0, y: 2, height: 14, barWidth: 1.5, minHeight: 1, pad: 0)
        text(Fmt.pct(r.cpuNow), textFont, x: 32, width: textPctWidth, align: .right, midY: 9)
    }

    /// Two level bars (CPU, memory) and both numbers stacked.
    private static func drawTwinGauges(_ r: MenuBarReading) {
        gauge(r.cpuNow, x: 0)
        gauge(r.memoryNow, x: 7)
        let x: CGFloat = 14
        text(number(r.cpuNow), smallFont, x: x, width: smallNumWidth, align: .right, midY: 13.5)
        text(number(r.memoryNow), smallFont, x: x, width: smallNumWidth, align: .right, midY: 4.5)
    }

    /// Two donut gauges marked C and M.
    private static func drawRings(_ r: MenuBarReading) {
        ring(r.cpuNow, center: NSPoint(x: 8.5, y: 9), letter: "C")
        ring(r.memoryNow, center: NSPoint(x: 26.5, y: 9), letter: "M")
    }

    /// "CPU 19%" over "MEM 62%".
    private static func drawStackedText(_ r: MenuBarReading) {
        let valueX = smallLabelWidth + 4
        text("CPU", smallFont, alpha: 0.7, x: 0, midY: 13.5)
        text(Fmt.pct(r.cpuNow), smallFont, x: valueX, width: smallPctWidth, align: .right, midY: 13.5)
        text("MEM", smallFont, alpha: 0.7, x: 0, midY: 4.5)
        text(Fmt.pct(r.memoryNow), smallFont, x: valueX, width: smallPctWidth, align: .right, midY: 4.5)
    }

    /// CPU bars on top, memory area below, each with its percentage beside it.
    private static func drawDualSparkline(_ r: MenuBarReading) {
        barGraph(r.cpu, x: 0, y: 10, height: 8, barWidth: 1.5, minHeight: 0.75, pad: 0)
        barGraph(r.memory, x: 0, y: 0, height: 8, barWidth: 2, minHeight: 0.75, alpha: 0.7,
                 pad: r.memory.first ?? 0)
        text(Fmt.pct(r.cpuNow), smallFont, x: 31, width: smallPctWidth, align: .right, midY: 13.5)
        text(Fmt.pct(r.memoryNow), smallFont, x: 31, width: smallPctWidth, align: .right, midY: 4.5)
    }

    /// Chip and RAM-stick glyphs, each followed by its number.
    private static func drawIconsAndNumbers(_ r: MenuBarReading) {
        var x: CGFloat = 0
        chipIcon(x: x)
        x += 12 + 2
        text(number(r.cpuNow), numberFont, x: x, midY: 9)
        x += numberWidth + 4
        ramIcon(x: x)
        x += 14 + 2
        text(number(r.memoryNow), numberFont, x: x, midY: 9)
    }

    /// "CPU 19%  MEM 62%" on one line.
    private static func drawInlineText(_ r: MenuBarReading, size: NSSize) {
        var x: CGFloat = 0
        text("CPU", labelFont, alpha: 0.7, x: x, midY: 9)
        x += width("CPU", labelFont) + 4
        text(Fmt.pct(r.cpuNow), textFont, x: x, midY: 9)
        x += textPctWidth + 5
        text("MEM", labelFont, alpha: 0.7, x: x, midY: 9)
        x += width("MEM", labelFont) + 4
        text(Fmt.pct(r.memoryNow), textFont, x: x, midY: 9)
    }

    // MARK: Pieces

    private static func ink(_ alpha: CGFloat = 1) -> NSColor { NSColor.black.withAlphaComponent(alpha) }

    private static func clamped(_ v: Double) -> CGFloat { CGFloat(min(max(v, 0), 1)) }

    private static func number(_ v: Double) -> String { "\(Int((clamped(v) * 100).rounded()))" }

    /// The last `bars` values as bottom-aligned bars, 2 pt apart; missing history is filled with `pad`.
    private static func barGraph(_ values: [Double], x: CGFloat, y: CGFloat, height: CGFloat,
                                 barWidth: CGFloat, minHeight: CGFloat, alpha: CGFloat = 1, pad: Double) {
        let recent = values.suffix(bars)
        let padded = Array(repeating: pad, count: bars - recent.count) + recent
        ink(alpha).setFill()
        for (i, v) in padded.enumerated() {
            let h = max(minHeight, clamped(v) * height)
            NSRect(x: x + CGFloat(i) * 2, y: y, width: barWidth, height: h).fill()
        }
    }

    /// A 4 x 15 pt bar filled from the bottom.
    private static func gauge(_ value: Double, x: CGFloat) {
        let rect = NSRect(x: x, y: 1.5, width: 4, height: 15)
        let track = NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5)
        ink(0.28).setFill()
        track.fill()
        NSGraphicsContext.saveGraphicsState()
        track.addClip()
        ink().setFill()
        NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * clamped(value)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// A donut that fills clockwise from 12 o'clock, with a letter in the middle.
    private static func ring(_ value: Double, center: NSPoint, letter: String) {
        let radius: CGFloat = 6.75
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = 2.5
        ink(0.28).setStroke()
        track.stroke()

        let f = clamped(value)
        if f > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * f,
                          clockwise: true)
            arc.lineWidth = 2.5
            ink().setStroke()
            arc.stroke()
        }
        text(letter, ringFont, x: center.x, align: .center, midY: center.y)
    }

    /// 12 x 12 pt processor glyph.
    private static func chipIcon(x: CGFloat) {
        let p = iconPoint(x: x)
        let path = NSBezierPath(roundedRect: NSRect(x: x + 2.5, y: 3 + 2.5, width: 7, height: 7),
                                xRadius: 1.2, yRadius: 1.2)
        for c: CGFloat in [4.5, 7.5] {
            path.move(to: p(c, 0.5)); path.line(to: p(c, 2.5))
            path.move(to: p(c, 9.5)); path.line(to: p(c, 11.5))
            path.move(to: p(0.5, c)); path.line(to: p(2.5, c))
            path.move(to: p(9.5, c)); path.line(to: p(11.5, c))
        }
        strokeIcon(path)
    }

    /// 14 x 12 pt memory-stick glyph.
    private static func ramIcon(x: CGFloat) {
        let p = iconPoint(x: x)
        let path = NSBezierPath(roundedRect: NSRect(x: x + 0.6, y: 3 + 3.4, width: 12.8, height: 6),
                                xRadius: 1, yRadius: 1)
        for c: CGFloat in [3.5, 6, 8.5, 11] {
            path.move(to: p(c, 4.8)); path.line(to: p(c, 6.4))
        }
        for c: CGFloat in [2.5, 5, 9, 11.5] {
            path.move(to: p(c, 8.6)); path.line(to: p(c, 10.6))
        }
        strokeIcon(path)
    }

    /// Maps top-down icon coordinates (as in an SVG) into a 12 pt box centered vertically.
    private static func iconPoint(x: CGFloat) -> (CGFloat, CGFloat) -> NSPoint {
        { px, py in NSPoint(x: x + px, y: 3 + 12 - py) }
    }

    private static func strokeIcon(_ path: NSBezierPath) {
        path.lineWidth = 1.2
        ink().setStroke()
        path.stroke()
    }

    private enum Align { case left, right, center }

    /// Draws one line of text with its cap height centered on `midY`.
    private static func text(_ s: String, _ font: NSFont, alpha: CGFloat = 1, x: CGFloat,
                             width slot: CGFloat = 0, align: Align = .left, midY: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink(alpha)]
        let w = (s as NSString).size(withAttributes: attrs).width
        let originX: CGFloat = switch align {
        case .left: x
        case .right: x + slot - w
        case .center: x - w / 2
        }
        let baseline = midY - font.capHeight / 2
        (s as NSString).draw(at: NSPoint(x: originX, y: baseline + font.descender), withAttributes: attrs)
    }

    private static func width(_ s: String, _ font: NSFont) -> CGFloat {
        ceil((s as NSString).size(withAttributes: [.font: font]).width)
    }
}
