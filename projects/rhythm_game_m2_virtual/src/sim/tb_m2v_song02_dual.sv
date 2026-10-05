`timescale 1ns/1ps
// Actual complete PCM, two sessions. Accelerated clocks preserve >=2 clocks
// between RAM reads; gameplay advances solely on FIFO consumption.
module tb_m2v_song02_dual #(parameter integer WATCH=0,FORMAL_CHART=0,CUSTOM_ENABLE=0);
    localparam integer M4_CHECKS=1;
    reg clk=0,sd_clk=0,pix_clk=0,rst_n=0,start=0,pause=0,frame=0,auto_mode=1,next_song=0;
    always #10 clk=~clk;
    always #2 sd_clk=~sd_clk;
    always #17 pix_clk=~pix_clk;
    wire req,busy,take,live,advance,fault,valid;
    wire [31:0] addr;
    wire [22:0] pos;
    wire song_select,primed;
    reg [3:0] keys=0;
    wire [16:0] ms;
    wire [2:0] state;
    wire signed [23:0] pcm,left,right;
    reg [7:0] data=0;
    reg dv=0,done=0;
    m2v_demo_audio #(.SAMPLE_BITS(23),.SONG2_ENABLE(1)) audio(.dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),.menu_mode(1'b0),.intro_mode(1'b0),.rst_n(rst_n),.sd_clk(sd_clk),.game_clk(clk),.session_live(live),
        .media_ready(1'b1),.take(take && primed),.sector_req(req),.sector_addr(addr),.sector_data(data),
        .sector_valid(dv),.sector_end(done),.busy(busy),.pcm(pcm),.sample_position(pos),.sample_advance(advance),.song_select(song_select),.primed(primed),.underflow(fault));
    m2v_game_scene #(.CUSTOM_ENABLE(CUSTOM_ENABLE),.COUNT_BITS(CUSTOM_ENABLE ? 11:FORMAL_CHART ? 10:8),.SONG2_FORMAL(FORMAL_CHART),.M51_VISUAL(FORMAL_CHART),.GAME_CLK_HZ(480000),.INTRO_MS(1),.LIFECYCLE(1),.EXTERNAL_PCM(1),.FORMAL_SONG(1),.AUTO_PLAY(0),.THEMED_UI(1),.WATCH_ENABLE(WATCH),.SAMPLE_BITS(23),.SONG2_ENABLE(1)) scene(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(),.upload_status(),
        .menu_mode(),.auto_mode(auto_mode),
        .rst_n(rst_n),.game_clk(clk),.pix_clk(pix_clk),.enable(1'b1),.key_rise(keys),
        .cmd_start(start),.cmd_next(next_song),.cmd_pause(pause),.pix_frame_start(frame),.pixel_x(10'd0),.pixel_y(10'd0),
        .background_rgb(24'd0),.demo_pcm(pcm),.audio_position(pos),.audio_advance(advance),
        .audio_take(take),.audio_session_live(live),.pixel_rgb(),.pcm_valid(valid),.pcm_left(left),.pcm_right(right),
        .game_time_ms(ms),.game_ui_state(state),.selected_song(song_select));
    wire out_valid,cdc_fault;
    wire [23:0] out_left,out_right;
    m2v_pcm_cdc delivery(.rst_n(rst_n),.src_clk(clk),.dst_clk(sd_clk),.src_valid(valid),
        .src_left(left),.src_right(right),.dst_valid(out_valid),.dst_left(out_left),.dst_right(out_right),.overflow(cdc_fault));
    reg [23:0] expected_delivery[0:12999999];
    integer sent=0,delivered=0;
    always @(posedge clk)if(rst_n && valid)begin expected_delivery[sent]=left;sent=sent+1;end
    always @(posedge sd_clk)begin
        if(rst_n && out_valid)begin
            if(delivered>=sent || out_left!==expected_delivery[delivered] || out_right!==out_left)$fatal(1,"PCM CDC delivery %0d",delivered);
            delivered=delivered+1;
        end
        if(cdc_fault)$fatal(1,"audio CDC overflow");
    end
    reg [15:0] samples[0:1919999];
    reg [15:0] song2_samples[0:4319999];
    integer expected_count,expected_notes;
    integer fd,i,n,base,checked=0,sectors=0,expected=0,session=0,saved_pos,saved_ms,saved_p,saved_combo,ak_lane,auto_events=0;
    reg [7:0] lo,hi;
    reg [120:0] saved_cues;
    reg [31:0] saved_visual;
    integer visual_changes=0;
    reg [31:0] previous_visual=0;
    always @(negedge clk)if(M4_CHECKS && state==(WATCH ? 6:3) && scene.spectrum!=previous_visual)begin
        visual_changes=visual_changes+1;previous_visual=scene.spectrum;
    end
    reg [23:0] expected_pcm;
    initial begin
        fd=$fopen("demo.pcm","rb");if(!fd)$fatal(1,"actual PCM missing");
        for(i=0;i<1920000;i=i+1)begin lo=$fgetc(fd);hi=$fgetc(fd);samples[i]={hi,lo};end
        $fclose(fd);
        fd=$fopen("song2.pcm","rb");if(!fd)$fatal(1,"Song02 PCM missing");
        for(i=0;i<4320000;i=i+1)begin lo=$fgetc(fd);hi=$fgetc(fd);song2_samples[i]={hi,lo};end
        $fclose(fd);
    end
    always begin
        @(posedge sd_clk);
        if(req)begin
            base=(addr-(song_select ? 32768:8192))*256;sectors=sectors+1;
            if(base<0 || base>=(song_select ? 4320000:1920000))$fatal(1,"wrong song LBA addr=%0d select=%0d",addr,song_select);
            repeat(sectors%4+3)@(negedge sd_clk);
            for(n=0;n<512;n=n+1)begin
                data=song_select ? (n%2 ? song2_samples[base+n/2][15:8]:song2_samples[base+n/2][7:0]) : (n%2 ? samples[base+n/2][15:8]:samples[base+n/2][7:0]);
                dv=1;@(negedge sd_clk);
            end
            dv=0;done=1;@(negedge sd_clk);done=0;
        end
    end
    always @(posedge clk)begin
        if(rst_n && advance)begin
            for(ak_lane=0;ak_lane<4;ak_lane=ak_lane+1)if(scene.song_game.engine.auto_keys[ak_lane])begin
                if(pos!==scene.song_game.engine.target[ak_lane])$fatal(1,"AUTO event off actual target sample");
                auto_events=auto_events+1;
            end
            if(pos!==expected || pcm!==(song_select ? {song2_samples[expected],8'd0}:{samples[expected],8'd0}))$fatal(1,"timeline/PCM session=%0d sample=%0d pos=%0d pcm=%h",session,expected,pos,pcm);
            expected_pcm=pcm;expected=expected+1;checked=checked+1;
            #1;
            if(M4_CHECKS && scene.formal_visual.energy.samples!==pos[5:0])$fatal(1,"M4 visual sample counter lost alignment");
            if(expected==2097152 || expected==3145728 || expected==4194304)$display("PASS: width boundary sample=%0d ms=%0d song=%0d",pos,ms,song_select+1);
            if(pos!==expected || ms!==(WATCH ? 0:expected/48) || left!==expected_pcm || right!==expected_pcm)$fatal(1,"audio/chart progress mismatch sample=%0d ms=%0d",expected,ms);
        end
        if(fault)$fatal(1,"FIFO underflow");
    end
    task command(input integer what);
        begin @(negedge clk);if(what==0)begin start=1;if(WATCH && state==2)keys=4'b0100;end else if(what==1)pause=1;else next_song=1;
            @(negedge clk);start=0;pause=0;next_song=0;keys=0;end
    endtask
    task snapshot;
        begin
            repeat(30)begin @(negedge pix_clk);frame=1;@(negedge pix_clk);frame=0;end
            repeat(4)@(negedge pix_clk);
        end
    endtask
    initial begin
        #103;rst_n=1;wait(state==1);command(0);wait(state==2);
        for(session=1;session<=4;session=session+1)begin
            expected=0;
            if((session==2 || session==3) != song_select)begin command(2);repeat(20)@(negedge clk);end
            expected_count=song_select ? 4320000:1920000;expected_notes=WATCH ? 0:(song_select ? (FORMAL_CHART ? 226:60):84);
            command(0);wait(state==(WATCH ? 6:3));wait(primed);
            if(session==1 || session==2)begin
                if(M4_CHECKS && session==1)begin
                    wait(pos>=9600);saved_p=visual_changes;auto_mode=0;
                    wait(pos>=24000);
                    if(visual_changes<=saved_p || state!=(WATCH ? 6:3))$fatal(1,"M4 manual visual stopped");
                    auto_mode=1;
                end
                wait(pos>=(song_select ? (FORMAL_CHART ? 2002912:2100000):500000));
                if(song_select && !FORMAL_CHART)begin keys=4'b0110;repeat(2)@(negedge clk);keys=0;end
                command(1);wait(state==(WATCH ? 7:4));repeat(5)@(negedge clk);
                saved_pos=pos;saved_ms=ms;saved_p=scene.perfect_count;saved_combo=scene.combo;saved_cues=scene.game_cues;saved_visual=scene.spectrum;
                repeat(10000)@(negedge clk);
                if(pos!=saved_pos || ms!=saved_ms || scene.game_cues!==saved_cues || left!==0)$fatal(1,"pause drift/timer leak");
                if(M4_CHECKS && scene.spectrum!==saved_visual)$fatal(1,"M4 pause visual drift");
                auto_mode=0;repeat(10)@(negedge clk);
                if(pos!=saved_pos || ms!=saved_ms || scene.perfect_count!=saved_p || scene.combo!=saved_combo)$fatal(1,"paused AUTO exit reset");
                auto_mode=1;repeat(10)@(negedge clk);
                if(pos!=saved_pos || ms!=saved_ms || scene.perfect_count!=saved_p || scene.combo!=saved_combo)$fatal(1,"paused AUTO join reset");
                if(M4_CHECKS && scene.spectrum!==saved_visual)$fatal(1,"M4 SW3 affects paused visual");
                command(1);wait(state==(WATCH ? 6:3));
            end
            wait(state==5);repeat(10)@(negedge clk);
            if(pos!=expected_count || ms!=(WATCH ? 0:expected_count/48) || expected!=expected_count || scene.perfect_count!=expected_notes || scene.good_count!=0 || scene.miss_count!=0 || scene.max_combo!=expected_notes)$fatal(1,"whole-song RESULT mismatch p/g/m/max=%0d/%0d/%0d/%0d",scene.perfect_count,scene.good_count,scene.miss_count,scene.max_combo);
            snapshot;
            if(scene.pix_perfect!=expected_notes || scene.pix_max_combo!=expected_notes || scene.legacy_display.u_compositor.perfect_bcd!==(WATCH ? 16'h0000:(song_select ? (FORMAL_CHART ? 16'h0226:16'h0060):16'h0084)) || scene.legacy_display.u_compositor.max_bcd!==(WATCH ? 16'h0000:(song_select ? (FORMAL_CHART ? 16'h0226:16'h0060):16'h0084)))$fatal(1,"RESULT snapshot/BCD mismatch");
            if(left!==0)$fatal(1,"RESULT audio not silent");
            $display("PASS: dual session=%0d song=%0d samples=%0d PERFECT=%0d GOOD=0 MISS=0 MAX=%0d ms=%0d",session,song_select+1,pos,expected_notes,expected_notes,ms);
            command(0);wait(state==2);repeat(50)@(negedge clk);
            if(M4_CHECKS && scene.spectrum!==0)$fatal(1,"M4 restart visual residue");
            if(pos!=0 || ms!=0 || scene.perfect_count!=0 || scene.max_combo!=0 || scene.game_cues[111:32]!=0)$fatal(1,"replay residue");
        end
        if(auto_events!=(WATCH ? 0:(FORMAL_CHART ? 620:288)))$fatal(1,"AUTO event count %0d",auto_events);
        repeat(50)@(negedge sd_clk);if(delivered!=sent || delivered<12480000)$fatal(1,"audio delivery lost samples");
        $display("PASS: M2 PCM output CDC source/delivery=%0d/%0d including menu/pause silence",sent,delivered);
        rst_n=0;repeat(5)@(negedge clk);rst_n=1;wait(state==1);
        if(pos!=0 || ms!=0)$fatal(1,"global reset residue");
        if(M4_CHECKS)begin
            if(visual_changes<500)$fatal(1,"M4 actual music not responsive changes=%0d",visual_changes);
            $display("PASS: M4 actual PCM two-song visual changes=%0d pause/SW3 freeze/restart/reset",visual_changes);
        end
        $display("PASS: Song02 dual audio master checked=%0d four sessions 23bit/17bit pause/resume/replay/reset/CDC RESULT",checked);$finish;
    end
    initial begin #(64'd4000000000);$fatal(1,"full-song timeout");end
endmodule
