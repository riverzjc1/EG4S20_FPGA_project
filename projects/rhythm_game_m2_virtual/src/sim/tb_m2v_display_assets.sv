`timescale 1ns/1ps
// Full raster differential oracle: frozen procedural compositor versus the
// asset reader. Neither the reference nor expected colors use baked tables.
module tb_m2v_display_assets;
    reg clk=0,rst=0,update=0,de=0;always #5 clk=~clk;
    reg [9:0] x=639,y=479;reg [2:0] state=0;
    reg theme=0;reg [4:0] song=0;reg [31:0] available=32'h001fffff;
    reg [120:0] cues=0;reg [31:0] spectrum=0;
    reg [10:0] p=0,g=0,m=0,combo=0,maxcombo=0;
    reg [3:0] note=0;reg [1:0] judgement=0;reg [7:0] flash=0;
    wire [23:0] bg={x[7:0],y[7:0],x[7:0]^y[7:0]};
    wire [23:0] reference,actual;
    m2v_ui_compositor #(.LIBRARY_ENABLE(1),.CUSTOM_ENABLE(1),.COUNT_BITS(11),
        .SONG2_FORMAL(1),.M51_VISUAL(1),.JUDGE_BOTTOM(1),.FORMAL_SONG(1),
        .SONG2_ENABLE(1),.MUSIC_VISUAL(1),.SCENE_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) oracle(
        .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(bg),
        .cues(cues),.ui_state(state),.selected_song(theme),.library_song(song),.library_available(available),
        .ui_time_ms(16'd0),.perfect_count(p),.good_count(g),.miss_count(m),.combo(combo),.max_combo(maxcombo),
        .note_active(note),.judge_type(judgement),.judge_lane(2'd0),.judge_flash_ms(flash),.spectrum(spectrum),.pixel_rgb(reference));
    m2v_asset_compositor dut(.visual_state(10'd768),
        .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(bg),
        .cues(cues),.ui_state(state),.selected_song(theme),.library_song(song),.library_available(available),
        .perfect_count(p),.good_count(g),.miss_count(m),.combo(combo),.max_combo(maxcombo),
        .note_active(note),.judge_type(judgement),.judge_flash_ms(flash),.spectrum(spectrum),.pixel_rgb(actual));
    reg [23:0] expected0,expected1,expected2,expected3;reg [3:0] valid=0;
    reg [9:0] x0,x1,x2,x3,y0,y1,y2,y3;
    integer checks=0,frame=0,xx,yy,j,band,style;
    always @(posedge clk)begin
        expected0<=reference;expected1<=expected0;expected2<=expected1;expected3<=expected2;valid<={valid[2:0],de};
        x0<=x;x1<=x0;x2<=x1;x3<=x2;y0<=y;y1<=y0;y2<=y1;y3<=y2;
        #1;if(rst && valid[3])begin
            if(actual!==expected3)$fatal(1,"ASSET_PIXELS frame=%0d state=%0d song=%0d xy=%0d,%0d expected=%06x actual=%06x",frame,state,song,x3,y3,expected3,actual);
            checks=checks+1;
        end
    end
    task raster;
        begin
            @(negedge clk);de=0;x=639;y=479;update=1;
            @(negedge clk);update=0;repeat(80)@(negedge clk);
            for(yy=0;yy<480;yy=yy+1)begin
                for(xx=0;xx<640;xx=xx+1)begin x=xx;y=yy;de=1;@(negedge clk);end
                de=0;repeat(80)@(negedge clk);
            end
            repeat(4)@(negedge clk);frame=frame+1;
        end
    endtask
    initial begin
        repeat(4)@(negedge clk);rst=1;
        for(j=0;j<8;j=j+1)begin state=j;theme=0;song=0;raster();theme=1;song=1;raster();end
        state=5;note=1;raster();note=0;
        state=2;
        for(j=2;j<21;j=j+1)begin song=j;note=4'b0001;maxcombo=1024;raster();end
        song=2;note=4'b0011;raster();note=4'b1001;raster();note=4'b0101;raster();
        state=3;note=0;p=1024;g=226;m=512;combo=1000;maxcombo=1024;
        for(j=0;j<16;j=j+1)begin
            cues={1'b1,8'd100,8'd100,32'h01020304,32'h90a0b0c0,8'h79,
                (8'h10|j[7:0]),(8'h10|j[7:0]),(8'h10|j[7:0]),(8'h10|j[7:0])};
            judgement=(j%3)+1;flash=j[0] ? 180:80;spectrum={4{j[3:0]}};raster();
        end
        state=4;combo=1024;raster();state=5;raster();
        // Independent band sweeps prove palette thresholds, stretched mesh,
        // tapered tips and left/right band selection for both asset pages.
        cues=0;judgement=0;flash=0;note=0;state=6;
        for(style=0;style<2;style=style+1)begin
            theme=style;song=style;
            for(band=0;band<4;band=band+1)for(j=0;j<16;j=j+1)begin
                spectrum=0;spectrum[band*4+:4]=j;raster();
            end
        end
        state=0;theme=0;
        for(band=0;band<4;band=band+1)for(j=0;j<16;j=j+1)begin
            spectrum=0;spectrum[band*4+:4]=j;raster();
        end
        $display("PASS: DISPLAY ASSETS exact frozen raster frames=%0d pixels=%0d",frame,checks);$finish;
    end
endmodule
