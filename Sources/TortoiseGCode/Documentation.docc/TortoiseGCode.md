# ``TortoiseGCode``

G-code export for pen plotters.

## Overview

`TortoiseGCode` converts a ``Tortoise`` command stream into G-code that traces
the drawing with a pen. It is a **pure function** — no platform APIs, no side
effects — and it is not tied to any firmware: how the pen is raised and
lowered is up to you.

```swift
import TortoiseGCode

let 🐢 = Tortoise()
for _ in 1...4 {
    🐢.forward(100)
    🐢.right(90)
}

// Actual size: 1 tortoise unit = 1 mm, with a 10 mm margin.
let gcode = 🐢.gcode()

// Fit onto an A4 sheet, for a GRBL drawing machine with a servo pen.
let a4 = 🐢.gcode(options: .init(
    paper: .init(width: 210, height: 297),
    pen: .servo(up: 90, down: 30)
))

try a4.write(to: URL(filePath: "square.gcode"), atomically: true, encoding: .utf8)
```

### Placement

The machine is assumed to have X to the right and Y up, like the tortoise,
with the paper's bottom-left corner at ``GCodeOptions/paperOrigin``.

- With ``GCodeOptions/paper`` set, the drawing is scaled — up or down, keeping
  its aspect ratio — to fill the area inside ``GCodeOptions/margin``, and is
  centered on the paper.
- With no paper (the default), 1 tortoise unit is 1 mm, and the drawing starts
  ``GCodeOptions/margin`` millimetres in from the paper origin.

Only what the pen actually draws counts toward the drawing's extent: fills and
fully transparent lines are left out, and arcs are measured exactly.

### What is plotted

| Feature | G-code |
|---------|--------|
| Line strokes | `G1`, in program order; connected segments keep the pen down |
| Arc strokes | `G1` segments within a tolerance (default 0.1 mm), or `G2`/`G3` with ``GCodeOptions/ArcMode/native`` |
| Dots | Pen lowered and raised in place; the size is ignored |
| Pen up / down | ``GCodeOptions/pen`` lines, written verbatim |
| `clear` command | Only output after the last `clear` is plotted |

A plotter holds one pen, so **colors, pen widths, the background and fills are
ignored**. Fully transparent lines and dots are skipped, as they are invisible
on screen.

### Output structure

The output starts with `G21` (millimetres), `G90` (absolute coordinates) and a
pen-up, followed by ``GCodeOptions/preamble``. It ends by raising the pen and
returning to (0, 0), followed by ``GCodeOptions/postamble``. Both drawing and
pen-up travel use `G1`, at ``GCodeOptions/drawFeedRate`` and
``GCodeOptions/travelFeedRate``. Coordinates are written to 3 decimal places.

## Topics

### Export

- ``TortoiseGCode``
- ``Tortoise/gcode(options:)``

### Options

- ``GCodeOptions``
