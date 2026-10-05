`timescale 1ns/1ps
module tb_m2v_s3_scene;
    reg clk=0, pix_clk=0, rst_n=0, enable=0, frame=0;
    reg [3:0] keys=0;
    reg [9:0] x=20,y=240;
    wire [23:0] rgb;
    wire valid;
    wire signed [23:0] left,right;
    wire [15:0] game_ms;
    always #10 clk=~clk;
    initial begin #7; forever #17 pix_clk=~pix_clk; end
    integer fp=0;
    always @(negedge pix_clk) begin fp=(fp+1)%100; frame=(fp==0); end
    m2v_game_scene #(.GAME_CLK_HZ(480000)) dut (.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(),.upload_status(),
        .menu_mode(),.auto_mode(1'b0),
        .rst_n(rst_n),.game_clk(clk),.pix_clk(pix_clk),.enable(enable),.key_rise(keys),
        .cmd_start(1'b0),.cmd_next(1'b0),.cmd_pause(1'b0),.game_ui_state(),.selected_song(),.pix_frame_start(frame),.pixel_x(x),.pixel_y(y),.audio_take(),.audio_session_live(),.audio_position(21'd0),.audio_advance(1'b0),.demo_pcm(24'sd0),.background_rgb(24'h123456),
        .pixel_rgb(rgb),.pcm_valid(valid),.pcm_left(left),.pcm_right(right),.game_time_ms(game_ms)
    );
    integer samples=0, blocks=0, consumed=0, updates=0;
    reg [107:0] prev_bundle=0;
    reg was_frame;
    always @(posedge clk) begin
        if (!dut.game_reset_n) begin samples=0; consumed=0; blocks=0; end
        else begin
            if (valid) consumed=consumed+1;
            #1;
            if(valid) begin
                samples=samples+1;
                if(left!==right || (left!==24'sd2000000 && left!==-24'sd2000000)) $fatal(1,"PCM data");
            end
            if(game_ms!==samples/48) $fatal(1,"audio/game drift samples=%0d ms=%0d",samples,game_ms);
            if(dut.spectrum_valid) blocks=blocks+1;
            if(blocks!=consumed/64) $fatal(1,"spectrum sample accounting");
        end
    end
    always @(posedge pix_clk) begin
        was_frame=frame;
        #2;
        if(rst_n) begin
            if(dut.u_snapshot.visible_bundle!==prev_bundle && !was_frame) $fatal(1,"mid-frame snapshot change");
            if(dut.pix_update) updates=updates+1;
        end
        prev_bundle=dut.u_snapshot.visible_bundle;
    end
    task settle; begin repeat(310) @(negedge pix_clk); end endtask
    task pause_check;
        integer t,n; reg [31:0] phase,acc; reg [3:0] active;
        begin
            @(negedge clk); enable=0;
            repeat(3) @(negedge clk);
            t=game_ms;n=samples;phase=dut.u_pcm.phase_acc;acc=dut.u_pcm.sample_acc;active=dut.note_active;
            settle;
            if(game_ms!=t || samples!=n || valid || dut.note_active!=active || dut.u_pcm.phase_acc!=phase || dut.u_pcm.sample_acc!=acc)
                $fatal(1,"pause state not held");
            if(dut.pix_ui_state!=4 || dut.pix_time_ms!=t || dut.pix_note_active!=active) $fatal(1,"pause snapshot");
            @(negedge clk);enable=1;
        end
    endtask
    task hit(input integer ms, input integer lane, input integer kind, input integer expected_p, input integer expected_g);
        begin
            wait(game_ms==ms);
            @(negedge clk);keys=1<<lane;
            @(negedge clk);keys=0;
            if(dut.note_active[lane] || dut.judge_type!=kind || dut.judge_lane!=lane || dut.perfect_count!=expected_p || dut.good_count!=expected_g)
                $fatal(1,"judgement ms=%0d lane=%0d",ms,lane);
            pause_check;
            // Snapshot of the held feedback must render the correct lane color.
            x=160+lane*96;y=388;#1;
            if(rgb!==(kind==1 ? 24'h6ef5ff : 24'hffd055)) $fatal(1,"judgement pixel %h",rgb);
            x=20;y=240;#1;
            if(rgb!==24'h123456) $fatal(1,"transparent region");
            @(negedge clk);keys=1<<lane;
            @(negedge clk);keys=0;
            if(dut.perfect_count!=expected_p || dut.good_count!=expected_g) $fatal(1,"duplicate hit");
        end
    endtask
    initial begin
        repeat(5) @(negedge clk);rst_n=1;
        repeat(5) @(negedge clk);enable=1;
        hit(950,0,2,0,1);
        hit(1500,1,1,1,1);
        hit(2050,2,2,1,2);
        wait(game_ms==2575);@(negedge clk);
        if(dut.miss_count!=0 || !dut.note_active[3]) $fatal(1,"premature MISS");
        wait(dut.miss_count==1);pause_check;
        if(dut.note_active!=0 || dut.combo!=0 || dut.max_combo!=3 || dut.pix_miss!=1 || dut.pix_note_active!=0)
            $fatal(1,"final judgement snapshot");
        x=448;y=388;#1;if(rgb!==24'hff728b) $fatal(1,"MISS pixel");
        if(blocks<1900 || updates<100 || dut.pix_spectrum==0) $fatal(1,"insufficient coverage");
        $display("PASS: S3 scene early GOOD / PERFECT / late GOOD / MISS, pause, audio timebase, spectrum blocks=%0d snapshots=%0d samples=%0d",blocks,updates,samples);
        $finish;
    end
    initial begin #40_000_000;$fatal(1,"scene timeout");end
endmodule
