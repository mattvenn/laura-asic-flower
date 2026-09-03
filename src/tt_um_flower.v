/*
 * A row of ~20 stick flowers, races the beam -- no frame buffer, no
 * multiplier anywhere. Each flower is a green stem (random length) topped
 * with a head of 4 lines through a point (8 ray-ends), in a random colour
 * from a small fixed palette. Sky (blue) on top, grass (green, matching the
 * stems) on the bottom, white in between. See flower.txt.
 *
 * "Random" here means LFSR-generated, not a stored table: the LFSR resets
 * to a fixed seed at the start of every scanline (hpos==0) and steps once
 * per flower slot boundary. Since hpos replays identically every line, this
 * reproduces the same sequence every frame -- a static picture -- without
 * storing per-flower state for all 20 flowers. It also means turning this
 * into a scrolling animation later is just: don't reset every line, keep
 * advancing as new flowers scroll into view.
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

  // Layout: 640/32 = 20 flower slots, each 32px wide, flower centred in it.
  localparam SLOT_BITS = 5;              // 2**5 = 32px per slot
  localparam GROUND_Y  = 360;            // top of the grass band / stem base
  localparam SKY_Y     = 120;            // bottom of the sky band
  localparam LEN_MIN   = 40;             // shortest stem
  localparam STEM_HALF_W = 1;
  localparam HEAD_R      = 14;           // ray length from the flower centre
  localparam HEAD_HALF_W = 1;
  localparam HEAD_HALF_W_DIAG = 2;       // thicker so diagonals look ~equal width

  // 16-bit maximal-length Fibonacci LFSR (taps 16,14,13,11).
  localparam [15:0] LFSR_SEED = 16'hACE1;
  reg  [15:0] lfsr;
  wire        lfsr_fb = lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];
  wire [15:0] lfsr_next = {lfsr[14:0], lfsr_fb};

  reg [6:0] cur_len;   // LEN_MIN + this = stem length, 40..167
  reg [2:0] cur_col;   // palette index

  wire new_line   = (hpos == 0);
  wire new_flower = (hpos[SLOT_BITS-1:0] == 0) && (hpos < 640);

  always @(posedge clk) begin
    if (new_line) begin
      lfsr    <= LFSR_SEED;
      cur_len <= LFSR_SEED[6:0];
      cur_col <= LFSR_SEED[9:7];
    end else if (new_flower) begin
      lfsr    <= lfsr_next;
      cur_len <= lfsr_next[6:0];
      cur_col <= lfsr_next[9:7];
    end
  end

  wire [9:0] head_y = GROUND_Y - (LEN_MIN + cur_len);

  // Position within the current flower's slot, relative to its centre.
  wire signed [7:0]  dx = $signed({2'b0, hpos[SLOT_BITS-1:0]}) - 8'sd16;  // -16..15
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

  wire in_head_h      = (abs_dy    <= HEAD_HALF_W)      && (abs_dx <= HEAD_R);
  wire in_head_v      = (abs_dx    <= HEAD_HALF_W)      && (abs_dy <= HEAD_R);
  wire in_head_diag1  = (abs_diag1 <= HEAD_HALF_W_DIAG) && (abs_dx <= HEAD_R);
  wire in_head_diag2  = (abs_diag2 <= HEAD_HALF_W_DIAG) && (abs_dx <= HEAD_R);
  wire in_head = in_head_h || in_head_v || in_head_diag1 || in_head_diag2;

  // Flower colour palette (RGB222), warm tones only so they read clearly
  // against the blue sky / green grass / white background.
  reg [1:0] pal_r, pal_g, pal_b;
  always @(*) begin
    case (cur_col)
      3'd0: {pal_r, pal_g, pal_b} = {2'd3, 2'd0, 2'd0}; // red
      3'd1: {pal_r, pal_g, pal_b} = {2'd3, 2'd1, 2'd0}; // orange
      3'd2: {pal_r, pal_g, pal_b} = {2'd3, 2'd3, 2'd0}; // yellow
      3'd3: {pal_r, pal_g, pal_b} = {2'd3, 2'd2, 2'd1}; // salmon
      3'd4: {pal_r, pal_g, pal_b} = {2'd3, 2'd0, 2'd2}; // pink
      3'd5: {pal_r, pal_g, pal_b} = {2'd3, 2'd0, 2'd3}; // magenta
      3'd6: {pal_r, pal_g, pal_b} = {2'd1, 2'd0, 2'd3}; // purple
      3'd7: {pal_r, pal_g, pal_b} = {2'd3, 2'd1, 2'd1}; // coral
    endcase
  end

  localparam [1:0] WHITE_R = 2'b11, WHITE_G = 2'b11, WHITE_B = 2'b11;
  localparam [1:0] SKY_R   = 2'b00, SKY_G   = 2'b00, SKY_B   = 2'b11;
  localparam [1:0] GRASS_R = 2'b00, GRASS_G = 2'b11, GRASS_B = 2'b00;

  reg [1:0] R, G, B;
  always @(*) begin
    if (vpos < SKY_Y)
      {R, G, B} = {SKY_R, SKY_G, SKY_B};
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
