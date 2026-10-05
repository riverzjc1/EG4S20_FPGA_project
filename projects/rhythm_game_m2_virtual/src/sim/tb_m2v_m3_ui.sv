`timescale 1ns/1ps
module tb_m2v_m3_ui;
    reg clk=0,rst_n=0,update=0;
    always #20 clk=~clk;
    reg [9:0] x=0,y=0;
    reg [2:0] state=3;
    reg [7:0] flash=0;
    reg [1:0] judge=0;
    reg [120:0] cues=0;
    reg [23:0] bg[0:307199];
    wire [23:0] rgb;
    m2v_ui_compositor #(.FORMAL_SONG(1)) dut(.library_song(5'd0),.library_available(32'd0),.pix_clk(clk),.pix_rst_n(rst_n),.snapshot_update(update),
        .pixel_x(x),.pixel_y(y),.background_rgb(bg[y*640+x]),.cues(cues),.ui_state(state),.selected_song(1'b0),
        .ui_time_ms(16'd2000),.perfect_count(8'd84),.good_count(8'd12),.miss_count(8'd3),.combo(8'd50),.max_combo(8'd60),
        .note_active(4'd0),.judge_type(judge),.judge_lane(2'd0),.judge_flash_ms(flash),.spectrum(32'd0),.pixel_rgb(rgb));
    string name;
    integer fd,n,a,b,r,g,bl,l,s,checks=0,bright_big,bright_normal;
    task pixel(input integer px,py,input [23:0] expected);
        begin x=px;y=py;#1;checks=checks+1;if(rgb!==expected)$fatal(1,"M3 pixel %0d,%0d got=%h expected=%h",px,py,rgb,expected);end
    endtask
    task capture(input string name);
        begin
            fd=$fopen({name,".ppm"},"wb");$fwrite(fd,"P6\n640 480\n255\n");
            for(b=0;b<480;b=b+1)for(a=0;a<640;a=a+1)begin x=a;y=b;#1;$fwrite(fd,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);end
            $fclose(fd);
        end
    endtask
    task word(input bit big,output integer bright);
        begin bright=0;for(b=(big ? 24:28);b<52;b=b+1)for(a=(big ? 252:280);a<(big ? 420:392);a=a+1)begin x=a;y=b;#1;if(rgb==24'h6ef5ff)bright=bright+1;end end
    endtask
    initial begin
        fd=$fopen("ui_play_bg.bmp","rb");if(!fd)$fatal(1,"background missing");
        for(n=0;n<54;n=n+1)r=$fgetc(fd);
        for(b=479;b>=0;b=b-1)for(a=0;a<640;a=a+1)begin bl=$fgetc(fd);g=$fgetc(fd);r=$fgetc(fd);bg[b*640+a]={r[7:0],g[7:0],bl[7:0]};end
        $fclose(fd);#101;rst_n=1;@(negedge clk);update=1;@(negedge clk);update=0;
        for(l=0;l<4;l=l+1)pixel(110+l*128,400,24'h101a2d);
        pixel(300,100,bg[64300]);pixel(300,300,bg[300*640+300]);capture("play_idle");
        for(l=0;l<4;l=l+1)begin
            for(s=0;s<16;s=s+1)begin
                cues=0;cues[l*8+:8]=8'h10 | s;
                pixel(128+l*128-(9+3*s),400,l==0 ? 24'hff648a:l==1 ? 24'hffb74d:l==2 ? 24'h5ce1e6:24'haa8cff);
                pixel(128+l*128-1,394,24'h7e91b5);
                pixel(128+l*128-31,462,l==0 ? 24'h652c45:l==1 ? 24'h65502c:l==2 ? 24'h24565f:24'h46375f);
                pixel(128+l*128,300,bg[300*640+128+l*128]); // never falling notes
            end
            cues=0;cues[l*8+:8]=8'h30;pixel(128+l*128,400,24'he8faff);
        end
        for(s=15;s>=0;s=s-3)begin cues[31:0]={4{8'h10 | s[7:0]}};$sformat(name,"approach_%02d",s);capture(name);end
        cues[31:0]=32'h30303030;capture("center_hit");
        cues=0;cues[79:72]=60;pixel(110,400,24'hff648a);capture("press");
        cues=0;cues[33:32]=1;cues[47:40]=180;judge=1;flash=180;
        pixel(110,400,24'he8faff);pixel(92,381,24'h6ef5ff);pixel(128,362,24'he8faff);pixel(0,100,24'h6ef5ff);
        word(1,bright_big);capture("perfect_attack");flash=100;word(0,bright_normal);
        if(bright_big!=2*bright_normal || bright_normal<300)$fatal(1,"BIG/NORMAL top judgement must stay bold/readable");capture("perfect_hold");pixel(256,56,bg[56*640+256]);pixel(300,200,bg[200*640+300]);
        cues[33:32]=2;judge=2;flash=180;pixel(110,400,24'h89702b);pixel(128,374,24'hffd055);pixel(128,362,24'h0b1422);capture("good");
        cues[33:32]=3;judge=3;pixel(110,400,24'h842f49);pixel(128,374,24'h0b1422);pixel(0,100,24'hff728b);capture("miss");
        cues=0;flash=0;judge=0;cues[111:104]=180;pixel(214,64,24'hffd055);pixel(214,76,24'h101a2d);capture("combo_milestone");
        cues=0;cues[120]=1;cues[119:112]=240;pixel(444,20,24'hffd055);capture("auto_join");
        cues[119:112]=0;pixel(444,20,24'h6ef5ff);capture("auto");
        cues[120]=0;cues[119:112]=240;capture("manual_return");
        state=4;capture("pause");state=5;
        if(dut.perfect_bcd!==12'h084 || dut.good_bcd!==12'h012 || dut.miss_bcd!==12'h003 || dut.max_bcd!==12'h060)$fatal(1,"RESULT decimal");
        capture("result");state=1;pixel(176,272,24'h6ef5ff);capture("title");state=2;pixel(56,136,24'h6ef5ff);pixel(336,136,24'h7e91b5);capture("select");
        $display("PASS: M3 UI fixed keys, 64 convergence/charge phases + 4 exact centers, open upper background, P/G/M pop/impact/edge, combo milestone, AUTO/MANUAL, pause/result/title/select bold glyphs checks=%0d pixels=%0d",checks,21*307200);$finish;
    end
endmodule
