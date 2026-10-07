`timescale 1ns/1ps
module tb_m2v_m5_sequence #(parameter LOOP=1);
    reg clk=0,rst_n=0,enable=0,paused=0,tick=0,ready=1,done=0,bank=0,valid=0;
    always #5 clk=~clk;
    wire load,request,idle;wire [31:0] sector,late;wire [7:0] index;wire [2:0] state;
    m2v_animation_loader #(.FRAME_COUNT(4),.LOOP(LOOP)) dut(.static_prefetch(1'b0),.static_due(1'b1),.committed_sector(),.committed_valid(),
        .clk(clk),.rst_n(rst_n),.enable(enable),.paused(paused),.tick(tick),
        .sequence_sector(32'd16384),.static_sector(32'd4096),.decoder_ready(ready),.write_started(!ready),.write_done(done),.display_valid(valid),.display_bank(bank),
        .load_start(load),.load_sector(sector),.switch_toggle(request),.idle(idle),
        .current_frame(index),.late_ticks(late),.failed(),.state_debug(state));
    integer cycles=0,loads=0,commits=0,countdown=0,pending=0,checks=0;
    reg seen=0,complete=0;
    reg [7:0] last_index=0;
    always @(negedge clk)if(rst_n)begin
        cycles=cycles+1;done=0;
        if(load)begin
            if(!ready || pending || !valid)$fatal(1,"M5 overwrite/incomplete front");
            loads=loads+1;ready=0;complete=0;
            countdown=loads%2 ? 19:143; // alternate card delays, including many deadlines
            if(sector!=4096 && (sector<16384 || (sector-16384)%1801!=0))$fatal(1,"M5 sector stride");
        end
        if(countdown>0)begin countdown=countdown-1;if(countdown==0)begin done=1;ready=1;complete=1;end end
        if(request!=seen)begin
            if(!complete)$fatal(1,"M5 half-frame switch");
            seen=request;pending=1;checks=checks+1;
        end
        if(pending && cycles%37==0)begin bank=~bank;pending=0;commits=commits+1;end
        if(index!=last_index)begin
            if(!complete)$fatal(1,"M5 incomplete index");
            last_index=index;checks=checks+1;
        end
        if(enable && !paused && cycles%23==0)tick=1;else tick=0;
    end
    reg clock_enable=0,clock_pause=0;reg [20:0] pos=0;wire sample_tick;
    m2v_animation_clock #(.CLK_HZ(100),.FPS(2),.SAMPLE_RATE(20),.AUDIO_TIMELINE(1)) deadline(
        .clk(clk),.rst_n(rst_n),.enable(clock_enable),.paused(clock_pause),.sample_position(pos),.tick(sample_tick));
    integer ticks=0;
    always @(negedge clk)if(sample_tick)ticks=ticks+1;
    reg ui_enable=1,ui_checked=0;
    genvar rate;
    generate for(rate=0;rate<6;rate=rate+1)begin : ui_rates
        localparam FPS=rate==0 ? 1:rate==1 ? 2:rate==2 ? 4:rate==3 ? 6:rate==4 ? 8:30;
        wire deadline_tick;
        integer count=0;
        m2v_animation_clock #(.CLK_HZ(120),.FPS(FPS)) clock_under_test(
            .clk(clk),.rst_n(rst_n),.enable(ui_enable),.paused(1'b0),
            .sample_position(21'd0),.tick(deadline_tick));
        always @(negedge clk)if(deadline_tick)count=count+1;
        initial begin wait(rst_n);repeat(240)@(negedge clk);#1;
            if(count!=FPS*2)$fatal(1,"M5 UI FPS %0d count %0d",FPS,count);end
    end endgenerate
    initial begin wait(rst_n);repeat(240)@(negedge clk);#2;ui_enable=0;ui_checked=1;end
    reg missing_enable=0,missing_ready=1;
    wire missing_load,missing_idle,missing_failed,missing_switch;
    m2v_animation_loader missing(.static_prefetch(1'b0),.static_due(1'b1),.committed_sector(),.committed_valid(),
        .clk(clk),.rst_n(rst_n),.enable(missing_enable),.paused(1'b0),.tick(1'b1),
        .sequence_sector(32'd16384),.static_sector(32'd4096),.decoder_ready(missing_ready),.write_started(1'b0),.write_done(1'b0),
        .display_valid(valid),.display_bank(1'b0),.load_start(missing_load),.load_sector(),
        .switch_toggle(missing_switch),.idle(missing_idle),.failed(missing_failed),
        .current_frame(),.late_ticks(),.state_debug());
    integer saved,saved_loads;
    initial begin
        #23;rst_n=1;valid=1;repeat(5)@(negedge clk);
        if(loads!=0 || !idle)$fatal(1,"M5 static fallback");
        enable=1;wait(state==3);paused=1;saved=commits;
        repeat(100)@(negedge clk);if(commits!=saved)$fatal(1,"M5 pause commit");
        paused=0;wait(commits>=3);
        if(LOOP)begin wait(commits>=5);if(late==0)$fatal(1,"M5 delay not exercised");end
        else begin wait(index==3 && state==1);saved_loads=loads;repeat(300)@(negedge clk);
            if(loads!=saved_loads || index!=3)$fatal(1,"M5 nonloop end");end
        enable=0;wait(idle);if(index!=0)$fatal(1,"M5 restore static");
        enable=1;wait(commits>saved+4);enable=0;wait(idle); // second UI session/replay
        clock_enable=1;pos=9;repeat(4)@(negedge clk);if(ticks!=0)$fatal(1,"M5 early sample frame");
        pos=10;repeat(4)@(negedge clk);if(ticks!=1)$fatal(1,"M5 sample deadline");
        clock_pause=1;pos=20;repeat(10)@(negedge clk);if(ticks!=1)$fatal(1,"M5 clock pause");
        clock_pause=0;repeat(4)@(negedge clk);if(ticks!=2)$fatal(1,"M5 resume deadline");
        pos=0;repeat(4)@(negedge clk);pos=10;repeat(4)@(negedge clk);
        if(ticks!=3)$fatal(1,"M5 replay sample phase");
        missing_enable=1;wait(missing_load);@(negedge clk);missing_ready=0;
        repeat(4)@(negedge clk);missing_ready=1;wait(missing_failed);wait(missing_idle);
        if(missing_switch)$fatal(1,"M5 missing asset switched front");
        if(!ui_checked)$fatal(1,"M5 UI FPS checks incomplete");
        enable=1;wait(!ready);rst_n=0;
        #1;if(state!=0 || load || request || index!=0)$fatal(1,"M5 inflight reset");
        enable=0;ready=1;done=0;pending=0;countdown=0;seen=0;last_index=0;
        repeat(4)@(negedge clk);rst_n=1;wait(idle);
        $display("PASS: M5 sequence loop=%0d loads=%0d commits=%0d checks=%0d late=%0d static/prefetch/blank/slow/pause/replay/sample/missing/reset",LOOP,loads,commits,checks,late);$finish;
    end
    initial begin #200000;$fatal(1,"M5 sequence timeout");end
endmodule
