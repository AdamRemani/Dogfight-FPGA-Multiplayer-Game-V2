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

    reg [`OBJECT_WIDTH-1:0] objects [0:`BLOCK_NUM-1];

    integer i, g, t;
    integer local_x, local_y;

    // Unpack objects
    always @* begin
        for (g = 0; g < `BLOCK_NUM; g = g+1) begin
            objects[g] = objects_bus[g*`OBJECT_WIDTH +: `OBJECT_WIDTH];
        end
    end

    // Sprite wires

    // Plane
    reg [13:0] plane_address [0:1];
    wire [11:0] plane_colour [0:1];

    // Background
    reg [16:0] background_address;
    wire [11:0] background_colour;

    // Bullets
    reg [11:0] bullet_address;
    wire [11:0] bullet_colour;

    // Text
    reg [9:0] text_address;
    wire [7:0] text_data;


    // Sprite initialisation

    // Player 1
    plane_rom plane_rom_inst (
        .clka(clk),
        .addra(plane_address[0]),
        .douta(plane_colour[0])
    );

    // Player 2
    plane_rom plane_rom_inst2 (
        .clka(clk),
        .addra(plane_address[1]),
        .douta(plane_colour[1])
    );

    // Background
    background_rom background_rom_inst (
        .clka(clk),
        .addra(background_address),
        .douta(background_colour)
    );

    // Bullet
    bullet_rom bullet_rom_inst (
        .clka(clk),
        .addra(bullet_address),
        .douta(bullet_colour)
    );

    // Text
    text_rom text_rom_inst (
        .clka(clk),
        .addra(text_address),
        .douta(text_data)
    );


    // HUD parameters
    localparam hud_height = 11'd100;
    localparam hud_colour = 12'h123;


    // Text parameters
    localparam text_x = 11'd20;
    localparam text_y = 11'd20;
    localparam text_scale = 4;

    localparam text_width = 8 * text_scale;
    localparam text_height = 8 * text_scale;
    localparam text_colour = 12'hFFF;


    // Message
    localparam text_length = 8;

    wire [7:0] message [0:text_length-1];

    assign {
        message[0],
        message[1],
        message[2],
        message[3],
        message[4],
        message[5],
        message[6],
        message[7]
    } = "PLAYER 1";


    // Character row and column
    wire [2:0] text_row;
    wire [2:0] text_column;

    assign text_row = (curr_y - text_y) / text_scale;
    assign text_column = (curr_x - text_x) / text_scale;


    // Function Block - returns true if curr_x and curr_y
    // are currently inside a defined block
    function block;
        input [10:0] x, y, blk_x, blk_y, blk_width, blk_height;

        begin
            block = ((x < blk_x + blk_width) &&
                     (x >= blk_x) &&
                     (y < blk_y + blk_height) &&
                     (y >= blk_y));
        end
    endfunction


    reg [11:0] colour;


    // Iterates through each coordinate
    // If block = true, pass the colour of that object
    // to the VGA controller
    always @* begin

        // Initialise background and sprite addresses
        plane_address[0] = 14'd0;
        plane_address[1] = 14'd0;
        bullet_address = 12'd0;
        text_address = 10'd0;

        local_x = 0;
        local_y = 0;

        background_address = (curr_y / 4) * 360 + (curr_x / 4);

        // Draw background
        colour = background_colour;


        // Draw game objects
        for (i = 0; i < `BLOCK_NUM; i = i+1) begin

            if (objects[i][`OBJ_ACTIVE] &&
                block(
                    curr_x,
                    curr_y,
                    objects[i][`OBJ_X],
                    objects[i][`OBJ_Y],
                    objects[i][`OBJ_WIDTH],
                    objects[i][`OBJ_HEIGHT]
                )) begin

                case (objects[i][`OBJ_SPRITE_ID])

                    // Obstacle / Rectangle
                    4'd0: begin
                        colour = objects[i][`OBJ_COLOUR];
                    end


                    // Plane
                    4'd1: begin

                        // Calculate coordinates relative to centre
                        local_x = curr_x - objects[i][`OBJ_X] - 50;
                        local_y = curr_y - objects[i][`OBJ_Y] - 50;

                        case (objects[i][`OBJ_ANGLE])

                            // 0 degrees
                            2'd0: plane_address[i] =
                                (local_y + 50) * 100 + (local_x + 50);

                            // 90 degrees
                            2'd1: plane_address[i] =
                                (49 - local_x) * 100 + (local_y + 50);

                            // 180 degrees
                            2'd2: plane_address[i] =
                                (49 - local_y) * 100 + (49 - local_x);

                            // 270 degrees
                            2'd3: plane_address[i] =
                                (local_x + 50) * 100 + (49 - local_y);

                        endcase

                        if (plane_colour[i] != 12'h000) begin
                            colour = plane_colour[i];
                        end

                    end


                    // Bullet
                    4'd2: begin

                        local_x = curr_x - objects[i][`OBJ_X];
                        local_y = curr_y - objects[i][`OBJ_Y];

                        case (objects[i][`OBJ_ANGLE])

                            // 0 degrees
                            2'd0: bullet_address =
                                local_y * 57 + local_x;

                            // 90 degrees
                            2'd1: bullet_address =
                                (38 - local_x) * 57 + local_y;

                            // 180 degrees
                            2'd2: bullet_address =
                                (38 - local_y) * 57 + (56 - local_x);

                            // 270 degrees
                            2'd3: bullet_address =
                                local_x * 57 + (56 - local_y);

                        endcase

                        if (bullet_colour != 12'h000) begin
                            colour = bullet_colour;
                        end

                    end


                    default: begin
                    end

                endcase
            end
        end


        // Retrieve character from ROM
        for (t = 0; t < text_length; t = t+1) begin

            if (block(
                curr_x + 11'd1,
                curr_y,
                text_x + (t * text_width),
                text_y,
                text_width,
                text_height
            )) begin

                text_address = message[t] * 8 + text_row;

            end
        end


        // Draw HUD
        if (curr_y < hud_height) begin

            colour = hud_colour;

            // Draw message
            if (block(
                curr_x,
                curr_y,
                text_x,
                text_y,
                text_width * text_length,
                text_height
            )) begin

                if (text_data[text_column]) begin
                    colour = text_colour;
                end

            end
        end

    end


    // Pass colour to VGA
    assign {draw_r, draw_g, draw_b} = colour;

endmodule