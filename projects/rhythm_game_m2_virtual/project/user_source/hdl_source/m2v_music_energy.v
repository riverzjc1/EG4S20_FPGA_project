// Formal PLAY envelope. Four existing 64-sample Goertzel bins, not an FFT.
// Consumes only successful PCM FIFO pops; no connection to judgement/timing.
// Packed snapshot word: [15:0] four 4-bit bands, [19:16] overall peak,
// [31:20] reserved zero. Legacy scene keeps its original four 8-bit levels.
module m2v_music_energy #(
    parameter integer BAND0_SHIFT=18, BAND1_SHIFT=16,
    parameter integer BAND2_SHIFT=14, BAND3_SHIFT=12,
    parameter integer PEAK_SHIFT=11, ATTACK=2
) (
    input wire clk,rst_n,enable,sample_valid,
    input wire signed [15:0] sample,
    output wire [31:0] visual_levels
);
    wire [31:0] raw;
    wire ready;
    pcm_spectrum_4band #(.PIPELINED(1),.STATE_BITS(26),
        .LEVEL_SHIFT_0(BAND0_SHIFT-4),.LEVEL_SHIFT_1(BAND1_SHIFT-4),
        .LEVEL_SHIFT_2(BAND2_SHIFT-4),.LEVEL_SHIFT_3(BAND3_SHIFT-4)) bands(
        .clk(clk),.rst_n(rst_n),.pcm_sample(sample),
        .sample_valid(enable && sample_valid),
        .level_0(raw[7:0]),.level_1(raw[15:8]),
        .level_2(raw[23:16]),.level_3(raw[31:24]),.frame_valid(ready));
    wire [15:0] abs_sample=sample[15] ? (~sample+16'd1):sample;
    reg [5:0] samples;
    reg [15:0] block_peak,ready_peak;
    reg [3:0] blocks;
    reg [3:0] peaks[0:4];
    reg [3:0] envelope[0:4];
    wire [15:0] scaled_peak=ready_peak>>PEAK_SHIFT;
    wire [19:0] targets={scaled_peak>15 ? 4'd15:scaled_peak[3:0],
                        raw[31:28],raw[23:20],raw[15:12],raw[7:4]};
    function [3:0] smooth;
        input [3:0] old_level,target;
        begin
            if(target>old_level)
                smooth=target-old_level>ATTACK ? old_level+ATTACK:target;
            else smooth=target<old_level ? old_level-1'b1:old_level;
        end
    endfunction
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            samples<=0;block_peak<=0;ready_peak<=0;blocks<=0;
            for(i=0;i<5;i=i+1)begin peaks[i]<=0;envelope[i]<=0;end
        end else if(enable)begin
            if(sample_valid)begin
                if(samples==63)begin
                    ready_peak<=abs_sample>block_peak ? abs_sample:block_peak;
                    block_peak<=0;samples<=0;
                end else begin
                    samples<=samples+1'b1;
                    if(abs_sample>block_peak)block_peak<=abs_sample;
                end
            end
            if(ready)begin
                blocks<=blocks+1'b1;
                for(i=0;i<5;i=i+1)begin
                    if(blocks==15)begin
                        envelope[i]<=smooth(envelope[i],targets[i*4+:4]>peaks[i] ? targets[i*4+:4]:peaks[i]);peaks[i]<=0;
                    end else peaks[i]<=targets[i*4+:4]>peaks[i] ? targets[i*4+:4]:peaks[i];
                end
            end
        end
    end
    assign visual_levels={12'd0,envelope[4],envelope[3],envelope[2],envelope[1],envelope[0]};
endmodule
