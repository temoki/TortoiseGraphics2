# Changelog

## 2.3.0

### Added
- **G-code export for pen plotters** — a new `TortoiseGCode` module (Linux
  too), beside `TortoiseSVG`. `TortoiseGCode.render(_:options:)` and
  `Tortoise.gcode(options:)` return G-code that traces the drawing with a pen,
  configured by `GCodeOptions`:
  - **Not tied to a firmware.** Pen up/down are raw G-code lines, with
    `.zAxis(up:down:)` (the default, `G0 Z5` / `G1 Z0`) and
    `.servo(up:down:dwell:)` (GRBL-style `M3 S…` + `G4 P…`) presets.
    Extra `preamble` / `postamble` lines go after the fixed header
    (`G21`, `G90`, pen up) and after the final return to (0, 0)
  - **Placement.** By default 1 tortoise unit = 1 mm, inset by a 10 mm
    `margin`. Give a `paper` (width × height in mm) and the drawing is scaled
    up or down to fill the area inside the margin, centered. The machine is
    taken to be Y-up with the paper's bottom-left at `paperOrigin`
  - **Arcs** are split into `G1` segments within 0.1 mm by default
    (`.linearized(tolerance:)`), or written as `G2`/`G3` with `.native`
  - Strokes are plotted in program order, keeping the pen down across
    connected segments. Dots are a pen tap in place. Colors, pen widths, the
    background and fills are ignored — a plotter holds one pen — and fully
    transparent strokes and dots are skipped
  - Separate `drawFeedRate` (default 1000 mm/min) and `travelFeedRate`
    (default 3000 mm/min); pen-up travel uses `G1`, not `G0`

### Fixed
- **TortoiseSVG drew arcs on the wrong side of their chord** (#56). The
  sweep-flag of every `A` command was inverted, so any arc short of a full
  circle — half circles included — bent the opposite way from `TortoiseCanvas`
  and from the tortoise's own path (`circle(radius: 40, extent: 180)` heading
  north bulged down instead of up). Endpoints were always right, and full
  circles looked right because both halves flipped. SVG exported by earlier
  versions with partial arcs should be regenerated. The `waves` gallery image
  has been regenerated with the corrected direction, so it now starts with a
  trough, as the Xcode preview always has

## 2.2.0

### Changed
- Requires Swift 6.4+ / Xcode 27+ (was Swift 6.2+ / Xcode 26+) — the package
  manifest now declares `swift-tools-version: 6.4`. No source changes were
  needed: the package builds without warnings and passes all tests under
  Swift 6.4. Platform requirements are unchanged (iOS 26+ · macOS 26+ ·
  visionOS 26+ · Linux)

## 2.1.0

### Added
- **Draw the tortoise yourself.** Three additions that only make sense
  together, for renderers that have to put the tortoise somewhere a `Canvas`
  cannot reach — a SwiftUI overlay, a sprite in another engine, a 3-D model
  standing on a real table in an immersive space:
  - `TortoiseSprite.hidden` (TortoiseUI) — the canvas animates the drawing
    exactly as before and draws no cursor. It is a property of one *view*,
    unlike `hideTortoise()`, which records a command and so travels with the
    drawing into every renderer and every serialized stream. With it,
    `ViewportMode.autoFit` insets by nothing — there is no sprite to keep
    clear of the edge — so the drawing runs edge to edge and any margin is the
    caller's to add
  - `TortoisePlayer.currentTortoiseState` (TortoiseUI) — where the tortoise
    is *right now*, position and heading interpolated between commands, so a
    cursor of your own walks with the line instead of jumping a command at a
    time. `nil` until the player is attached to a canvas. It changes on every
    display frame, so read it from somewhere already running once per frame
    rather than observing it from a SwiftUI `body`
  - `ViewportMode.transform(canvasSize:viewSize:drawingBounds:spriteHalfExtent:)`
    and `TortoiseSprite.halfExtent` are now public — the mapping from tortoise
    coordinates onto the view, so a custom cursor lands exactly where the
    built-in sprite would have. Reimplementing that mapping is the failure
    worth avoiding: it agrees on the day it is written and drifts silently
    afterwards
- `TortoiseState.interpolated(toward:progress:)` (TortoiseCore) — the state
  part-way through a command. Only position and heading move; pen state,
  colors, visibility and speed come from the state being interpolated *from*,
  because those change at a command rather than across one. The heading takes
  the short way round (350° → 10° sweeps 20° forward), and `progress` is
  clamped to 0...1. This is now the single implementation of that blend:
  `CanvasRenderer` and `TortoisePlayer.currentTortoiseState` both go through
  it, so a custom cursor cannot drift a fraction of a command away from the
  built-in sprite

### Changed
- No behavior changes. `TortoiseSprite` gains a case, so an exhaustive
  `switch` over it in your own code needs one more arm — the only source-level
  effect of this release

## 2.0.0

First stable release of the 2.x series — a from-scratch rewrite of
[TortoiseGraphics](https://github.com/temoki/TortoiseGraphics) for Swift 6
strict concurrency and SwiftUI. There are no code changes since
2.0.0-beta12; the beta sections below record how the release was built up.

### Highlights

- **Event-sourcing core.** `Tortoise` accumulates an immutable
  `[TortoiseCommand]` stream, and every renderer consumes that same stream
  through the pure `CommandPlayer.play(commands:)`. `TortoiseState.applying(_:)`
  is the single state-transition reducer shared by recording and replay
- **`TortoiseUI`.** `TortoiseCanvas` animates the drawing on `TimelineView` +
  `Canvas` with sub-frame interpolation, so the tortoise visibly walks as it
  draws. `TortoisePlayer` adds pause, single-step, seek, and a viewer-side
  speed override; `.tortoiseViewport(_:)` and `.tortoiseSprite(_:)` configure
  scaling and the tortoise's own artwork
- **`TortoiseSVG`.** Export any drawing as an SVG string or file, with the
  `viewBox` cropped to the drawing by default (`fit: false` keeps the full
  `canvasSize`)
- **Serialization.** `TortoiseCommand`, `Color`, `Point`, and `Size` are
  `Codable` with a hand-written JSON wire format that is **frozen for the 2.x
  series**, so recorded drawings can be persisted as app documents or golden
  files
- **Linux.** `TortoiseCore` and `TortoiseSVG` build and pass their tests on
  Linux; `TortoiseUI` requires SwiftUI and is omitted there

### Installation

A plain `from: "2.0.0"` requirement now resolves — the `from: "2.0.0-beta1"`
prerelease lower bound the README asked for during the beta is no longer
needed.

### Breaking changes from 1.x

- Renamed: `Vec2D` → `Point`, `Size2D` → `Size`, `Turtle`/`turtle` →
  `Tortoise`/`tortoise` throughout
- Removed: Python-style shorthand aliases (`fd`, `bk`, `rt`, `lt`, `pu`,
  `pd`, etc.)
- Requires Swift 6.2+ / Xcode 26+ / iOS 26+ · macOS 26+ · visionOS 26+

## 2.0.0-beta12

### Fixed
- A program that never set a background color rendered with **no background at all**, even though `Tortoise.backgroundColor` reports white from the moment it is created — so an empty tortoise claimed white but drew nothing. On a dark host the default black pen was nearly invisible, `ImageRenderer` exports came out as fully transparent PNGs, and the SVG carried no background `<rect>`. `CommandPlayer.play`'s `initialBackgroundColor` defaulted to `.clear` while `Tortoise` starts at white, and `CanvasModel` / `TortoiseSVG` each fell back to `.clear` of their own for an empty stream. All four now share one constant, the new `Color.defaultBackground` (white) ([#44](https://github.com/temoki/TortoiseGraphics2/issues/44))

### Changed
- **Behavior change:** drawings without an explicit `.backgroundColor` command now render on white in both `TortoiseCanvas` and `TortoiseSVG` (previously transparent). If you were relying on the transparent default — for instance to let SwiftUI's `.background()` modifier show through, or to export a PNG with an alpha channel — set it explicitly with `tortoise.backgroundColor = .clear`. Both renderers still skip the fill entirely when the background is transparent, so that path is unchanged. SVG goldens gain one `<rect fill="#ffffff"/>` line; canvas output is unchanged wherever the view already sat on a white backdrop

## 2.0.0-beta11

### Added
- `TortoiseSprite` (TortoiseUI) and the `.tortoiseSprite(_:)` environment modifier — the tortoise can now be drawn as your own image instead of the built-in green triangle: `.tortoiseSprite(.image(Image("Turtle"), size: CGSize(width: 40, height: 40)))`. The image is centered on the tortoise's position and rotated so its top edge faces the heading (supply artwork that points up), with transparency preserved. `size` is a bounding box in points at viewport scale 1 — the image is scaled to fit inside it with its aspect ratio preserved, then scales with the viewport exactly like the triangle (clamped to 0.5×–2×). `ViewportMode.autoFit` now insets the drawing by the sprite's half-diagonal instead of a triangle-sized constant, so a large sprite never clips at the view edge. The default remains `.triangle`, and its rendering is unchanged

### Changed
- CI: `actions/cache` 4 → 6 and `codecov/codecov-action` 5 → 7 ([#40](https://github.com/temoki/TortoiseGraphics2/pull/40), [#39](https://github.com/temoki/TortoiseGraphics2/pull/39))
- Test dependency: `swift-snapshot-testing` 1.19.3 → 1.19.4. It is only used by the test targets, so packages depending on TortoiseGraphics2 are unaffected ([#41](https://github.com/temoki/TortoiseGraphics2/pull/41))

### Fixed
- README: the viewport section told readers to use the `.tortoiseViewport(_:)` modifier but its code sample omitted the modifier entirely; it now shows the actual call, and notes that `.autoFit` spacing comes from SwiftUI's `.padding()`
- README: documented two shipped features that had never been mentioned — the `fit:` parameter on `TortoiseSVG.render(_:)` / `Tortoise.svg()` (viewBox cropping, added in 2.0.0-beta3) and `Codable` command-stream serialization (added in 2.0.0-beta8), the latter as a new "Command serialization" section linking to the DocC article. Also noted that `TortoiseUI` / `TortoiseSVG` re-export `TortoiseCore`

## 2.0.0-beta10

### Fixed
- `TortoiseCanvas` built one `Path` and issued one `ctx.stroke` call per committed line segment, so redrawing the committed layer cost ~0.37µs per element no matter how much of it was on screen — 4.2ms for a 10,000-stroke drawing, half of a 120 Hz frame budget, paid again on every command commit. (The dominant cost is per-element CPU overhead, not rasterization: overdraw and off-screen strokes barely move the number, so `ViewportMode` is not a performance lever.) Consecutive strokes sharing a pen color and width now merge into a single multi-subpath `Path` drawn with one `ctx.stroke` call; round caps apply per subpath, so the drawing is unchanged. A 10,000-stroke redraw drops from 4.17ms to 0.64ms (6.5×), 4,000 from 1.68ms to 0.36ms. Translucent pen colors (`alpha < 1`) are excluded from the merge, since overlapping segments must blend once per stroke to match the SVG renderer's one `<line>` per stroke ([#37](https://github.com/temoki/TortoiseGraphics2/issues/37))

## 2.0.0-beta9

### Added
- README: Showcase section listing apps built with this library, starting with [TortoiseBlocks](https://github.com/temoki/TortoiseBlocks) — a block-programming app for kids whose playback UI is driven by `TortoiseCanvas` + `TortoisePlayer`

### Fixed
- `TortoiseCanvas` rebuilt every committed element's `Path` on every display frame during playback (~500 elements × 120 Hz ≈ 60k Path constructions per second), so programs with a few hundred commands visibly stuttered. The canvas is now two stacked layers: committed output renders in a static `Canvas` that re-renders only when a command commits (at most ~20×/sec even at speed 10, plus `step()` / `seek(to:)` / `clear`), while only the in-progress stroke/arc and the tortoise sprite draw at display refresh rate ([#35](https://github.com/temoki/TortoiseGraphics2/issues/35))
- `TortoiseCanvas` drew each line segment with SwiftUI's default butt line caps, leaving visible notches at the joints between consecutive segments (each command is an independent stroke) — most obvious at corners with a thick `penWidth`. Strokes and arcs now use round caps and joins, so joints look connected, matching the SVG renderer's existing `stroke-linecap="round"`
- Xcode Previews in the examples gallery stopped with `DebugDylibNotEnabled` (newer Xcode versions refuse to preview executable targets unless `ENABLE_DEBUG_DYLIB` is set, and SwiftPM offers no way to set it) — the example drawings moved from the `Examples` executable into an `ExamplesGallery` library target under `Sources/Examples/Gallery/`, which Xcode previews without that setting; on Xcode 26.6 this also requires the code to live under `Sources/` and both new targets to be package products. The SVG regeneration command is now `swift run ExamplesRunner` (was `swift run Examples`) ([#31](https://github.com/temoki/TortoiseGraphics2/issues/31))

## 2.0.0-beta8

### Added
- `TortoisePlayer` (TortoiseUI) — playback control for `TortoiseCanvas`: `isPaused` (pauses the underlying `TimelineView` schedule, so a paused canvas stops redrawing entirely), `step()` (advance one command while paused), `seek(to:)` (jump forward or backward to any command index), and `speedOverride` (viewer-side speed that takes precedence over the stream's `.speed()` commands without rewinding playback). `currentCommandIndex` and `isFinished` are observable for UI such as highlighting the currently executing command. Attach with the new `TortoiseCanvas(_:player:)` initializer; all existing initializers are unchanged ([#23](https://github.com/temoki/TortoiseGraphics2/issues/23))
- `Tortoise.reset()` — discards the command stream and restores the initial state (position, heading, pen, fill, visibility, speed, and background; `canvasSize` is kept), matching Python turtle's `reset()`. Unlike `clear()`, which appends a command, `reset()` empties the stream, so replay cost no longer accumulates when a program is re-run repeatedly. `TortoiseCanvas` now detects changes through a composite key (tortoise instance identity + a monotonic internal mutation counter) instead of `commands.count`, so a `reset()` followed by re-recording the same number of commands still redraws — and so does swapping in a different `Tortoise` instance that happens to have the same command count ([#24](https://github.com/temoki/TortoiseGraphics2/issues/24))
- `Codable` conformance for `TortoiseCommand`, `Color`, `Point`, and `Size`, with hand-written coding keys so the JSON wire format is decoupled from Swift identifier names and frozen for the 2.x series — command streams can now be persisted as app documents, test fixtures, or golden files. The format and its stability guarantee are documented in the new "Command Serialization" DocC article ([#25](https://github.com/temoki/TortoiseGraphics2/issues/25))

### Changed
- CI: pull requests now run CI regardless of their base branch (so stacked PRs get feedback during review), and codecov statuses are configured via `codecov.yml` to tolerate SwiftUI view-internal lines that tests cannot execute (project threshold 1%, patch informational)

## 2.0.0-beta7

### Changed
- `CommandPlayer` is now a caseless `enum` (it was a `struct` with only static members, so instantiating it was meaningless), and its `play` parameter `initialTortoise:` is renamed to `initialState:` to match its `TortoiseState` type — results of a pre-2.0.0 public API audit
- `Dot` and `PlaybackFrame` now conform to `Equatable`, matching the other drawing-output types

## 2.0.0-beta6

### Added
- Discoverability: GitHub topics set on the repository, and `.spi.yml` added for the Swift Package Index (documentation hosting for all three targets)
- Examples gallery: six single-file drawings with SwiftUI `#Preview`s under `Examples/` (square spiral, fractal tree, Koch snowflake, circle rosette, filled star, waves), shown as a grid in the README's new Gallery section; `swift run Examples` regenerates the `docs/examples/*.svg` images from the same drawing code the previews use
- Code coverage measurement in CI: the macOS test job now runs with `--enable-code-coverage`, exports lcov, and uploads to [Codecov](https://codecov.io/gh/temoki/TortoiseGraphics2); coverage badge added to README
- Release automation: pushing a version tag now creates the GitHub Release automatically, with that version's CHANGELOG section as release notes; the manual steps are documented in CONTRIBUTING.md
- Linux support for `TortoiseCore` and `TortoiseSVG`, verified by a new CI job (`swift:6.2` container) — the package manifest omits the SwiftUI-based `TortoiseUI` product and targets on Linux, so plain `swift build` / `swift test` work there out of the box
- `TortoiseState.applying(_:)` — a pure state-transition reducer, now the single source of truth shared by `Tortoise` (recording) and `CommandPlayer` (replay). This removes the duplicated state math that could silently drift apart, and is also useful for custom renderers doing incremental replay
- Community documents: `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md` (Contributor Covenant 2.1), GitHub issue forms (bug report / feature request), and a pull request template

### Changed
- CI hardening: Xcode selection no longer pins a single point release (it picks the newest stable Xcode 26.x on the runner image), SwiftPM build directories are cached across runs, and release-mode compilation moved to its own parallel job so the test job no longer builds everything twice
- `Tortoise.heading` and `TortoiseState.heading` are now always normalized to [0, 360), matching `towards()` and Python turtle — previously counterclockwise turns reported negative values (e.g. `left(90)` from north returned `-90`; it now returns `270`)

### Fixed
- `circle(radius:extent:)` with a negative radius produced mathematically inconsistent results — the end position landed on the wrong side of the circle (a zero-extent arc even teleported the tortoise to the opposite side). It now matches Python turtle: the center sits to the tortoise's right and the sweep and turn directions flip, so the arc bends the other way
- `clear()` while a fill is in progress now discards the in-progress fill (matching Python turtle): previously the pre-clear vertices leaked into the polygon completed by a later `endFill()`, resurrecting erased geometry — `isFilling` now also becomes `false` after `clear()`, and a fill started after a discarded one renders at the correct z-order in `TortoiseCanvas`
- `TortoiseCanvas`: the `TimelineView(.animation)` schedule kept firing at display refresh rate after playback finished, redrawing an unchanged canvas and wasting CPU/battery — the schedule is now paused once playback completes, and resumes when new commands re-create the playback model
- README: the installation snippet pointed at the v1 repository URL (`temoki/TortoiseGraphics`) and used `from: "2.0.0"`, which cannot resolve prerelease tags — it now points at this repository, uses a prerelease-aware `from: "2.0.0-beta1"` requirement, and includes the required `platforms` declaration

### Removed
- `Angle` type from `TortoiseCore` — no API accepted or returned it; all angles in the public API are plain `Double` degrees

## 2.0.0-beta5

### Added
- Comprehensive drawing-command golden tests: shared `DrawingScenario` fixtures (13 scenarios) covering every `TortoiseCommand` case, verified against checked-in goldens via swift-snapshot-testing — full-string SVG comparison in `TortoiseSVGTests`, and `TortoiseCanvas` PNG snapshots rendered with `ImageRenderer` in the new `TortoiseUITests` target (macOS)

### Fixed
- `TortoiseCanvas`: strokes drawn between `beginFill()` and `endFill()` were invisible during animation and only appeared all at once when the fill completed. `CanvasModel` now appends them live and tracks where to insert the fill polygon afterward, instead of buffering the strokes until `endFill`.

## 2.0.0-beta4

### Added
- Documentation site published to GitHub Pages (`.github/workflows/docs.yml`), triggered on version-tag pushes — combines the `TortoiseCore`, `TortoiseUI`, and `TortoiseSVG` DocC catalogs into a single browsable site
- `swift-docc-plugin` package dependency, so `swift package generate-documentation` (already referenced in `CLAUDE.md`) actually works
- Documentation badge in README linking to the published site

## 2.0.0-beta3

### Added
- Animated GIF (`docs/animated-square.gif`) added to README for the SwiftUI animated view section
- `TortoiseCanvas` closure init: describe the drawing inline without creating a `Tortoise` instance
- `.tortoiseViewport(_:)` environment modifier to set `ViewportMode` from outside the view
- SVG autoFit: `TortoiseSVG.render(_:fit:)` and `Tortoise.svg(fit:)` crop the `viewBox` to the actual drawing bounding box (default `fit: true`)
- `DrawingBounds` moved to `TortoiseCore` (public) — shared between `TortoiseUI` and `TortoiseSVG`
- Tortoise Star SVG (`docs/tortoise-star.svg`) added to README

### Changed
- `TortoiseCanvasView` renamed to `TortoiseCanvas` (matches SwiftUI `Canvas` naming)
- `TortoiseCanvas` default background is now `.clear`; use SwiftUI's `.background()` modifier instead
- `ViewportMode.autoFit` no longer takes a `padding:` parameter; use SwiftUI's `.padding()` instead
- Default viewport mode changed from `.scaleToFit` to `.autoFit`
- `TortoiseUI` and `TortoiseSVG` re-export `TortoiseCore` via `@_exported import` — no need to import `TortoiseCore` separately
- TortoiseSVG public API redesigned to be Tortoise-centric: `TortoiseSVG.render(_ tortoise:)` and `Tortoise.svg()` replace the old `render(commands:canvasSize:)` and `write(commands:canvasSize:to:)`

### Removed
- `TortoiseSVG.write(commands:canvasSize:to:)` — use `String.write(to:atomically:encoding:)` on the result of `svg()` instead
- `ViewportMode.autoFit(padding:)` parameter

## 2.0.0-beta2

### Fixed
- CI: use `xcrun swift-format` instead of `swift-format` to resolve command not found error
- README: fix link text "tortoise graphics" → "turtle graphics"

## 2.0.0-beta1

Version 2 of [TortoiseGraphics](https://github.com/temoki/TortoiseGraphics), rewritten from scratch for Swift 6 strict concurrency and SwiftUI.

### New in v2

**Swift 6 & modern SwiftUI**
- Full strict concurrency compliance (`@MainActor`, `Sendable`)
- `TortoiseCanvasView` built on `TimelineView` + `Canvas` for smooth animation

**Event-sourcing architecture**
- `Tortoise` accumulates `[TortoiseCommand]` as an immutable stream; all renderers consume the same stream
- `CommandPlayer.play(commands:)` is a pure function shared by both renderers

**TortoiseUI**
- Sub-frame animation: the tortoise visibly walks as it draws, with position and heading interpolated between frames
- Three viewport modes: `.scaleToFit`, `.original`, `.autoFit(padding:)`

**TortoiseSVG** (new module)
- Export drawings as SVG string or file — no platform dependencies

**API additions**
- `dot(size:)`, `setX(_:)`, `setY(_:)`, `towards(x:y:)`, `distance(x:y:)`, `isFilling`
- `Size` and `Point` as first-class public types

**Breaking changes from v1**
- Renamed: `Vec2D` → `Point`, `Size2D` → `Size`, `Turtle`/`turtle` → `Tortoise`/`tortoise` throughout
- Removed: Python-style shorthand aliases (`fd`, `bk`, `rt`, `lt`, `pu`, `pd`, etc.)
- Requires Swift 6.2+ / Xcode 26+ / iOS 26+ · macOS 26+ · visionOS 26+
