"""
Checks that hvsync_generator is wired up correctly through the Tiny VGA Pmod
pin packing: hsync/vsync land exactly where the timing parameters say they
should, and outside display_on the R/G/B bits are always 0.

Only ports are touched (clk, rst_n, ena, ui_in, uio_in, uo_out, uio_out,
uio_oe) -- hpos/vpos/hsync/vsync are internal wires inside tt_um_flower, not
ports, and a gate-level netlist won't expose them under those names (or at
all, once synthesis flattens/renames internals). So hpos/vpos are modelled
here in Python instead of read from the DUT, mirroring exactly what
hvsync_generator does, and only uo_out is ever sampled.
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge

PERIOD_NS = 40  # arbitrary in sim; ~25.2 MHz is the real target on hardware

H_DISPLAY, H_BACK, H_FRONT, H_SYNC = 640, 48, 16, 96
V_DISPLAY, V_TOP, V_BOTTOM, V_SYNC = 480, 33, 10, 2

H_SYNC_START = H_DISPLAY + H_FRONT
H_SYNC_END = H_SYNC_START + H_SYNC - 1
H_MAX = H_DISPLAY + H_BACK + H_FRONT + H_SYNC - 1
V_SYNC_START = V_DISPLAY + V_BOTTOM
V_SYNC_END = V_SYNC_START + V_SYNC - 1
V_MAX = V_DISPLAY + V_TOP + V_BOTTOM + V_SYNC - 1

RGB_MASK = 0b0111_0111  # uo_out bits 0,1,2,4,5,6 -- everything but hsync/vsync
HSYNC_BIT = 0b1000_0000
VSYNC_BIT = 0b0000_1000


async def reset(dut):
    dut.rst_n.value = 0
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 1)


@cocotb.test()
async def test_sync_and_blanking(dut):
    cocotb.start_soon(Clock(dut.clk, PERIOD_NS, unit="ns").start())
    await reset(dut)

    # hvsync_generator's reset forces hpos/vpos to 0 for as long as it's
    # asserted, and reset() above releases it well before this point -- so
    # the model starts at (0, 0) too. If that were somehow wrong, the very
    # first iteration below would immediately catch the mismatch.
    hpos, vpos = 0, 0
    for line in range(V_MAX + 1):  # one full frame, ending on the wraparound
        for _ in range(H_MAX + 1):
            expect_hsync = not (H_SYNC_START <= hpos <= H_SYNC_END)
            expect_vsync = not (V_SYNC_START <= vpos <= V_SYNC_END)

            hmaxxed = hpos == H_MAX
            vmaxxed = vpos == V_MAX
            hpos_new = 0 if hmaxxed else hpos + 1
            vpos_new = (0 if vmaxxed else vpos + 1) if hmaxxed else vpos

            await RisingEdge(dut.clk)
            uo_out = int(dut.uo_out.value)

            assert bool(uo_out & HSYNC_BIT) == expect_hsync, f"hpos={hpos}"
            assert bool(uo_out & VSYNC_BIT) == expect_vsync, f"vpos={vpos}"

            display_on = hpos_new < H_DISPLAY and vpos_new < V_DISPLAY
            if not display_on:
                assert uo_out & RGB_MASK == 0, (
                    f"lit outside display area at hpos={hpos_new} vpos={vpos_new}"
                )

            hpos, vpos = hpos_new, vpos_new

        assert hpos == 0
        expected_vpos = line + 1 if line < V_MAX else 0
        assert vpos == expected_vpos
