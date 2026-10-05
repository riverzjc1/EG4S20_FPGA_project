`timescale 1ns/1ps
// Production serial preview versus the unchanged parallel expression. Scores,
// lane heads, all judgement/timer/Auto outputs must match on EVERY clock.
module tb_m2v_shared_preview;
    reg clk=0,rst_n=0,enable=0,advance=0,auto_mode=0,song=0,custom=1;
    always #10 clk=~clk;
    reg [22:0] position=0;
    reg [3:0] keys=0,ready=15;
    reg [91:0] targets=0;
    reg [43:0] counts={4{11'd256}};
    wire [43:0] heads[0:1];wire [120:0] cues[0:1];
    wire [10:0] perfect[0:1],good[0:1],miss[0:1],combo[0:1],maxcombo[0:1];
    wire [16:0] ms[0:1];wire [1:0] judge[0:1],lane[0:1];
    wire [7:0] flash[0:1];wire [3:0] auto_keys[0:1];
    genvar g;
    generate for(g=0;g<2;g=g+1)begin : variant
        m2v_song_game #(.COUNT_BITS(11),.SONG2_FORMAL(1),.CUSTOM_ENABLE(1),.SAMPLE_BITS(23),.SONG2_ENABLE(1),.SERIAL_PREVIEW(g)) dut(
            .clk(clk),.rst_n(rst_n),.enable(enable),.advance(advance),.auto_mode(auto_mode),.song_select(song),
            .sample_position(position),.key_rise(keys),.custom_mode(custom),.custom_targets(targets),.custom_counts(counts),
            .custom_target_valid(ready),.custom_heads(heads[g]),.game_time_ms(ms[g]),.perfect_count(perfect[g]),
            .good_count(good[g]),.miss_count(miss[g]),.combo(combo[g]),.max_combo(maxcombo[g]),.judge_type(judge[g]),
            .judge_lane(lane[g]),.judge_flash_ms(flash[g]),.cues(cues[g]),.auto_keys(auto_keys[g]));
    end endgenerate
    integer cycles=0,checks=0,seed=19840123,n,k,boundary,delta;
    reg [22:0] base;
    always @(posedge clk)begin
        #2;
        if(rst_n)begin
            if({heads[0],ms[0],perfect[0],good[0],miss[0],combo[0],maxcombo[0],judge[0],lane[0],flash[0],cues[0][120:32],auto_keys[0]} !==
               {heads[1],ms[1],perfect[1],good[1],miss[1],combo[1],maxcombo[1],judge[1],lane[1],flash[1],cues[1][120:32],auto_keys[1]})
                $fatal(1,"Preview optimization changed gameplay at cycle %0d",cycles);
            cycles=cycles+1;
        end
    end
    task stable_preview;
        begin
            repeat(custom ? 5:16)@(negedge clk);
            if(cues[0][31:0]!==cues[1][31:0])$fatal(1,"Preview threshold mismatch position=%0d parallel=%h shared=%h",position,cues[0][31:0],cues[1][31:0]);
            checks=checks+1;
        end
    endtask
    initial begin
        repeat(4)@(negedge clk);rst_n=1;
        // Inclusive approach thresholds, both previews, all lanes. Include
        // out-of-preview, arrived, cached-invalid and 23-bit high timestamps.
        for(n=0;n<2;n=n+1)begin
            song=n;
            for(boundary=0;boundary<=17;boundary=boundary+1)
                for(delta=-1;delta<=1;delta=delta+1)begin
                    position=23'd7600000;
                    for(k=0;k<4;k=k+1)targets[k*23+:23]=position+boundary*(n ? 1200:1800)+delta+k;
                    ready=15;stable_preview();ready=5;stable_preview();
                end
        end
        // Rapid changes exercise the shared pipeline while judgement remains
        // identical even for simultaneous four-lane hits and Auto switching.
        enable=1;
        for(n=0;n<500;n=n+1)begin
            @(negedge clk);position=100000+n*100;ready=$random(seed);keys=$random(seed);
            song=n[2];auto_mode=n[5];advance=n[0];
            for(k=0;k<4;k=k+1)begin
                case(n%7)
                    0:delta=-14401;1:delta=-14400;2:delta=-4800;
                    3:delta=0;4:delta=4800;5:delta=14400;default:delta=14401;
                endcase
                targets[k*23+:23]=position+delta+k;
            end
            @(negedge clk);keys=0;advance=0;
            if(n%19==0)begin enable=0;stable_preview();enable=1;end
        end
        enable=0;auto_mode=0;stable_preview();
        custom=0;ready=15;
        for(n=0;n<2;n=n+1)begin song=n;position=0;stable_preview();position=48000;stable_preview();end
        rst_n=0;repeat(3)@(negedge clk);rst_n=1;stable_preview();
        $display("PASS: SHARED PREVIEW exact thresholds=%0d gameplay clocks=%0d reset/cache/Manual/Auto/chords/Pause",checks,cycles);$finish;
    end
    initial begin #10000000;$fatal(1,"Shared preview timeout");end
endmodule
