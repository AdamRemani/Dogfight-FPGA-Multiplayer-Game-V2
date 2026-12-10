`timescale 1ns / 1ps

module keyboard(
    input clk,
    input rst, 
    input PS2_CLK, 
    input PS2_DATA, 
    output logic [4:0] keys
    );
    
    //Pix clk runs at 106.4MHz
    //PS/2 communication at 10-16.7kHz
    //Synchronisation registers
    
    logic clk_meta, clk_sync;
    logic data_meta, data_sync;
    logic [7:0] scan_code;
    logic scan_valid;
    logic clk_prev;
    logic [10:0] shift_reg;
    logic [3:0] bit_count;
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

    logic released;
    
    always @(posedge clk)begin
        if(!rst) begin
            keys <= 5'b00000;
            released <= 1'b0;
        end
        
        else if (scan_valid) begin
            if (scan_code == 8'hF0) begin
                released <=1'b1;
           end
       else begin
            case (scan_code)
                8'h29: keys[0] <= !released;
                8'h1D: keys[1] <= !released;
                8'h1C: keys[2] <= !released;
                8'h23: keys[3] <= !released;
                8'h1B: keys[4] <= !released;
                default: begin end
            endcase
            released <= 1'b0;
        end
    end
end
        
                
    
endmodule
