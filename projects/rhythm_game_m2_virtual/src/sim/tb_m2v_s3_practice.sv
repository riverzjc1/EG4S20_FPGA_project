`timescale 1ns/1ps
module tb_m2v_s3_practice;
    reg clk=0,rst_n=0,pause_switch=0;
    reg [3:0] key_n=4'b1111;
    always #10 clk=~clk;
    wire [3:0] press;
    wire pause_down;
    genvar k;
    generate for(k=0;k<4;k=k+1) begin : buttons
        m2v_board_button #(.DEBOUNCE_CYCLES(4)) b(
            .clk(clk),.rst_n(rst_n),.key_n(key_n[k]),.press(press[k]),.down());
    end endgenerate
    m2v_board_button #(.DEBOUNCE_CYCLES(4)) pb(
        .clk(clk),.rst_n(rst_n),.key_n(!pause_switch),.press(),.down(pause_down));
    wire [2:0] state;
    wire [15:0] game_ms;
    wire start=press[1] && (state==1 || state==2 || state==5);
    wire pause_cmd=(state==3 && pause_down) || (state==4 && !pause_down);
    rhythm_m2_ui_controller #(.CLK_HZ(1000),.INTRO_MS(1)) ui(.cmd_previous(1'b0),.set_selected(1'b0),.selected_value(5'd0),.song_available(32'd3),.intro_finished(1'b0),
        .clk(clk),.rst_n(rst_n),.cmd_start(start),.cmd_next(1'b0),
        .cmd_pause(pause_cmd),.game_finished(game_ms>=8400),
        .ui_state(state),.selected_song(),.ui_time_ms());
    wire [7:0] perfect,good,miss,combo,max_combo;
    wire [3:0] active;
    rhythm_game_core #(.EXTERNAL_TICK(1),.PRACTICE(1)) game(
        .clk(clk),.rst_n(rst_n && state>=3),.enable(state==3),.tick_ms(1'b1),
        .key_rise(state==3 ? press : 4'b0000),.game_time_ms(game_ms),
        .perfect_count(perfect),.good_count(good),.miss_count(miss),
        .combo(combo),.max_combo(max_combo),.note_active(active),
        .judge_type(),.judge_lane(),.judge_flash_ms());
    reg [15:0] render_ms=0;
    reg [9:0] x=70;
    wire [23:0] rgb;
    rhythm_renderer #(.PRACTICE(1)) renderer(
        .pixel_x(x),.pixel_y(10'd198),.game_time_ms(render_ms),
        .combo(8'd0),.note_active(4'b1111),.judge_type(2'd0),
        .judge_lane(2'd0),.judge_flash_ms(8'd0),
        .red(rgb[23:16]),.green(rgb[15:8]),.blue(rgb[7:0]));
    task tap(input integer lane);
        begin
            @(negedge clk);key_n[lane]=0;
            repeat(12) @(negedge clk);
            key_n[lane]=1;
            repeat(12) @(negedge clk);
        end
    endtask
    integer paused_time;
    initial begin
        render_ms=2000;#1;if(rgb!==24'hff648a)$fatal(1,"lane0 render time");
        render_ms=4000;x=118;#1;if(rgb!==24'hffb74d)$fatal(1,"lane1 render time");
        render_ms=6000;x=166;#1;if(rgb!==24'h5ce1e6)$fatal(1,"lane2 render time");
        render_ms=8000;x=214;#1;if(rgb!==24'haa8cff)$fatal(1,"lane3 render time");
        repeat(4) @(negedge clk);rst_n=1;
        wait(state==1);tap(1);if(state!=2)$fatal(1,"TITLE to SELECT");
        tap(1);if(state!=3)$fatal(1,"SELECT to PLAY");
        // Short bounce is rejected; a held key generates only one hit.
        @(negedge clk);key_n[0]=0;
        @(negedge clk);key_n[0]=1;
        repeat(12) @(negedge clk);
        if(perfect!=0 || good!=0)$fatal(1,"bounce/early key scored");
        wait(game_ms==1994);tap(0);
        if(perfect!=1 || combo!=1)$fatal(1,"first note / held key");
        wait(game_ms==3000);@(negedge clk);pause_switch=1;
        wait(state==4);@(negedge clk);paused_time=game_ms;
        repeat(40) @(negedge clk);
        if(game_ms!=paused_time)$fatal(1,"pause did not freeze");
        pause_switch=0;wait(state==3);
        wait(game_ms==4144);tap(1);
        if(good!=1 || combo!=2)$fatal(1,"wide GOOD window");
        wait(game_ms==5994);tap(0); // Wrong lane cannot hit lane 2.
        wait(game_ms==6310);
        if(miss!=1 || active[2]!=0 || combo!=0)$fatal(1,"wrong-key MISS");
        wait(game_ms==7994);tap(3);
        wait(state==5);
        if(perfect!=2 || good!=1 || miss!=1 || max_combo!=2 || active!=0)
            $fatal(1,"practice result counters");
        tap(1);if(state!=2 || game_ms!=0)$fatal(1,"result restart reset");
        $display("PASS: S3 practice 2/4/6/8s render, debounced keys, PERFECT/GOOD/MISS, pause/resume, result/restart");
        $finish;
    end
    initial begin #1_000_000;$fatal(1,"practice timeout");end
endmodule
