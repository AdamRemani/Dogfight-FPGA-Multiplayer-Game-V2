`timescale 1ns / 1ps
`include "game_types.vh"

module drawcon(
    input clk,
    input [10:0] curr_x, curr_y,
    input [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus,
    input [7:0] player_1_score,
    input [7:0] player_2_score,
    input [7:0] player_3_score,
    input [5:0] remaining_seconds,
    input [2:0] winner,
    input [1:0] game_state,
    input menu_selection,
    output [3:0] draw_r, draw_g, draw_b
);

    wire [16:0] background_address;
    wire [11:0] background_colour;
    wire [11:0] sprite_colour;
    wire sprite_visible;
    wire [11:0] hud_colour;
    wire hud_visible;
    reg [11:0] colour;

    // Background ROM at 4x scale.
    assign background_address = (curr_y / 4) * 360 + (curr_x / 4);

    background_rom background_rom_inst (
        .clka(clk),
        .addra(background_address),
        .douta(background_colour)
    );

    sprite_renderer sprite_renderer_inst (
        .clk(clk),
        .curr_x(curr_x),
        .curr_y(curr_y),
        .objects_bus(objects_bus),
        .sprite_colour(sprite_colour),
        .sprite_visible(sprite_visible)
    );

    hud hud_inst (
        .clk(clk),
        .curr_x(curr_x),
        .curr_y(curr_y),
        .player_1_score(player_1_score),
        .player_2_score(player_2_score),
        .player_3_score(player_3_score),
        .remaining_seconds(remaining_seconds),
        .winner(winner),
        .game_state(game_state),
        .menu_selection(menu_selection),
        .hud_colour(hud_colour),
        .hud_visible(hud_visible)
    );

    // Combine layers; the HUD covers the full screen outside gameplay.
    always @* begin
        colour = background_colour;
        if (sprite_visible)
            colour = sprite_colour;
        if (hud_visible)
            colour = hud_colour;
    end

    assign {draw_r, draw_g, draw_b} = colour;
endmodule
