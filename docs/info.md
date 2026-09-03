## How it works

Draws a flower on a VGA display. It races the beam and holds no frame buffer
at all: every pixel's colour is computed combinationally from the current
scan position (`hpos`, `vpos`), which `hvsync_generator.v` (vendored
unmodified from [vga-playground.com](https://vga-playground.com)) counts up
at 640x480@60Hz.

The flower itself -- a yellow centre disc, 6 purple drop-shaped petals, a
green stem, and 2 green leaves -- is built from a single reusable shape
primitive, `drop_shape.v`: a capsule whose radius tapers linearly from a
small round base to a larger round tip. Petals and leaves are just different
instances of it at different positions, sizes and orientations. Distance
tests use the same max+min/2 octagon approximation as vga-playground's
`rings` example, so there's no general multiplier anywhere in the design --
only comparisons and constant multiplies (shift-add).

## How to test

Plug a Tiny VGA Pmod into the output header and a VGA monitor into the Pmod.
Provide a clean ~25.2MHz clock on `clk` and release `rst_n`. The flower
should appear immediately and stay static (no animation yet).

## External hardware

[Tiny VGA Pmod](https://github.com/mole99/tiny-vga) driving a VGA monitor.
