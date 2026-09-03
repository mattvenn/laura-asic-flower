/*
 * A field of stick flowers, scrolling slowly left, races the beam -- no
 * frame buffer, no multiplier anywhere. Each flower is a green stem
 * (random length) topped with a head of 4 lines through a point (8
 * ray-ends), in a random colour from a small fixed palette. Sky (blue,
 * with a yellow sun scrolling right at half the flowers' speed, wrapping
 * at the screen edge) on top, grass (green, matching the stems) on the
 * bottom, white in between. See flower.txt.
 *
 * "Random" means a cheap stateless hash of the flower's position in an
 * infinite scrolling world, not a stored table or a stepped LFSR: world_pix
 * = scroll_int + hpos gives each screen column an absolute world
 * coordinate, world_pix>>5 gives which 32px flower slot it's in, and
 * mix16() hashes that slot index straight to a (length, colour) pair.
 * Because it's a pure function of the slot index, a flower keeps the same
 * length/colour for as long as it's on screen and automatically gets new
 * (but consistent) values as new slots scroll in from the right -- no
 * shift register of visible flowers' state needed.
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

  // Layout: 640/32 = 20 flower slots on screen at once, each 32px wide,
  // flower centred in it.
  localparam SLOT_BITS = 5;              // 2**5 = 32px per slot
  localparam GROUND_Y  = 360;            // top of the grass band / stem base
  localparam SKY_Y     = 120;            // bottom of the sky band
  localparam LEN_MIN   = 40;             // shortest stem
  localparam STEM_HALF_W  = 2;           // 1.5x the original 1 (rounded up)
  localparam HEAD_R_H     = 24;          // horizontal ray length: 14 + 8 + 2
  localparam HEAD_R_V     = 22;          // vertical ray length: 14 + 8
  localparam HEAD_R_DIAG  = 14;          // diagonal ray length, unchanged
  localparam HEAD_HALF_W  = 2;           // 2x the original 1
  localparam HEAD_HALF_W_DIAG = 4;       // 2x the original 2, keeps the same ratio

  wire new_frame = (hpos == 0) && (vpos == 0);

  // Flower scroll: one world pixel every 4 frames (~15px/s at 60Hz), so a
  // new flower slot (32px) scrolls in roughly every 2 seconds.
  localparam FRAME_DIV_BITS = 2;
  reg [FRAME_DIV_BITS-1:0] frame_div;
  reg [15:0] scroll_int;

  always @(posedge clk) begin
    if (!rst_n) begin
      frame_div  <= 0;
      scroll_int <= 0;
    end else if (new_frame) begin
      if (frame_div == {FRAME_DIV_BITS{1'b1}}) begin
        frame_div   <= 0;
        scroll_int  <= scroll_int + 1'b1;
      end else begin
        frame_div <= frame_div + 1'b1;
      end
    end
  end

  // Sun scroll: half the flowers' rate (one screen pixel every 8 frames),
  // moving right instead of left, wrapping back to the left edge at 640.
  localparam SUN_FRAME_DIV_BITS = 3;
  reg [SUN_FRAME_DIV_BITS-1:0] sun_frame_div;
  reg [9:0] sun_x;

  always @(posedge clk) begin
    if (!rst_n) begin
      sun_frame_div <= 0;
      sun_x         <= 600;
    end else if (new_frame) begin
      if (sun_frame_div == {SUN_FRAME_DIV_BITS{1'b1}}) begin
        sun_frame_div <= 0;
        sun_x         <= (sun_x == 10'd639) ? 10'd0 : sun_x + 1'b1;
      end else begin
        sun_frame_div <= sun_frame_div + 1'b1;
      end
    end
  end

  wire [15:0] world_pix = scroll_int + {6'b0, hpos};
  wire [10:0] slot_idx  = world_pix[15:5];
  wire [4:0]  local_x   = world_pix[4:0];

  // Cheap stateless xorshift-style hash: no multiplier, just constant
  // shifts and XORs.
  function [15:0] mix16;
    input [15:0] seed;
    reg [15:0] h;
    begin
      h = seed ^ 16'h9E37;
      h = h ^ (h << 7);
      h = h ^ (h >> 9);
      h = h ^ (h << 4);
      mix16 = h;
    end
  endfunction

  wire [15:0] flower_hash = mix16({5'b0, slot_idx});
  wire [6:0] cur_len = flower_hash[6:0];   // LEN_MIN + this = stem length, 40..167
  wire [3:0] cur_col = flower_hash[10:7];  // palette index, 0..15

  wire [9:0] head_y = GROUND_Y - (LEN_MIN + cur_len);

  // Position within the current flower's slot, relative to its centre.
  wire signed [7:0]  dx = $signed({2'b0, local_x}) - 8'sd16;         // -16..15
  wire signed [10:0] dy = $signed({1'b0, vpos}) - $signed({1'b0, head_y}); // ~-320..287

  wire [7:0]  abs_dx = dx[7]  ? -dx : dx;
  wire [10:0] abs_dy = dy[10] ? -dy : dy;

  // Sign-extend both to a common width before combining, so the diagonal
  // tests aren't corrupted by dy's much larger range.
  wire signed [11:0] dx_ext = {{4{dx[7]}}, dx};
  wire signed [11:0] dy_ext = {dy[10], dy};
  wire signed [11:0] diag1  = dx_ext - dy_ext; // "\" direction
  wire signed [11:0] diag2  = dx_ext + dy_ext; // "/" direction
  wire [11:0] abs_diag1 = diag1[11] ? -diag1 : diag1;
  wire [11:0] abs_diag2 = diag2[11] ? -diag2 : diag2;

  wire in_stem = (abs_dx <= STEM_HALF_W) && (vpos >= head_y) && (vpos <= GROUND_Y);

  wire in_head_h      = (abs_dy    <= HEAD_HALF_W)      && (abs_dx <= HEAD_R_H);
  wire in_head_v      = (abs_dx    <= HEAD_HALF_W)      && (abs_dy <= HEAD_R_V);
  wire in_head_diag1  = (abs_diag1 <= HEAD_HALF_W_DIAG) && (abs_dx <= HEAD_R_DIAG);
  wire in_head_diag2  = (abs_diag2 <= HEAD_HALF_W_DIAG) && (abs_dx <= HEAD_R_DIAG);
  wire in_head = in_head_h || in_head_v || in_head_diag1 || in_head_diag2;

  // Sun: scrolls right at half the flowers' speed, wrapping at the screen
  // edge; centred vertically in the sky band. Same octagon distance
  // approximation as the rest of the design -- no multiplier.
  //
  // Two extra copies of the sun are evaluated 640px either side of the
  // real one (centred at sun_x - 640 and sun_x + 640). Only one is ever
  // in range of the screen at a time: the "-640" copy renders the sliver
  // that has wrapped onto the left edge while the real sun is still
  // exiting on the right, and the "+640" copy renders the sliver still
  // due to appear on the right edge just after sun_x itself has wrapped
  // back to 0. Together they keep the total lit width constant through
  // the wrap instead of the sun shrinking before it reappears.
  localparam SUN_CY = SKY_Y / 2;   // 60, centred in the 0..119 sky band
  localparam SUN_R  = 35;          // 28 * 1.25
  wire signed [10:0] sdx = $signed({1'b0, hpos}) - $signed({1'b0, sun_x});
  wire signed [10:0] sdy = $signed({1'b0, vpos}) - SUN_CY;
  wire [9:0] s_mag_x = sdx[10] ? -sdx : sdx;
  wire [9:0] s_mag_y = sdy[10] ? -sdy : sdy;
  wire [9:0] s_mx = (s_mag_x > s_mag_y) ? s_mag_x : s_mag_y;
  wire [9:0] s_mn = (s_mag_x > s_mag_y) ? s_mag_y : s_mag_x;
  wire in_sun_main = (s_mx + (s_mn >> 1)) <= SUN_R;

  wire signed [11:0] sdx_wrap_lo = $signed({2'b00, hpos})
                                  - ($signed({2'b00, sun_x}) - 12'sd640);
  wire [10:0] s_mag_x_wrap_lo = sdx_wrap_lo[11] ? -sdx_wrap_lo : sdx_wrap_lo;
  wire [10:0] s_mx_wrap_lo = (s_mag_x_wrap_lo > s_mag_y) ? s_mag_x_wrap_lo : {1'b0, s_mag_y};
  wire [10:0] s_mn_wrap_lo = (s_mag_x_wrap_lo > s_mag_y) ? {1'b0, s_mag_y} : s_mag_x_wrap_lo;
  wire in_sun_wrap_lo = (s_mx_wrap_lo + (s_mn_wrap_lo >> 1)) <= SUN_R;

  wire signed [11:0] sdx_wrap_hi = $signed({2'b00, hpos})
                                  - ($signed({2'b00, sun_x}) + 12'sd640);
  wire [10:0] s_mag_x_wrap_hi = sdx_wrap_hi[11] ? -sdx_wrap_hi : sdx_wrap_hi;
  wire [10:0] s_mx_wrap_hi = (s_mag_x_wrap_hi > s_mag_y) ? s_mag_x_wrap_hi : {1'b0, s_mag_y};
  wire [10:0] s_mn_wrap_hi = (s_mag_x_wrap_hi > s_mag_y) ? {1'b0, s_mag_y} : s_mag_x_wrap_hi;
  wire in_sun_wrap_hi = (s_mx_wrap_hi + (s_mn_wrap_hi >> 1)) <= SUN_R;

  wire in_sun = in_sun_main || in_sun_wrap_lo || in_sun_wrap_hi;

  // Flower colour palette (RGB222), picked from the RGB222 swatch table by
  // hand -- labels below are the R,G,B digits.
  reg [1:0] pal_r, pal_g, pal_b;
  always @(*) begin
    case (cur_col)
      4'd0:  {pal_r, pal_g, pal_b} = {2'd0, 2'd1, 2'd3}; // 013
      4'd1:  {pal_r, pal_g, pal_b} = {2'd0, 2'd2, 2'd1}; // 021
      4'd2:  {pal_r, pal_g, pal_b} = {2'd1, 2'd0, 2'd2}; // 102
      4'd3:  {pal_r, pal_g, pal_b} = {2'd2, 2'd0, 2'd1}; // 201
      4'd4:  {pal_r, pal_g, pal_b} = {2'd2, 2'd0, 2'd2}; // 202
      4'd5:  {pal_r, pal_g, pal_b} = {2'd1, 2'd2, 2'd3}; // 123
      4'd6:  {pal_r, pal_g, pal_b} = {2'd3, 2'd0, 2'd0}; // 300
      4'd7:  {pal_r, pal_g, pal_b} = {2'd2, 2'd2, 2'd3}; // 223
      4'd8:  {pal_r, pal_g, pal_b} = {2'd2, 2'd3, 2'd2}; // 232
      4'd9:  {pal_r, pal_g, pal_b} = {2'd3, 2'd1, 2'd0}; // 310
      4'd10: {pal_r, pal_g, pal_b} = {2'd3, 2'd1, 2'd3}; // 313
      4'd11: {pal_r, pal_g, pal_b} = {2'd3, 2'd2, 2'd3}; // 323
      4'd12: {pal_r, pal_g, pal_b} = {2'd3, 2'd3, 2'd0}; // 330
      4'd13: {pal_r, pal_g, pal_b} = {2'd3, 2'd3, 2'd1}; // 331
      4'd14: {pal_r, pal_g, pal_b} = {2'd3, 2'd2, 2'd0}; // 320
      4'd15: {pal_r, pal_g, pal_b} = {2'd2, 2'd1, 2'd3}; // 213
    endcase
  end

  // Sky and grass are each split into two horizontal bands, half and half.
  localparam SKY_SPLIT_Y   = SKY_Y / 2;               // 60
  localparam GRASS_SPLIT_Y = GROUND_Y + (480 - GROUND_Y) / 2; // 420

  localparam [1:0] WHITE_R  = 2'b11, WHITE_G  = 2'b11, WHITE_B  = 2'b11;
  localparam [1:0] SKY_R    = 2'b00, SKY_G    = 2'b00, SKY_B    = 2'b11; // upper sky
  localparam [1:0] SKY2_R   = 2'b00, SKY2_G   = 2'b01, SKY2_B   = 2'b11; // lower sky: 013
  localparam [1:0] GRASS_R  = 2'b00, GRASS_G  = 2'b11, GRASS_B  = 2'b00; // upper grass / stems
  localparam [1:0] GRASS2_R = 2'b00, GRASS2_G = 2'b01, GRASS2_B = 2'b00; // lower grass: 010
  localparam [1:0] SUN_R_C  = 2'b11, SUN_G_C  = 2'b11, SUN_B_C  = 2'b00;

  reg [1:0] R, G, B;
  always @(*) begin
    if (vpos < SKY_SPLIT_Y)
      {R, G, B} = in_sun ? {SUN_R_C, SUN_G_C, SUN_B_C} : {SKY_R, SKY_G, SKY_B};
    else if (vpos < SKY_Y)
      {R, G, B} = in_sun ? {SUN_R_C, SUN_G_C, SUN_B_C} : {SKY2_R, SKY2_G, SKY2_B};
    else if (vpos >= GRASS_SPLIT_Y)
      {R, G, B} = {GRASS2_R, GRASS2_G, GRASS2_B};
    else if (vpos >= GROUND_Y)
      {R, G, B} = {GRASS_R, GRASS_G, GRASS_B};
    else if (in_head)
      {R, G, B} = {pal_r, pal_g, pal_b};
    else if (in_stem)
      {R, G, B} = {GRASS_R, GRASS_G, GRASS_B};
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
