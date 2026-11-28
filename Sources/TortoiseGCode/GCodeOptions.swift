import Foundation

/// Settings for ``TortoiseGCode`` output.
///
/// Every property has a default, so `GCodeOptions()` produces usable G-code
/// for a Z-axis pen plotter at actual size (1 tortoise unit = 1 mm).
/// All lengths are in millimetres and all feed rates in mm/min.
public struct GCodeOptions: Sendable, Hashable {
    /// The paper to fit the drawing onto, or `nil` to plot at actual size.
    ///
    /// With a paper, the drawing is scaled — up or down, keeping its aspect
    /// ratio — to fill the area inside ``margin`` and centered on the paper.
    /// With `nil`, 1 tortoise unit is 1 mm, and the paper is taken to be the
    /// drawing plus ``margin`` on every side, so the drawing starts
    /// ``margin`` millimetres in from ``paperOrigin``.
    public var paper: Paper?

    /// Blank space kept between the drawing and every edge of the paper.
    public var margin: Double

    /// Machine coordinates of the paper's bottom-left corner.
    ///
    /// The machine is assumed to have X to the right and Y up, like the
    /// tortoise. Use this to match where the paper actually sits on the bed.
    public var paperOrigin: Point

    /// How the machine raises and lowers the pen.
    public var pen: Pen

    /// Feed rate while the pen is down.
    public var drawFeedRate: Double

    /// Feed rate while the pen is up. Travel uses `G1` rather than `G0`,
    /// because on some machines `G0` is fast enough to shake a pen holder.
    public var travelFeedRate: Double

    /// How arcs and circles are written.
    public var arcs: ArcMode

    /// Lines emitted after the fixed header (`G21`, `G90`, pen up),
    /// before any drawing — for homing or machine-specific setup.
    public var preamble: [String]

    /// Lines emitted after the pen has been raised and returned to (0, 0).
    public var postamble: [String]

    public init(
        paper: Paper? = nil,
        margin: Double = 10,
        paperOrigin: Point = .zero,
        pen: Pen = .zAxis(),
        drawFeedRate: Double = 1000,
        travelFeedRate: Double = 3000,
        arcs: ArcMode = .linearized(),
        preamble: [String] = [],
        postamble: [String] = []
    ) {
        self.paper = paper
        self.margin = margin
        self.paperOrigin = paperOrigin
        self.pen = pen
        self.drawFeedRate = drawFeedRate
        self.travelFeedRate = travelFeedRate
        self.arcs = arcs
        self.preamble = preamble
        self.postamble = postamble
    }
}

extension GCodeOptions {
    /// A sheet of paper, in millimetres.
    public struct Paper: Sendable, Hashable {
        public var width: Double
        public var height: Double

        public init(width: Double, height: Double) {
            self.width = width
            self.height = height
        }
    }

    /// The G-code lines that raise and lower the pen.
    ///
    /// Write the lines your machine needs, or start from a preset:
    ///
    /// ```swift
    /// .zAxis(up: 5, down: 0)               // G0 Z5 / G1 Z0
    /// .servo(up: 90, down: 30)             // M3 S90 / M3 S30, each followed by a dwell
    /// GCodeOptions.Pen(up: ["M280 P0 S90"], down: ["M280 P0 S30"])
    /// ```
    public struct Pen: Sendable, Hashable {
        /// Lines that raise the pen.
        public var up: [String]
        /// Lines that lower the pen.
        public var down: [String]

        public init(up: [String], down: [String]) {
            self.up = up
            self.down = down
        }

        /// A pen raised and lowered on the Z axis: `G0 Z<up>` / `G1 Z<down>`.
        ///
        /// The plunge uses the feed rate already in effect, which is the
        /// travel feed rate of the move that just reached the start point.
        public static func zAxis(up: Double = 5, down: Double = 0) -> Pen {
            Pen(
                up: ["G0 Z\(GCodeNumber.format(up))"],
                down: ["G1 Z\(GCodeNumber.format(down))"]
            )
        }

        /// A servo driven by the spindle PWM, as on GRBL-based drawing
        /// machines: `M3 S<value>`, then `G4 P<dwell>` to let the servo
        /// settle before moving.
        ///
        /// `dwell` is in seconds, as GRBL reads `G4 P`; pass 0 to omit it.
        public static func servo(up: Double, down: Double, dwell: Double = 0.15) -> Pen {
            func lines(_ value: Double) -> [String] {
                let move = "M3 S\(GCodeNumber.format(value))"
                return dwell > 0 ? [move, "G4 P\(GCodeNumber.format(dwell))"] : [move]
            }
            return Pen(up: lines(up), down: lines(down))
        }
    }

    /// How arcs and circles are written.
    public enum ArcMode: Sendable, Hashable {
        /// Split every arc into `G1` segments that stay within `tolerance`
        /// millimetres of the true curve on paper. Works on any firmware.
        case linearized(tolerance: Double = 0.1)
        /// Write `G2` / `G3` moves with `I` / `J` center offsets.
        /// Smaller output, exact curves, but the firmware must support arcs.
        /// Arcs are split into pieces of at most 180°.
        case native
    }
}

/// Number formatting shared by the presets and the writer.
enum GCodeNumber {
    /// Rounds to 3 decimal places (1 µm) and drops trailing zeros.
    static func format(_ value: Double) -> String {
        let rounded = quantize(value)
        if rounded == 0 { return "0" }
        var s = String(format: "%.3f", rounded)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// The value as it will be written; comparing rounded values tells
    /// whether two points land on the same output coordinate.
    static func quantize(_ value: Double) -> Double {
        (value * 1000).rounded() / 1000
    }
}
