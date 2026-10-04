`timescale 1ns/1ps
module tb_m2v_m3_player #(parameter integer PREVIEW_MS=600);
    reg clk=0,rst_n=0,enable=1,advance=0,auto_mode=0;
    reg [20:0] pos=0;
    reg [3:0] keys=0;
    always #10 clk=~clk;
    wire [7:0] p,g,m,c,max_c,flash;
    wire [15:0] ms;
    wire [1:0] judge,lane;
    wire [120:0] cues;
    wire [3:0] auto_keys;
    m2v_song_game #(.PREVIEW_MS(PREVIEW_MS)) dut(
        .custom_mode(1'b0),.custom_targets(92'd0),.custom_counts(44'd0),.custom_target_valid(4'd0),.custom_heads(),
        .clk(clk),.rst_n(rst_n),.enable(enable),.advance(advance),.song_select(1'b0),.auto_mode(auto_mode),
        .sample_position(pos),.key_rise(keys),.game_time_ms(ms),.perfect_count(p),.good_count(g),.miss_count(m),
        .combo(c),.max_combo(max_c),.judge_type(judge),.judge_lane(lane),.judge_flash_ms(flash),.cues(cues),.auto_keys(auto_keys));
    reg [27:0] chart[0:83];
    reg seen[0:83];
    integer i,j,k,stage,first,second,first_lane,total,checks=0,t,d,bitno;
    reg [3:0] mask;
    reg [31:0] expected;
    task reset_game(input bit mode);
        begin @(negedge clk);rst_n=0;auto_mode=mode;pos=0;keys=0;advance=0;enable=1;
            repeat(3)@(negedge clk);rst_n=1;repeat(3)@(negedge clk);end
    endtask
    task step(input integer sample,input [3:0] key,input bit adv);
        begin @(negedge clk);pos=sample;keys=key;advance=adv;
            @(negedge clk);keys=0;advance=0;checks=checks+1;end
    endtask
    task whole_chart(input bit mode);
        begin
            reset_game(mode);i=0;
            while(i<84)begin
                t=chart[i]>>4;mask=0;
                while(i<84 && (chart[i]>>4)==t)begin mask[chart[i][1:0]]=1;i=i+1;end
                // Real and automatic events deliberately coincide: OR must judge once.
                step(t,mask,1);step(t,mask,0);
            end
            if(p!=84 || g!=0 || m!=0 || max_c!=84 || c!=84)$fatal(1,"full chart mode=%0d counts=%0d/%0d/%0d max=%0d",mode,p,g,m,max_c);
            step(1920000,0,1);repeat(40)@(negedge clk);
            if(p+g+m!=84)$fatal(1,"chart end duplicate/out of bounds");
        end
    endtask
    initial begin
        $readmemh("chart.mem",chart);first=chart[0]>>4;first_lane=chart[0][1:0];second=0;
        for(j=1;j<84;j=j+1)if(second==0 && chart[j][1:0]==first_lane)second=chart[j]>>4;
        mask=1<<first_lane;
        reset_game(0);step(first-4800,mask,0);if(p!=1 || g!=0)$fatal(1,"early P inclusive");
        reset_game(0);step(first+4800,mask,0);if(p!=1)$fatal(1,"late P inclusive");
        reset_game(0);step(first-4801,mask,0);if(g!=1)$fatal(1,"early GOOD");
        reset_game(0);step(first+4801,mask,0);if(g!=1)$fatal(1,"late GOOD");
        reset_game(0);step(first-14400,mask,0);if(g!=1)$fatal(1,"early G inclusive");
        reset_game(0);step(first+14400,mask,0);if(g!=1)$fatal(1,"late G inclusive");
        reset_game(0);step(first-14401,mask,0);if(p+g+m!=0)$fatal(1,"too early must ignore");
        step(first+14401,0,0);if(m!=1 || c!=0)$fatal(1,"MISS boundary");
        reset_game(0);step(first,(1<<((first_lane+1)%4)),0);if(p+g!=0)$fatal(1,"wrong key scored");
        step(first,mask,0);if(p!=1)$fatal(1,"right key");step(first,mask,0);if(p!=1)$fatal(1,"repeated edge duplicate");
        whole_chart(0);whole_chart(1);
        // Independent chronological oracle: only the first unexpired note per lane.
        reset_game(0);for(j=0;j<84;j=j+1)seen[j]=0;
        for(k=0;k<=1920;k=k+1)begin
            step(k*1000,0,0);repeat(35)@(negedge clk);expected=0;mask=0;
            for(j=0;j<84;j=j+1)begin
                t=chart[j]>>4;d=t-pos;
                if(t+14400>=pos && !mask[chart[j][1:0]])begin
                    mask[chart[j][1:0]]=1;
                    if(d<=PREVIEW_MS*48)begin
                        stage=d<=0 ? 0:(d-1)*16/(PREVIEW_MS*48);
                        expected[chart[j][1:0]*8+:8]=d<=0 ? 8'h30:(8'h10 | stage);
                        if(d>=0)seen[j]=1;
                    end
                end
            end
            if(cues[31:0]!==expected)$fatal(1,"nearest cue sample=%0d got=%h expected=%h",pos,cues[31:0],expected);
        end
        for(j=0;j<84;j=j+1)if(!seen[j])$fatal(1,"note %0d never previewed",j);
        if(m!=84)$fatal(1,"complete all-MISS chart");
        // Every bucket boundary and center: strictly no early closure.
        reset_game(0);
        for(j=0;j<16;j=j+1)begin
            step(first-(j+1)*(PREVIEW_MS*48/16),0,0);
            if(cues[first_lane*8+:8] !== (8'h10 | j))$fatal(1,"bucket boundary %0d",j);
        end
        step(first-PREVIEW_MS*48-1,0,0);if(cues[first_lane*8+:8]!=0)$fatal(1,"outside preview");
        step(first-1,0,0);if(cues[first_lane*8+:8]!=8'h10)$fatal(1,"early closure");
        step(first,0,0);if(cues[first_lane*8+:8]!=8'h30)$fatal(1,"center time");
        // SW3 join protection inclusive 125ms; no stealing imminent note.
        reset_game(0);step(first-6000,0,0);auto_mode=1;repeat(3)@(negedge clk);
        step(first,0,1);if(dut.head[first_lane]!=0 || auto_keys[first_lane])$fatal(1,"guard stole note");
        step(first,1<<first_lane,1);if(dut.head[first_lane]!=1)$fatal(1,"player cannot hit guarded note");
        step(second,0,1);if(dut.head[first_lane]!=2)$fatal(1,"auto failed next eligible note");
        reset_game(0);step(first-6001,0,0);auto_mode=1;repeat(3)@(negedge clk);
        step(first,0,1);if(dut.head[first_lane]!=1)$fatal(1,"outside guard should join");
        reset_game(1);step(first-4800,1<<first_lane,0);step(first,0,1);
        if(p!=1 || dut.head[first_lane]!=1)$fatal(1,"early player and AUTO duplicate");
        // Exit at current position immediately gates auto, no song/reset side effects.
        reset_game(1);auto_mode=0;repeat(2)@(negedge clk);step(first,0,1);
        if(dut.head[first_lane]!=0 || auto_keys!=0 || pos!=first)$fatal(1,"AUTO exit semantics");
        step(first,1<<first_lane,0);if(p!=1)$fatal(1,"manual takeover");
        // Rapid changes and pause changes preserve chart/timeline and resume eligibility.
        reset_game(0);
        for(j=0;j<10;j=j+1)begin auto_mode=~auto_mode;repeat(2)@(negedge clk);end
        enable=0;auto_mode=1;repeat(3)@(negedge clk);step(first-24000,0,1);
        if(p+g+m!=0 || ms!=0 || auto_keys!=0)$fatal(1,"paused event leak");
        auto_mode=0;repeat(2)@(negedge clk);auto_mode=1;repeat(2)@(negedge clk);
        enable=1;step(first,0,1);if(dut.head[first_lane]!=1)$fatal(1,"pause mode resume");
        whole_chart(1);whole_chart(1); // restart in AUTO and continuous second game
        $display("PASS: M3 player samples P +/-4800 G +/-14400 MISS, wrong/repeat/chords; nearest-only 84 previews / configurable 16 stages / exact center; SW3 manual/auto/live/125ms guard/rapid/pause/replay two games checks=%0d",checks);$finish;
    end
endmodule
