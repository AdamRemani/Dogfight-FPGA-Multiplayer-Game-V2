`timescale 1ns / 1ps

module keyboard(
    input clk,
    input rst, 
    input PS2_CLK, 
    input PS2_DATA, 
    output reg [4:0] player_1_keys,
    output reg [4:0] player_2_keys,
    output reg [4:0] player_3_keys,
    output reg pause_key
    );
    
    //Pix clk runs at 106.4MHz
    //PS/2 communication at 10-16.7kHz
    //Synchronisation registers
    
    reg clk_meta, clk_sync;
    reg data_meta, data_sync;
    reg [7:0] scan_code;
    reg scan_valid;
    reg clk_prev;
    reg [10:0] shift_reg;
    reg [3:0] bit_count;
    reg released;
    wire falling_edge;
    
    always @(posedge clk) begin
        if (!rst) begin
            clk_meta <= 1'b1;
            clk_sync <= 1'b1;
            
            data_meta <= 1'b1;
            data_sync <= 1'b1;
            
            clk_prev <= 1'b1;
        end
        else begin
        //Sync keyboard clock (metastability)
        clk_meta <= PS2_CLK;
        clk_sync <= clk_meta;
        
        //Sync keynboard data
        data_meta <= PS2_DATA;
        data_sync <= data_meta;
        
        clk_prev <= clk_sync;
        end
      end
      
      //Calculate PS2_CLK falling edge
      assign falling_edge = clk_prev && !clk_sync;  
      
      always @(posedge clk) begin
           if(!rst) begin
              shift_reg <= 11'd0;
              bit_count <= 4'd0;
              scan_code <= 8'd0;
              scan_valid <= 1'b0;
           end
           else begin
              scan_valid <= 1'b0;
           
             if (falling_edge) begin
           
                
                //wait for start bit
                if (bit_count != 4'd0 || !data_sync) begin
               
                    shift_reg <= {data_sync , shift_reg[10:1]};
              
                if (bit_count == 4'd10) begin
                    bit_count <= 4'd0;
                    
                if (!shift_reg[1] && data_sync && ^shift_reg[10:2]) begin
                    scan_code <= shift_reg[9:2];
                    scan_valid <= 1'b1;     
                   end 
               end
          else begin
              bit_count <= bit_count + 4'd1;
          end
          end
      end
      end
   end   
       
   // Decode keyboard inputs
always @(posedge clk) begin

    if (!rst) begin
        player_1_keys <= 5'b00000;
        player_2_keys <= 5'b00000;
        player_3_keys <= 5'b00000;
        pause_key <= 1'b0;
        released <= 1'b0;
    end

    else if (scan_valid) begin

        if (scan_code == 8'hF0) begin
            released <= 1'b1;
        end

        else begin

            case (scan_code)

                // Player 1
                8'h29: player_1_keys[0] <= !released; // Space
                8'h1D: player_1_keys[1] <= !released; // W
                8'h1C: player_1_keys[2] <= !released; // A
                8'h23: player_1_keys[3] <= !released; // D
                8'h1B: player_1_keys[4] <= !released; // S

                // Player 2
                8'h5A: player_2_keys[0] <= !released; // Enter
                8'h43: player_2_keys[1] <= !released; // I
                8'h3B: player_2_keys[2] <= !released; // J
                8'h4B: player_2_keys[3] <= !released; // L
                8'h42: player_2_keys[4] <= !released; // K

                // Player 3
                8'h2D: player_3_keys[0] <= !released; // R
                8'h2C: player_3_keys[1] <= !released; // T
                8'h2B: player_3_keys[2] <= !released; // F
                8'h33: player_3_keys[3] <= !released; // H
                8'h34: player_3_keys[4] <= !released; // G

                // Game controls
                8'h4D: pause_key <= !released; // P

                default: begin
                end

            endcase

            released <= 1'b0;

        end
    end
end
    
endmodule
