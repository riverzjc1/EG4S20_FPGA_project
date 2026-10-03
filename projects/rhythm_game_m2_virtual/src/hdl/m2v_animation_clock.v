// UI-clock or audio-position driven deadlines. No pixel arithmetic or divider.
module m2v_animation_clock #(
    parameter integer CLK_HZ=100000000,FPS=2,SAMPLE_RATE=48000,
    parameter integer AUDIO_TIMELINE=0
)(input wire clk,rst_n,enable,paused,
  input wire [20:0] sample_position, output reg tick);
    localparam integer PERIOD=CLK_HZ/FPS, SAMPLE_PERIOD=SAMPLE_RATE/FPS;
    reg [26:0] counter;
    reg [20:0] next_sample,previous_sample;
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n)begin counter<=0;next_sample<=SAMPLE_PERIOD;previous_sample<=0;tick<=0;end
        else begin
            tick<=0;previous_sample<=sample_position;
            if(!enable || sample_position<previous_sample)begin
                counter<=0;next_sample<=SAMPLE_PERIOD;
            end else if(!paused)begin
                if(AUDIO_TIMELINE)begin
                    if(sample_position>=next_sample)begin tick<=1;next_sample<=next_sample+SAMPLE_PERIOD;end
                end else if(counter==PERIOD-1)begin counter<=0;tick<=1;end
                else counter<=counter+1'b1;
            end
        end
    end
endmodule
