`timescale 1ns / 1ps
`include "game_types.vh"

module drawcon(
    input clk,
    input [10:0] curr_x, curr_y,
    input [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus,
    output [3:0] draw_r, draw_g, draw_b
    );

    reg [`OBJECT_WIDTH-1:0] objects [0:`BLOCK_NUM-1];

    integer i, g;
    integer local_x, local_y;

    //Unpack objects
    always @* begin
        for (g = 0; g < `BLOCK_NUM; g = g+1) begin
            objects[g] = objects_bus[g*`OBJECT_WIDTH +: `OBJECT_WIDTH];
        end
    end

    //Sprite wires
    //Plane
    reg [13:0] plane_address [0:1];
    wire [11:0] plane_colour [0:1];

    //Background
    reg [16:0] background_address;
    wire [11:0] background_colour;

    //Bullets
    reg [11:0] bullet_address;
    wire [11:0] bullet_colour;

    //Sprite Initialisation

    //PlAYER 1
    plane_rom plane_rom_inst (
        .clka(clk),
        .addra(plane_address[0]),
        .douta(plane_colour[0])
    );
    
    //PlAYER 2
    plane_rom plane_rom_inst2 (
        .clka(clk),
        .addra(plane_address[1]),
        .douta(plane_colour[1])
    );

    //Background
    background_rom background_rom_inst (
        .clka(clk),
        .addra(background_address),
        .douta(background_colour)
    );

    //Bullet
    bullet_rom bullet_rom_inst (
        .clka(clk),
        .addra(bullet_address),
        .douta(bullet_colour)
    );

    //Function Block - returns true if curr_x and curr_y
    //are currently inside a defined block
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

    //Iterates through each coordinate
    //If block = true, pass the colour of that object to the VGA controller
    always @* begin

        //Initialise background and sprite addresses
        plane_address[0] = 14'd0;
        plane_address[1] = 14'd0;
        bullet_address = 12'd0;
        local_x = 0;
        local_y = 0;
        background_address = (curr_y / 4) * 360 + (curr_x / 4);

        colour = background_colour;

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

                    //Obstacle / Rectangle
                    4'd0: begin
                        colour = objects[i][`OBJ_COLOUR];
                    end

                    //Plane
                    4'd1: begin
                        
                    //Calculate coordinates relative to the centre
                    local_x = curr_x - objects[i][`OBJ_X] - 50;
                    local_y = curr_y - objects[i][`OBJ_Y] - 50;
                        
                    case (objects[i][`OBJ_ANGLE])
            
                    //0 degrees
                    2'd0: plane_address[i] =
                        (local_y + 50) * 100 + (local_x + 50);
            
                    //90 degrees
                    2'd1: plane_address[i] =
                        (49 - local_x) * 100 + (local_y + 50);
            
                    //180 degrees
                    2'd2: plane_address[i] =
                        (49 - local_y) * 100 + (49 - local_x);
            
                    //270 degrees
                    2'd3: plane_address[i] =
                        (local_x + 50) * 100 + (49 - local_y);
                endcase   
                    if (plane_colour[i] != 12'h000) begin
                     colour = plane_colour[i];
                    end
                
                
                    end

                    //Bullet
                    4'd2: begin
                        
                         local_x = curr_x - objects[i][`OBJ_X];
                         local_y = curr_y - objects[i][`OBJ_Y];
                        
                         case (objects[i][`OBJ_ANGLE])

                        //0 degrees
                        2'd0: bullet_address =
                            local_y * 57 + local_x;
                
                        //90 degrees
                        2'd1: bullet_address =
                            (38 - local_x) * 57 + local_y;
                
                        //180 degrees
                        2'd2: bullet_address =
                            (38 - local_y) * 57 + (56 - local_x);
                
                        //270 degrees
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
    end

    //Pass colour to VGA
    assign {draw_r, draw_g, draw_b} = colour;

endmodule