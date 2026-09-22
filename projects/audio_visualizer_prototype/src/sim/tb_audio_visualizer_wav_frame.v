`timescale 1ns/1ps

// Reads 64 real PCM samples from the generated 48 kHz WAV asset. The run
// directory must contain sunrise-pulse-48k-mono-v1.wav beside this testbench.
module tb_audio_visualizer_wav_frame;
    reg clk;
    reg rst_n;
    reg signed [15:0] pcm_sample;
    reg sample_valid;
    wire [7:0] level_0, level_1, level_2, level_3;
    wire frame_valid;
    reg [7:0] wav_bytes [0:127];
    integer file_handle;
    integer read_count;
    integer sample_index;
    integer errors;

    pcm_spectrum_4band u_dut (
        .clk(clk), .rst_n(rst_n), .pcm_sample(pcm_sample), .sample_valid(sample_valid),
        .level_0(level_0), .level_1(level_1), .level_2(level_2), .level_3(level_3),
        .frame_valid(frame_valid)
    );

    always #10 clk = ~clk;

    initial begin
        clk = 1'b0;
        rst_n = 1'b0;
        pcm_sample = 16'sd0;
        sample_valid = 1'b0;
        errors = 0;
        file_handle = $fopen("sunrise-pulse-48k-mono-v1.wav", "rb");
        if (file_handle == 0) begin
            $display("FAIL: cannot open generated WAV test asset");
            $finish;
        end

        // 44-byte WAV header + 5 s * 48000 samples/s + 223-sample offset,
        // times two bytes per 16-bit mono sample.
        if ($fseek(file_handle, 480490, 0) != 0) begin
            $display("FAIL: cannot seek generated WAV test asset");
            $finish;
        end
        read_count = $fread(wav_bytes, file_handle);
        $fclose(file_handle);
        if (read_count != 128) begin
            $display("FAIL: expected 128 PCM bytes, got %0d", read_count);
            $finish;
        end

        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);

        for (sample_index = 0; sample_index < 64; sample_index = sample_index + 1) begin
            // WAV PCM is little-endian.
            pcm_sample = {wav_bytes[sample_index * 2 + 1], wav_bytes[sample_index * 2]};
            sample_valid = 1'b1;
            @(posedge clk);
            #1;
            sample_valid = 1'b0;
            @(posedge clk);
        end

        #1;
        if (level_0 == 0 || level_1 == 0 || level_2 == 0 || level_3 == 0) begin
            $display("FAIL real WAV frame: levels=%0d,%0d,%0d,%0d", level_0, level_1, level_2, level_3);
            errors = errors + 1;
        end else begin
            $display("PASS real WAV frame: levels=%0d,%0d,%0d,%0d", level_0, level_1, level_2, level_3);
        end
        if (errors == 0)
            $display("PASS: real 48 kHz WAV frequency-frame RTL check Errors: 0");
        $finish;
    end
endmodule
