"""
Checks that hvsync_generator is wired up correctly through the Tiny VGA Pmod
pin packing: hsync/vsync land exactly where the timing parameters say they
should, and outside display_on the R/G/B bits are always 0.

hsync/vsync are registered off the *old* hpos/vpos (the position during the
interval that just completed), while display_on and the RGB bits are
combinational on the *new* hpos/vpos (the position now current after the
clock edge) -- so each is checked against a different sample.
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

    assert int(dut.hpos.value) == 0
    assert int(dut.vpos.value) == 0

    hpos_old, vpos_old = 0, 0
    for line in range(V_MAX + 1):  # one full frame, ending on the wraparound
        for _ in range(H_MAX + 1):
            await RisingEdge(dut.clk)

            expect_hsync = not (H_SYNC_START <= hpos_old <= H_SYNC_END)
            expect_vsync = not (V_SYNC_START <= vpos_old <= V_SYNC_END)
            assert int(dut.hsync.value) == int(expect_hsync), f"hpos={hpos_old}"
            assert int(dut.vsync.value) == int(expect_vsync), f"vpos={vpos_old}"

            hpos_new = int(dut.hpos.value)
            vpos_new = int(dut.vpos.value)

            display_on = hpos_new < H_DISPLAY and vpos_new < V_DISPLAY
            if not display_on:
                assert int(dut.uo_out.value) & RGB_MASK == 0, (
                    f"lit outside display area at hpos={hpos_new} vpos={vpos_new}"
                )

            hpos_old, vpos_old = hpos_new, vpos_new

        assert hpos_old == 0
        expected_vpos = line + 1 if line < V_MAX else 0
        assert vpos_old == expected_vpos
