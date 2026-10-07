`timescale 1ns/1ps
// Full raster differential oracle: frozen procedural compositor versus the
// asset reader. Neither the reference nor expected colors use baked tables.
module tb_m2v_visual_display;
    reg clk=0,rst=0,update=0,de=0;always #5 clk=~clk;
    reg [9:0] x=639,y=479;reg [2:0] state=0;
    reg [9:0] visual=10'd768;
    reg theme=0;reg [4:0] song=0;reg [31:0] available=32'h001fffff;
    reg [120:0] cues=0;reg [31:0] spectrum=0;
    reg [10:0] p=0,g=0,m=0,combo=0,maxcombo=0;
    reg [3:0] note=0;reg [1:0] judgement=0;reg [7:0] flash=0;
    wire [23:0] bg={x[7:0],y[7:0],x[7:0]^y[7:0]};
    wire [23:0] reference,reference_music,reference_quiet,actual;
    // Independent geometry oracle in the TESTBENCH only. Production uses a
    // precompiled row lookup and contains no circle/square arithmetic.
    integer wx,wy,radius;reg ring;
    always @(*)begin
        wx=(x>=320 ? x-320:319-x)/8;wy=(y>=232 ? y-232:231-y)/8;
        radius=visual[6:3]+1;
        ring=visual[7] && wx<16 && wy<16 && wx*wx+wy*wy>=(radius-1)*(radius-1) && wx*wx+wy*wy<radius*radius;
    end
    wire [23:0] event_bg=ring ? 24'h6ef5ff:visual[0] ? 24'd0:bg;
    wire [31:0] event_levels=visual[2:1]==2 ? {spectrum[31:16],{4{spectrum[19:16]}}}:spectrum;
    assign reference=visual[2:1]==1 ? reference_quiet:reference_music;
    m2v_ui_compositor #(.LIBRARY_ENABLE(1),.CUSTOM_ENABLE(1),.COUNT_BITS(11),
        .SONG2_FORMAL(1),.M51_VISUAL(1),.JUDGE_BOTTOM(1),.FORMAL_SONG(1),
        .SONG2_ENABLE(1),.MUSIC_VISUAL(1),.SCENE_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) oracle(
        .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(event_bg),
        .cues(cues),.ui_state(state),.selected_song(theme),.library_song(song),.library_available(available),
        .ui_time_ms(16'd0),.perfect_count(p),.good_count(g),.miss_count(m),.combo(combo),.max_combo(maxcombo),
        .note_active(state==2 ? {note[3:1],1'b0}:note),.judge_type(judgement),.judge_lane(2'd0),.judge_flash_ms(flash),.spectrum(event_levels),.pixel_rgb(reference_music));
    m2v_ui_compositor #(.LIBRARY_ENABLE(1),.CUSTOM_ENABLE(1),.COUNT_BITS(11),
        .SONG2_FORMAL(1),.M51_VISUAL(1),.JUDGE_BOTTOM(1),.FORMAL_SONG(1),
        .SONG2_ENABLE(1),.MUSIC_VISUAL(0),.SCENE_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) quiet_oracle(
        .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(event_bg),
        .cues(cues),.ui_state(state),.selected_song(theme),.library_song(song),.library_available(available),
        .ui_time_ms(16'd0),.perfect_count(p),.good_count(g),.miss_count(m),.combo(combo),.max_combo(maxcombo),
        .note_active(state==2 ? {note[3:1],1'b0}:note),.judge_type(judgement),.judge_lane(2'd0),.judge_flash_ms(flash),.spectrum(event_levels),.pixel_rgb(reference_quiet));
    // Keep the Song02 feature compiled in while checking other-song pixels.
    m2v_asset_compositor #(.SONG2_OP(1),.EVENT_ENABLE(1),.CLEAN_SELECT(1)) dut(.visual_state(visual),
        .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(bg),
        .cues(cues),.ui_state(state),.selected_song(theme),.library_song(song),.library_available(available),
        .perfect_count(p),.good_count(g),.miss_count(m),.combo(combo),.max_combo(maxcombo),
        .note_active(note),.judge_type(judgement),.judge_flash_ms(flash),.spectrum(spectrum),.pixel_rgb(actual));
    reg [23:0] expected0,expected1,expected2,expected3;reg [3:0] valid=0;
    reg [9:0] x0,x1,x2,x3,y0,y1,y2,y3;
    integer checks=0,frame=0,xx,yy,j,band,style;
    integer capture_file=0;
    reg capture;
    initial capture=$test$plusargs("CAPTURE");
    always @(posedge clk)begin
        expected0<=reference;expected1<=expected0;expected2<=expected1;expected3<=expected2;valid<={valid[2:0],de};
        x0<=x;x1<=x0;x2<=x1;x3<=x2;y0<=y;y1<=y0;y2<=y1;y3<=y2;
        #1;if(rst && valid[3])begin
            if(actual!==expected3)$fatal(1,"ASSET_PIXELS frame=%0d state=%0d song=%0d xy=%0d,%0d expected=%06x actual=%06x",frame,state,song,x3,y3,expected3,actual);
            checks=checks+1;
            if(capture_file!=0)$fwrite(capture_file,"%c%c%c",actual[23:16],actual[15:8],actual[7:0]);
        end
    end
    task raster;
        begin
            if(capture && (frame==0 || frame==1 || frame==2 || frame==10 || frame==19 || frame==21 || frame==23))begin
                capture_file=$fopen($sformatf("rtl_frame_%02d.ppm",frame),"wb");
                if(capture_file==0)$fatal(1,"Cannot open RTL capture");
                $fwrite(capture_file,"P6\n640 480\n255\n");
            end
            @(negedge clk);de=0;x=639;y=479;update=1;
            @(negedge clk);update=0;repeat(80)@(negedge clk);
            for(yy=0;yy<480;yy=yy+1)begin
                for(xx=0;xx<640;xx=xx+1)begin x=xx;y=yy;de=1;@(negedge clk);end
                de=0;repeat(80)@(negedge clk);
            end
            repeat(4)@(negedge clk);
            if(capture_file!=0)begin $fclose(capture_file);capture_file=0;end
            frame=frame+1;
        end
    endtask
    initial begin
        repeat(4)@(negedge clk);rst=1;
        available=32'h0000000f;
        state=2;note=1;maxcombo=60;song=2;theme=1;raster();
        state=3;note=0;p=226;combo=1024;maxcombo=1024;
        cues={1'b1,8'd100,8'd100,32'h01020304,32'h90a0b0c0,8'h79,32'h17191b1d};
        judgement=1;flash=180;spectrum=32'h000f7531;
        visual=10'd768;raster();visual[0]=1;raster();
        for(j=0;j<16;j=j+1)begin visual[7:3]={1'b1,j[3:0]};raster();end
        visual[7:0]=0;
        for(style=0;style<2;style=style+1)begin
            theme=style;
            for(band=0;band<3;band=band+1)begin
                visual[2:1]=band;state=6;raster();state=7;raster();
            end
        end
        $display("PASS: VISUAL DISPLAY independent raster BLACKOUT/WAVE16/SPECTRUM/PLAY-core-HUD/LISTEN/Pause/hidden-count frames=%0d pixels=%0d",frame,checks);$finish;
    end
endmodule
