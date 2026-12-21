`timescale 1ns / 1ps
`include "game_types.vh"

// Maintains the state of the dogfight game: players, bullets, balloons, collisions,
// scores and match time. The renderer receives a packed snapshot of the objects.
// All persistent game state is updated on the pixel clock, with frame_tick
// acting as a clock enable for gameplay updates.
module game_logic(
    input clk,
    input rst,                  // Active-low synchronous reset
    input frame_tick,           // One pulse per VGA frame
    // Key bits: [0] shoot, [1] forward, [2] rotate left,
    // [3] rotate right, [4] backward.
    input [4:0] player_1_keys,
    input [4:0] player_2_keys,
    input [4:0] player_3_keys,
    input pause_key,

    output [7:0] player_1_score,
    output [7:0] player_2_score,
    output [7:0] player_3_score,
    output [5:0] remaining_seconds,
    output [2:0] winner,        // 0 = undecided, 1/2/3 = player wins, 4 = draw
    output reg [1:0] game_state,
    output reg menu_selection,  // 0 = Replay/Resume, 1 = Back to Menu
    output reg [`BLOCK_NUM*`OBJECT_WIDTH-1:0] objects_bus
);

    // Game parameters
    localparam player_num = 3;
    localparam integer screen_width = 1440;
    localparam integer screen_height = 900;
    localparam integer hud_height = 164; // 100-pixel Info bar + 64-pixel gameplay HUD
    localparam frame_rate = 12'd60;      // Nominal frames per second
    localparam match_duration = 12'd3600; // 60 seconds at nominal frame rate

    // Player parameters
    localparam speed = 11'd4;            // Pixels per frame
    localparam player_width = 11'd100;
    localparam player_height = 11'd100;
    localparam respawn_delay = 8'd180;   // Frames before a player can respawn
    localparam explosion_duration = 8'd24; // First 0.4 seconds of the respawn delay
    localparam explosion_stage_frames = 8'd6; // Four animation stages
    localparam rotation_delay = 4'd11;   // Frames between permitted rotations
    localparam collision_padding = 40; // Inset aircraft hitbox on each side

    // Bullet parameters
    localparam bullets_per_player = 5;
    localparam bullet_num = player_num * bullets_per_player; // Total bullet slots
    localparam bullet_width = 11'd57;
    localparam bullet_height = 11'd39;
    localparam bullet_speed = 11'd15;    // Pixels per frame
    localparam shoot_delay = 3'd5;       // Minimum frames between successful shots
    localparam bullet_spawn_offset = 11'd30; // Offset along the side of the aircraft

    // Balloon parameters: four common blue balloons and one rare gold balloon.
    localparam blue_balloon_num = 4;
    localparam balloon_num = blue_balloon_num + 1;
    localparam gold_balloon_slot = blue_balloon_num;
    localparam balloon_width = 11'd29;
    localparam balloon_height = 11'd64;
    localparam balloon_speed = 11'd1;            // Rise one pixel per frame
    localparam blue_respawn_delay = 10'd180;      // Three seconds
    localparam gold_respawn_delay = 10'd900;      // Fifteen seconds
    localparam blue_balloon_points = 8'd1;
    localparam gold_balloon_points = 8'd3;
    localparam balloon_spawn_y = screen_height - balloon_height;

    // Player state: each array index identifies one player.
    // Positions describe the top-left corner of the sprite.
    // Angle encoding: 0 = right, 1 = down, 2 = left, 3 = up.
    reg [10:0] player_x [0:player_num-1];
    reg [10:0] player_y [0:player_num-1];
    reg [1:0] player_angle [0:player_num-1];
    reg player_alive [0:player_num-1];
    reg [7:0] player_kills [0:player_num-1]; // Total points: aircraft and balloons
    reg [7:0] player_respawn_cooldown [0:player_num-1];
    reg [3:0] rotation_cooldown [0:player_num-1];
    reg [2:0] bullet_cooldown [0:player_num-1];

    // Bullet state: inactive slots are available for reuse.
    // Each player has a dedicated range of bullets_per_player slots.
    reg [10:0] bullet_x [0:bullet_num-1];
    reg [10:0] bullet_y [0:bullet_num-1];
    reg [1:0] bullet_angle [0:bullet_num-1];
    reg bullet_active [0:bullet_num-1];

    // Balloon state: the X coordinate is constant; Y changes as the balloon rises.
    wire [10:0] balloon_x [0:balloon_num-1];
    reg [10:0] balloon_y [0:balloon_num-1];
    reg balloon_active [0:balloon_num-1];
    // Only balloons destroyed by bullets should produce an explosion.
    reg balloon_popped [0:balloon_num-1];
    // Ten bits are required to store the gold balloon's 900-frame cooldown.
    reg [9:0] balloon_cooldown [0:balloon_num-1];
    wire [10:0] balloon_initial_y [0:balloon_num-1];

    // Non-overlapping horizontal lanes allow one ROM per balloon colour.
    // The gold balloon rises near the centre of the screen.
    assign balloon_x[0] = 11'd200;
    assign balloon_x[1] = 11'd460;
    assign balloon_x[2] = 11'd950;
    assign balloon_x[3] = 11'd1210;
    assign balloon_x[gold_balloon_slot] = 11'd705;

    // Stagger the initial blue balloons vertically.
    assign balloon_initial_y[0] = balloon_spawn_y;
    assign balloon_initial_y[1] = 11'd700;
    assign balloon_initial_y[2] = 11'd560;
    assign balloon_initial_y[3] = 11'd420;
    assign balloon_initial_y[gold_balloon_slot] = balloon_spawn_y;

    // Player inputs and spawn positions
    // Use arrays so all three players can be accessed by the same loop index.
    // These fixed coordinates are used at reset and after a death.
    wire [4:0] player_btn [0:player_num-1];
    wire [10:0] spawn_x [0:player_num-1];
    wire [10:0] spawn_y [0:player_num-1];
    wire [1:0] spawn_angle [0:player_num-1];

    assign player_btn[0] = player_1_keys;
    assign player_btn[1] = player_2_keys;
    assign player_btn[2] = player_3_keys;
    // Aircraft centres form a roughly equilateral triangle (600 px apart).
    // P1 and P2 face inwards horizontally; P3 faces up into the arena.
    assign spawn_x[0] = 11'd370;
    assign spawn_y[0] = 11'd220;
    assign spawn_angle[0] = 2'd0; // Right

    assign spawn_x[1] = 11'd970;
    assign spawn_y[1] = 11'd220;
    assign spawn_angle[1] = 2'd2; // Left

    assign spawn_x[2] = 11'd670;
    assign spawn_y[2] = 11'd740;
    assign spawn_angle[2] = 2'd3; // Up

    // Match timer and scores
    reg [11:0] match_timer;
    wire match_over;
    assign match_over = (match_timer == 12'd0);
    // Integer division discards partial seconds (rounds down).
    assign remaining_seconds = match_timer / frame_rate;
    assign player_1_score = player_kills[0];
    assign player_2_score = player_kills[1];
    assign player_3_score = player_kills[2];

    // Only report a winner once time expires. A winning score must exceed
    // BOTH other scores. Any tie for the maximum produces a draw.
    assign winner = !match_over ? 3'd0 :
        ((player_kills[0] > player_kills[1]) &&
         (player_kills[0] > player_kills[2])) ? 3'd1 :
        ((player_kills[1] > player_kills[0]) &&
         (player_kills[1] > player_kills[2])) ? 3'd2 :
        ((player_kills[2] > player_kills[0]) &&
         (player_kills[2] > player_kills[1])) ? 3'd3 : 3'd4;

    // Game lifecycle selected by the players.
    localparam MENU    = 2'd0;
    localparam PLAYING = 2'd1;
    localparam RESULTS = 2'd2;
    localparam PAUSED  = 2'd3;

    // Sample the keyboard once per frame to recognise new presses.
    reg [4:0] previous_keys;
    reg previous_pause_key;
    wire up_pressed, down_pressed, confirm_pressed, pause_pressed;
    assign up_pressed = player_1_keys[1] && !previous_keys[1];
    assign down_pressed = player_1_keys[4] && !previous_keys[4];
    assign confirm_pressed = player_1_keys[0] && !previous_keys[0];
    assign pause_pressed = pause_key && !previous_pause_key;

    // A new match uses the existing reset logic, without resetting the FPGA.
    wire start_match;
    assign start_match = frame_tick && confirm_pressed &&
        ((game_state == MENU) ||
         (game_state == RESULTS && !menu_selection));

    // Resuming preserves all current match state; unlike start_match,
    // it does not trigger the gameplay reset.
    wire resume_match;
    assign resume_match = frame_tick && confirm_pressed &&
        (game_state == PAUSED && !menu_selection);

    // Prevent the Space press used to start or resume a match from firing a bullet.
    // Shooting is enabled again as soon as Player 1 releases Space.
    reg start_space_held;
    always @(posedge clk) begin
        if (!rst)
            start_space_held <= 1'b0;
        else if (start_match || resume_match)
            start_space_held <= 1'b1;
        else if (!player_1_keys[0])
            start_space_held <= 1'b0;
    end

    // Game state and menu selection.
    always @(posedge clk) begin
        if (!rst) begin
            game_state <= MENU;
            menu_selection <= 1'b0;
            previous_keys <= 5'b00000;
            previous_pause_key <= 1'b0;
        end
        else begin
            if (frame_tick) begin
                previous_keys <= player_1_keys;
                previous_pause_key <= pause_key;
            end

            case (game_state)
                MENU: begin
                    if (start_match)
                        game_state <= PLAYING;
                end

                PLAYING: begin
                    if (match_over) begin
                        game_state <= RESULTS;
                        menu_selection <= 1'b0;
                    end
                    else if (frame_tick && pause_pressed) begin
                        game_state <= PAUSED;
                        menu_selection <= 1'b0; // Highlight Resume
                    end
                end

                // Results and Pause use identical menu navigation.
                // Only a Replay from RESULTS asserts start_match.
                RESULTS, PAUSED: begin
                    if (frame_tick) begin
                        // Confirm the currently highlighted option.
                        if (confirm_pressed) begin
                            if (menu_selection == 1'b0)
                                game_state <= PLAYING;
                            else begin
                                game_state <= MENU;
                                menu_selection <= 1'b0;
                            end
                        end
                        else if (up_pressed)
                            menu_selection <= 1'b0;
                        else if (down_pressed)
                            menu_selection <= 1'b1;
                    end
                end

                default: begin
                    game_state <= MENU;
                    menu_selection <= 1'b0;
                end
            endcase
        end
    end

    // Game objects and temporary variables
    reg [`OBJECT_WIDTH-1:0] objects [0:`BLOCK_NUM-1];
    integer i, j, g, k, p, q, slot;
    integer b, b_obj;

    // Temporary per-frame collision and scoring flags. Blocking assignments
    // let later bullet iterations see a target that was hit earlier this frame.
    reg [balloon_num-1:0] balloon_hit;
    reg [player_num-1:0] plane_hit;
    reg bullet_hit_plane;
    reg bullet_hit_balloon;
    reg [7:0] score_delta [0:player_num-1];
    // Blocking-assigned temporary values are consumed immediately in the
    // clocked process, unlike the non-blocking updates to game state.
    reg fired;                  // Prevent more than one shot per player per frame
    reg movement_valid;         // Indicates that the proposed move fits on screen
    reg [10:0] next_x, next_y;  // Unpacked coordinates returned by move_object

    // Signed temporary coordinates allow negative spawn positions to be
    // detected before storing them in the unsigned bullet position registers.
    reg signed [12:0] bullet_spawn_x, bullet_spawn_y;

    // Pack aircraft, bullets and balloons into the shared object format.
    // Field order must match the bit ranges defined in game_types.vh.
    // Aircraft are first, then bullet slots, then balloon slots.
    always @* begin
        for (j = 0; j < player_num; j = j+1) begin
            objects[j] = {
                player_angle[j], player_x[j], player_y[j],
                player_width, player_height,
                12'h400, 4'd1, player_alive[j]
            };
        end

        // At 90 or 270 degrees, angle bit 0 is set: swap the bullet
        // width and height to match the rotated sprite bounding box.
        for (i = 0; i < bullet_num; i = i+1) begin
            objects[i + player_num] = {
                bullet_angle[i], bullet_x[i], bullet_y[i],
                (bullet_angle[i][0] ? bullet_height : bullet_width),
                (bullet_angle[i][0] ? bullet_width : bullet_height),
                12'h400, 4'd2, bullet_active[i]
            };
        end

        // Balloon sprite IDs: 3 = blue, 4 = gold. Both use a 29x64 ROM sprite.
        for (b_obj = 0; b_obj < balloon_num; b_obj = b_obj+1) begin
            objects[player_num + bullet_num + b_obj] = {
                2'd0, balloon_x[b_obj], balloon_y[b_obj],
                balloon_width, balloon_height,
                12'h000, // Balloon colours are supplied by their sprite ROMs.
                (b_obj == gold_balloon_slot ? 4'd4 : 4'd3),
                balloon_active[b_obj]
            };
        end
    end

    // Repurpose a destroyed object's existing rendering slot as an explosion.
    // Both effect types share the same 64x64 ROM artwork and four-stage timing.
    // Aircraft: 32 -> 64 -> 64 -> 32 pixels. Balloons: 16 -> 32 -> 32 -> 16.
    function [`OBJECT_WIDTH-1:0] explosion_object;
        input [10:0] x, y;
        input [9:0] cooldown, full_delay;
        input is_balloon;
        reg [1:0] stage;
        reg [10:0] size, effect_x, effect_y;
        begin
            if (cooldown > full_delay - explosion_stage_frames)
                stage = 2'd0;
            else if (cooldown > full_delay - 2*explosion_stage_frames)
                stage = 2'd1;
            else if (cooldown > full_delay - 3*explosion_stage_frames)
                stage = 2'd2;
            else
                stage = 2'd3;

            if (is_balloon) begin
                // Centre over the balloon body near local (14,20), not its string.
                // The fixed balloon lanes are far enough from the screen edges
                // that subtracting two pixels from X cannot underflow.
                if (stage == 2'd1 || stage == 2'd2) begin
                    size = 11'd32;
                    effect_x = x - 11'd2;
                    effect_y = y + 11'd4;
                end
                else begin
                    size = 11'd16;
                    effect_x = x + 11'd6;
                    effect_y = y + 11'd12;
                end
            end
            else begin
                // Centre over the original 100x100 aircraft sprite.
                if (stage == 2'd1 || stage == 2'd2) begin
                    size = 11'd64;
                    effect_x = x + 11'd18;
                    effect_y = y + 11'd18;
                end
                else begin
                    size = 11'd32;
                    effect_x = x + 11'd34;
                    effect_y = y + 11'd34;
                end
            end

            explosion_object = {
                stage, effect_x, effect_y,
                size, size, 12'h000,
                (is_balloon ? 4'd6 : 4'd5), 1'b1
            };
        end
    endfunction

    // Pack objects into the output bus. Each object occupies OBJECT_WIDTH bits.
    // The indexed part-select (+:) selects a fixed-width slice starting at
    // g * OBJECT_WIDTH, which drawcon can unpack using the same format.
    always @* begin
        for (g = 0; g < `BLOCK_NUM; g = g+1) begin
            objects_bus[g*`OBJECT_WIDTH +: `OBJECT_WIDTH] = objects[g];
        end

        // Substitute a visual effect for a dead aircraft for 24 gameplay ticks.
        // Only the rendering bus changes: the internal collision objects remain
        // unchanged and player_alive still controls shooting, movement and hits.
        for (g = 0; g < player_num; g = g+1) begin
            if (!player_alive[g] &&
                player_respawn_cooldown[g] > respawn_delay - explosion_duration) begin
                objects_bus[g*`OBJECT_WIDTH +: `OBJECT_WIDTH] = explosion_object(
                    player_x[g], player_y[g],
                    {2'b00, player_respawn_cooldown[g]},
                    {2'b00, respawn_delay}, 1'b0
                );
            end
        end

        // Balloon pops reuse the beginning of each balloon's respawn cooldown.
        // Keep the balloon collision object inactive; only the render bus changes.
        for (g = 0; g < balloon_num; g = g+1) begin
            if (!balloon_active[g] && balloon_popped[g] &&
                balloon_cooldown[g] >
                    (g == gold_balloon_slot ? gold_respawn_delay :
                                             blue_respawn_delay) - explosion_duration) begin
                objects_bus[(player_num + bullet_num + g)*`OBJECT_WIDTH +: `OBJECT_WIDTH] =
                    explosion_object(
                        balloon_x[g], balloon_y[g], balloon_cooldown[g],
                        (g == gold_balloon_slot ? gold_respawn_delay : blue_respawn_delay),
                        1'b1
                    );
            end
        end
    end

    // Axis-aligned bounding box (AABB) collision detection.
    // Returns 1 when the two hitboxes overlap on both axes.
    // Touching edges alone do not count as a collision (strict comparisons).
    function collision;
        input [`OBJECT_WIDTH-1:0] a, b;
        integer padding_a, padding_b;
        begin
            // Aircraft use a smaller hitbox than their full sprite rectangle;
            // bullets and balloons use their entire bounding box.
            padding_a = (a[`OBJ_SPRITE_ID] == 4'd1) ? collision_padding : 0;
            padding_b = (b[`OBJ_SPRITE_ID] == 4'd1) ? collision_padding : 0;

            // Compare right/left and bottom/top edges after applying padding.
            collision = (
                (a[`OBJ_X] + a[`OBJ_WIDTH] - padding_a > b[`OBJ_X] + padding_b) &&
                (a[`OBJ_X] + padding_a < b[`OBJ_X] + b[`OBJ_WIDTH] - padding_b) &&
                (a[`OBJ_Y] + a[`OBJ_HEIGHT] - padding_a > b[`OBJ_Y] + padding_b) &&
                (a[`OBJ_Y] + padding_a < b[`OBJ_Y] + b[`OBJ_HEIGHT] - padding_b)
            );
        end
    endfunction

    // Check that an entire object is inside the playable area.
    // Width and height are the object's current (rotated) dimensions.
    // Reject negative X, any Y inside the HUD, or an object extending
    // beyond the right or bottom screen edge. The dimensions are zero-extended
    // and cast to signed so arithmetic with negative coordinates stays signed.
    function inside_playfield;
        input signed [12:0] x, y;
        input [10:0] width, height;
        begin
            inside_playfield = (
                (x >= 0) && (y >= hud_height) &&
                (x + $signed({2'b00, width}) <= screen_width) &&
                (y + $signed({2'b00, height}) <= screen_height)
            );
        end
    endfunction

    // Shared movement for aircraft and bullets.
    // Returns {valid, next_x, next_y}: one validity bit and two 11-bit positions.
    // This function calculates a proposed position; it does not modify state.
    // The caller decides whether to stop the aircraft or deactivate a bullet.
    function [22:0] move_object;
        input [10:0] x, y, width, height, move_speed;
        input [1:0] angle;
        reg signed [12:0] candidate_x, candidate_y;
        reg valid;
        begin
            // Add two leading zero bits before casting to signed. This preserves
            // the positive unsigned coordinate while allowing negative results.
            candidate_x = $signed({2'b00, x});
            candidate_y = $signed({2'b00, y});

            case (angle)
                2'd0: candidate_x = candidate_x + $signed({2'b00, move_speed}); // Right
                2'd1: candidate_y = candidate_y + $signed({2'b00, move_speed}); // Down
                2'd2: candidate_x = candidate_x - $signed({2'b00, move_speed}); // Left
                2'd3: candidate_y = candidate_y - $signed({2'b00, move_speed}); // Up
                default: candidate_x = -13'sd1;
            endcase

            // Validate the complete sprite before narrowing the coordinates.
            valid = inside_playfield(candidate_x, candidate_y, width, height);

            // Invalid moves return the original position and a zero valid bit.
            if (valid)
                move_object = {1'b1, candidate_x[10:0], candidate_y[10:0]};
            else
                move_object = {1'b0, x, y};
        end
    endfunction

    // Update game state on frame_tick (approximately 60 Hz)
    always @(posedge clk) begin
        // Reset the match on FPGA reset, Play or Replay.
        if (!rst || start_match) begin
            match_timer <= match_duration;

            // Reset players
            for (p = 0; p < player_num; p = p+1) begin
                player_x[p] <= spawn_x[p];
                player_y[p] <= spawn_y[p];
                player_angle[p] <= spawn_angle[p];
                player_alive[p] <= 1'b1;
                player_kills[p] <= 8'd0;
                rotation_cooldown[p] <= 4'd0;
                bullet_cooldown[p] <= 3'd0;
                player_respawn_cooldown[p] <= 8'd0;
            end

            // Reset bullets
            for (k = 0; k < bullet_num; k = k+1) begin
                bullet_x[k] <= 11'd0;
                bullet_y[k] <= 11'd0;
                bullet_active[k] <= 1'b0;
                bullet_angle[k] <= 2'd0;
            end

            // Blue balloons start visible. The gold balloon makes its first
            // appearance after 900 gameplay frames, not during the menu.
            for (b = 0; b < balloon_num; b = b+1) begin
                balloon_y[b] <= balloon_initial_y[b];
                balloon_active[b] <= (b != gold_balloon_slot);
                balloon_popped[b] <= 1'b0;
                balloon_cooldown[b] <= (b == gold_balloon_slot) ?
                                       gold_respawn_delay : 10'd0;
            end
        end
        // Only update gameplay while a match is being played.
        // Skip the pause-entry frame too, so all match data freezes immediately.
        // Non-blocking assignments use the pre-update state for this frame.
        else if (frame_tick && game_state == PLAYING && !match_over && !pause_pressed) begin
            match_timer <= match_timer - 12'd1;

            // Clear temporary scoring flags once per frame.
            balloon_hit = {balloon_num{1'b0}};
            plane_hit = {player_num{1'b0}};
            for (p = 0; p < player_num; p = p+1) begin
                score_delta[p] = 8'd0;
            end

            // Update cooldowns and handle shooting
            // Stop each counter at zero rather than allowing unsigned underflow.
            for (p = 0; p < player_num; p = p+1) begin
                if (player_respawn_cooldown[p] > 0)
                    player_respawn_cooldown[p] <= player_respawn_cooldown[p] - 8'd1;

                if (bullet_cooldown[p] > 0)
                    bullet_cooldown[p] <= bullet_cooldown[p] - 3'd1;

                if (rotation_cooldown[p] > 0)
                    rotation_cooldown[p] <= rotation_cooldown[p] - 4'd1;

                // Clear the per-player temporary flag before scanning bullet slots.
                fired = 1'b0;

                // Shooting is allowed only while alive and off cooldown.
                if (player_btn[p][0] && player_alive[p] &&
                    (p != 0 || !start_space_held) &&
                    bullet_cooldown[p] == 3'd0) begin

                    // Calculate the spawn position before allocating a slot.
                    bullet_spawn_x = $signed({2'b00, player_x[p]});
                    bullet_spawn_y = $signed({2'b00, player_y[p]});

                    // Position the bullet just beyond the appropriate aircraft edge.
                    // The long side of the bullet is aligned with its flight direction.
                    case (player_angle[p])
                        2'd0: begin // Right edge
                            bullet_spawn_x = bullet_spawn_x + $signed({2'b00, player_width});
                            bullet_spawn_y = bullet_spawn_y + $signed({2'b00, bullet_spawn_offset});
                        end
                        2'd1: begin // Bottom edge
                            bullet_spawn_x = bullet_spawn_x + $signed({2'b00, bullet_spawn_offset});
                            bullet_spawn_y = bullet_spawn_y + $signed({2'b00, player_height});
                        end
                        2'd2: begin // Left edge
                            bullet_spawn_x = bullet_spawn_x - $signed({2'b00, bullet_width});
                            bullet_spawn_y = bullet_spawn_y + $signed({2'b00, bullet_spawn_offset});
                        end
                        2'd3: begin // Top edge
                            bullet_spawn_x = bullet_spawn_x + $signed({2'b00, bullet_spawn_offset});
                            bullet_spawn_y = bullet_spawn_y - $signed({2'b00, bullet_width});
                        end
                        default: bullet_spawn_x = -13'sd1;
                    endcase

                    // Only spawn bullets that fit inside the playable area.
                    // An invalid shot does not activate a slot or start a cooldown.
                    if (inside_playfield(
                        bullet_spawn_x, bullet_spawn_y,
                        (player_angle[p][0] ? bullet_height : bullet_width),
                        (player_angle[p][0] ? bullet_width : bullet_height)
                    )) begin
                        for (k = 0; k < bullets_per_player; k = k+1) begin
                            // P1 owns slots 0-4, P2 owns 5-9, P3 owns 10-14.
                            slot = p * bullets_per_player + k;

                            // Use the first available slot and copy the aircraft angle.
                            // fired is set immediately to stop later loop iterations
                            // from allocating another bullet during this frame.
                            if (!bullet_active[slot] && !fired) begin
                                bullet_x[slot] <= bullet_spawn_x[10:0];
                                bullet_y[slot] <= bullet_spawn_y[10:0];
                                bullet_angle[slot] <= player_angle[p];
                                bullet_active[slot] <= 1'b1;
                                bullet_cooldown[p] <= shoot_delay;
                                fired = 1'b1;
                            end
                        end
                    end
                end
            end

            // Update active bullets
            // Check collisions using the existing frame state before moving bullets.
            // A newly fired bullet becomes active after this clock edge.
            for (k = 0; k < bullet_num; k = k+1) begin
                if (bullet_active[k]) begin
                    bullet_hit_plane = 1'b0;

                    // Check every aircraft, including the shooter. If several
                    // aircraft overlap, the lowest aircraft index is checked first.
                    for (p = 0; p < player_num; p = p+1) begin
                        if (!bullet_hit_plane && player_alive[p] &&
                            collision(objects[k + player_num], objects[p])) begin

                            player_alive[p] <= 1'b0;
                            bullet_active[k] <= 1'b0;
                            player_respawn_cooldown[p] <= respawn_delay;
                            bullet_hit_plane = 1'b1;

                            // The first bullet to hit this aircraft owns the
                            // destruction. Self-hits destroy the aircraft but
                            // award no points to anyone.
                            if (!plane_hit[p]) begin
                                if ((k / bullets_per_player) != p) begin
                                    score_delta[k / bullets_per_player] =
                                        score_delta[k / bullets_per_player] + 8'd1;
                                end
                                plane_hit[p] = 1'b1;
                            end
                        end
                    end

                    if (!bullet_hit_plane) begin
                        // Aircraft hits retain priority. If no plane was hit,
                        // test the same bullet against the active balloons.
                        bullet_hit_balloon = 1'b0;
                        for (b = 0; b < balloon_num; b = b+1) begin
                            if (!bullet_hit_balloon && balloon_active[b] &&
                                collision(objects[k + player_num],
                                          objects[player_num + bullet_num + b])) begin

                                bullet_active[k] <= 1'b0;
                                bullet_hit_balloon = 1'b1;

                                // Award only the first hit on this balloon this frame.
                                // Dividing the bullet slot by five gives its owner.
                                if (!balloon_hit[b]) begin
                                    score_delta[k / bullets_per_player] =
                                        score_delta[k / bullets_per_player] +
                                        (b == gold_balloon_slot ?
                                         gold_balloon_points : blue_balloon_points);
                                    balloon_hit[b] = 1'b1;
                                end
                            end
                        end

                        // Move the bullet only if no aircraft or balloon was hit.
                        if (!bullet_hit_balloon) begin
                            {movement_valid, next_x, next_y} = move_object(
                                bullet_x[k], bullet_y[k],
                                objects[k + player_num][`OBJ_WIDTH],
                                objects[k + player_num][`OBJ_HEIGHT],
                                bullet_speed, bullet_angle[k]
                            );

                            if (movement_valid) begin
                                bullet_x[k] <= next_x;
                                bullet_y[k] <= next_y;
                            end
                            // Recycle the slot when the next move leaves the playfield.
                            else begin
                                bullet_active[k] <= 1'b0;
                            end
                        end
                    end
                end
            end

            // Award each player all points earned this frame in one registered
            // update. Separate non-blocking increments would overwrite each other.
            for (p = 0; p < player_num; p = p+1) begin
                player_kills[p] <= player_kills[p] + score_delta[p];
            end

            // Balloons rise while visible, then wait for their type-specific
            // delay after a hit or reaching the top. No points for escaping.
            // Aircraft never interact with balloon state.
            for (b = 0; b < balloon_num; b = b+1) begin
                if (balloon_hit[b]) begin
                    balloon_active[b] <= 1'b0;
                    balloon_popped[b] <= 1'b1;
                    balloon_cooldown[b] <= (b == gold_balloon_slot) ?
                                           gold_respawn_delay : blue_respawn_delay;
                end
                else if (balloon_active[b]) begin
                    {movement_valid, next_x, next_y} = move_object(
                        balloon_x[b], balloon_y[b], balloon_width, balloon_height,
                        balloon_speed, 2'd3
                    );

                    if (movement_valid) begin
                        balloon_y[b] <= next_y;
                    end
                    else begin
                        balloon_active[b] <= 1'b0;
                        balloon_popped[b] <= 1'b0; // Escaping does not explode.
                        balloon_cooldown[b] <= (b == gold_balloon_slot) ?
                                               gold_respawn_delay : blue_respawn_delay;
                    end
                end
                // Reactivate after 180 (blue) or 900 (gold) gameplay ticks.
                else if (balloon_cooldown[b] > 10'd1) begin
                    balloon_cooldown[b] <= balloon_cooldown[b] - 10'd1;
                end
                else begin
                    balloon_y[b] <= balloon_spawn_y;
                    balloon_active[b] <= 1'b1;
                    balloon_popped[b] <= 1'b0;
                    balloon_cooldown[b] <= 10'd0;
                end
            end

            // Check every distinct aircraft pair (P1/P2, P1/P3, P2/P3).
            // Aircraft collisions destroy both participants and award no points.
            // q > p avoids checking the same pair twice or testing self-collision.
            for (p = 0; p < player_num; p = p+1) begin
                for (q = 0; q < player_num; q = q+1) begin
                    if (q > p && player_alive[p] && player_alive[q] &&
                        collision(objects[p], objects[q])) begin

                        player_alive[p] <= 1'b0;
                        player_alive[q] <= 1'b0;
                        player_respawn_cooldown[p] <= respawn_delay;
                        player_respawn_cooldown[q] <= respawn_delay;
                    end
                end
            end

            // Respawn each dead player when its own cooldown reaches zero.
            // Restore that player's starting position and facing direction.
            for (p = 0; p < player_num; p = p+1) begin
                if (!player_alive[p] && player_respawn_cooldown[p] == 8'd0) begin
                    player_alive[p] <= 1'b1;
                    player_x[p] <= spawn_x[p];
                    player_y[p] <= spawn_y[p];
                    player_angle[p] <= spawn_angle[p];
                end
            end

            // Player movement and rotation
            for (p = 0; p < player_num; p = p+1) begin
                if (player_alive[p]) begin
                    // Calculate the next position in the current facing direction.
                    // Forward movement has priority if both keys are pressed and
                    // the forward position is valid.
                    {movement_valid, next_x, next_y} = move_object(
                        player_x[p], player_y[p], player_width, player_height,
                        speed, player_angle[p]
                    );

                    if (player_btn[p][1] && movement_valid) begin
                        player_x[p] <= next_x;
                        player_y[p] <= next_y;
                    end
                    // Backward movement: XOR with 2'b10 toggles the high angle bit
                    // (0 <-> 2, 1 <-> 3) without changing the aircraft orientation.
                    else if (player_btn[p][4]) begin
                        {movement_valid, next_x, next_y} = move_object(
                            player_x[p], player_y[p], player_width, player_height,
                            speed, player_angle[p] ^ 2'b10
                        );

                        if (movement_valid) begin
                            player_x[p] <= next_x;
                            player_y[p] <= next_y;
                        end
                    end

                    // Aircraft rotation
                    // A 2-bit angle naturally wraps between 0 and 3. Rotation
                    // is independent of movement and limited by its own cooldown.
                    if (rotation_cooldown[p] == 4'd0) begin
                        if (player_btn[p][2]) begin
                            player_angle[p] <= player_angle[p] - 2'd1;
                            rotation_cooldown[p] <= rotation_delay;
                        end
                        else if (player_btn[p][3]) begin
                            player_angle[p] <= player_angle[p] + 2'd1;
                            rotation_cooldown[p] <= rotation_delay;
                        end
                    end
                end
            end
        end
    end
endmodule
