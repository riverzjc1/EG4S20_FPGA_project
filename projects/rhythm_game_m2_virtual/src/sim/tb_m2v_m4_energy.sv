`timescale 1ns/1ps
module tb_m2v_m4_energy;
    reg clk=0,rst_n=0,enable=1,valid=0;
    reg signed [15:0] sample=0;
    always #10 clk=~clk;
    wire [31:0] old_levels,new_levels,visual;
    wire old_ready,new_ready;
    pcm_spectrum_4band legacy(.clk(clk),.rst_n(rst_n),.pcm_sample(sample),.sample_valid(valid),
        .level_0(old_levels[7:0]),.level_1(old_levels[15:8]),.level_2(old_levels[23:16]),.level_3(old_levels[31:24]),.frame_valid(old_ready));
    pcm_spectrum_4band #(.PIPELINED(1),.STATE_BITS(26)) piped(.clk(clk),.rst_n(rst_n),.pcm_sample(sample),.sample_valid(valid),
        .level_0(new_levels[7:0]),.level_1(new_levels[15:8]),.level_2(new_levels[23:16]),.level_3(new_levels[31:24]),.frame_valid(new_ready));
    m2v_music_energy dut(.clk(clk),.rst_n(rst_n),.enable(enable),.sample_valid(valid),.sample(sample),.visual_levels(visual));
    integer state_checks=0;
    integer frames=0,i,j,k,bin,amplitude,tone,b;
    reg [31:0] expected,saved;
    always @(negedge clk)begin
        if(old_ready)expected=old_levels;
        if(new_ready)begin
            if(new_levels!==expected)$fatal(1,"pipelined recurrence differs frame=%0d %h/%h",frames,new_levels,expected);
            frames=frames+1;
        end
    end
    task feed(input integer value,input integer gap);
        begin @(negedge clk);valid=1;sample=value;
            @(negedge clk);valid=0;repeat(gap-1)@(negedge clk);
            if(legacy.s1_0!=={{10{piped.s1_0[25]}},piped.s1_0} || legacy.s2_0!=={{10{piped.s2_0[25]}},piped.s2_0} ||
               legacy.s1_1!=={{10{piped.s1_1[25]}},piped.s1_1} || legacy.s2_1!=={{10{piped.s2_1[25]}},piped.s2_1} ||
               legacy.s1_2!=={{10{piped.s1_2[25]}},piped.s1_2} || legacy.s2_2!=={{10{piped.s2_2[25]}},piped.s2_2} ||
               legacy.s1_3!=={{10{piped.s1_3[25]}},piped.s1_3} || legacy.s2_3!=={{10{piped.s2_3[25]}},piped.s2_3})$fatal(1,"26-bit shared recurrence state differs");
            state_checks=state_checks+1;
        end
    endtask
    task reset;
        begin rst_n=0;repeat(5)@(negedge clk);rst_n=1;repeat(5)@(negedge clk);end
    endtask
    initial begin
        reset();
        for(i=0;i<2048;i=i+1)feed(0,8);
        if(visual!==0)$fatal(1,"silence unstable");
        for(b=0;b<4;b=b+1)begin
            reset();bin=1<<b;
            for(i=0;i<4096;i=i+1)begin tone=$rtoi(5000.0*$sin(6.283185307179586*bin*i/64.0));feed(tone,10);end
            repeat(10)@(negedge clk);
            if(visual[b*4+:4]<4)$fatal(1,"band %0d not responsive %h",b,visual);
            for(j=0;j<4;j=j+1)if(j!=b && visual[j*4+:4]>2)$fatal(1,"band mapping leaked %0d/%0d %h",b,j,visual);
            saved=visual;enable=0;
            for(i=0;i<512;i=i+1)feed(32767,10);
            if(visual!==saved)$fatal(1,"pause envelope drift");
            enable=1;
            for(i=0;i<16384;i=i+1)feed(0,10);
            if(visual!==0)$fatal(1,"release does not return to silence %h",visual);
        end
        reset();
        for(i=0;i<4096;i=i+1)feed(i[0] ? -32768:32767,8);
        reset();
        for(i=0;i<4096;i=i+1)feed($random,8);
        reset();
        for(i=0;i<4096;i=i+1)feed($rtoi(64.0*$sin(6.283185307179586*i/64.0)),10);
        if(visual[19:16]>1 || visual[15:0]>1)$fatal(1,"low energy overreacts %h",visual);
        if(frames<1000)$fatal(1,"insufficient recurrence checks");
        $display("PASS: M4 energy silence/low/strong/four tones/pause/resume/reset, pipelined legacy equivalence frames=%0d states=%0d",frames,state_checks);$finish;
    end
endmodule
