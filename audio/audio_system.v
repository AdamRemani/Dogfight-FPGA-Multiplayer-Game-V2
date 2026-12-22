module audio_player(
    input  clk,
    input  start, // 1 clk pulse
    input  [4:0] note,
    input  [1:0] bend,
    input  [3:0] length,
    input  [1:0] voice_select, 
    output [3:0] busy, //status signal
    output AUD_SD, //basically an enable line for audio
    output AUD_PWM //final Audio output
    );
    
wire [3:0] start_voice = start ? (4'b0001 << voice_select) : 4'b0000;
wire [5:0] raw [3:0];

voice voice_0 (.clk(clk), .start(start_voice[0]), .note(note), .bend(bend),
    .length(length), .busy(busy[0]), .raw(raw[0]));

voice voice_1 (.clk(clk), .start(start_voice[1]), .note(note), .bend(bend),
    .length(length), .busy(busy[1]), .raw(raw[1]));

voice voice_2 (.clk(clk), .start(start_voice[2]), .note(note), .bend(bend),
    .length(length), .busy(busy[2]), .raw(raw[2]));

voice voice_3 (.clk(clk), .start(start_voice[3]), .note(note), .bend(bend),
    .length(length), .busy(busy[3]), .raw(raw[3]));

assign AUD_SD = 1'b1;          // enable audio amplifier

reg [7:0] level = 8'd128;
always @(posedge clk)
    level <= {2'b00, raw[0]} + {2'b00, raw[1]} + {2'b00, raw[2]} + {2'b00, raw[3]};   // 0..63 centred on 128

PWM pwm_inst(
    .clk(clk),
    .PWM_in(level),
    .PWM_out(AUD_PWM)
);
endmodule
