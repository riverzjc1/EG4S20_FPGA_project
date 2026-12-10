// Four fixed Goertzel frequency bands for a 48 kHz signed PCM stream.
// Verilog-2001 only; multipliers are intentionally inferred for FPGA DSP blocks.
module pcm_spectrum_4band #(
    parameter integer PIPELINED=0, STATE_BITS=36,
    parameter integer LEVEL_SHIFT_0=11, LEVEL_SHIFT_1=11,
    parameter integer LEVEL_SHIFT_2=11, LEVEL_SHIFT_3=11
) (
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
    reg signed [STATE_BITS-1:0] s1_0, s2_0;
    reg signed [STATE_BITS-1:0] s1_1, s2_1;
    reg signed [STATE_BITS-1:0] s1_2, s2_2;
    reg signed [STATE_BITS-1:0] s1_3, s2_3;

    wire signed [STATE_BITS+15:0] product_0 = s1_0 * COEFF_0;
    wire signed [STATE_BITS+15:0] product_1 = s1_1 * COEFF_1;
    wire signed [STATE_BITS+15:0] product_2 = s1_2 * COEFF_2;
    wire signed [STATE_BITS+15:0] product_3 = s1_3 * COEFF_3;
    wire signed [STATE_BITS-1:0] sample_extended = {{(STATE_BITS-16){pcm_sample[15]}}, pcm_sample};
    wire signed [STATE_BITS-1:0] next_0 = sample_extended + (product_0 >>> 14) - s2_0;
    wire signed [STATE_BITS-1:0] next_1 = sample_extended + (product_1 >>> 14) - s2_1;
    wire signed [STATE_BITS-1:0] next_2 = sample_extended + (product_2 >>> 14) - s2_2;
    wire signed [STATE_BITS-1:0] next_3 = sample_extended + (product_3 >>> 14) - s2_3;

    function [7:0] magnitude_to_level;
        input signed [STATE_BITS-1:0] current;
        input signed [STATE_BITS-1:0] previous;
        input integer shift;
        reg [STATE_BITS-1:0] current_abs;
        reg [STATE_BITS-1:0] previous_abs;
        reg [STATE_BITS:0] magnitude;
        begin
            current_abs = current[STATE_BITS-1] ? (~current + 1'b1) : current;
            previous_abs = previous[STATE_BITS-1] ? (~previous + 1'b1) : previous;
            magnitude = current_abs + previous_abs;
            if ((magnitude >> shift) > 255)
                magnitude_to_level = 8'hff;
            else
                magnitude_to_level = magnitude >> shift;
        end
    endfunction

    generate if(!PIPELINED)begin : legacy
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
                    level_0 <= magnitude_to_level(next_0, s1_0, LEVEL_SHIFT_0);
                    level_1 <= magnitude_to_level(next_1, s1_1, LEVEL_SHIFT_1);
                    level_2 <= magnitude_to_level(next_2, s1_2, LEVEL_SHIFT_2);
                    level_3 <= magnitude_to_level(next_3, s1_3, LEVEL_SHIFT_3);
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
    end else begin : pipelined
        // Six phases/sample, two time-shared band pairs. Formal 48kHz has
        // 1041/1042 clocks between pops; accelerated tests retain >=10.
        // STATE_BITS=26 is safe for any 64 signed16 samples: N*32768/sin(w)
        // <21.5M at the lowest bin, below the signed26 limit 33.55M.
        // Legacy defaults retain 36 bits and accept consecutive sample_valid.
        reg [2:0] phase;
        reg signed [STATE_BITS-1:0] captured_sample;
        reg signed [STATE_BITS+15:0] product_a,product_b;
        reg signed [STATE_BITS-1:0] next_a,next_b;
        reg [STATE_BITS:0] magnitude[0:3];
        wire signed [STATE_BITS-1:0] mul_a=phase==2 ? s1_2:s1_0;
        wire signed [STATE_BITS-1:0] mul_b=phase==2 ? s1_3:s1_1;
        wire signed [15:0] coeff_a=phase==2 ? COEFF_2:COEFF_0;
        wire signed [15:0] coeff_b=phase==2 ? COEFF_3:COEFF_1;
        wire signed [STATE_BITS+15:0] shared_product_a=mul_a*coeff_a;
        wire signed [STATE_BITS+15:0] shared_product_b=mul_b*coeff_b;
        wire signed [STATE_BITS-1:0] prev2_a=phase==3 ? s2_2:s2_0;
        wire signed [STATE_BITS-1:0] prev2_b=phase==3 ? s2_3:s2_1;
        wire signed [STATE_BITS-1:0] prev1_a=phase==4 ? s1_2:s1_0;
        wire signed [STATE_BITS-1:0] prev1_b=phase==4 ? s1_3:s1_1;
        function [STATE_BITS:0] abs_sum;
            input signed [STATE_BITS-1:0] a,b;
            reg [STATE_BITS-1:0] aa,bb;
            begin aa=a[STATE_BITS-1] ? (~a+1'b1):a;bb=b[STATE_BITS-1] ? (~b+1'b1):b;
                abs_sum={1'b0,aa}+{1'b0,bb};end
        endfunction
        wire [STATE_BITS:0] shared_magnitude_a=abs_sum(next_a,prev1_a);
        wire [STATE_BITS:0] shared_magnitude_b=abs_sum(next_b,prev1_b);
        function [7:0] scaled;
            input [STATE_BITS:0] value;
            input integer shift;
            begin scaled=(value>>shift)>255 ? 8'hff:(value>>shift);end
        endfunction
        integer j;
        always @(posedge clk or negedge rst_n)begin
            if(!rst_n)begin
                phase<=0;sample_count<=0;captured_sample<=0;
                product_a<=0;product_b<=0;next_a<=0;next_b<=0;
                s1_0<=0;s2_0<=0;s1_1<=0;s2_1<=0;s1_2<=0;s2_2<=0;s1_3<=0;s2_3<=0;
                level_0<=0;level_1<=0;level_2<=0;level_3<=0;frame_valid<=0;
                for(j=0;j<4;j=j+1)magnitude[j]<=0;
            end else begin
                frame_valid<=0;
                case(phase)
                    0:if(sample_valid)begin
                        product_a<=shared_product_a;product_b<=shared_product_b;
                        captured_sample<=sample_extended;phase<=1;
                    end
                    1,3:begin
                        next_a<=captured_sample+(product_a>>>14)-prev2_a;
                        next_b<=captured_sample+(product_b>>>14)-prev2_b;
                        phase<=phase+1'b1;
                    end
                    2:begin
                        magnitude[0]<=shared_magnitude_a;magnitude[1]<=shared_magnitude_b;
                        product_a<=shared_product_a;product_b<=shared_product_b;
                        if(sample_count==63)begin s1_0<=0;s2_0<=0;s1_1<=0;s2_1<=0;end
                        else begin s1_0<=next_a;s2_0<=s1_0;s1_1<=next_b;s2_1<=s1_1;end
                        phase<=3;
                    end
                    4:begin
                        magnitude[2]<=shared_magnitude_a;magnitude[3]<=shared_magnitude_b;
                        if(sample_count==63)begin s1_2<=0;s2_2<=0;s1_3<=0;s2_3<=0;end
                        else begin s1_2<=next_a;s2_2<=s1_2;s1_3<=next_b;s2_3<=s1_3;end
                        phase<=5;
                    end
                    5:begin
                        if(sample_count==63)begin
                            level_0<=scaled(magnitude[0],LEVEL_SHIFT_0);level_1<=scaled(magnitude[1],LEVEL_SHIFT_1);
                            level_2<=scaled(magnitude[2],LEVEL_SHIFT_2);level_3<=scaled(magnitude[3],LEVEL_SHIFT_3);
                            frame_valid<=1;
                        end
                        sample_count<=sample_count+1'b1;phase<=0;
                    end
                    default:phase<=0;
                endcase
            end
        end
    end endgenerate
endmodule
