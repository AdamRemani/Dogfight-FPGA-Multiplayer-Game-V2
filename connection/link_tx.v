`timescale 1ns / 1ps

module link_tx #(
    parameter NIBBLES = 4,         // payload width = 4*NIBBLES bits
    parameter HALF    = 500,       // sys clocks per half bit period (100 kHz at 100 MHz)
    parameter GAP     = 100000     // idle sys clocks between frames (1 ms)
)(
    input                       clk,
    input                       rst,        // active low, same as your keyboard
    input  [4*NIBBLES-1:0]      payload,
    output reg                  tx_clk,
    output reg                  tx_data
);
    localparam FRAME_W = 4*NIBBLES + 4;

    function [3:0] fold(input [4*NIBBLES-1:0] d);
        integer i;
        begin
            fold = 4'h0;
            for (i = 0; i < NIBBLES; i = i + 1)
                fold = fold ^ d[4*i +: 4];
        end
    endfunction

    wire [FRAME_W-1:0] frame = {payload, ~fold(payload)};

    reg [FRAME_W-1:0] shreg;
    reg [7:0]         bits_left;
    reg [31:0]        cnt;
    reg               sending;

    always @(posedge clk) begin
        if (!rst) begin
            tx_clk    <= 1'b0;
            tx_data   <= 1'b0;
            sending   <= 1'b0;
            cnt       <= 0;
            bits_left <= 0;
            shreg     <= 0;
        end
        else if (!sending) begin
            tx_clk <= 1'b0;
            if (cnt == GAP-1) begin
                cnt       <= 0;
                tx_data   <= frame[FRAME_W-1];     // first bit on the wire before first clock edge
                shreg     <= frame << 1;
                bits_left <= FRAME_W;
                sending   <= 1'b1;
            end
            else cnt <= cnt + 1;
        end
        else begin
            if (cnt == HALF-1) begin                // data has been stable for HALF cycles
                tx_clk <= 1'b1;                     // rising edge: receiver samples here
                cnt    <= cnt + 1;
            end
            else if (cnt == 2*HALF-1) begin         // falling edge: move on to the next bit
                tx_clk <= 1'b0;
                cnt    <= 0;
                if (bits_left == 1) begin
                    sending <= 1'b0;
                    tx_data <= 1'b0;
                end
                else begin
                    tx_data   <= shreg[FRAME_W-1];
                    shreg     <= shreg << 1;
                    bits_left <= bits_left - 1;
                end
            end
            else cnt <= cnt + 1;
        end
    end
endmodule
