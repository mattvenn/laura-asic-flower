Build a submit-ready Tiny Tapeout project: "VGA Flower" by "Laura, Matt & Claude".
Work on your own until all the GitHub Actions are green.

## Setup
- Create my repo from https://github.com/TinyTapeout/ttgf-verilog-template with
  `gh repo create <name> --template TinyTapeout/ttgf-verilog-template --public --clone`,
  and enable GitHub Pages (source: GitHub Actions).
- I have no local EDA or simulation tools. Do all testing and hardening in CI: push, then
  read the results with `gh`.

## Tiny Tapeout rules
- Never edit .github/workflows/.
- In src/config.json, only change CLOCK_PERIOD, to 39.68 (25.2 MHz).
- It must fit 1 tile (~1000 cells): no multipliers, dividers, memories or frame buffer.
- Keep info.yaml's pins and structure. top_module `tt_um_flower`, clock_hz 25200000.
- Outputs follow the Tiny VGA Pmod mapping: uo[0..7] = R1 G1 B1 vsync R0 G0 B0 hsync.
  The ui and uio pins are unused.

## Design
640x480@60Hz, RGB222, racing the beam. Use hvsync_generator.v from
https://github.com/TinyTapeout/vga-playground (src/examples/common/).
- Top quarter: blue sky in two shades. A yellow sun (radius ~35) drifts right slowly and
  wraps from the right edge to the left.
- Bottom quarter: green grass in two shades.
- Middle: white, with 20 stick flowers (one per 32px slot) scrolling slowly left. Each has
  a green stem of random length and a head of 4 lines through a point, like `*`, in a
  random colour.
- "Random" means a cheap hash (shifts and XORs) of the flower's slot in the scrolling
  world, so a flower keeps its look while it's on screen.

## Tests and docs
- Write a cocotb test that only touches top-level ports, so it also passes gate-level:
  run one frame and check the hsync/vsync timing and that RGB is 0 during blanking.
- Fill in docs/info.md.

## Done when
gds, precheck, gl_test, test and docs are all green. If a job fails, fix the root cause
and push again. If gl_test gives X outputs, look at the reset logic: an async reset on
hvsync_generator's counters fixes it. At the end, give me the run links and the
https://vga-playground.com/?repo=<repo URL> link.
