import Testing
import TortoiseCore

@testable import TortoiseGCode

// MARK: - Helpers

/// Rendered G-code lines for the given commands.
private func gcode(_ commands: TortoiseCommand..., options: GCodeOptions = GCodeOptions())
    -> [String]
{
    gcode(commands, options: options)
}

private func gcode(_ commands: [TortoiseCommand], options: GCodeOptions = GCodeOptions())
    -> [String]
{
    let out = TortoiseGCode.render(commands: commands, options: options)
    #expect(out.hasSuffix("\n"))
    return out.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
}

/// Only the motion lines (G1/G2/G3 with X and Y).
private func moves(_ lines: [String]) -> [String] {
    lines.filter { $0.contains(" X") }
}

private let header = ["G21", "G90", "G0 Z5"]

// MARK: - Tests

@Suite("TortoiseGCode")
struct TortoiseGCodeTests {

    // MARK: Document structure

    @Test("an empty drawing is just the header and the return to origin")
    func emptyDrawing() {
        #expect(gcode() == header + ["G1 X0 Y0 F3000"])
    }

    @Test("a single line at actual size, inset by the default 10 mm margin")
    func singleLine() {
        #expect(
            gcode(.forward(100))
                == header + [
                    "G1 X10 Y10 F3000",
                    "G1 Z0",
                    "G1 X10 Y110 F1000",
                    "G0 Z5",
                    "G1 X0 Y0 F3000",
                ])
    }

    @Test("preamble follows the fixed header; postamble follows the return home")
    func preambleAndPostamble() {
        let options = GCodeOptions(preamble: ["$H"], postamble: ["M2"])
        let lines = gcode(.forward(10), options: options)
        #expect(Array(lines.prefix(4)) == header + ["$H"])
        #expect(Array(lines.suffix(2)) == ["G1 X0 Y0 F3000", "M2"])
    }

    // MARK: Pen

    @Test("connected segments are drawn without lifting the pen")
    func connectedSegments() {
        var commands: [TortoiseCommand] = []
        for _ in 0..<4 { commands += [.forward(50), .rotate(90)] }
        let lines = gcode(commands)
        #expect(lines.filter { $0 == "G1 Z0" }.count == 1)
        #expect(lines.filter { $0 == "G0 Z5" }.count == 2)  // header + end
    }

    @Test("pen-up travel lifts the pen and moves at the travel feed rate")
    func penUpTravel() {
        let lines = gcode(.forward(10), .penUp, .forward(10), .penDown, .forward(10))
        #expect(
            Array(lines.dropFirst(3))
                == [
                    "G1 X10 Y10 F3000", "G1 Z0", "G1 X10 Y20 F1000",
                    "G0 Z5", "G1 X10 Y30 F3000", "G1 Z0", "G1 X10 Y40 F1000",
                    "G0 Z5", "G1 X0 Y0 F3000",
                ])
    }

    @Test("custom pen lines are written verbatim")
    func customPen() {
        let pen = GCodeOptions.Pen(up: ["M280 P0 S90"], down: ["M280 P0 S30", "G4 P100"])
        let lines = gcode(.forward(10), options: GCodeOptions(pen: pen))
        #expect(lines.contains("M280 P0 S90"))
        #expect(lines.firstIndex(of: "M280 P0 S30")! + 1 == lines.firstIndex(of: "G4 P100")!)
    }

    @Test("pen presets")
    func penPresets() {
        #expect(GCodeOptions.Pen.zAxis() == .init(up: ["G0 Z5"], down: ["G1 Z0"]))
        #expect(
            GCodeOptions.Pen.zAxis(up: 2.5, down: -0.5)
                == .init(up: ["G0 Z2.5"], down: ["G1 Z-0.5"]))
        #expect(
            GCodeOptions.Pen.servo(up: 90, down: 30)
                == .init(up: ["M3 S90", "G4 P0.15"], down: ["M3 S30", "G4 P0.15"]))
        #expect(
            GCodeOptions.Pen.servo(up: 90, down: 30, dwell: 0)
                == .init(up: ["M3 S90"], down: ["M3 S30"]))
    }

    @Test("feed rate is restated after pen lines, which may change it")
    func feedRateAfterPenLines() {
        let options = GCodeOptions(drawFeedRate: 500, travelFeedRate: 2000)
        let lines = moves(gcode(.forward(10), .forward(10), options: options))
        #expect(lines == ["G1 X10 Y10 F2000", "G1 X10 Y20 F500", "G1 X10 Y30", "G1 X0 Y0 F2000"])
    }

    // MARK: Elements

    @Test("a dot lowers and raises the pen in place, ignoring its size")
    func dot() {
        let lines = gcode(.penUp, .setPosition(Point(x: 5, y: 5)), .dot(30))
        #expect(
            Array(lines.dropFirst(3))
                == ["G1 X10 Y10 F3000", "G1 Z0", "G0 Z5", "G1 X0 Y0 F3000"])
    }

    @Test("fills are not plotted, and do not count toward the bounds")
    func fillsIgnored() {
        let commands: [TortoiseCommand] = [
            .penUp, .beginFill, .forward(100), .rotate(90), .forward(100), .endFill,
            .penDown, .forward(10),
        ]
        let lines = moves(gcode(commands))
        // Only the final 10-unit stroke is plotted, so it alone sets the paper.
        #expect(lines == ["G1 X10 Y10 F3000", "G1 X20 Y10 F1000", "G1 X0 Y0 F3000"])
    }

    @Test("colors and pen widths do not affect the output")
    func colorsIgnored() {
        let plain = gcode(.forward(10))
        let styled = gcode(.penColor(.red), .penWidth(8), .backgroundColor(.blue), .forward(10))
        #expect(plain == styled)
    }

    @Test("fully transparent strokes and dots are skipped")
    func transparentSkipped() {
        let lines = moves(
            gcode(.penColor(.clear), .forward(50), .dot(5), .penColor(.black), .forward(10)))
        #expect(lines == ["G1 X10 Y10 F3000", "G1 X10 Y20 F1000", "G1 X0 Y0 F3000"])
    }

    @Test("only output after the last clear is plotted")
    func clear() {
        let lines = moves(gcode(.forward(50), .clear, .rotate(90), .forward(10)))
        #expect(lines == ["G1 X10 Y10 F3000", "G1 X20 Y10 F1000", "G1 X0 Y0 F3000"])
    }

    // MARK: Placement

    @Test("with a paper, the drawing is scaled up to fill the margins and centered")
    func fitToPaper() {
        let options = GCodeOptions(paper: .init(width: 100, height: 200), margin: 10)
        let lines = moves(gcode(.forward(10), options: options))
        // 10 units tall on 180 mm of usable height → scale 18, centered horizontally.
        #expect(lines == ["G1 X50 Y10 F3000", "G1 X50 Y190 F1000", "G1 X0 Y0 F3000"])
    }

    @Test("with a paper, a wide drawing is scaled by its width")
    func fitByWidth() {
        let options = GCodeOptions(paper: .init(width: 100, height: 200), margin: 0)
        let lines = moves(gcode(.rotate(90), .forward(400), options: options))
        #expect(lines == ["G1 X0 Y100 F3000", "G1 X100 Y100 F1000", "G1 X0 Y0 F3000"])
    }

    @Test("paperOrigin shifts the whole drawing")
    func paperOrigin() {
        let options = GCodeOptions(paperOrigin: Point(x: 30, y: -5))
        let lines = moves(gcode(.forward(10), options: options))
        #expect(lines == ["G1 X40 Y5 F3000", "G1 X40 Y15 F1000", "G1 X0 Y0 F3000"])
    }

    @Test("a lone point is centered on the paper")
    func singlePoint() {
        let options = GCodeOptions(paper: .init(width: 100, height: 50))
        let lines = moves(gcode(.dot(4), options: options))
        #expect(lines.first == "G1 X50 Y25 F3000")
    }

    // MARK: Arcs

    @Test("a half circle is bounded exactly, not by its full circle")
    func arcBounds() {
        // Heading north, radius 10, 180° CCW: from (0,0) around (-10,0) to (-20,0),
        // bulging left to x = -20 and up to y = 10 — never below y = 0.
        let lines = moves(gcode(.arc(radius: 10, extent: 180), options: .init(arcs: .native)))
        #expect(lines.first == "G1 X30 Y10 F3000")
        #expect(lines.contains("G3 X10 Y10 I-10 J0 F1000"))
    }

    @Test("native arcs: positive extent is G3, negative is G2, split at 180°")
    func nativeArcs() {
        let options = GCodeOptions(arcs: .native)
        let ccw = moves(gcode(.arc(radius: 10, extent: 360), options: options))
        #expect(ccw.filter { $0.hasPrefix("G3") }.count == 2)
        let cw = moves(gcode(.arc(radius: 10, extent: -90), options: options))
        #expect(cw.filter { $0.hasPrefix("G2") }.count == 1)
        #expect(!cw.contains { $0.hasPrefix("G3") })
    }

    @Test("linearized arcs stay within the tolerance")
    func linearizedArcs() {
        let coarse = moves(
            gcode(.arc(radius: 50, extent: 360), options: .init(arcs: .linearized(tolerance: 1))))
        let fine = moves(
            gcode(.arc(radius: 50, extent: 360), options: .init(arcs: .linearized(tolerance: 0.01)))
        )
        #expect(!coarse.contains { $0.hasPrefix("G2") || $0.hasPrefix("G3") })
        // θ = 2·acos(1 − tol/r): tol 1 on r 50 → 22.9° steps → 16 pieces.
        #expect(coarse.count == 2 + 16)
        #expect(fine.count > coarse.count * 5)
    }

    @Test("the default tolerance is 0.1 mm")
    func defaultTolerance() {
        #expect(GCodeOptions().arcs == .linearized(tolerance: 0.1))
    }

    // MARK: Formatting

    @Test("numbers are rounded to 3 decimals with trailing zeros dropped")
    func numberFormat() {
        #expect(GCodeNumber.format(1) == "1")
        #expect(GCodeNumber.format(1.5) == "1.5")
        #expect(GCodeNumber.format(1.23456) == "1.235")
        #expect(GCodeNumber.format(-0.0001) == "0")
        #expect(GCodeNumber.format(-2.25) == "-2.25")
    }
}

// MARK: - Tortoise API

@Suite("TortoiseGCode Tortoise API")
@MainActor
struct TortoiseGCodeAPITests {
    @Test("gcode(options:) matches render(_:options:)")
    func extensionMatchesRender() {
        let 🐢 = Tortoise()
        🐢.forward(30)
        🐢.circle(radius: 20)
        let options = GCodeOptions(paper: .init(width: 210, height: 297))
        #expect(🐢.gcode(options: options) == TortoiseGCode.render(🐢, options: options))
        #expect(🐢.gcode() == TortoiseGCode.render(🐢))
    }
}
