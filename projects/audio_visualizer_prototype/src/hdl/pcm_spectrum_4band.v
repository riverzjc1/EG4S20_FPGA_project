// Four fixed Goertzel frequency bands for a 48 kHz signed PCM stream.
// Verilog-2001 only; multipliers are intentionally inferred for FPGA DSP blocks.
module pcm_spectrum_4band (
    input  wire               clk,
    input  wire               rst_n,
    input  wire signed [15:0] pcm_sample,
    input  wire               sample_valid,
    output reg  [7:0]         level_0,
    output reg  [7:0]         level_1,
    output reg  [7:0]         level_2,
    output reg  [7:0]         level_3,
    output reg                frame_valid
);
    // 2*cos(2*pi*k/64), Q1.14: k=1,2,4,8.
    localparam signed [15:0] COEFF_0 = 16'sd32610;
    localparam signed [15:0] COEFF_1 = 16'sd32138;
    localparam signed [15:0] COEFF_2 = 16'sd30273;
    localparam signed [15:0] COEFF_3 = 16'sd23170;

    reg [5:0] sample_count;
    reg signed [35:0] s1_0, s2_0;
    reg signed [35:0] s1_1, s2_1;
    reg signed [35:0] s1_2, s2_2;
    reg signed [35:0] s1_3, s2_3;

    wire signed [51:0] product_0 = s1_0 * COEFF_0;
    wire signed [51:0] product_1 = s1_1 * COEFF_1;
    wire signed [51:0] product_2 = s1_2 * COEFF_2;
    wire signed [51:0] product_3 = s1_3 * COEFF_3;
    wire signed [35:0] sample_extended = {{20{pcm_sample[15]}}, pcm_sample};
    wire signed [35:0] next_0 = sample_extended + (product_0 >>> 14) - s2_0;
    wire signed [35:0] next_1 = sample_extended + (product_1 >>> 14) - s2_1;
    wire signed [35:0] next_2 = sample_extended + (product_2 >>> 14) - s2_2;
    wire signed [35:0] next_3 = sample_extended + (product_3 >>> 14) - s2_3;

    function [7:0] magnitude_to_level;
        input signed [35:0] current;
        input signed [35:0] previous;
        reg [35:0] current_abs;
        reg [35:0] previous_abs;
        reg [36:0] magnitude;
        begin
            current_abs = current[35] ? (~current + 1'b1) : current;
            previous_abs = previous[35] ? (~previous + 1'b1) : previous;
            magnitude = current_abs + previous_abs;
            if (magnitude > 37'd522239)
                magnitude_to_level = 8'hff;
            else
                magnitude_to_level = magnitude >> 11;
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_count <= 6'd0;
            s1_0 <= 36'sd0; s2_0 <= 36'sd0;
            s1_1 <= 36'sd0; s2_1 <= 36'sd0;
            s1_2 <= 36'sd0; s2_2 <= 36'sd0;
            s1_3 <= 36'sd0; s2_3 <= 36'sd0;
            level_0 <= 8'd0; level_1 <= 8'd0;
            level_2 <= 8'd0; level_3 <= 8'd0;
            frame_valid <= 1'b0;
        end else begin
            frame_valid <= 1'b0;
            if (sample_valid) begin
                if (sample_count == 6'd63) begin
                    level_0 <= magnitude_to_level(next_0, s1_0);
                    level_1 <= magnitude_to_level(next_1, s1_1);
                    level_2 <= magnitude_to_level(next_2, s1_2);
                    level_3 <= magnitude_to_level(next_3, s1_3);
                    sample_count <= 6'd0;
                    s1_0 <= 36'sd0; s2_0 <= 36'sd0;
                    s1_1 <= 36'sd0; s2_1 <= 36'sd0;
                    s1_2 <= 36'sd0; s2_2 <= 36'sd0;
                    s1_3 <= 36'sd0; s2_3 <= 36'sd0;
                    frame_valid <= 1'b1;
                end else begin
                    sample_count <= sample_count + 1'b1;
                    s2_0 <= s1_0; s1_0 <= next_0;
                    s2_1 <= s1_1; s1_1 <= next_1;
                    s2_2 <= s1_2; s1_2 <= next_2;
                    s2_3 <= s1_3; s1_3 <= next_3;
                end
            end
        end
    end
endmodule
