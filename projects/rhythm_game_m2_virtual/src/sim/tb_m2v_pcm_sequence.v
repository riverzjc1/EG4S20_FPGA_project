`timescale 1ns/1ps

module tb_m2v_pcm_sequence;
    localparam integer TARGET_SAMPLES = 480; // 10 ms at 48 kHz
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    wire sample_valid;
    wire signed [23:0] sample_left;
    wire signed [23:0] sample_right;
    integer wav_fd;
    integer sample_count;
    integer clock_count;
    integer last_valid_clock;
    integer valid_delta;
    reg dump_enable;
    reg observed_positive;
    reg observed_negative;

    always #10 clk = ~clk; // 50 MHz

    m2v_pcm_sequence #(.NOTE_HOLD_SAMPLES(60)) dut (
        .clk(clk), .rst_n(rst_n), .enable(1'b1), .restart(1'b0), .sample_tick(), .sample_valid(sample_valid),
        .sample_left(sample_left), .sample_right(sample_right)
    );

    task write_wav_header;
        begin
            $fwrite(wav_fd, "RIFF");
            $fwrite(wav_fd, "%c%c%c%c", 8'hA4, 8'h07, 0, 0); // 36 + 480 * 4
            $fwrite(wav_fd, "WAVEfmt ");
            $fwrite(wav_fd, "%c%c%c%c", 16, 0, 0, 0);
            $fwrite(wav_fd, "%c%c", 1, 0);       // PCM
            $fwrite(wav_fd, "%c%c", 2, 0);       // stereo
            $fwrite(wav_fd, "%c%c%c%c", 8'h80, 8'hBB, 0, 0); // 48 kHz
            $fwrite(wav_fd, "%c%c%c%c", 0, 8'hEE, 2, 0);     // 192000 B/s
            $fwrite(wav_fd, "%c%c", 4, 0);       // block align
            $fwrite(wav_fd, "%c%c", 16, 0);      // 16 bits/sample
            $fwrite(wav_fd, "data");
            $fwrite(wav_fd, "%c%c%c%c", 8'h80, 8'h07, 0, 0); // 480 * 4
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            clock_count <= 0;
            last_valid_clock <= -1;
        end else begin
            clock_count <= clock_count + 1;
            if (sample_valid) begin
                if (last_valid_clock >= 0) begin
                    valid_delta = clock_count - last_valid_clock;
                    if ((valid_delta < 1041) || (valid_delta > 1042))
                        $fatal(1, "48 kHz sample interval is %0d clocks", valid_delta);
                end
                last_valid_clock <= clock_count;
                if (sample_left !== sample_right) $fatal(1, "unexpected left/right mismatch");
                if (sample_left > 0) observed_positive <= 1'b1;
                if (sample_left < 0) observed_negative <= 1'b1;
                if (dump_enable) begin
                    $fwrite(wav_fd, "%c%c%c%c", sample_left[15:8], sample_left[23:16], sample_right[15:8], sample_right[23:16]);
                    sample_count <= sample_count + 1;
                end
            end
        end
    end

    initial begin
        sample_count = 0;
        dump_enable = 1'b0;
        observed_positive = 1'b0;
        observed_negative = 1'b0;
        wav_fd = $fopen("artifacts/m2v_pcm_48k_stereo.wav", "wb");
        if (wav_fd == 0) $fatal(1, "cannot create PCM WAV");
        write_wav_header;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        dump_enable = 1'b1;
        wait (sample_count == TARGET_SAMPLES);
        @(negedge clk);
        dump_enable = 1'b0;
        $fclose(wav_fd);
        if (!observed_positive || !observed_negative) $fatal(1, "PCM waveform has no bipolar signal");
        $display("PASS: M2-V3 PCM stream, %0d stereo frames at 48 kHz", sample_count);
        $finish;
    end
endmodule
