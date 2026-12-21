`timescale 1ns / 1ps

module hud(
    input clk,
    input [10:0] curr_x, curr_y,

    input [7:0] player_1_score,
    input [7:0] player_2_score,
    input [7:0] player_3_score,
    input [5:0] remaining_seconds,
    input [2:0] winner,
    input [1:0] game_state,
    input menu_selection,

    output [11:0] hud_colour,
    output hud_visible
);

    // Info bar: 100 pixels in the assigned Group A colour.
    // Gameplay HUD: a separate 64-pixel bar below the Info bar.
    localparam info_height = 11'd100;
    localparam hud_height = 11'd64;
    localparam total_height = info_height + hud_height;
    localparam info_colour = 12'hF00;
    localparam background_colour = 12'h123;
    localparam text_colour = 12'hFFF;
    localparam text_length = 40;
    localparam text_scale = 4;

    localparam MENU = 2'd0;
    localparam PLAYING = 2'd1;
    localparam RESULTS = 2'd2;
    localparam PAUSED = 2'd3;
    localparam selected_colour = 12'hFF0;

    wire text_pixel;
    wire [23:0] player_1_digits, player_2_digits, player_3_digits, timer_digits;

    // Convert an unsigned 8-bit number into three ASCII digits.
    function [23:0] decimal_ascii;
        input [7:0] value;
        reg [7:0] hundreds, tens, units;
        begin
            hundreds = 8'h30 + (value / 100);
            tens = 8'h30 + ((value / 10) % 10);
            units = 8'h30 + (value % 10);
            decimal_ascii = {hundreds, tens, units};
        end
    endfunction

    // Reuse the same conversion for all three scores and the timer.
    assign player_1_digits = decimal_ascii(player_1_score);
    assign player_2_digits = decimal_ascii(player_2_score);
    assign player_3_digits = decimal_ascii(player_3_score);
    assign timer_digits = decimal_ascii({2'b00, remaining_seconds});

    // All three text rows share a fixed-width message and one font ROM.
    wire [text_length*8-1:0] title_message, id_message;
    wire [text_length*8-1:0] score_message;
    reg [text_length*8-1:0] message;
    reg [10:0] text_y;
    reg [11:0] current_text_colour;
    wire title_row, info_row;

    // Centred game name and group members' student IDs.
    assign title_message = {
        {16{8'h20}}, "DOGFIGHT", {16{8'h20}}
    };
    assign id_message = {
        {6{8'h20}},
        "5725210", "   ", "5705975", "   ", "5720828",
        {7{8'h20}}
    };

    // Short player labels keep all three scores and the timer within 40 characters.
    // 1 + 7 + 10 + 10 + 11 + 1 = 40 characters.
    assign score_message = {
        " P1: ", player_1_digits,
        "   P2: ", player_2_digits,
        "   P3: ", player_3_digits,
        "   TIME: ", timer_digits[15:0], " "
    };

    // Choose one text row at a time, retaining the single font ROM.
    assign title_row = (curr_y < 11'd50);
    assign info_row = (curr_y < info_height);

    always @* begin
        message = {text_length{8'h20}};
        text_y = 11'd0;
        current_text_colour = text_colour;

        // Required red Info bar is present in every state.
        if (title_row) begin
            message = title_message;
            text_y = 11'd9;
        end
        else if (info_row) begin
            message = id_message;
            text_y = 11'd59;
        end
        else begin
            case (game_state)
                MENU: begin
                    if (curr_y >= 11'd300 && curr_y < 11'd332) begin
                        message = "                DOGFIGHT                ";
                        text_y = 11'd300;
                    end
                    else if (curr_y >= 11'd430 && curr_y < 11'd462) begin
                        message = "                > PLAY <                ";
                        text_y = 11'd430;
                        current_text_colour = selected_colour;
                    end
                    else if (curr_y >= 11'd500 && curr_y < 11'd532) begin
                        message = "          PRESS SPACE TO START          ";
                        text_y = 11'd500;
                    end
                end

                PLAYING: begin
                    message = score_message;
                    text_y = 11'd116;
                end

                RESULTS, PAUSED: begin
                    if (curr_y >= 11'd240 && curr_y < 11'd272) begin
                        if (game_state == PAUSED)
                            message = "              GAME PAUSED               ";
                        else begin
                            case (winner)
                                3'd1: message = "             PLAYER 1 WINS              ";
                                3'd2: message = "             PLAYER 2 WINS              ";
                                3'd3: message = "             PLAYER 3 WINS              ";
                                3'd4: message = "                  DRAW                  ";
                                default: message = {text_length{8'h20}};
                            endcase
                        end
                        text_y = 11'd240;
                    end
                    else if (game_state == RESULTS &&
                             curr_y >= 11'd320 && curr_y < 11'd352) begin
                        message = {{6{8'h20}}, "P1: ", player_1_digits,
                                   "   P2: ", player_2_digits,
                                   "   P3: ", player_3_digits, {7{8'h20}}};
                        text_y = 11'd320;
                    end
                    else if (curr_y >= 11'd430 && curr_y < 11'd462) begin
                        if (game_state == PAUSED)
                            message = menu_selection ? "                 RESUME                 " : "               > RESUME <               ";
                        else
                            message = menu_selection ? "                 REPLAY                 " : "               > REPLAY <               ";
                        text_y = 11'd430;
                        if (!menu_selection)
                            current_text_colour = selected_colour;
                    end
                    else if (curr_y >= 11'd500 && curr_y < 11'd532) begin
                        message = menu_selection ? "            > BACK TO MENU <            " : "              BACK TO MENU              ";
                        text_y = 11'd500;
                        if (menu_selection)
                            current_text_colour = selected_colour;
                    end
                    else if (curr_y >= 11'd600 && curr_y < 11'd632) begin
                        message = "      W/S: SELECT   SPACE: CONFIRM      ";
                        text_y = 11'd600;
                    end
                end
                default: begin end
            endcase
        end
    end

    // Render all screens using the existing text renderer.
    text_renderer #(
        .text_length(text_length),
        .text_scale(text_scale)
    ) text_renderer_inst (
        .clk(clk),
        .curr_x(curr_x),
        .curr_y(curr_y),
        .text_x(11'd80),
        .text_y(text_y),
        .message(message),
        .pixel_on(text_pixel)
    );

    // In Menu, Pause and Results the interface covers the whole active display.
    // During gameplay only the two existing bars are drawn.
    assign hud_visible = (game_state != PLAYING) || (curr_y < total_height);
    assign hud_colour = text_pixel ? current_text_colour :
                        info_row ? info_colour : background_colour;

endmodule
