`timescale 1ns/1ps
module tb_m2v_s3_snapshot_stress #(parameter FORMAL_CUES=0,EVENT_CUES=1);
    reg src_clk=0,pix_clk=0,rst_n=0,request=0,run_src=1;
    integer src_half=13,pix_half=20;
    always begin #(src_half); if(run_src) src_clk=~src_clk; end
    initial begin #7;forever begin #(pix_half);pix_clk=~pix_clk;end end
    reg [15:0] serial=0;
    wire [120:0] source_cues={serial,~serial,serial,~serial,serial,~serial,serial,serial[8:0]};
    wire [107:0] base_source={serial[7:0]^8'ha5,serial[2:0],serial[0],serial,serial[7:0],~serial[7:0],
        serial[15:8],serial[7:0]^8'h5a,serial[3:0],serial[1:0],~serial[1:0],
        serial[7:0]+8'd7,serial,~serial};
    wire [228:0] source={(FORMAL_CUES ? source_cues:121'd0),base_source};
    wire [228:0] visible;
    wire [9:0] visual_source=EVENT_CUES ? serial[9:0]:10'd768;
    wire [9:0] visual_visible;
    wire update;
    m2v_ui_snapshot #(.FORMAL_CUES(FORMAL_CUES),.EVENT_ENABLE(EVENT_CUES)) dut(.src_visual(visual_source),.pix_visual(visual_visible),.pix_library_song(),.pix_library_available(),.src_library_song(5'd0),.src_library_available(32'd0),
        .src_clk(src_clk),.src_rst_n(rst_n),.src_ui_state(source[99:97]),.src_selected_song(source[96]),
        .src_time_ms(source[95:80]),.src_perfect_count(source[79:72]),.src_good_count(source[71:64]),
        .src_miss_count(source[63:56]),.src_combo(source[55:48]),.src_max_combo(source[107:100]),.src_note_active(source[47:44]),
        .src_judge_type(source[43:42]),.src_judge_lane(source[41:40]),.src_judge_flash_ms(source[39:32]),
        .src_cues(source_cues),.pix_cues(visible[228:108]),.src_spectrum(source[31:0]),.pix_clk(pix_clk),.pix_rst_n(rst_n),.pix_snapshot_request(request),
        .pix_snapshot_update(update),.pix_ui_state(visible[99:97]),.pix_selected_song(visible[96]),
        .pix_time_ms(visible[95:80]),.pix_perfect_count(visible[79:72]),.pix_good_count(visible[71:64]),
        .pix_miss_count(visible[63:56]),.pix_combo(visible[55:48]),.pix_max_combo(visible[107:100]),.pix_note_active(visible[47:44]),
        .pix_judge_type(visible[43:42]),.pix_judge_lane(visible[41:40]),.pix_judge_flash_ms(visible[39:32]),
        .pix_spectrum(visible[31:0]));
    reg [228:0] sampled_source, expected, previous=0;
    reg [9:0] sampled_visual,expected_visual=0,previous_visual=0;
    reg old_ack, sampled_request;
    integer captures=0,commits=0,total_commits=0,busy_requests=0;
    always @(negedge src_clk) if(rst_n) serial<=serial+1'b1;
    always @(posedge src_clk) begin
        sampled_source=source;sampled_visual=visual_source;old_ack=dut.ack_toggle_src;
        #1;
        if(rst_n && old_ack!==dut.ack_toggle_src) begin
            expected=sampled_source;expected_visual=sampled_visual;captures=captures+1;
            if(dut.held_bundle!=={expected_visual,37'd0,expected}) $fatal(1,"mixed source capture");
        end
    end
    always @(posedge pix_clk) begin
        sampled_request=request;
        if(rst_n && request && dut.busy_pix && dut.ack_sync_pix[2]!=dut.req_toggle_pix) busy_requests=busy_requests+1;
        #2;
        if(rst_n) begin
            if(update) begin
                if(!sampled_request || visible!==expected || visual_visible!==expected_visual) $fatal(1,"torn or off-boundary snapshot");
                commits=commits+1;total_commits=total_commits+1;
                if(commits>captures) $fatal(1,"duplicate commit");
            end else if(visible!==previous || visual_visible!==previous_visual) $fatal(1,"unannounced visible update");
        end else if(visible!==0 || visual_visible!==0 || update) $fatal(1,"reset did not clear snapshot");
        previous=visible;previous_visual=visual_visible;
    end
    integer i,phase;
    initial begin
        repeat(4) @(negedge pix_clk);rst_n=1;
        for(phase=0;phase<3;phase=phase+1) begin
            for(i=0;i<1000;i=i+1) begin
                @(negedge pix_clk);request=(i%3!=0);
                if(i==200)run_src=0;
                if(i==230)run_src=1;
            end
            // Reset while requests remain in flight; restart at another ratio.
            @(negedge pix_clk);rst_n=0;request=0;
            repeat(5) @(negedge pix_clk);
            captures=0;commits=0;expected=0;expected_visual=0;
            src_half=phase==0 ? 29 : 7;pix_half=phase==0 ? 11 : 23;
            rst_n=1;
        end
        if(total_commits<100 || busy_requests<100) $fatal(1,"insufficient CDC pressure");
        $display("PASS: S3 coherent CDC (229 formal + 37 catalog + 10 visual bits) commits=%0d busy_requests=%0d, three ratios, stopped source, in-flight reset",total_commits,busy_requests);$finish;
    end
    initial begin #1_000_000;$fatal(1,"CDC timeout");end
endmodule
