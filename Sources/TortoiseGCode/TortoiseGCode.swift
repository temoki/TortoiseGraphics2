import Foundation
@_exported import TortoiseCore

/// G-code export for TortoiseGraphics, for pen plotters.
///
/// Converts a ``Tortoise`` command stream into G-code that traces the
/// drawing with a pen. Pure function; no platform-specific dependencies.
///
/// ```swift
/// let 🐢 = Tortoise()
/// for _ in 1...4 {
///     🐢.forward(100)
///     🐢.right(90)
/// }
/// let gcode = TortoiseGCode.render(🐢)
/// // or:
/// let gcode = 🐢.gcode(options: .init(paper: .init(width: 210, height: 297)))
/// ```
///
/// A plotter holds one pen, so only line geometry is plotted: lines, arcs
/// and dots are traced in program order, while colors, pen widths, the
/// background and fills are ignored. Fully transparent lines and dots are
/// skipped, as they are invisible on screen.
public enum TortoiseGCode {
    /// Renders a tortoise's drawing as G-code.
    @MainActor
    public static func render(_ tortoise: Tortoise, options: GCodeOptions = GCodeOptions())
        -> String
    {
        render(commands: tortoise.commands, options: options)
    }

    static func render(commands: [TortoiseCommand], options: GCodeOptions) -> String {
        GCodeBuilder(frames: CommandPlayer.play(commands: commands), options: options).build()
    }
}

// MARK: - Tortoise extension

extension Tortoise {
    /// Returns the tortoise's drawing as G-code for a pen plotter.
    ///
    /// Declared as a function rather than a computed property because
    /// G-code generation has non-trivial cost.
    public func gcode(options: GCodeOptions = GCodeOptions()) -> String {
        TortoiseGCode.render(self, options: options)
    }
}

// MARK: - GCodeBuilder

private struct GCodeBuilder {
    let frames: [PlaybackFrame]
    let options: GCodeOptions

    func build() -> String {
        let elements = plottedElements()
        var writer = GCodeWriter(options: options)
        writer.writeHeader()
        if let bounds = Self.bounds(of: elements) {
            let placement = Placement(bounds: bounds, options: options)
            for element in elements {
                writer.plot(path(for: element, placement: placement))
            }
        }
        writer.writeFooter()
        return writer.lines.joined(separator: "\n") + "\n"
    }

    /// Visible line geometry after the last `clear`, in program order.
    private func plottedElements() -> [PlotElement] {
        var elements: [PlotElement] = []
        for frame in frames {
            if frame.didClear { elements.removeAll() }
            if let s = frame.newStroke, s.color.alpha > 0 {
                elements.append(.stroke(s))
            }
            if let a = frame.newArcStroke, a.color.alpha > 0, a.sweep != 0 {
                elements.append(.arc(a))
            }
            if let d = frame.newDot, d.color.alpha > 0 {
                elements.append(.dot(d.center))
            }
        }
        return elements
    }

    /// Bounding box of where the pen actually goes, in tortoise space.
    ///
    /// Unlike ``DrawingBounds/compute(from:)`` this ignores fills and
    /// transparent output, which are not plotted, and bounds arcs exactly
    /// rather than by their full circle, so the drawing fills the paper.
    private static func bounds(of elements: [PlotElement]) -> DrawingBounds? {
        var builder = DrawingBounds.Builder()
        for element in elements {
            switch element {
            case .stroke(let s):
                builder.expand(to: s.from)
                builder.expand(to: s.to)
            case .dot(let p):
                builder.expand(to: p)
            case .arc(let a):
                let start = a.startAngle
                let end = a.startAngle + a.sweep
                builder.expand(to: a.point(at: start))
                builder.expand(to: a.point(at: end))
                // Add each axis extreme (every 90°) the sweep passes through.
                let low = min(start, end)
                let high = abs(a.sweep) >= 360 ? low + 360 : max(start, end)
                var quarter = (low / 90).rounded(.up)
                while quarter * 90 <= high {
                    builder.expand(to: a.point(at: quarter * 90))
                    quarter += 1
                }
            }
        }
        return builder.build()
    }

    private func path(for element: PlotElement, placement: Placement) -> PlotPath {
        switch element {
        case .stroke(let s):
            return PlotPath(start: placement.map(s.from), moves: [.line(placement.map(s.to))])
        case .dot(let p):
            return PlotPath(start: placement.map(p), moves: [])
        case .arc(let a):
            return arcPath(a, placement: placement)
        }
    }

    private func arcPath(_ arc: ArcStroke, placement: Placement) -> PlotPath {
        let start = placement.map(arc.point(at: arc.startAngle))
        let pieces: Int
        switch options.arcs {
        case .linearized(let tolerance):
            // A chord of angle θ on radius r deviates r(1 - cos(θ/2)) from the curve.
            let radius = arc.radius * placement.scale
            guard radius > 0 else { return PlotPath(start: start, moves: []) }
            let ratio = min(max(tolerance, 0.001) / radius, 1)
            let maxStep = 2 * acos(1 - ratio) * (180 / .pi)
            pieces = max(1, Int((abs(arc.sweep) / maxStep).rounded(.up)))
        case .native:
            pieces = max(1, Int((abs(arc.sweep) / 180).rounded(.up)))
        }

        let center = placement.map(arc.center)
        let moves: [PlotMove] = (1...pieces).map { i in
            let angle = arc.startAngle + arc.sweep * Double(i) / Double(pieces)
            let to = placement.map(arc.point(at: angle))
            switch options.arcs {
            case .linearized:
                return .line(to)
            case .native:
                // Tortoise and machine space are both Y-up, so a positive
                // (counterclockwise) sweep stays counterclockwise: G3.
                return .arc(to: to, center: center, counterclockwise: arc.sweep > 0)
            }
        }
        return PlotPath(start: start, moves: moves)
    }
}

// MARK: - Placement

/// Maps tortoise space onto machine millimetres, rounded to output precision.
private struct Placement {
    let scale: Double
    let source: Point
    let target: Point

    init(bounds: DrawingBounds, options: GCodeOptions) {
        let margin = options.margin
        let paperWidth: Double
        let paperHeight: Double
        if let paper = options.paper {
            var scales: [Double] = []
            if bounds.width > 0 { scales.append((paper.width - 2 * margin) / bounds.width) }
            if bounds.height > 0 { scales.append((paper.height - 2 * margin) / bounds.height) }
            scale = max(0, scales.min() ?? 1)
            paperWidth = paper.width
            paperHeight = paper.height
        }
        else {
            scale = 1
            paperWidth = bounds.width + 2 * margin
            paperHeight = bounds.height + 2 * margin
        }
        source = Point(x: bounds.centerX, y: bounds.centerY)
        target = Point(
            x: options.paperOrigin.x + paperWidth / 2,
            y: options.paperOrigin.y + paperHeight / 2
        )
    }

    func map(_ p: Point) -> Point {
        Point(
            x: GCodeNumber.quantize(target.x + (p.x - source.x) * scale),
            y: GCodeNumber.quantize(target.y + (p.y - source.y) * scale)
        )
    }
}

// MARK: - GCodeWriter

/// Emits lines while tracking pen state, position and the modal feed rate.
private struct GCodeWriter {
    let options: GCodeOptions
    private(set) var lines: [String] = []
    private var position: Point?
    private var isPenDown = false
    private var feedRate: Double?

    init(options: GCodeOptions) {
        self.options = options
    }

    mutating func writeHeader() {
        lines.append("G21")
        lines.append("G90")
        penUp()
        lines.append(contentsOf: options.preamble)
    }

    mutating func writeFooter() {
        if isPenDown { penUp() }
        if position != .zero { move(to: .zero, feedRate: options.travelFeedRate) }
        lines.append(contentsOf: options.postamble)
    }

    /// Plots a path, keeping the pen down when it starts where the last one ended.
    mutating func plot(_ path: PlotPath) {
        if !(isPenDown && position == path.start) {
            if isPenDown { penUp() }
            if position != path.start {
                move(to: path.start, feedRate: options.travelFeedRate)
            }
            penDown()
        }
        for move in path.moves {
            switch move {
            case .line(let to):
                if to != position { self.move(to: to, feedRate: options.drawFeedRate) }
            case .arc(let to, let center, let counterclockwise):
                guard let from = position, to != from else { continue }
                let i = GCodeNumber.format(center.x - from.x)
                let j = GCodeNumber.format(center.y - from.y)
                let code = counterclockwise ? "G3" : "G2"
                let f = feed(options.drawFeedRate)
                lines.append("\(code) \(coordinates(to)) I\(i) J\(j)\(f)")
                position = to
            }
        }
    }

    private mutating func move(to point: Point, feedRate rate: Double) {
        let f = feed(rate)
        lines.append("G1 \(coordinates(point))\(f)")
        position = point
    }

    private mutating func penUp() {
        lines.append(contentsOf: options.pen.up)
        isPenDown = false
        // The pen lines are the user's; they may set a feed rate of their own.
        feedRate = nil
    }

    private mutating func penDown() {
        lines.append(contentsOf: options.pen.down)
        isPenDown = true
        feedRate = nil
    }

    /// ` F<rate>` when the rate differs from the one in effect, else empty.
    private mutating func feed(_ rate: Double) -> String {
        guard rate != feedRate else { return "" }
        feedRate = rate
        return " F\(GCodeNumber.format(rate))"
    }

    private func coordinates(_ p: Point) -> String {
        "X\(GCodeNumber.format(p.x)) Y\(GCodeNumber.format(p.y))"
    }
}

// MARK: - Private types

private enum PlotElement {
    case stroke(Stroke)
    case arc(ArcStroke)
    case dot(Point)
}

/// A pen-down run: where it starts and the moves that follow, in machine mm.
private struct PlotPath {
    let start: Point
    let moves: [PlotMove]
}

private enum PlotMove {
    case line(Point)
    case arc(to: Point, center: Point, counterclockwise: Bool)
}

extension ArcStroke {
    /// The point on the arc's circle at `degrees` (0 = east, CCW positive).
    fileprivate func point(at degrees: Double) -> Point {
        let rad = degrees * .pi / 180
        return Point(x: center.x + radius * cos(rad), y: center.y + radius * sin(rad))
    }
}
