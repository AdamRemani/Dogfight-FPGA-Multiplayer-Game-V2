`timescale 1ns / 1ps

module link_rx #(
    parameter NIBBLES       = 4,
    parameter TIMEOUT       = 2000,     // > one bit period (2*HALF), < GAP
    parameter ALIVE_TIMEOUT = 500000    // 5 ms without a good frame -> not alive
)(
    input                        clk,
    input                        rst,       // active low
    input                        rx_clk,    // raw from the pin
    input                        rx_data,   // raw from the pin
    output reg [4*NIBBLES-1:0]   payload,   // last good payload (holds its value)
    output reg                   valid,     // 1-cycle pulse on each good frame
    output                       alive      // frames are arriving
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

    reg [2:0]         clk_s;
    reg [1:0]         dat_s;
    reg [FRAME_W-1:0] shreg;
    reg [7:0]         bit_cnt;
    reg [15:0]        idle_cnt;
    reg [23:0]        alive_cnt;

    assign alive = (alive_cnt < ALIVE_TIMEOUT);

    always @(posedge clk) begin
        if (!rst) begin
            clk_s     <= 3'b000;
            dat_s     <= 2'b00;
            shreg     <= 0;
            bit_cnt   <= 0;
            idle_cnt  <= TIMEOUT + 1;           // start "past" the timeout so nothing is evaluated
            alive_cnt <= 24'hFFFFFF;
            payload   <= 0;
            valid     <= 1'b0;
        end
        else begin
            // 2-flop synchronisers, plus one more stage on the clock for edge detection
            clk_s <= {clk_s[1:0], rx_clk};
            dat_s <= {dat_s[0],   rx_data};
            valid <= 1'b0;

            if (alive_cnt != 24'hFFFFFF) alive_cnt <= alive_cnt + 1;

            if (clk_s[2:1] == 2'b01) begin                 // rising edge of received clock
                idle_cnt <= 0;
                shreg    <= {shreg[FRAME_W-2:0], dat_s[1]};
                if (bit_cnt != 8'hFF) bit_cnt <= bit_cnt + 1;
            end
            else if (idle_cnt == TIMEOUT) begin            // frame has ended: check it once
                if (bit_cnt == FRAME_W &&
                    shreg[3:0] == ~fold(shreg[FRAME_W-1:4])) begin
                    payload   <= shreg[FRAME_W-1:4];
                    valid     <= 1'b1;
                    alive_cnt <= 0;
                end
                bit_cnt  <= 0;                             // always restart for the next frame
                idle_cnt <= idle_cnt + 1;
            end
            else if (idle_cnt < TIMEOUT)
                idle_cnt <= idle_cnt + 1;
        end
    end
endmodule
