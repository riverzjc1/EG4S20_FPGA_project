`timescale 1ns/1ps

// Open-source audio path from lab_ex5_i2s:
// tone generator -> I2S receiver -> HDMI ACR calculator.
module tb_audio_chain;
    reg audio_mclk;
    reg video_clk;
    reg rst;
    wire i2s_bclk;
    wire i2s_lrck;
    wire i2s_dout;
    wire audio_valid;
    wire [23:0] left_data;
    wire [23:0] right_data;
    wire acr_valid;
    wire [19:0] acr_cts;
    wire [19:0] acr_n;

    integer sample_count;
    integer acr_count;
    reg [19:0] last_acr_n;

    hdmi_audio_tone_i2s_64fs tone (
        .I_mclk      (audio_mclk),
        .I_rst       (rst),
        .O_i2s_BCLK  (i2s_bclk),
        .O_i2s_LRCK  (i2s_lrck),
        .O_i2s_DOUT  (i2s_dout)
    );

    I2S_receiver receiver (
        .I_clk              (video_clk),
        .I_rst              (rst),
        .I_i2s_BCLK         (i2s_bclk),
        .I_i2s_LRCK         (i2s_lrck),
        .I_i2s_DOUT         (i2s_dout),
        .O_audio_valid      (audio_valid),
        .O_audio_left_data  (left_data),
        .O_audio_right_data (right_data)
    );

    audio_arc_calculate #(.ACR_N(6144)) acr (
        .I_clk         (video_clk),
        .I_rst         (rst),
        .I_audio_valid (audio_valid),
        .O_acr_valid   (acr_valid),
        .O_acr_cts     (acr_cts),
        .O_acr_n       (acr_n)
    );

    initial begin
        audio_mclk = 1'b0;
        video_clk = 1'b0;
        rst = 1'b1;
        sample_count = 0;
        acr_count = 0;
        last_acr_n = 20'd0;
        #500 rst = 1'b0;
    end

    always #40.690104 audio_mclk = ~audio_mclk; // 12.288 MHz
    always #20 video_clk = ~video_clk;          // 25 MHz

    always @(posedge video_clk) begin
        if (audio_valid)
            sample_count <= sample_count + 1;
        if (acr_valid) begin
            acr_count <= acr_count + 1;
            last_acr_n <= acr_n;
        end
    end

    initial begin
        #3_000_000; // 3 ms: at least 100 PCM frames and two ACR updates
        if (sample_count < 100 || acr_count < 2 || last_acr_n != 20'd6144) begin
            $display("FAIL: audio samples=%0d ACR=%0d last_N=%0d", sample_count, acr_count, last_acr_n);
            $fatal(1);
        end
        $display("PASS: audio samples=%0d ACR=%0d last_N=%0d", sample_count, acr_count, last_acr_n);
        $finish;
    end
endmodule
