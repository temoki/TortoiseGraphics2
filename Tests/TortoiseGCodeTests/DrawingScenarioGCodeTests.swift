import SnapshotTesting
import Testing
import TortoiseGCode
import TortoiseTestSupport

extension Snapshotting where Value == String, Format == String {
    /// Full-string G-code golden comparison; failures print a line diff.
    @MainActor
    fileprivate static let gcode = Snapshotting(pathExtension: "gcode", diffing: .lines)
}

@Suite("Drawing scenario G-code goldens")
@MainActor
struct DrawingScenarioGCodeTests {
    @Test("scenario matches golden G-code", arguments: DrawingScenario.all)
    func golden(scenario: DrawingScenario) {
        let output = TortoiseGCode.render(scenario.makeTortoise())
        assertSnapshot(of: output, as: .gcode, named: scenario.name, testName: "scenario")
    }
}
