import Foundation
import Testing
import TortoiseCore

@testable import TortoiseSVG

// MARK: - Helpers

private let canvas400 = Size(width: 400, height: 400)

/// Returns the rendered SVG for the given command array on a 400×400 canvas.
private func svg(_ commands: TortoiseCommand...) -> String {
    TortoiseSVG.render(commands: commands, canvasSize: canvas400)
}

// MARK: - Tests

@Suite("TortoiseSVG")
struct TortoiseSVGTests {

    // MARK: SVG structure

    @Test("SVG document starts with XML declaration")
    func xmlDeclaration() {
        let out = svg()
        #expect(out.hasPrefix("<?xml version=\"1.0\" encoding=\"UTF-8\"?>"))
    }

    @Test("SVG element reflects canvas size in viewBox and dimensions")
    func svgDimensions() {
        let out = TortoiseSVG.render(commands: [], canvasSize: Size(width: 300, height: 200))
        #expect(out.contains("viewBox=\"0 0 300 200\""))
        #expect(out.contains("width=\"300\""))
        #expect(out.contains("height=\"200\""))
    }

    // MARK: Background

    @Test("default background is white, matching a fresh Tortoise (#44)")
    func defaultBackground() {
        let out = svg()
        #expect(out.contains("<rect"))
        #expect(out.contains("fill=\"#ffffff\""))
    }

    @Test("an explicitly transparent background emits no rect element")
    func clearBackground() {
        let out = svg(.backgroundColor(.clear))
        #expect(!out.contains("<rect"))
    }

    @Test("backgroundColor command changes the background rect fill")
    func customBackground() {
        let out = svg(.backgroundColor(.red))
        #expect(out.contains("fill=\"#ff0000\""))
    }

    @Test("last backgroundColor wins when set multiple times")
    func lastBackgroundWins() {
        let out = svg(.backgroundColor(.red), .backgroundColor(.blue))
        #expect(out.contains("fill=\"#0000ff\""))
        #expect(!out.contains("fill=\"#ff0000\""))
    }

    // MARK: Line strokes

    @Test("forward with pen down produces a line element")
    func lineStroke() {
        // Default: pen is down, start (0,0) heading north → end (0,100)
        // SVG 400×400: start (200,200), end (200,100)
        let out = svg(.forward(100))
        #expect(out.contains("<line"))
        #expect(out.contains("x1=\"200\""))
        #expect(out.contains("y1=\"200\""))
        #expect(out.contains("x2=\"200\""))
        #expect(out.contains("y2=\"100\""))
    }

    @Test("penUp suppresses line output")
    func penUpSuppressesLine() {
        let out = svg(.penUp, .forward(100))
        #expect(!out.contains("<line"))
    }

    @Test("line element carries pen color")
    func lineColor() {
        let out = svg(.penColor(.blue), .forward(100))
        #expect(out.contains("stroke=\"#0000ff\""))
    }

    @Test("line element carries pen width")
    func lineWidth() {
        let out = svg(.penWidth(3), .forward(100))
        #expect(out.contains("stroke-width=\"3\""))
    }

    @Test("line element uses round linecap")
    func lineLinecap() {
        let out = svg(.forward(100))
        #expect(out.contains("stroke-linecap=\"round\""))
    }

    // MARK: Arc strokes

    @Test("arc with pen down produces an SVG path with A command")
    func arcPath() {
        let out = svg(.arc(radius: 50, extent: 90))
        #expect(out.contains("<path"))
        #expect(out.contains(" A "))
    }

    @Test("full-circle arc (extent=360) uses two A commands to avoid degenerate arc")
    func fullCircleArc() {
        let out = svg(.arc(radius: 50, extent: 360))
        let count = out.components(separatedBy: " A ").count - 1
        #expect(count == 2)
    }

    @Test("arc with large extent uses large-arc-flag=1")
    func largeArcFlag() {
        // extent=270° > 180° → large-arc-flag should be 1
        let out = svg(.arc(radius: 50, extent: 270))
        #expect(out.contains("0 1,"))
    }

    @Test("arc with small extent uses large-arc-flag=0")
    func smallArcFlag() {
        // extent=90° < 180° → large-arc-flag should be 0
        let out = svg(.arc(radius: 50, extent: 90))
        #expect(out.contains("0 0,"))
    }

    /// Arcs the sweep direction must be right for: both senses, both radius
    /// signs, under and over 180°, the exact half circle, and the full circle.
    static let arcCases: [(radius: Double, extent: Double)] = [
        (40, 90), (40, -120), (40, 180), (40, -180), (40, 270),
        (-40, 90), (-40, -120), (-30, 180), (40, 360), (-40, -360),
    ]

    @Test(
        "every A segment bends the way the tortoise turned (#56)",
        arguments: arcCases)
    func arcBendsTheRightWay(radius: Double, extent: Double) throws {
        // Start away from the origin and off-axis, so a mirrored arc cannot
        // coincide with the right one by symmetry.
        let commands: [TortoiseCommand] = [
            .penUp, .setPosition(Point(x: 30, y: -20)), .setHeading(30), .penDown,
            .arc(radius: radius, extent: extent),
        ]
        let arc = try #require(CommandPlayer.play(commands: commands).last?.newArcStroke)
        let segments = svgArcSegments(TortoiseSVG.render(commands: commands, canvasSize: canvas400))
        let pieces = abs(arc.sweep) >= 360 ? 2 : 1
        try #require(segments.count == pieces)

        for (index, segment) in segments.enumerated() {
            // Midpoint of this piece as the tortoise defines it.
            let pieceSweep =
                (abs(arc.sweep) >= 360 ? (arc.sweep > 0 ? 360 : -360) : arc.sweep)
                / Double(pieces)
            let angle = (arc.startAngle + pieceSweep * (Double(index) + 0.5)) * .pi / 180
            let expected = Point(
                x: 200 + arc.center.x + arc.radius * cos(angle),
                y: 200 - (arc.center.y + arc.radius * sin(angle)))
            let actual = segment.midpoint
            // A mirrored arc misses by about the diameter (60–80 here). The
            // slack is for exact half circles, where the 2-decimal endpoints
            // leave the chord a hair off 2r and the decoded center moves ~0.3.
            #expect(
                actual.distance(to: expected) < 1,
                "piece \(index): SVG midpoint \(actual), tortoise midpoint \(expected)")
        }
    }

    @Test("arc path carries pen color and width")
    func arcStyle() {
        let out = svg(.penColor(.red), .penWidth(2), .arc(radius: 50, extent: 90))
        #expect(out.contains("stroke=\"#ff0000\""))
        #expect(out.contains("stroke-width=\"2\""))
    }

    // MARK: Fills

    @Test("beginFill / endFill with polygon produces polygon element")
    func fillPolygon() {
        // Equilateral triangle
        let commands: [TortoiseCommand] = [
            .beginFill,
            .forward(100), .rotate(120),
            .forward(100), .rotate(120),
            .forward(100),
            .endFill,
        ]
        let out = TortoiseSVG.render(commands: commands, canvasSize: canvas400)
        #expect(out.contains("<polygon"))
        #expect(out.contains("points="))
    }

    @Test("fill polygon carries fill color")
    func fillColor() {
        let commands: [TortoiseCommand] = [
            .fillColor(.blue),
            .beginFill,
            .forward(100), .rotate(90),
            .forward(100), .rotate(90),
            .forward(100), .rotate(90),
            .forward(100),
            .endFill,
        ]
        let out = TortoiseSVG.render(commands: commands, canvasSize: canvas400)
        #expect(out.contains("fill=\"#0000ff\""))
    }

    // MARK: Drawing order

    @Test("fill is emitted before subsequent strokes in SVG output")
    func fillBeforeStroke() {
        // Draw a fill polygon, then a line on top
        let commands: [TortoiseCommand] = [
            .beginFill,
            .forward(50), .rotate(90), .forward(50), .rotate(90),
            .forward(50), .rotate(90), .forward(50),
            .endFill,
            .penColor(.red), .forward(100),
        ]
        let out = TortoiseSVG.render(commands: commands, canvasSize: canvas400)
        let polygonIdx = out.range(of: "<polygon")?.lowerBound
        let lineIdx = out.range(of: "<line")?.lowerBound
        #expect(polygonIdx != nil)
        #expect(lineIdx != nil)
        if let p = polygonIdx, let l = lineIdx { #expect(p < l) }
    }

    // MARK: Clear

    @Test("clear removes all prior strokes from the SVG output")
    func clearRemovesStrokes() {
        // Draw a line, then clear — no line should appear in output
        let out = svg(.forward(100), .clear)
        #expect(!out.contains("<line"))
    }

    @Test("strokes after clear appear in the SVG output")
    func strokesAfterClear() {
        // Clear, then draw — the post-clear line should appear
        let out = svg(.forward(100), .clear, .forward(50))
        #expect(out.contains("<line"))
        // Only one line (the post-clear one)
        let lineCount = out.components(separatedBy: "<line").count - 1
        #expect(lineCount == 1)
    }

    // MARK: Semi-transparent colors

    @Test("semi-transparent color uses rgba() format")
    func semiTransparentColor() {
        let halfRed = Color(red: 1, green: 0, blue: 0, alpha: 0.5)
        let out = svg(.penColor(halfRed), .forward(100))
        #expect(out.contains("rgba(255,0,0,0.5)"))
    }
}

// MARK: - SVG arc decoding

/// One `A` command of a path, with the point it starts from.
private struct SVGArcSegment {
    let from: Point
    let radius: Double
    let largeArc: Bool
    let sweep: Bool
    let to: Point

    /// The point halfway along the arc, in SVG coordinates, found by
    /// converting the endpoint form to the center form as an SVG renderer
    /// does (SVG 1.1 §F.6.5, with rx = ry and no rotation). Independent of
    /// `TortoiseSVG`'s own math, so it can catch a wrong flag.
    var midpoint: Point {
        let hx = (from.x - to.x) / 2
        let hy = (from.y - to.y) / 2
        let half2 = hx * hx + hy * hy
        let r = max(radius, half2.squareRoot())
        var k = ((r * r - half2) / half2).squareRoot()
        if largeArc == sweep { k = -k }
        let cx = k * hy + (from.x + to.x) / 2
        let cy = -k * hx + (from.y + to.y) / 2
        let a1 = atan2(from.y - cy, from.x - cx)
        var delta = atan2(to.y - cy, to.x - cx) - a1
        if sweep && delta < 0 { delta += 2 * .pi }
        if !sweep && delta > 0 { delta -= 2 * .pi }
        let mid = a1 + delta / 2
        return Point(x: cx + r * cos(mid), y: cy + r * sin(mid))
    }
}

/// Every `A` command in the document's paths, each with its start point.
private func svgArcSegments(_ svg: String) -> [SVGArcSegment] {
    var segments: [SVGArcSegment] = []
    for line in svg.split(separator: "\n") {
        guard let start = line.range(of: "d=\""),
            let end = line[start.upperBound...].firstIndex(of: "\"")
        else { continue }
        let tokens = line[start.upperBound..<end]
            .replacingOccurrences(of: ",", with: " ")
            .split(separator: " ")
        var current = Point.zero
        var i = 0
        while i < tokens.count {
            switch tokens[i] {
            case "M":
                current = Point(x: Double(tokens[i + 1])!, y: Double(tokens[i + 2])!)
                i += 3
            case "A":
                let to = Point(x: Double(tokens[i + 6])!, y: Double(tokens[i + 7])!)
                segments.append(
                    SVGArcSegment(
                        from: current, radius: Double(tokens[i + 1])!,
                        largeArc: tokens[i + 4] == "1", sweep: tokens[i + 5] == "1", to: to))
                current = to
                i += 8
            default:
                i += 1
            }
        }
    }
    return segments
}
