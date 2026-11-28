# Contributing to TortoiseGraphics2

Thank you for your interest in improving TortoiseGraphics2! Bug reports, feature
requests, documentation fixes, and pull requests are all welcome.

## Requirements

- **Swift** 6.4+ / **Xcode** 27+
- **macOS** to run the full test suite — the golden image tests in
  `TortoiseUITests` render a SwiftUI view and are macOS-only.

## Building and testing

```bash
swift build                                      # build all targets
swift test                                       # run all tests
swift test --filter TortoiseCore                 # run one test suite
swift test --filter "forward with pen down"      # run a single test by name
swift package generate-documentation             # build the DocC documentation
```

Tests use [swift-testing](https://github.com/swiftlang/swift-testing)
(`@Suite`, `@Test`, `#expect`) — not XCTest. `Tortoise` is `@MainActor`, so
test suites that use it are annotated `@MainActor`.

## Code style

Formatting is enforced by `swift-format` in CI; the `.swift-format` file at the
repository root is the source of truth.

```bash
# What CI runs — must pass:
xcrun swift-format lint --recursive --strict Sources Tests

# Auto-format your changes:
xcrun swift-format format --in-place --recursive Sources Tests
```

## Architecture ground rules

The design follows an **event-sourcing pattern**: `Tortoise` accumulates
`[TortoiseCommand]` (it never mutates past state), and renderers are pure
functions that replay the same stream via `CommandPlayer.play()`.

- `TortoiseCore` must stay free of platform dependencies (Foundation and
  Observation only — no SwiftUI, no CoreGraphics).
- `TortoiseUI`, `TortoiseSVG` and `TortoiseGCode` all depend on `TortoiseCore`
  and never on each other.
- Key design decisions (main-actor rules, sub-frame animation, fill ordering,
  and more) are documented in [CLAUDE.md](CLAUDE.md) — a useful read for human
  contributors too, not just AI assistants.

## Golden snapshot tests

All three renderers are verified against the same drawing scenarios
(`Tests/TortoiseTestSupport/DrawingScenarios.swift`), which together cover
every `TortoiseCommand` case:

- **SVG strings** — `Tests/TortoiseSVGTests/__Snapshots__/`
- **G-code strings** — `Tests/TortoiseGCodeTests/__Snapshots__/`
- **Canvas PNGs** (macOS-only) — `Tests/TortoiseUITests/__Snapshots__/`

Rules:

- Never edit files under `__Snapshots__/` by hand.
- If you intentionally change renderer output or scenario programs, re-record
  **all** golden sets in the same commit and visually inspect the results:

  ```bash
  SNAPSHOT_TESTING_RECORD=all swift test --filter DrawingScenario
  ```

- If you add or change a `TortoiseCommand` — or anything else that affects
  visible output — add or update a scenario so every renderer stays covered.

The PNG goldens depend on OS-level rendering. The current set was recorded on
**macOS 26** (Xcode 26); CI compares them on the `xcode-27` runner image
(macOS 27), with a small
byte-wise tolerance (`precision: 0.995`, defined once as `.canvasGolden` in
`Tests/TortoiseUITests/CanvasGoldenSnapshotting.swift`) absorbing
antialiasing drift between OS versions. Don't add `perceptualPrecision`: that
comparison crashes the test process on macOS 27
([#49](https://github.com/temoki/TortoiseGraphics2/issues/49)). If a PR bumps the CI runner image
(`runs-on:`) or you re-record on a different macOS version, confirm
the PNG golden tests still pass in CI — and if they don't, re-record both
golden sets and visually inspect them as described above.

## Submitting a pull request

1. Fork the repository and create a branch from `main`.
2. Make your change, including tests for new behavior.
3. Verify locally that `swift test` and the swift-format lint pass.
4. Add a `CHANGELOG.md` entry for user-visible changes.
5. Open a pull request against `main`. CI must pass: tests on macOS and
   Linux, a release-mode build, and the format lint.

Please keep each pull request focused on a single topic — small PRs are
reviewed faster.

## Releasing (maintainers)

Everything is driven by pushing a version tag; there are no manual steps in
the GitHub web UI.

1. Make sure the release commit is on `main` with CI green.
2. In `CHANGELOG.md`, rename the `## Unreleased` heading to the new version
   (e.g. `## 2.4.0` — the heading must match the tag exactly), commit,
   and push.
3. Tag that commit and push the tag:

   ```bash
   git tag 2.4.0
   git push origin 2.4.0
   ```

4. The tag push triggers two workflows:
   - **release.yml** creates the GitHub Release, using the tag's CHANGELOG
     section as release notes (it fails if the section is missing) and
     appending the auto-generated compare link.
   - **docs.yml** rebuilds the DocC site and deploys it to GitHub Pages.

Version tags follow [SemVer](https://semver.org). Note that a plain
`from: "<version>"` SwiftPM requirement never resolves prerelease tags, so a
prerelease needs a matching prerelease lower bound in the README's
installation snippet.

Don't push throwaway tags matching `X.Y.Z*` to test workflows: any such tag
deploys the docs site and creates a public release.

## Reporting bugs and requesting features

Please use the issue templates. For bugs, a minimal tortoise program that
reproduces the problem helps enormously.

## License

By contributing, you agree that your contributions will be licensed under the
[MIT License](LICENSE).
