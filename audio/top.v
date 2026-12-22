`timescale 1ns / 1ps
module voice(
    input        clk,
    input        start,        // 1-clk pulse: play this note
    input  [4:0] note,         // 0 = C3 ... 11 = B3, 12 = C4 ... 23 = B4
    input  [1:0] bend,         // 01 = up, 10 = down, 00/11 = flat
    input  [3:0] length,       // duration in 100 ms units (0 = nothing)
    output       busy,         // high while a note is playing
    output [5:0] raw          // raw 6 bit output, this is combined with others for concurrent sounds
);

reg [15:0] inc [0:31];
initial $readmemh("notes.mem", inc);
// ----------------------------------------------------------------- timer ---
wire        playing;
wire [31:0] ticks_played;
wire [31:0] ticks_total;

wire start_ok = start & ~playing;          // ignore requests while busy
assign busy   = playing;

note_timer timer_inst(
    .clk(clk),
    .start(start_ok),
    .length_units({1'b0, length}),
    .playing(playing),
    .ticks_played(ticks_played),
    .ticks_total(ticks_total)
);

// Latch the request so the caller may change its inputs straight afterwards.
reg [31:0] base_l = 0;
reg [1:0]  bend_l = 0;
always @(posedge clk) if (start_ok) begin
    base_l <= inc[note];
    bend_l <= (bend == 2'b11) ? 2'b00 : bend;
end

// ------------------------------------------------------------ pitch bend ---
localparam [31:0] WINDOW     = 32'd5_000_000;  // 50 ms at 100 MHz
localparam        BEND_SHIFT = 3;              // ~12-15 % bend at the very end

wire [31:0] remaining = ticks_total - ticks_played;
wire        in_window = playing && (remaining < WINDOW);
wire [31:0] elapsed_w = WINDOW - remaining;
wire [7:0]  frac      = elapsed_w[22:15];      // 0 .. ~152
wire [31:0] delta     = ((base_l >> BEND_SHIFT) * frac) >> 7;

reg [31:0] phase_inc_cur = 0;
always @(posedge clk) begin
    if      (in_window && bend_l[0]) phase_inc_cur <= base_l + delta;
    else if (in_window && bend_l[1]) phase_inc_cur <= base_l - delta;
    else                             phase_inc_cur <= base_l;
end

// ------------------------------------------------------ phase accumulator ---
reg [31:0] phase = 0;
always @(posedge clk) phase <= playing ? (phase + phase_inc_cur) : 32'd0;

// ------------------------------------------------------------- sine table ---
reg [7:0] sine_rom [0:255];
initial $readmemh("sine.mem", sine_rom);

reg [7:0] sample;
always @(posedge clk) sample <= sine_rom[phase[31:24]];
assign raw = playing ? sample[7:2] : 6'd32;       // output raw if playing, otherwise output 32 (middle of 0 to 63)

endmodule
