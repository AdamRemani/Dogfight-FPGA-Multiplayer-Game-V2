`timescale 1ns / 1ps
`include "game_types.vh"

module game_logic(
    input clk,
    input rst,
    input frame_tick,
    input [4:0] player_1_keys,
    input [4:0] player_2_keys,
    
    output [7:0] player_1_score,
    output [7:0] player_2_score,
    output [5:0] remaining_seconds,
    output [1:0] winner,
    output reg [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus
);

    reg [`OBJECT_WIDTH-1:0] objects [0:`BLOCK_NUM-1];

    // Game parameters
    localparam player_num = 2;
    localparam speed = 11'd4;
    localparam screen_width = 11'd1440;
    localparam screen_height = 11'd900;
    localparam player_width = 11'd100;
    localparam player_height = 11'd100;
    localparam hud_height = 11'd100;
    
    localparam match_duration = 12'd3600;
    reg [11:0] match_timer;
    wire match_over;

    assign match_over = (match_timer == 12'd0);
    assign remaining_seconds = match_timer / 12'd60;
    
    assign winner = !match_over ? 2'd0 :
        (player_kills[0] > player_kills[1]) ? 2'd1 :
        (player_kills[1] > player_kills[0]) ? 2'd2 :
        2'd3; 


    // Set up bullet parameters
    localparam bullets_per_player = 5;
    localparam bullet_num = player_num * bullets_per_player;
    localparam bullet_width = 11'd57;
    localparam bullet_height = 11'd39;
    localparam bullet_speed = 11'd15;

    reg [10:0] bullet_x [0:bullet_num-1];
    reg [10:0] bullet_y [0:bullet_num-1];
    reg bullet_flipped [0:bullet_num-1];
    reg bullet_active [0:bullet_num-1];

    reg [2:0] bullet_cooldown [0:player_num-1];
    reg [7:0] player_1_respawn_cooldown;
    reg [7:0] player_2_respawn_cooldown;

    reg fired;

    // Player parameters
    
    reg [10:0] player_x [0:player_num-1];
    reg [10:0] player_y [0:player_num-1];
    reg player_flipped [0:player_num-1];
    reg [1:0] player_angle [0:player_num - 1];
    reg [1:0] bullet_angle [0:bullet_num-1];
    reg player_alive [0:player_num-1];
    reg [3:0] rotation_cooldown [0:player_num-1];

    wire [4:0] player_btn [0:player_num-1];
    assign player_btn[0] = player_1_keys;
    assign player_btn[1] = player_2_keys;

    reg [7:0] player_kills [0:player_num-1];
    assign player_1_score = player_kills[0];
    assign player_2_score = player_kills[1];

    // Loop variables
    integer i, j, g, k, p, slot;

    // Game objects
    // Combine player and bullet attributes
    always @* begin
        // Player 1 + 2
        for (j = 0; j < player_num; j = j + 1) begin
            objects[j] = {
                player_angle[j],
                player_x[j],
                player_y[j],
                player_width,
                player_height,
                12'b0100_0000_0000,
                4'd1,
                player_flipped[j],
                player_alive[j]
            };
        end

        // Bullets
        for (i = 0; i < bullet_num; i = i + 1) begin
            objects[i + player_num] = {
                bullet_angle[i],
                bullet_x[i],
                bullet_y[i],
                (bullet_angle[i][0] ? bullet_height : bullet_width),
                (bullet_angle[i][0] ? bullet_width : bullet_height),
                12'b0100_0000_0000,
                4'd2,
                bullet_flipped[i],
                bullet_active[i]
            };
        end
    end

    // Pack objects into output bus
    always @* begin
        for (g = 0; g < `BLOCK_NUM; g = g + 1) begin
            objects_bus[g*`OBJECT_WIDTH +: `OBJECT_WIDTH]
                = objects[g];
        end
    end

    // Detects collision between two objects using AABB
    function collision;

        input [`OBJECT_WIDTH-1:0] a;
        input [`OBJECT_WIDTH-1:0] b;

        integer padding_a, padding_b;

        begin
            // Only apply padding to aircraft
            padding_a = (a[`OBJ_SPRITE_ID] == 4'd1) ? 40 : 0;
            padding_b = (b[`OBJ_SPRITE_ID] == 4'd1) ? 40 : 0;

            collision = (
                (a[`OBJ_X] + a[`OBJ_WIDTH] - padding_a > b[`OBJ_X] + padding_b) &&
                (a[`OBJ_X] + padding_a < b[`OBJ_X] + b[`OBJ_WIDTH] - padding_b) &&
                (a[`OBJ_Y] + a[`OBJ_HEIGHT] - padding_a > b[`OBJ_Y] + padding_b) &&
                (a[`OBJ_Y] + padding_a < b[`OBJ_Y] + b[`OBJ_HEIGHT] - padding_b)
            );
        end
    endfunction

    // Update game state on frame_tick (60Hz)
    always @(posedge clk) begin
        if (!rst) begin
        
            match_timer <= match_duration;
        
            // Player 1
            player_x[0] <= 11'd100;
            player_y[0] <= 11'd100;
            player_flipped[0] <= 1'b0;
            player_angle[0] <= 2'd0;
            player_alive[0] <= 1'b1;
            player_1_respawn_cooldown <= 7'd0;

            // Player 2
            player_x[1] <= 11'd400;
            player_y[1] <= 11'd280;
            player_flipped[1] <= 1'b0;
            player_angle[1] <= 2'd0;
            player_alive[1] <= 1'b1;
            player_2_respawn_cooldown <= 7'd0;

            // Reset bullet/rotation cooldown
           for (p = 0; p < player_num; p = p+1) begin
                rotation_cooldown[p] <= 4'd0;
                bullet_cooldown[p] <= 3'd0;
                player_kills[p] <= 8'd0;

            end
            
            // Reset bullets
            for (k = 0; k < bullet_num; k = k + 1) begin
                bullet_x[k] <= 11'd0;
                bullet_y[k] <= 11'd0;
                bullet_flipped[k] <= 1'b0;
                bullet_active[k] <= 1'b0;
                bullet_angle[k] <= 2'd0;
            end
             
        end
        else if (frame_tick && !match_over ) begin
            
            match_timer <= match_timer - 1;
            
            // Update cooldown every frame
            
            if (player_1_respawn_cooldown > 0) begin
                player_1_respawn_cooldown <= player_1_respawn_cooldown - 7'd1;
            end

            if (player_2_respawn_cooldown > 0) begin
                player_2_respawn_cooldown <= player_2_respawn_cooldown - 7'd1;
            end

            // Bullet shooting
            for (p = 0; p < player_num; p = p+1) begin

            // Update individual bullet cooldown
            if (bullet_cooldown[p] > 0) begin
                bullet_cooldown[p] <= bullet_cooldown[p] - 3'd1;
            end
        
            fired = 1'b0;

    if (player_btn[p][0] && player_alive[p]) begin

        for (k = 0; k < bullets_per_player; k = k+1) begin

            // Calculate the player's dedicated bullet slot
            slot = p * bullets_per_player + k;

            if (!bullet_active[slot] &&
                !fired &&
                bullet_cooldown[p] == 3'd0) begin

                bullet_active[slot] <= 1'b1;
                bullet_angle[slot] <= player_angle[p];

                fired = 1'b1;
                bullet_cooldown[p] <= 3'd5;

                case (player_angle[p])

                    // Facing right
                    2'd0: begin
                        bullet_x[slot] <= player_x[p] + player_width;
                        bullet_y[slot] <= player_y[p] + 30;
                    end

                    // Facing down
                    2'd1: begin
                        bullet_x[slot] <= player_x[p] + 30;
                        bullet_y[slot] <= player_y[p] + player_height;
                    end

                    // Facing left
                    2'd2: begin
                        bullet_x[slot] <= player_x[p] - bullet_width;
                        bullet_y[slot] <= player_y[p] + 30;
                    end

                    // Facing up
                    2'd3: begin
                        bullet_x[slot] <= player_x[p] + 30;
                        bullet_y[slot] <= player_y[p] - bullet_width;
                    end

                            endcase
                        end
                    end
                end
            end

            // Active bullets
            for (k = 0; k < bullet_num; k = k + 1) begin
                if (bullet_active[k]) begin
                    // Collision with Player 1
                    if (player_alive[0] &&
                        collision(objects[k + player_num], objects[0])) begin
                        player_alive[0] <= 1'b0;
                        bullet_active[k] <= 1'b0;
                        player_1_respawn_cooldown <= 8'd180;
                        player_kills[1] <= player_kills[1] + 8'd1;
                    end

                    // Collision with Player 2
                    else if (player_alive[1] &&
                        collision(objects[k + player_num], objects[1])) begin
                        player_alive[1] <= 1'b0;
                        bullet_active[k] <= 1'b0;
                        player_2_respawn_cooldown <= 8'd180;
                        player_kills[0] <= player_kills[0] + 8'd1;

                    end
                    else begin
                        case (bullet_angle[k])

                            // Right
                            2'd0: begin
                                if (bullet_x[k] <=
                                    screen_width - bullet_width - bullet_speed) begin
                                    bullet_x[k] <= bullet_x[k] + bullet_speed;
                                end
                                else begin
                                    bullet_active[k] <= 1'b0;
                                end
                            end

                            // Down
                            2'd1: begin
                                if (bullet_y[k] <=
                                    screen_height - bullet_width - bullet_speed) begin
                                    bullet_y[k] <= bullet_y[k] + bullet_speed;
                                end
                                else begin
                                    bullet_active[k] <= 1'b0;
                                end
                            end

                            // Left
                            2'd2: begin
                                if (bullet_x[k] >= bullet_speed) begin
                                    bullet_x[k] <= bullet_x[k] - bullet_speed;
                                end
                                else begin
                                    bullet_active[k] <= 1'b0;
                                end
                            end

                            // Up
                            2'd3: begin
                                if (bullet_y[k] >= bullet_speed + hud_height) begin
                                    bullet_y[k] <= bullet_y[k] - bullet_speed;
                                end
                                else begin
                                    bullet_active[k] <= 1'b0;
                                end
                            end
                        endcase
                    end
                end
            end

            // Aircraft collision
            if (player_alive[0] && player_alive[1]) begin
                if (collision(objects[0], objects[1])) begin
                    player_alive[0] <= 1'b0;
                    player_alive[1] <= 1'b0;

                    player_1_respawn_cooldown <= 8'd180;
                    player_2_respawn_cooldown <= 8'd180;
                end
            end

            // Respawn Player 1
            if (!player_alive[0] &&
                player_1_respawn_cooldown == 8'd0) begin
                player_alive[0] <= 1'b1;
                player_x[0] <= 11'd100;
                player_y[0] <= 11'd100;
                player_angle[0] <= 2'd0;
            end

            // Respawn Player 2
            if (!player_alive[1] &&
                player_2_respawn_cooldown == 8'd0) begin
                player_alive[1] <= 1'b1;
                player_x[1] <= 11'd400;
                player_y[1] <= 11'd280;
                player_angle[1] <= 2'd0;
            end

            // Player movement and rotation
            for (p = 0; p < player_num; p = p+1) begin

            // Update individual rotation cooldown
             if (rotation_cooldown[p] > 0) begin
                 rotation_cooldown[p] <= rotation_cooldown[p] - 4'd1;
             end

            if (player_alive[p]) begin

            // Forward and backward movement
            case (player_angle[p])

            // Facing right (0 degrees)
            2'd0: begin
                if (player_btn[p][1] && player_x[p] <=
                    screen_width - player_width - speed) begin

                    player_x[p] <= player_x[p] + speed;
                end
                else if (player_btn[p][4] && player_x[p] >= speed) begin

                    player_x[p] <= player_x[p] - speed;
                end
            end

            // Facing down (90 degrees)
            2'd1: begin
                if (player_btn[p][1] && player_y[p] <=
                    screen_height - player_height - speed) begin

                    player_y[p] <= player_y[p] + speed;
                end
                else if (player_btn[p][4] && player_y[p] >= speed + hud_height) begin

                    player_y[p] <= player_y[p] - speed;
                end
            end

            // Facing left (180 degrees)
            2'd2: begin
                if (player_btn[p][1] && player_x[p] >= speed) begin

                    player_x[p] <= player_x[p] - speed;
                end
                else if (player_btn[p][4] && player_x[p] <=
                         screen_width - player_width - speed) begin

                    player_x[p] <= player_x[p] + speed;
                end
            end

            // Facing up (270 degrees)
            2'd3: begin
                if (player_btn[p][1] && player_y[p] >= speed + hud_height) begin

                    player_y[p] <= player_y[p] - speed;
                end
                else if (player_btn[p][4] && player_y[p] <=
                         screen_height - player_height - speed) begin

                    player_y[p] <= player_y[p] + speed;
                end
            end

        endcase

        // Aircraft rotation
        if (rotation_cooldown[p] == 0) begin

            if (player_btn[p][2]) begin
                player_angle[p] <= player_angle[p] - 2'd1;
                rotation_cooldown[p] <= 4'd11;
            end

            else if (player_btn[p][3]) begin
                player_angle[p] <= player_angle[p] + 2'd1;
                rotation_cooldown[p] <= 4'd11;
            end

        end
    end
end
end
    end
    endmodule