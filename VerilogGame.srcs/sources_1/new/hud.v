`timescale 1ns / 1ps

module hud(
    input clk,
    input [10:0] curr_x, curr_y,

    input [7:0] player_1_score,
    input [7:0] player_2_score,
    input [5:0] remaining_seconds,
    input [1:0] winner,

    output [11:0] hud_colour,
    output hud_visible
);

    // HUD parameters
    localparam hud_height = 11'd100;
    localparam background_colour = 12'h123;
    localparam text_colour = 12'hFFF;

    // Text renderer signal
    wire text_pixel;

    // Render player text
    text_renderer #(
        .text_length(8),
        .text_scale(4)
    ) text_renderer_inst (
        .clk(clk),
        .curr_x(curr_x),
        .curr_y(curr_y),

        .text_x(11'd20),
        .text_y(11'd20),
        .message("PLAYER 1"),

        .pixel_on(text_pixel)
    );

    // Determine whether the current pixel is inside the HUD
    assign hud_visible = (curr_y < hud_height);

    // Draw text over the HUD background
    assign hud_colour = text_pixel ?
                        text_colour : background_colour;

endmodule