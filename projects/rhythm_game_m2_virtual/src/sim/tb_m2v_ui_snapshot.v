`timescale 1ns/1ps

module tb_m2v_ui_snapshot;
    reg src_clk = 1'b0;
    reg pix_clk = 1'b0;
    reg src_rst_n = 1'b0;
    reg pix_rst_n = 1'b0;
    reg [2:0] src_ui_state = 3'd3;
    reg src_selected_song = 1'b1;
    reg [15:0] src_time_ms = 16'd1234;
    reg [7:0] src_perfect_count = 8'd2;
    reg [7:0] src_good_count = 8'd1;
    reg [7:0] src_miss_count = 8'd0;
    reg [7:0] src_combo = 8'd3;
    reg pix_snapshot_request = 1'b0;
    wire pix_snapshot_update;
    wire [2:0] pix_ui_state;
    wire pix_selected_song;
    wire [15:0] pix_time_ms;
    wire [7:0] pix_perfect_count, pix_good_count, pix_miss_count, pix_combo, pix_max_combo;

    always #10 src_clk = ~src_clk; // 50 MHz game clock
    always #20 pix_clk = ~pix_clk; // 25 MHz pixel clock

    m2v_ui_snapshot dut (
        .src_clk(src_clk), .src_rst_n(src_rst_n), .src_ui_state(src_ui_state),
        .src_selected_song(src_selected_song), .src_time_ms(src_time_ms),
        .src_perfect_count(src_perfect_count), .src_good_count(src_good_count),
        .src_miss_count(src_miss_count), .src_combo(src_combo), .src_max_combo(8'd12), .src_note_active(4'b1010), .src_judge_type(2'd2), .src_judge_lane(2'd1), .src_judge_flash_ms(8'd180), .src_cues(121'd0),.pix_cues(),.src_spectrum(32'h12345678),
        .pix_clk(pix_clk), .pix_rst_n(pix_rst_n), .pix_snapshot_request(pix_snapshot_request),
        .pix_snapshot_update(pix_snapshot_update), .pix_ui_state(pix_ui_state),
        .pix_selected_song(pix_selected_song), .pix_time_ms(pix_time_ms),
        .pix_perfect_count(pix_perfect_count), .pix_good_count(pix_good_count),
        .pix_miss_count(pix_miss_count), .pix_combo(pix_combo), .pix_max_combo(pix_max_combo), .pix_note_active(), .pix_judge_type(), .pix_judge_lane(), .pix_judge_flash_ms(), .pix_spectrum()
    );

    task request_snapshot;
        begin
            repeat (3) begin
                repeat (12) @(negedge pix_clk);
                pix_snapshot_request=1;
                @(negedge pix_clk); pix_snapshot_request=0;
            end
            @(negedge pix_clk);
        end
    endtask

    task check_first_snapshot;
        begin
            if ((pix_ui_state !== 3'd3) || (pix_selected_song !== 1'b1) || (pix_time_ms !== 16'd1234) ||
                (pix_perfect_count !== 8'd2) || (pix_good_count !== 8'd1) || (pix_miss_count !== 0) || (pix_combo !== 8'd3) || (pix_max_combo !== 8'd12))
                $fatal(1, "first coherent UI snapshot mismatch");
        end
    endtask

    initial begin
        #45 src_rst_n = 1'b1;
        #15 pix_rst_n = 1'b1;
        request_snapshot;
        check_first_snapshot;
        src_ui_state = 3'd5; src_selected_song = 1'b0; src_time_ms = 16'd2600;
        src_perfect_count = 8'd8; src_good_count = 8'd4; src_miss_count = 8'd1; src_combo = 8'd0;
        repeat (8) @(posedge pix_clk);
        check_first_snapshot;
        request_snapshot;
        if ((pix_ui_state !== 3'd5) || (pix_selected_song !== 1'b0) || (pix_time_ms !== 16'd2600) ||
            (pix_perfect_count !== 8'd8) || (pix_good_count !== 8'd4) || (pix_miss_count !== 8'd1) || (pix_combo !== 0) || (pix_max_combo !== 8'd12))
            $fatal(1, "second coherent UI snapshot mismatch");
        $display("PASS: M2-V4 source/pixel CDC snapshot updates only on explicit request");
        $finish;
    end
endmodule
