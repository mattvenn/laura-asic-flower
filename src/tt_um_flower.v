/*
 * VGA flower, races the beam -- no frame buffer, no memory at all. Colour is
 * a pure function of (hpos, vpos), recomputed every pixel: a yellow centre
 * disc, 6 purple drop-shaped petals, a green stem, and 2 larger green
 * drop-shaped leaves, all on a white background. See flower.txt.
 *
 * Static picture for now (per flower.txt); layering (front to back) is
 * centre, petals, leaves, stem, background -- see the priority mux below.
 *
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_flower (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  wire hsync, vsync, display_on;
  wire [9:0] hpos, vpos;

  hvsync_generator hvsync_gen (
      .clk(clk),
      .reset(~rst_n),
      .hsync(hsync),
      .vsync(vsync),
      .display_on(display_on),
      .hpos(hpos),
      .vpos(vpos)
  );

  // Flower centre: a plain yellow disc, octagon-approximated (max+min/2,
  // same trick as vga-playground's rings example -- no multiplier).
  localparam CX = 320, CY = 170, R_CENTER = 24;

  wire signed [10:0] cdx = $signed({1'b0, hpos}) - CX;
  wire signed [10:0] cdy = $signed({1'b0, vpos}) - CY;
  wire [9:0] c_mag_x = cdx[10] ? -cdx : cdx;
  wire [9:0] c_mag_y = cdy[10] ? -cdy : cdy;
  wire [9:0] c_mx = (c_mag_x > c_mag_y) ? c_mag_x : c_mag_y;
  wire [9:0] c_mn = (c_mag_x > c_mag_y) ? c_mag_y : c_mag_x;
  wire in_center = (c_mx + (c_mn >> 1)) <= R_CENTER;

  // Stem: a vertical green bar below the centre. Half-width 5 is 1.5x the
  // original half-width of 3 (rounded from 4.5).
  localparam STEM_X0 = CX - 5, STEM_X1 = CX + 5;
  localparam STEM_Y0 = 190, STEM_Y1 = 460;
  wire in_stem = (hpos >= STEM_X0) && (hpos <= STEM_X1) &&
                 (vpos >= STEM_Y0) && (vpos <= STEM_Y1);

  // 6 petals, 60 degrees apart, one pointing straight up. Base/tip points
  // and the fixed-point (axis, perpendicular) pairs were precomputed
  // offline for these angles -- see drop_shape.v for what they mean.
  wire petal0, petal1, petal2, petal3, petal4, petal5;
  drop_shape #(.BX(320), .BY(146), .TX(320), .TY( 82), .AX(   0), .AY(-256), .PX( 256), .PY(   0), .L(64), .R_BASE(14), .R_TIP(28))
      p0 (.pix_x(hpos), .pix_y(vpos), .hit(petal0));
  drop_shape #(.BX(341), .BY(158), .TX(396), .TY(126), .AX( 222), .AY(-128), .PX( 128), .PY( 222), .L(64), .R_BASE(14), .R_TIP(28))
      p1 (.pix_x(hpos), .pix_y(vpos), .hit(petal1));
  drop_shape #(.BX(341), .BY(182), .TX(396), .TY(214), .AX( 222), .AY( 128), .PX(-128), .PY( 222), .L(64), .R_BASE(14), .R_TIP(28))
      p2 (.pix_x(hpos), .pix_y(vpos), .hit(petal2));
  drop_shape #(.BX(320), .BY(194), .TX(320), .TY(258), .AX(   0), .AY( 256), .PX(-256), .PY(   0), .L(64), .R_BASE(14), .R_TIP(28))
      p3 (.pix_x(hpos), .pix_y(vpos), .hit(petal3));
  drop_shape #(.BX(299), .BY(182), .TX(244), .TY(214), .AX(-222), .AY( 128), .PX(-128), .PY(-222), .L(64), .R_BASE(14), .R_TIP(28))
      p4 (.pix_x(hpos), .pix_y(vpos), .hit(petal4));
  drop_shape #(.BX(299), .BY(158), .TX(244), .TY(126), .AX(-222), .AY(-128), .PX( 128), .PY(-222), .L(64), .R_BASE(14), .R_TIP(28))
      p5 (.pix_x(hpos), .pix_y(vpos), .hit(petal5));

  wire in_petals = petal0 | petal1 | petal2 | petal3 | petal4 | petal5;

  // 2 leaves, same drop shape and size as the petals, attached partway down
  // the stem.
  wire leaf_l, leaf_r;
  drop_shape #(.BX(311), .BY(329), .TX(250), .TY(309), .AX(-243), .AY(-81), .PX( 81), .PY(-243), .L(64), .R_BASE(14), .R_TIP(28))
      lf_l (.pix_x(hpos), .pix_y(vpos), .hit(leaf_l));
  drop_shape #(.BX(329), .BY(329), .TX(390), .TY(309), .AX( 243), .AY(-81), .PX( 81), .PY( 243), .L(64), .R_BASE(14), .R_TIP(28))
      lf_r (.pix_x(hpos), .pix_y(vpos), .hit(leaf_r));

  wire in_leaves = leaf_l | leaf_r;

  // Colours (RGB222). Priority front-to-back: centre, petals, leaves, stem,
  // white background.
  localparam [1:0] WHITE_R  = 2'b11, WHITE_G  = 2'b11, WHITE_B  = 2'b11;
  localparam [1:0] YELLOW_R = 2'b11, YELLOW_G = 2'b11, YELLOW_B = 2'b00;
  localparam [1:0] PURPLE_R = 2'b10, PURPLE_G = 2'b00, PURPLE_B = 2'b10;
  localparam [1:0] GREEN_R  = 2'b00, GREEN_G  = 2'b11, GREEN_B  = 2'b00;

  reg [1:0] R, G, B;
  always @(*) begin
    if (in_center)
      {R, G, B} = {YELLOW_R, YELLOW_G, YELLOW_B};
    else if (in_petals)
      {R, G, B} = {PURPLE_R, PURPLE_G, PURPLE_B};
    else if (in_leaves)
      {R, G, B} = {GREEN_R, GREEN_G, GREEN_B};
    else if (in_stem)
      {R, G, B} = {GREEN_R, GREEN_G, GREEN_B};
    else
      {R, G, B} = {WHITE_R, WHITE_G, WHITE_B};
  end

  // Tiny VGA Pmod bit packing, all on uo_out.
  assign uo_out[0] = display_on & R[1];
  assign uo_out[4] = display_on & R[0];
  assign uo_out[1] = display_on & G[1];
  assign uo_out[5] = display_on & G[0];
  assign uo_out[2] = display_on & B[1];
  assign uo_out[6] = display_on & B[0];
  assign uo_out[3] = vsync;
  assign uo_out[7] = hsync;

  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;

  wire _unused_ok = &{ena, ui_in, uio_in};

endmodule
