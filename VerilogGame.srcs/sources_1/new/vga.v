`timescale 1ns / 1ps

module vga(
    input clk,
    input rst,
    input[3:0] draw_r,draw_g, draw_b,
    output[3:0] pix_r, pix_g, pix_b,
    output hsync,
    output vsync,
    output [10:0] curr_x, curr_y,
    output frame_tick
    );
   
    //Internal Signals
    reg [10:0] hcount;
    reg [9:0] vcount;
    
    wire line_end = (hcount == 11'd1903);
    wire frame_end = (vcount == 10'd931);
    wire display_region;
    
    //setting hsync and vsync (Front and Back porch)
    assign hsync = ((hcount >= 11'd0) && (hcount<= 11'd151));
    assign vsync = ((vcount >= 10'd0) && (vcount<= 10'd2));

    //set display region - when pixels are being sent through
    assign display_region = ((hcount >= 11'd384) && (hcount<= 11'd1823) &&  (vcount >= 10'd31) && (vcount<= 10'd930));
    
    //assign pixel RGB
    assign pix_r = display_region ? draw_r: 4'b0000;
    assign pix_g = display_region ? draw_g : 4'b0000;
    assign pix_b = display_region ? draw_b : 4'b0000;
    
    //hcount synchronous
    //increment hcount until 1903 
    //set to 0 once row complete
    //increment vcount when hcount = 1903 (when row has been populated)
    //set vcount to 0 upon frame completion
    always@(posedge clk) begin
        if(!rst) begin
            hcount <= 11'd0;
            vcount <= 10'd0;
        end
        else begin
            if (line_end) begin
                hcount <= 11'd0;
                vcount <= vcount +1;
                if (frame_end) 
                    vcount <= 10'd0;         
            end
            else
                hcount <= hcount + 11'd1; 
            end
        end        
    
    //Making the x and y coordinates respective to the display region
    assign curr_x = display_region ? (hcount - 11'd384) : 11'd0;
    assign curr_y = display_region ? (vcount - 10'd31) : 11'd0;
    
    //Frame_tick - makes clock for game_logic
    assign frame_tick = line_end && frame_end;

endmodule
