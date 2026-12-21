`timescale 1ns / 1ps
`include "game_types.vh"

module sprite_renderer(
    input clk,
    input [10:0] curr_x, curr_y,
    input [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus,

    output reg [11:0] sprite_colour,
    output reg sprite_visible
);

    // Original sprite dimensions
    localparam plane_width = 11'd100;
    localparam plane_height = 11'd100;
    localparam bullet_width = 11'd57;
    localparam bullet_height = 11'd39;
    localparam balloon_width = 11'd29;

    // Game objects
    reg [`OBJECT_WIDTH-1:0] objects [0:`BLOCK_NUM-1];

    integer i, g;
    reg [10:0] local_x, local_y;

    // Unpack objects from the game logic bus
    always @* begin
        for (g = 0; g < `BLOCK_NUM; g = g+1) begin
            objects[g] = objects_bus[g*`OBJECT_WIDTH +: `OBJECT_WIDTH];
        end
    end

    // Plane ROM signals
    reg [13:0] plane_address [0:2];
    wire [11:0] plane_colour [0:2];

    // Explosion ROM signals: 64x64 pixels, 12-bit RGB.
    // Independent read addresses allow overlapping aircraft explosions.
    reg [11:0] explosion_address [0:2];
    wire [11:0] explosion_colour [0:2];
    reg [11:0] explosion_pixel;

    // All balloon pops share one additional ROM read port: their fixed lanes
    // are far enough apart for even the largest pop to never overlap another.
    reg [11:0] balloon_pop_address;
    wire [11:0] balloon_pop_colour;

    // Bullet ROM signals
    reg [11:0] bullet_address;
    wire [11:0] bullet_colour;

    // Balloon ROM signals. 29 * 64 = 1856 pixels, requiring 11 address bits.
    reg [10:0] blue_balloon_address, gold_balloon_address;
    wire [11:0] blue_balloon_colour, gold_balloon_colour;


    // Player 1 sprite ROM
    plane_rom plane_rom_inst (
        .clka(clk),
        .addra(plane_address[0]),
        .douta(plane_colour[0])
    );

    // Player 2 sprite ROM
    plane_rom plane_rom_inst2 (
        .clka(clk),
        .addra(plane_address[1]),
        .douta(plane_colour[1])
    );

    // Player 3 sprite ROM (same generated IP, independent address and output).
    plane_rom plane_rom_inst3 (
        .clka(clk),
        .addra(plane_address[2]),
        .douta(plane_colour[2])
    );

    // Same generated explosion ROM IP, one read instance per aircraft.
    genvar e;
    generate
        for (e = 0; e < 3; e = e+1) begin : explosion_roms
            explosion_rom explosion_rom_inst (
                .clka(clk),
                .addra(explosion_address[e]),
                .douta(explosion_colour[e])
            );
        end
    endgenerate

    // Reuse the same explosion IP for balloon pops; no additional COE needed.
    explosion_rom balloon_pop_rom_inst (
        .clka(clk),
        .addra(balloon_pop_address),
        .douta(balloon_pop_colour)
    );

    // Bullet sprite ROM
    bullet_rom bullet_rom_inst (
        .clka(clk),
        .addra(bullet_address),
        .douta(bullet_colour)
    );


    // One blue ROM is shared by all four blue balloons, because their
    // horizontal lanes never overlap. The rare gold balloon has its own ROM.
    blue_balloon_rom blue_balloon_rom_inst (
        .clka(clk),
        .addra(blue_balloon_address),
        .douta(blue_balloon_colour)
    );

    gold_balloon_rom gold_balloon_rom_inst (
        .clka(clk),
        .addra(gold_balloon_address),
        .douta(gold_balloon_colour)
    );

    // Returns true if the current pixel is inside an object
    function block;

        input [10:0] x, y;
        input [10:0] blk_x, blk_y;
        input [10:0] blk_width, blk_height;

        begin
            block = ((x < blk_x + blk_width) &&
                     (x >= blk_x) &&
                     (y < blk_y + blk_height) &&
                     (y >= blk_y));
        end

    endfunction


    // Calculate the ROM address of a rotated sprite
    // Width and height are the original sprite dimensions
    function [13:0] sprite_address;

        input [10:0] x, y;
        input [10:0] width, height;
        input [1:0] angle;

        begin
            case (angle)

                // 0 degrees
                2'd0: sprite_address =
                    y * width + x;

                // 90 degrees
                2'd1: sprite_address =
                    (height - 1 - x) * width + y;

                // 180 degrees
                2'd2: sprite_address =
                    (height - 1 - y) * width + (width - 1 - x);

                // 270 degrees
                2'd3: sprite_address =
                    x * width + (width - 1 - y);

                default: sprite_address = 14'd0;

            endcase
        end

    endfunction


    // Fade the three RGB channels independently for either explosion type.
    function [11:0] explosion_fade;
        input [11:0] colour;
        input [1:0] stage;
        begin
            case (stage)
                2'd2: explosion_fade = {
                    1'b0, colour[11:9],
                    1'b0, colour[7:5],
                    1'b0, colour[3:1]
                };
                2'd3: explosion_fade = {
                    2'b00, colour[11:10],
                    2'b00, colour[7:6],
                    2'b00, colour[3:2]
                };
                default: explosion_fade = colour;
            endcase
        end
    endfunction

    // Sprite rendering
    always @* begin

        // Initialise ROM addresses
        plane_address[0] = 14'd0;
        plane_address[1] = 14'd0;
        plane_address[2] = 14'd0;
        explosion_address[0] = 12'd0;
        explosion_address[1] = 12'd0;
        explosion_address[2] = 12'd0;
        explosion_pixel = 12'h000;
        balloon_pop_address = 12'd0;
        bullet_address = 12'd0;
        blue_balloon_address = 11'd0;
        gold_balloon_address = 11'd0;

        local_x = 11'd0;
        local_y = 11'd0;

        // Default: no visible sprite at the current pixel
        sprite_colour = 12'h000;
        sprite_visible = 1'b0;


        // Iterate through all game objects
        for (i = 0; i < `BLOCK_NUM; i = i+1) begin

            // Check whether the object is active and contains
            // the current pixel
            if (objects[i][`OBJ_ACTIVE] &&
                block(
                    curr_x,
                    curr_y,
                    objects[i][`OBJ_X],
                    objects[i][`OBJ_Y],
                    objects[i][`OBJ_WIDTH],
                    objects[i][`OBJ_HEIGHT]
                )) begin

                // Coordinates relative to the object's top-left
                local_x = curr_x - objects[i][`OBJ_X];
                local_y = curr_y - objects[i][`OBJ_Y];

                case (objects[i][`OBJ_SPRITE_ID])

                    // Rectangle
                    4'd0: begin

                        sprite_colour = objects[i][`OBJ_COLOUR];
                        sprite_visible = 1'b1;

                    end

                    // Plane
                    4'd1: begin

                        // Aircraft occupy object slots 0, 1 and 2
                        if (i < 3) begin

                            plane_address[i] = sprite_address(
                                local_x,
                                local_y,
                                plane_width,
                                plane_height,
                                objects[i][`OBJ_ANGLE]
                            );

                            // Black pixels are transparent
                            if (plane_colour[i] != 12'h000) begin

                                sprite_colour = plane_colour[i];
                                sprite_visible = 1'b1;

                            end
                        end
                    end

                    // Bullet
                    4'd2: begin

                        bullet_address = sprite_address(
                            local_x,
                            local_y,
                            bullet_width,
                            bullet_height,
                            objects[i][`OBJ_ANGLE]
                        );

                        // Black pixels are transparent
                        if (bullet_colour != 12'h000) begin

                            sprite_colour = bullet_colour;
                            sprite_visible = 1'b1;

                        end
                    end

                    // Blue balloon (29x64, always upright)
                    4'd3: begin
                        blue_balloon_address = local_y * balloon_width + local_x;

                        if (blue_balloon_colour != 12'h000) begin
                            sprite_colour = blue_balloon_colour;
                            sprite_visible = 1'b1;
                        end
                    end

                    // Gold balloon (29x64, always upright)
                    4'd4: begin
                        gold_balloon_address = local_y * balloon_width + local_x;

                        if (gold_balloon_colour != 12'h000) begin
                            sprite_colour = gold_balloon_colour;
                            sprite_visible = 1'b1;
                        end
                    end

                    // Aircraft explosion: the angle field encodes the stage.
                    4'd5: begin
                        if (i < 3) begin
                            // A 64x64 image uses six address bits per axis.
                            // At half size, sample every second source pixel
                            // using shifts (append a zero bit to each axis).
                            case (objects[i][`OBJ_ANGLE])
                                2'd0, 2'd3: explosion_address[i] =
                                    {local_y[4:0], 1'b0, local_x[4:0], 1'b0};
                                default: explosion_address[i] =
                                    {local_y[5:0], local_x[5:0]};
                            endcase

                            explosion_pixel = explosion_fade(
                                explosion_colour[i], objects[i][`OBJ_ANGLE]
                            );

                            if (explosion_pixel != 12'h000) begin
                                sprite_colour = explosion_pixel;
                                sprite_visible = 1'b1;
                            end
                        end
                    end

                    // Balloon pop: the same 64x64 artwork at 16x16 or 32x32.
                    4'd6: begin
                        // Sample every fourth or second pixel using bit shifts.
                        case (objects[i][`OBJ_ANGLE])
                            2'd0, 2'd3: balloon_pop_address =
                                {local_y[3:0], 2'b00, local_x[3:0], 2'b00};
                            default: balloon_pop_address =
                                {local_y[4:0], 1'b0, local_x[4:0], 1'b0};
                        endcase

                        explosion_pixel = explosion_fade(
                            balloon_pop_colour, objects[i][`OBJ_ANGLE]
                        );

                        if (explosion_pixel != 12'h000) begin
                            sprite_colour = explosion_pixel;
                            sprite_visible = 1'b1;
                        end
                    end

                    default: begin
                    end

                endcase
            end
        end
    end

endmodule
