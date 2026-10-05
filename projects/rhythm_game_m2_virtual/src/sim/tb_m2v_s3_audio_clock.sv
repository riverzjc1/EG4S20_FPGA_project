`timescale 1ns/1ps
module tb_m2v_s3_audio_clock;
    reg clk=0,pix_clk=0,rst_n=0,enable=0;
    always #10 clk=~clk;
    always #20 pix_clk=~pix_clk;
    wire valid;wire [15:0] game_ms;
    m2v_game_scene dut(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.uart_tx(),.upload_status(),
        .menu_mode(),.auto_mode(1'b0),.rst_n(rst_n),.game_clk(clk),.pix_clk(pix_clk),.enable(enable),
        .key_rise(4'd0),.cmd_start(1'b0),.cmd_next(1'b0),.cmd_pause(1'b0),.game_ui_state(),.selected_song(),.pix_frame_start(1'b0),.pixel_x(10'd0),.pixel_y(10'd0),
        .audio_take(),.audio_session_live(),.audio_position(21'd0),.audio_advance(1'b0),.demo_pcm(24'sd0),.background_rgb(24'd0),.pixel_rgb(),.pcm_valid(valid),.pcm_left(),.pcm_right(),.game_time_ms(game_ms));
    longint enabled_cycles=0,samples=0,last_cycle=0;
    integer short_gaps=0,long_gaps=0,pauses=0,i;
    reg sampled_enable;
    always @(posedge clk) begin
        sampled_enable=enable && dut.game_reset_n;
        if(sampled_enable) enabled_cycles=enabled_cycles+1;
        #1;
        if(dut.game_reset_n) begin
            if(valid) begin
                samples=samples+1;
                if(last_cycle!=0) begin
                    if(enabled_cycles-last_cycle==1041) short_gaps=short_gaps+1;
                    else if(enabled_cycles-last_cycle==1042) long_gaps=long_gaps+1;
                    else $fatal(1,"PCM interval across pause %0d",enabled_cycles-last_cycle);
                end
                last_cycle=enabled_cycles;
            end
            if(samples!=(enabled_cycles*48000)/50000000 || game_ms!=samples/48)
                $fatal(1,"50 MHz audio/game accounting cycles=%0d samples=%0d ms=%0d",enabled_cycles,samples,game_ms);
            if(!sampled_enable && valid) $fatal(1,"sticky sample_valid while paused");
        end
    end
    initial begin
        repeat(5) @(negedge clk);rst_n=1;
        repeat(5) @(negedge clk);enable=1;
        // Pause immediately after a valid sample, and just before the next one.
        for(i=0;i<30;i=i+1) begin
            wait(valid);@(negedge clk);enable=0;pauses=pauses+1;
            repeat(7+i) @(negedge clk);enable=1;
            repeat(1040) @(negedge clk);enable=0;pauses=pauses+1;
            repeat(11) @(negedge clk);enable=1;
        end
        wait(enabled_cycles==5_000_000);@(negedge clk);enable=0;
        repeat(3) @(negedge clk);
        if(samples!=4800 || game_ms!=100 || short_gaps==0 || long_gaps==0) $fatal(1,"50 MHz insufficient rate coverage");
        $display("PASS: S3 real 50MHz/48kHz samples=%0d game_ms=%0d gaps1041=%0d gaps1042=%0d pauses=%0d",samples,game_ms,short_gaps,long_gaps,pauses);$finish;
    end
    initial begin #120_000_000;$fatal(1,"audio clock timeout");end
endmodule
