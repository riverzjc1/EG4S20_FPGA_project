`timescale 1ns/1ps

module tb_audio_visualizer_prototype;
    reg clk;
    reg rst_n;
    reg signed [15:0] pcm_sample;
    reg sample_valid;
    wire [7:0] level_0, level_1, level_2, level_3;
    wire frame_valid;
    reg de;
    reg [9:0] pixel_x, pixel_y;
    wire overlay_en;
    wire [15:0] overlay_rgb565;
    integer errors;
    integer index;
    integer frame_seen;

    pcm_spectrum_4band u_spectrum (
        .clk(clk), .rst_n(rst_n), .pcm_sample(pcm_sample), .sample_valid(sample_valid),
        .level_0(level_0), .level_1(level_1), .level_2(level_2), .level_3(level_3),
        .frame_valid(frame_valid)
    );

    spectrum_overlay_4band u_overlay (
        .de(de), .pixel_x(pixel_x), .pixel_y(pixel_y),
        .level_0(level_0), .level_1(level_1), .level_2(level_2), .level_3(level_3),
        .overlay_en(overlay_en), .overlay_rgb565(overlay_rgb565)
    );

    always #10 clk = ~clk;

    // frame_valid is registered by the analyzer; record its full-cycle pulse so
    // checks are not coupled to the testbench drive task's final clock edge.
    always @(posedge clk) begin
        if (frame_valid)
            frame_seen = frame_seen + 1;
    end

    function signed [15:0] sine_bin2;
        input [5:0] n;
        reg signed [15:0] magnitude;
        begin
            case (n[3:0])
                4'd0, 4'd8: magnitude = 16'sd0;
                4'd1, 4'd7, 4'd9, 4'd15: magnitude = 16'sd3196;
                4'd2, 4'd6, 4'd10, 4'd14: magnitude = 16'sd5793;
                4'd3, 4'd5, 4'd11, 4'd13: magnitude = 16'sd7568;
                4'd4, 4'd12: magnitude = 16'sd8192;
                default: magnitude = 16'sd0;
            endcase
            sine_bin2 = n[4] ? -magnitude : magnitude;
        end
    endfunction

    function signed [15:0] sine_bin4;
        input [5:0] n;
        reg signed [15:0] magnitude;
        begin
            case (n[2:0])
                3'd0, 3'd4: magnitude = 16'sd0;
                3'd1, 3'd3, 3'd5, 3'd7: magnitude = 16'sd5793;
                3'd2, 3'd6: magnitude = 16'sd8192;
                default: magnitude = 16'sd0;
            endcase
            sine_bin4 = n[3] ? -magnitude : magnitude;
        end
    endfunction

    task apply_reset;
        begin
            rst_n = 1'b0;
            sample_valid = 1'b0;
            pcm_sample = 16'sd0;
            repeat (3) @(posedge clk);
            rst_n = 1'b1;
            @(posedge clk);
        end
    endtask

    task send_bin2_frame;
        begin
            for (index = 0; index < 64; index = index + 1) begin
                pcm_sample = sine_bin2(index[5:0]);
                sample_valid = 1'b1;
                @(posedge clk);
                #1;
                sample_valid = 1'b0;
                @(posedge clk);
            end
        end
    endtask

    task send_bin4_frame;
        begin
            for (index = 0; index < 64; index = index + 1) begin
                pcm_sample = sine_bin4(index[5:0]);
                sample_valid = 1'b1;
                @(posedge clk);
                #1;
                sample_valid = 1'b0;
                @(posedge clk);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        rst_n = 1'b0;
        pcm_sample = 16'sd0;
        sample_valid = 1'b0;
        de = 1'b1;
        pixel_x = 10'd0;
        pixel_y = 10'd0;
        errors = 0;
        frame_seen = 0;

        apply_reset;
        send_bin2_frame;
        #1;
        if (frame_seen != 1 || !(level_1 > level_0 && level_1 > level_2 && level_1 > level_3)) begin
            $display("FAIL bin2: levels=%0d,%0d,%0d,%0d", level_0, level_1, level_2, level_3);
            errors = errors + 1;
        end else begin
            $display("PASS bin2: levels=%0d,%0d,%0d,%0d", level_0, level_1, level_2, level_3);
        end

        // No reset here: the analyzer must start a clean second 64-sample frame.
        send_bin4_frame;
        #1;
        if (frame_seen != 2 || !(level_2 > level_0 && level_2 > level_1 && level_2 > level_3)) begin
            $display("FAIL bin4: levels=%0d,%0d,%0d,%0d", level_0, level_1, level_2, level_3);
            errors = errors + 1;
        end else begin
            $display("PASS bin4: levels=%0d,%0d,%0d,%0d", level_0, level_1, level_2, level_3);
        end

        pixel_x = 10'd350;
        pixel_y = 10'd400;
        #1;
        if (!overlay_en || overlay_rgb565 != 16'h07e0) begin
            $display("FAIL overlay: en=%b color=%h", overlay_en, overlay_rgb565);
            errors = errors + 1;
        end else begin
            $display("PASS overlay: en=%b color=%h", overlay_en, overlay_rgb565);
        end

        if (errors == 0)
            $display("PASS: audio_visualizer_prototype Errors: 0");
        else
            $display("FAIL: audio_visualizer_prototype Errors: %0d", errors);
        $finish;
    end
endmodule
