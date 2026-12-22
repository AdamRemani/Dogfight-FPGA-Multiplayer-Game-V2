`timescale 1ns / 1ps

module keyboard_connectivity(
    input        clk,
    input        rst,
    input        sw0,
    input        PS2_CLK,
    input        PS2_DATA,
    inout  [4:1] JA,
    inout  [4:1] JD,
    output reg [15:0] LED
);

    // --------------------------------
    // Internal signals
    // --------------------------------

    wire [4:0] player_1_keys;
    wire [4:0] player_2_keys;
    wire [3:0] nav_keys;
    wire [1:0] status_switches;
    assign status_switches = 2'b00;
    assign nav_keys = 4'b0000;

    wire tx_clk, tx_data;
    wire rx_clk_raw, rx_data_raw;

    wire [15:0] rx_payload;
    wire [15:0] tx_payload = {player_1_keys, player_2_keys, nav_keys, status_switches};

    wire rx_valid, rx_alive;

    // Both modules always running
    wire tx_rst = rst; //1'b1; //
    wire rx_rst = rst; //1'b1; //

    // --------------------------------
    // Pmod connections
    // --------------------------------
    // Board A (sw0=1): TX on JA[1:2], RX on JA[3:4]
    // Board B (sw0=0): TX on JD[3:4], RX on JD[1:2]
    assign JA[1] = sw0 ? tx_clk  : 1'bz;
    assign JA[2] = sw0 ? tx_data : 1'bz;
    assign JA[3] = 1'bz;
    assign JA[4] = 1'bz;

    assign JD[1] = 1'bz;
    assign JD[2] = 1'bz;
    assign JD[3] = sw0 ? 1'bz : tx_clk;
    assign JD[4] = sw0 ? 1'bz : tx_data;

    assign rx_clk_raw  = sw0 ? JA[3] : JD[1];
    assign rx_data_raw = sw0 ? JA[4] : JD[2];

    // --------------------------------
    // Keyboard
    // --------------------------------
    keyboard keyboard_inst (
        .clk(clk),
        .rst(rst),
        .PS2_CLK(PS2_CLK),
        .PS2_DATA(PS2_DATA),
        .player_1_keys(player_1_keys),
        .player_2_keys(player_2_keys)
//        .nav_keys(nav_keys) ##not yet implemented
    );

    // --------------------------------
    // Transmitter
    // --------------------------------
    link_tx #(.NIBBLES(4)) tx (
        .clk(clk),
        .rst(tx_rst),
        .payload(tx_payload), 
        // payload construction: [5 player 1 bits, 5 player 2 bits, 4 nav bits, 2 switch bits]
        .tx_clk(tx_clk),
        .tx_data(tx_data)
    );

    // --------------------------------
    // Receiver
    // --------------------------------
    link_rx #(.NIBBLES(4)) rx (
        .clk(clk),
        .rst(rx_rst),
        .rx_clk(rx_clk_raw),
        .rx_data(rx_data_raw),
        .payload(rx_payload),
        .valid(rx_valid),
        .alive(rx_alive)
    );

    // --------------------------------
    // LEDs
    // --------------------------------
    integer i;
    always @(*) begin
        for (i = 15; i > 1; i = i - 1) begin
            LED[i] = rx_payload[i];
        end
        
    LED[0] = rx_alive;
    LED[1] = rx_alive;
    end


endmodule
