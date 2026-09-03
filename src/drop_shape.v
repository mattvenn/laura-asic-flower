/*
 * A "drop" (petal/leaf) shape: a capsule from a small round base to a larger
 * round tip, with the radius tapering linearly between them. Used for both
 * petals and leaves -- same primitive, different size/position parameters.
 *
 * No general multiplier anywhere: AX/AY/PX/PY are compile-time constants (a
 * fixed-point unit axis and its perpendicular, scaled by 256), so dx*AX is a
 * constant multiply (shift-add), and the "distance from a point" test uses
 * the same max+min/2 octagon approximation as vga-playground's rings example
 * rather than a true squared-distance compare.
 *
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module drop_shape #(
    parameter signed [10:0] BX = 0,   // base point (pixels)
    parameter signed [10:0] BY = 0,
    parameter signed [10:0] TX = 0,   // tip point (pixels)
    parameter signed [10:0] TY = 0,
    parameter signed [9:0]  AX = 0,   // unit axis, base->tip, times 256
    parameter signed [9:0]  AY = 0,
    parameter signed [9:0]  PX = 0,   // axis rotated 90 degrees, times 256
    parameter signed [9:0]  PY = 0,
    parameter L      = 64,            // base-to-tip length in pixels, power of 2
    parameter R_BASE = 14,            // radius at the base (pixels)
    parameter R_TIP  = 28             // radius at the tip (pixels)
) (
    input  wire [9:0] pix_x,
    input  wire [9:0] pix_y,
    output wire       hit
);

  localparam SHIFT = $clog2(L);

  wire signed [10:0] dx  = $signed({1'b0, pix_x}) - BX;
  wire signed [10:0] dy  = $signed({1'b0, pix_y}) - BY;
  wire signed [10:0] dxt = $signed({1'b0, pix_x}) - TX;
  wire signed [10:0] dyt = $signed({1'b0, pix_y}) - TY;

  wire signed [20:0] u = (dx * AX + dy * AY) >>> 8;
  wire signed [20:0] v = (dx * PX + dy * PY) >>> 8;

  function [9:0] oct_dist;
    input signed [10:0] ddx, ddy;
    reg [9:0] mag_x, mag_y, mx, mn;
    begin
      mag_x = ddx[10] ? -ddx : ddx;
      mag_y = ddy[10] ? -ddy : ddy;
      mx = (mag_x > mag_y) ? mag_x : mag_y;
      mn = (mag_x > mag_y) ? mag_y : mag_x;
      oct_dist = mx + (mn >> 1);
    end
  endfunction

  wire base_cap = (u < 0) && (oct_dist(dx, dy) <= R_BASE);
  wire tip_cap  = (u > L) && (oct_dist(dxt, dyt) <= R_TIP);

  wire signed [20:0] r_at_u = R_BASE + (((R_TIP - R_BASE) * u) >>> SHIFT);
  wire signed [20:0] v_abs  = v[20] ? -v : v;
  wire body = (u >= 0) && (u <= L) && (v_abs <= r_at_u);

  assign hit = base_cap || tip_cap || body;

endmodule
