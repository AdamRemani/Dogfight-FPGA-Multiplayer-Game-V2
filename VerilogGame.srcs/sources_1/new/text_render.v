`timescale 1ns / 1ps

module text_renderer #(
    parameter text_length = 8,
    parameter text_scale = 4
)(
    input clk,
    input [10:0] curr_x, curr_y,
    input [10:0] text_x, text_y,

    input [text_length*8-1:0] message,

    output pixel_on
);

    // Character dimensions
    localparam text_width = 8 * text_scale;
    localparam text_height = 8 * text_scale;

    // Font ROM signals
    reg [9:0] text_address;
    wire [7:0] text_data;

    text_rom text_rom_inst (
        .clka(clk),
        .addra(text_address),
        .douta(text_data)
    );

    // Convert the message into an array of ASCII characters
    wire [7:0] characters [0:text_length-1];

    genvar c;

    generate
        for (c = 0; c < text_length; c = c+1) begin
            assign characters[c] =
                message[(text_length-c)*8-1 -: 8];
        end
    endgenerate

    // Row and column within the character
    wire [2:0] text_row;
    wire [2:0] text_column;

    assign text_row = (curr_y - text_y) / text_scale;
    assign text_column = (curr_x - text_x) / text_scale;

    // Fetch the character one clock ahead due to ROM latency
    wire [10:0] fetch_x;
    assign fetch_x = curr_x + 11'd1;

    integer t;

    // Retrieve the appropriate character row
    always @* begin

        text_address = 10'd0;

        for (t = 0; t < text_length; t = t+1) begin

            if (fetch_x >= text_x + t * text_width &&
                fetch_x < text_x + (t+1) * text_width &&
                curr_y >= text_y &&
                curr_y < text_y + text_height) begin

                text_address = characters[t] * 8 + text_row;

            end
        end
    end

    // Determine whether the current pixel contains text
    assign pixel_on = (
        curr_x >= text_x &&
        curr_x < text_x + text_width * text_length &&
        curr_y >= text_y &&
        curr_y < text_y + text_height &&
        text_data[text_column]
    );

endmodule