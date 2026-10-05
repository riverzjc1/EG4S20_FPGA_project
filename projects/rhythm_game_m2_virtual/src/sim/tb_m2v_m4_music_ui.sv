`timescale 1ns/1ps
module tb_m2v_m4_music_ui;
    reg clk=0,rst_n=0,update=0;
    always #20 clk=~clk;
    reg [9:0] x=0,y=0;
    reg [2:0] state=3;
    reg [7:0] flash=0;
    reg [1:0] judge=0;
    reg [120:0] cues=0;
    reg [31:0] levels=0;
    reg [23:0] bg[0:307199];
    reg [23:0] core_reference[0:43199];
    integer core_checks=0;
    wire [23:0] rgb,reference;
    m2v_ui_compositor #(.FORMAL_SONG(1),.MUSIC_VISUAL(1)) dut(.library_song(5'd0),.library_available(32'd0),.pix_clk(clk),.pix_rst_n(rst_n),.snapshot_update(update),
        .pixel_x(x),.pixel_y(y),.background_rgb(bg[y*640+x]),.cues(cues),.ui_state(state),.selected_song(1'b0),
        .ui_time_ms(16'd2000),.perfect_count(8'd84),.good_count(8'd0),.miss_count(8'd0),.combo(8'd50),.max_combo(8'd84),
        .note_active(4'd0),.judge_type(judge),.judge_lane(2'd0),.judge_flash_ms(flash),.spectrum(levels),.pixel_rgb(rgb));
    m2v_ui_compositor #(.FORMAL_SONG(1),.MUSIC_VISUAL(0)) baseline(.library_song(5'd0),.library_available(32'd0),.pix_clk(clk),.pix_rst_n(rst_n),.snapshot_update(update),
        .pixel_x(x),.pixel_y(y),.background_rgb(bg[y*640+x]),.cues(cues),.ui_state(state),.selected_song(1'b0),
        .ui_time_ms(16'd2000),.perfect_count(8'd84),.good_count(8'd0),.miss_count(8'd0),.combo(8'd50),.max_combo(8'd84),
        .note_active(4'd0),.judge_type(judge),.judge_lane(2'd0),.judge_flash_ms(flash),.spectrum(levels),.pixel_rgb(reference));
    integer fd,n,a,b,r,g,bl,frames=0,changed=0,pixels=0,i;
    integer band_pixels[0:3];
    integer geometry_checks=0;
    string name;
    task commit;
        begin @(negedge clk);update=1;@(negedge clk);update=0;end
    endtask
    task capture(input string name);
        begin
            changed=0;fd=$fopen({name,".ppm"},"wb");$fwrite(fd,"P6\n640 480\n255\n");
            for(b=0;b<480;b=b+1)for(a=0;a<640;a=a+1)begin
                x=a;y=b;#1;pixels=pixels+1;
                if(rgb!==reference)begin
                    changed=changed+1;
                    if(state!=3 && state!=4)$fatal(1,"visual outside PLAY/PAUSE");
                    if(a<232 || a>=412 || b<112 || b>=352)$fatal(1,"M4 overlaps M3/HUD %0d,%0d",a,b);
                    if(state==4 && a>=192 && a<432 && b>=176 && b<256)$fatal(1,"pause must cover ring");
                end
                if(a>=232 && a<412 && b>=112 && b<352)begin
                    if(name=="m4_play_auto")core_reference[(b-112)*180+a-232]=rgb;
                    if(flash!=0 && state==3)begin
                        core_checks=core_checks+1;
                        if(rgb!==core_reference[(b-112)*180+a-232])$fatal(1,"judgement cuts core/ring %0d,%0d",a,b);
                    end
                end
                $fwrite(fd,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
            end
            $fclose(fd);frames=frames+1;
        end
    endtask
    task check_band(input integer band_id);
        begin
            x=384;y=232;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 0 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 0 tick 1");
            x=392;y=232;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 0 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 0 tick 2");
            x=400;y=232;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 0 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 0 tick 3");
            x=380;y=268;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 1 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 1 tick 1");
            x=388;y=272;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 1 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 1 tick 2");
            x=396;y=276;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 1 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 1 tick 3");
            x=368;y=296;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 2 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 2 tick 1");
            x=372;y=304;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 2 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 2 tick 2");
            x=376;y=312;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 2 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 2 tick 3");
            x=344;y=316;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 3 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 3 tick 1");
            x=348;y=324;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 3 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 3 tick 2");
            x=352;y=336;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 3 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 3 tick 3");
            x=320;y=320;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 4 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 4 tick 1");
            x=320;y=332;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 4 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 4 tick 2");
            x=320;y=344;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 4 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 4 tick 3");
            x=296;y=316;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 5 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 5 tick 1");
            x=292;y=324;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 5 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 5 tick 2");
            x=288;y=336;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 5 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 5 tick 3");
            x=272;y=296;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 6 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 6 tick 1");
            x=268;y=304;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 6 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 6 tick 2");
            x=264;y=312;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 6 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 6 tick 3");
            x=260;y=268;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 7 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 7 tick 1");
            x=252;y=272;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 7 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 7 tick 2");
            x=244;y=276;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 7 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 7 tick 3");
            x=256;y=232;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 8 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 8 tick 1");
            x=248;y=232;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 8 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 8 tick 2");
            x=240;y=232;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 8 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 8 tick 3");
            x=260;y=196;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 9 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 9 tick 1");
            x=252;y=192;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 9 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 9 tick 2");
            x=244;y=188;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 9 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 9 tick 3");
            x=272;y=168;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 10 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 10 tick 1");
            x=268;y=160;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 10 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 10 tick 2");
            x=264;y=152;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 10 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 10 tick 3");
            x=296;y=148;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 11 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 11 tick 1");
            x=292;y=140;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 11 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 11 tick 2");
            x=288;y=128;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 11 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 11 tick 3");
            x=320;y=144;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 12 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 12 tick 1");
            x=320;y=132;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 12 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 12 tick 2");
            x=320;y=120;#1;geometry_checks=geometry_checks+1;
            if(band_id==3)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 12 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 12 tick 3");
            x=344;y=148;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 13 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 13 tick 1");
            x=348;y=140;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 13 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 13 tick 2");
            x=352;y=128;#1;geometry_checks=geometry_checks+1;
            if(band_id==2)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 13 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 13 tick 3");
            x=368;y=168;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 14 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 14 tick 1");
            x=372;y=160;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 14 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 14 tick 2");
            x=376;y=152;#1;geometry_checks=geometry_checks+1;
            if(band_id==1)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 14 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 14 tick 3");
            x=380;y=196;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 15 tick 1 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 15 tick 1");
            x=388;y=192;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 15 tick 2 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 15 tick 2");
            x=396;y=188;#1;geometry_checks=geometry_checks+1;
            if(band_id==0)begin if(rgb!==24'h6ef5ff)$fatal(1,"M4 segment 15 tick 3 inactive");end
            else if(rgb!==bg[y*640+x])$fatal(1,"M4 wrong band segment 15 tick 3");
        end
    endtask
    initial begin
        fd=$fopen("ui_play_bg.bmp","rb");if(!fd)$fatal(1,"background missing");
        for(n=0;n<54;n=n+1)r=$fgetc(fd);
        for(b=479;b>=0;b=b-1)for(a=0;a<640;a=a+1)begin bl=$fgetc(fd);g=$fgetc(fd);r=$fgetc(fd);bg[b*640+a]={r[7:0],g[7:0],bl[7:0]};end
        $fclose(fd);#101;rst_n=1;commit();capture("m4_silence");
        if(changed<1000)$fatal(1,"missing core");
        for(i=1;i<=3;i=i+1)begin levels={12'd0,i[1:0],2'b00,16'hffff};commit();$sformat(name,"m4_energy_%0d",i);capture(name);end
        for(i=0;i<4;i=i+1)begin levels=15<<(i*4);commit();check_band(i);$sformat(name,"m4_band_%0d",i);capture(name);band_pixels[i]=changed;end
        levels=32'h000affff;cues[31:0]=32'h16161616;cues[120]=1;commit();capture("m4_play_auto");
        judge=1;flash=180;cues[33:32]=1;cues[47:40]=180;capture("m4_perfect");flash=100;capture("m41_perfect_normal");
        judge=2;flash=180;cues[33:32]=2;capture("m41_good_big");flash=100;capture("m41_good_normal");
        judge=3;flash=180;cues[33:32]=3;capture("m41_miss_big");flash=100;capture("m41_miss_normal");
        flash=0;judge=0;cues[33:32]=0;cues[47:40]=0;capture("m41_judgement_gone");
        flash=0;judge=0;cues=0;state=4;capture("m4_pause");state=3;capture("m4_resume");
        state=5;capture("m4_result");if(changed!=0)$fatal(1,"RESULT residual");
        state=1;capture("m4_title");if(changed!=0)$fatal(1,"TITLE residual");
        state=3;levels=0;commit();capture("m4_second_idle");
        $display("PASS: M4 UI 16 segments four bands core sizes, priority, pause/result/restart; frames=%0d pixels=%0d geometry=%0d core_unoccluded=%0d",frames,pixels,geometry_checks,core_checks);$finish;
    end
endmodule
