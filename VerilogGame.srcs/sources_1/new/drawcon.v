`timescale 1ns / 1ps
`include "game_types.vh"

module drawcon(
    input clk,
    input [10:0] curr_x, curr_y,
    input [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus,

    input [7:0] player_1_score,
    input [7:0] player_2_score,
    input [5:0] remaining_seconds,
    input [1:0] winner,

    output [3:0] draw_r, draw_g, draw_b
);

    // Background signals
    wire [16:0] background_address;
    wire [11:0] background_colour;

    // Sprite renderer signals
    wire [11:0] sprite_colour;
    wire sprite_visible;

    // HUD signals
    wire [11:0] hud_colour;
    wire hud_visible;

    // Final pixel colour
    reg [11:0] colour;


    // Calculate background ROM address at 4x scale
    assign background_address =
        (curr_y / 4) * 360 + (curr_x / 4);


    // Background ROM
    background_rom background_rom_inst (
        .clka(clk),
        .addra(background_address),
        .douta(background_colour)
    );


    // Render game objects
    sprite_renderer sprite_renderer_inst (
        .clk(clk),
        .curr_x(curr_x),
        .curr_y(curr_y),
        .objects_bus(objects_bus),

        .sprite_colour(sprite_colour),
        .sprite_visible(sprite_visible)
    );


    // Render HUD
    hud hud_inst (
        .clk(clk),
        .curr_x(curr_x),
        .curr_y(curr_y),

        .player_1_score(player_1_score),
        .player_2_score(player_2_score),
        .remaining_seconds(remaining_seconds),
        .winner(winner),

        .hud_colour(hud_colour),
        .hud_visible(hud_visible)
    );


    // Combine rendering layers in order of priority
    always @* begin

        // Background
        colour = background_colour;

        // Game objects
        if (sprite_visible)
            colour = sprite_colour;

        // HUD
        if (hud_visible)
            colour = hud_colour;

    end


    // Pass final pixel colour to VGA
    assign {draw_r, draw_g, draw_b} = colour;

endmodule