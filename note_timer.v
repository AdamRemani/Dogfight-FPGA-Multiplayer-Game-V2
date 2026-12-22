`timescale 1ns / 1ps

// Counts clock ticks while a note is playing. start loads a new note.
module note_timer #(
    parameter TICKS_PER_UNIT = 10_000_000     // 100 ms at 100 MHz
)(
    input         clk,
    input         start,
    input  [4:0]  length_units,
    output reg    playing       = 1'b0,
    output reg [31:0] ticks_played = 32'd0,
    output reg [31:0] ticks_total  = 32'd0
);
 
always @(posedge clk) begin
    if (start) begin                           // (re)trigger
        ticks_total  <= length_units * TICKS_PER_UNIT;
        ticks_played <= 32'd0;
        playing      <= (length_units != 5'd0);
    end else if (playing) begin
        if (ticks_played + 1 >= ticks_total)
            playing <= 1'b0;                   // note finished
        ticks_played <= ticks_played + 1;
    end
end
 
endmodule
