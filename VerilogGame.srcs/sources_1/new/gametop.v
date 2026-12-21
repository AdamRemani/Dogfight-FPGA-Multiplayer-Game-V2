`timescale 1ns / 1ps
`include "game_types.vh"

module gametop(
    //Game top inputs are FPGA pins
    input clk,
    input rst,

    //Game top outputs are sent to FPGA pins
    output [3:0] pix_r, pix_g, pix_b,
    output hsync,
    output vsync,

    input PS2_CLK,
    input PS2_DATA
    );

    wire [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus;

    //Internal Wires
    wire pixclk;
    wire frame_tick;
    wire [3:0] draw_r, draw_g, draw_b;
    wire [10:0] curr_x, curr_y;
    wire [4:0] player_1_keys, player_2_keys, player_3_keys;
    wire pause_key;
    wire [7:0] player_1_score, player_2_score, player_3_score;
    wire [5:0] remaining_seconds;
    wire [2:0] winner;
    wire [1:0] game_state;
    wire menu_selection;

    game_logic game_logic_inst(
        .clk(pixclk),
        .rst(rst),
        .frame_tick(frame_tick),
        .player_1_keys(player_1_keys),
        .player_2_keys(player_2_keys),
        .player_3_keys(player_3_keys),
        .pause_key(pause_key),
        .objects_bus(objects_bus),
        .player_1_score(player_1_score),
        .player_2_score(player_2_score),
        .player_3_score(player_3_score),
        .remaining_seconds(remaining_seconds),
        .winner(winner),
        .game_state(game_state),
        .menu_selection(menu_selection)
    );

    //106.4MHz clock
    clk_wiz_0 inst(
        .clk_out1(pixclk),
        .clk_in1(clk)
    );

    vga vga_inst(
        .clk(pixclk),
        .rst(rst),
        .draw_r(draw_r),
        .draw_g(draw_g),
        .draw_b(draw_b),
        .pix_r(pix_r),
        .pix_g(pix_g),
        .pix_b(pix_b),
        .hsync(hsync),
        .vsync(vsync),
        .curr_x(curr_x),
        .curr_y(curr_y),
        .frame_tick(frame_tick)
    );

    drawcon drawcon_inst(
        .clk(pixclk),
        .curr_x(curr_x),
        .curr_y(curr_y),
        .draw_r(draw_r),
        .draw_g(draw_g),
        .draw_b(draw_b),
        .objects_bus(objects_bus),
        .player_1_score(player_1_score),
        .player_2_score(player_2_score),
        .player_3_score(player_3_score),
        .remaining_seconds(remaining_seconds),
        .winner(winner),
        .game_state(game_state),
        .menu_selection(menu_selection)
        
    );

    keyboard keyboard_inst(
        .clk(pixclk),
        .rst(rst),
        .PS2_CLK(PS2_CLK),
        .PS2_DATA(PS2_DATA),
        .player_1_keys(player_1_keys),
        .player_2_keys(player_2_keys),
        .player_3_keys(player_3_keys),
        .pause_key(pause_key)
    );

endmodule
