`timescale 1ns/1ps
module tb_m2v_visual_events;
    reg clk=0,rst_n=0;always #10 clk=~clk;
    reg busy=1,ready=0,we=0;reg [9:0] wa=0;reg [7:0] wd=0,count=8;
    reg [2:0] ui=2;reg [22:0] pos=0;
    wire bg_valid,blackout;wire [2:0] bg;wire [1:0] spectrum;wire [4:0] wave;wire [7:0] executed;
    m2v_visual_events dut(.builtin_script(1'b0),.prepare_accepted(1'b1),.prepare_valid(),.prepare_id(),.prepare_due(),.clk(clk),.rst_n(rst_n),.load_busy(busy),.selected_ready(ready),
        .event_write(we),.event_address(wa),.event_data(wd),.event_count(count),.ui_state(ui),.sample_position(pos),
        .background_valid(bg_valid),.background_id(bg),.blackout(blackout),.spectrum_mode(spectrum),.wave(wave),.executed_count(executed));
    reg [63:0] words[0:7];integer i,j;
    task settle;begin repeat(180)@(negedge clk);end endtask
    task restart(input [2:0] mode);begin ui=2;settle;pos=0;ui=mode;settle;end endtask
    initial begin
        $readmemh("event_words.hex",words);
        repeat(4)@(negedge clk);rst_n=1;
        for(i=0;i<8;i=i+1)for(j=0;j<8;j=j+1)begin
            @(negedge clk);we=1;wa=i*8+j;wd=words[i][j*8+:8];
        end
        @(negedge clk);we=0;busy=0;ready=1;restart(6);
        if(!bg_valid || bg!=0 || executed!=1)$fatal(1,"first background missing");
        pos=23999;settle;if(blackout)$fatal(1,"early execution");
        pos=24000;settle;if(!blackout)$fatal(1,"blackout missing");
        ui=7;pos=48000;settle;if(!blackout || executed!=2)$fatal(1,"pause advanced events");
        ui=6;settle;if(blackout)$fatal(1,"resume restore missing");
        pos=72000;settle;if(spectrum!=1)$fatal(1,"spectrum off missing");
        pos=96000;settle;if(spectrum!=2)$fatal(1,"spectrum peak missing");
        pos=120000;settle;if(wave!=16)$fatal(1,"wave start missing");
        pos=120900;settle;if(wave!=17)$fatal(1,"wave phase not sample timed");
        ui=7;pos=121800;settle;if(wave!=17)$fatal(1,"paused wave advanced");
        ui=6;settle;if(wave!=18)$fatal(1,"wave resume");
        pos=134400;settle;if(wave[4])$fatal(1,"wave not finished");
        pos=239999;settle;if(bg!=2 || executed!=8)$fatal(1,"end sequence");
        settle;if(executed!=8)$fatal(1,"duplicate event");
        restart(3);if(bg!=0 || blackout || spectrum || executed!=1)$fatal(1,"PLAY replay state leak");
        // Mode masking, same timestamp ordering and maximum event capacity.
        ui=2;busy=1;count=128;settle;
        for(i=0;i<128;i=i+1)for(j=0;j<8;j=j+1)begin
            @(negedge clk);we=1;wa=i*8+j;
            case(j)4:wd=2;5:wd=2;6:wd=i%2;default:wd=0;endcase
        end
        @(negedge clk);we=0;busy=0;restart(3);repeat(3000)@(negedge clk);
        if(executed!=128 || blackout)$fatal(1,"mode mask / max count");
        restart(6);repeat(3000)@(negedge clk);if(executed!=128 || !blackout)$fatal(1,"same timestamp ordering");
        ui=5;settle;if(bg_valid || blackout || wave[4])$fatal(1,"Result state leak");
        count=0;restart(3);if(executed || bg_valid || blackout || spectrum || wave[4])$fatal(1,"no-event fallback");
        $display("PASS: VISUAL EVENTS sample deadlines / modes / Pause / Replay / Result / same-time / max128 / empty");$finish;
    end
endmodule
