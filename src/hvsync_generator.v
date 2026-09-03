// Based on https://github.com/TinyTapeout/vga-playground
// (src/examples/common/hvsync_generator.v), CC0 licensed. If the timing
// needs to change, override the parameters at instantiation rather than
// editing the constants below.
//
// One change from upstream: hpos/vpos use an explicit asynchronous reset
// instead of folding `reset` into the same-cycle next-state mux (the
// original `hmaxxed`/`vmaxxed` included `|| reset`). That synchronous-reset
// style makes each bit's reset value dependent on that bit's own current
// (self-feedback) value through the mux, which OpenLane's synthesis mapped
// to a reconvergent-fanout structure for two vpos bits -- functionally fine
// on real silicon, but gate-level 4-state simulation can't resolve the
// resulting combinational loop past X, even after thousands of reset
// cycles (confirmed locally against the actual synthesized netlist). An
// async reset drives hpos/vpos to 0 directly through each flop's own
// reset pin, sidestepping that loop entirely.
`ifndef HVSYNC_GENERATOR_H
`define HVSYNC_GENERATOR_H

/*
Video sync generator, used to drive a VGA monitor.
Timing from: https://en.wikipedia.org/wiki/Video_Graphics_Array
To use:
- Wire the hsync and vsync signals to top level outputs
- Add a 3-bit (or more) "rgb" output to the top level
*/

module hvsync_generator(clk, reset, hsync, vsync, display_on, hpos, vpos);

  input clk;
  input reset;
  output reg hsync, vsync;
  output display_on;
  output reg [9:0] hpos;
  output reg [9:0] vpos;

  // declarations for TV-simulator sync parameters
  // horizontal constants
  parameter H_DISPLAY       = 640; // horizontal display width
  parameter H_BACK          =  48; // horizontal left border (back porch)
  parameter H_FRONT         =  16; // horizontal right border (front porch)
  parameter H_SYNC          =  96; // horizontal sync width
  // vertical constants
  parameter V_DISPLAY       = 480; // vertical display height
  parameter V_TOP           =  33; // vertical top border
  parameter V_BOTTOM        =  10; // vertical bottom border
  parameter V_SYNC          =   2; // vertical sync # lines
  // derived constants
  parameter H_SYNC_START    = H_DISPLAY + H_FRONT;
  parameter H_SYNC_END      = H_DISPLAY + H_FRONT + H_SYNC - 1;
  parameter H_MAX           = H_DISPLAY + H_BACK + H_FRONT + H_SYNC - 1;
  parameter V_SYNC_START    = V_DISPLAY + V_BOTTOM;
  parameter V_SYNC_END      = V_DISPLAY + V_BOTTOM + V_SYNC - 1;
  parameter V_MAX           = V_DISPLAY + V_TOP + V_BOTTOM + V_SYNC - 1;

  wire hmaxxed = (hpos == H_MAX);	// set when hpos is maximum
  wire vmaxxed = (vpos == V_MAX);	// set when vpos is maximum

  // horizontal position counter
  always @(posedge clk or posedge reset)
  begin
    if (reset) begin
      hsync <= 1;
      hpos  <= 0;
    end else begin
      hsync <= ~(hpos>=H_SYNC_START && hpos<=H_SYNC_END);
      if(hmaxxed)
        hpos <= 0;
      else
        hpos <= hpos + 1;
    end
  end

  // vertical position counter
  always @(posedge clk or posedge reset)
  begin
    if (reset) begin
      vsync <= 1;
      vpos  <= 0;
    end else begin
      vsync <= ~(vpos>=V_SYNC_START && vpos<=V_SYNC_END);
      if(hmaxxed)
        if (vmaxxed)
          vpos <= 0;
        else
          vpos <= vpos + 1;
    end
  end

  // display_on is set when beam is in "safe" visible frame
  assign display_on = (hpos<H_DISPLAY) && (vpos<V_DISPLAY);

endmodule

`endif
