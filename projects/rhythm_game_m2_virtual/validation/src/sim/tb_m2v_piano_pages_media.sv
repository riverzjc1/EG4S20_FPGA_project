`timescale 1ns/1ps
// Accelerated sector transport; production decoder, audio FIFO/arbiter,
// static loader, double buffer, official SDRAM controller/model and raster.
module tb_m2v_piano_pages_media;
    reg sc=0,gc=0,pc=0,shifted=0,rst=0;
    always #5 sc=~sc;always #10 gc=~gc;
    initial begin #3;forever #20 pc=~pc;end
    always @(gc)shifted<=#8 gc;
    reg boot=0,paused=0,live=0;
    reg [31:0] desired=32'h20000000;reg due=1;
    wire dec_ready,wr_req,wr_ack,wr_valid,wr_done,bmp_req;
    wire [31:0] bmp_addr;wire [23:0] wr_rgb;
    wire load;wire [31:0] load_tag;wire switch_toggle,idle,committed_valid;
    wire [31:0] committed;
    wire display_valid,bank,pixel_valid;wire [23:0] pixel;
    wire wo,ru,pe,failed;
    wire hs,vs,de;reg vs_d=1;
    wire frame=vs_d && !vs;
    always @(posedge pc)vs_d<=vs;
    color_bar raster(.clk(pc),.rst(!rst),.hs(hs),.vs(vs),.de(de),.rgb_r(),.rgb_g(),.rgb_b());
    reg [2:0] sw_sync=0;reg sw_seen=0;
    always @(posedge pc)begin sw_sync<={sw_sync[1:0],switch_toggle};sw_seen<=sw_sync[2];end
    m2v_animation_loader #(.DEADLINE_STATIC(1),.DYNAMIC_STATIC(1),.STATIC_SECTOR(32'h20000000)) loader(
        .clk(sc),.rst_n(rst),.enable(1'b0),.paused(1'b0),.tick(1'b0),
        .static_sector(desired),.sequence_sector(32'd0),.static_due(due),.static_prefetch(1'b1),
        .decoder_ready(dec_ready),.write_started(wr_req),.write_done(wr_done),
        .display_valid(display_valid),.display_bank(bank),.load_start(load),.load_sector(load_tag),
        .switch_toggle(switch_toggle),.idle(idle),.current_frame(),.late_ticks(),.failed(failed),.state_debug(),
        .committed_sector(committed),.committed_valid(committed_valid));
    wire req,owner,busy;wire [31:0] addr;
    reg valid=0,eos=0;reg [7:0] data=0;
    wire audio_req;wire [31:0] audio_addr;
    m2v_sector_arbiter arbiter(.clk(sc),.rst_n(rst),.audio_req(audio_req),.bmp_req(bmp_req),
        .audio_addr(audio_addr),.bmp_addr(bmp_addr),.sector_valid(valid),.sector_end(eos),
        .req(req),.addr(addr),.audio_owner(owner),.busy(busy));
    bmp_read #(.ENABLE_SCAN(0),.ALLOW_QUAD(1),.ALLOW_DOWNSCALE2(1),.ALLOW_ZOOM(1)) decoder(.clk(sc),.rst(!rst),.ready(dec_ready),
        .scan_start(1'b0),.scan_start_sector(32'd0),.scan_max_sector(32'd0),.scan_target_count(3'd1),
        .scan_done(),.scan_found_valid(),.scan_found_sector(),.scan_found_total(),.state_code(),
        .load_start(boot || load),.score_quad(1'b1),.background_scale(boot ? 2'd0:load_tag[31:30]),.load_sector(32'd0),
        .sd_init_done(1'b1),.bmp_width(16'd640),.bmp_height(16'd480),.write_req(wr_req),.write_req_ack(wr_ack),
        .sd_sec_read(bmp_req),.sd_sec_read_addr(bmp_addr),.sd_sec_read_data(data),
        .sd_sec_read_data_valid(valid && !owner),.sd_sec_read_end(eos && !owner),
        .bmp_data_wr_en(wr_valid),.bmp_data(wr_rgb));
    // Match the top-level scan coordinates and the existing four-clock scene
    // pipeline before the three-clock extension pipeline.
    reg [9:0] scan_x=0,scan_y=0,px=0,py=0;
    reg [9:0] check_x0=0,check_x1=0,check_x2=0,check_x3=0;
    reg [9:0] check_y0=0,check_y1=0,check_y2=0,check_y3=0;
    reg [23:0] scene0=0,scene1=0,scene2=0,scene3=0;
    reg [3:0] scene_valid=0;
    always @(posedge pc)begin
        if(frame)begin scan_x<=0;scan_y<=0;end
        if(de)begin
            px<=scan_x;py<=scan_y;
            if(scan_x==639)begin scan_x<=0;scan_y<=scan_y+1'b1;end
            else scan_x<=scan_x+1'b1;
        end
        check_x0<=px;check_x1<=check_x0;check_x2<=check_x1;check_x3<=check_x2;
        check_y0<=py;check_y1<=check_y0;check_y2<=check_y1;check_y3<=check_y2;
        scene0<=pixel;scene1<=scene0;scene2<=scene1;scene3<=scene2;
        scene_valid<={scene_valid[2:0],pixel_valid};
    end
    wire page_commit;wire [23:0] fade_rgb;
    m2v_display_extensions #(.INPUT_SETTINGS(1),.PAGE_TRANSITIONS(1)) fade(
        .rst_n(rst),.game_clk(gc),.pix_clk(pc),.frame_start(frame),.ui_state(3'd3),.song2(1'b0),.key4(1'b0),
        .brightness_setting(2'd0),.page_fade_enable(1'b1),.page_index(desired[31:30]),.sample_valid(1'b0),.sample(16'sd0),
        .pixel_x(px),.pixel_y(py),.rgb(scene3),.switch_request(sw_sync[2]!=sw_seen),
        .display_valid(display_valid),.display_bank(bank),.switch_commit(page_commit),.pixel_rgb(fade_rgb));
    reg [23:0] fx_d0=0,fx_d1=0,fx_expected;reg [1:0] fx_valid=0;reg fx_check;
    reg [3:0] wipe_phases=0;reg [7:0] cover_steps=0,reveal_steps=0;
    integer fx_count=0,fx_ticks=0,page_commits=0,covered_checks=0,revealed_checks=0;
    reg expected_cover,expected_badge;reg [3:0] expected_cover_pipe=0;
    always @(posedge pc)begin
        fx_check=rst && fx_valid[1] && fx_ticks%61==0;
        if(fx_valid[1])fx_ticks=fx_ticks+1;
        fx_expected=fx_d1;
        expected_cover=(fade.page_transition.phase==1 && px<fade.page_transition.edge_x*16) ||
                       fade.page_transition.phase==2 ||
                       (fade.page_transition.phase==3 && px>=fade.page_transition.edge_x*16);
        expected_cover_pipe<={expected_cover_pipe[2:0],expected_cover};
        expected_badge=check_x3>=576 && check_x3<624 && check_y3>=16 && check_y3<48;
        fx_d0<=expected_cover_pipe[3] ? 24'hf2ecde:scene3;fx_d1<=fx_d0;
        // The standalone test checks the N/4 glyph. Here check every sampled
        // score/wipe pixel against its independent scan-coordinate model.
        fx_valid<={fx_valid[0],scene_valid[3] && !expected_badge};
        #1;
        if(rst && pixel_valid)begin
            wipe_phases[fade.page_transition.phase]=1;
            if(fade.page_transition.phase==1)cover_steps[fade.page_transition.edge_x/5]=1;
            if(fade.page_transition.phase==3)reveal_steps[fade.page_transition.edge_x/5]=1;
        end
        if(fx_check)begin
            if(fade_rgb!==fx_expected)$fatal(1,"Page wipe RGB pipeline mismatch got%h expected%h",fade_rgb,fx_expected);
            fx_count=fx_count+1;
            if(fx_expected==24'hf2ecde)covered_checks=covered_checks+1;
            else revealed_checks=revealed_checks+1;
        end
        if(rst && page_commit)begin
            if(fade.page_transition.phase!=2 || de)$fatal(1,"Page switched outside covered blank");
            page_commits=page_commits+1;
        end
    end
    wire primed;
    reg [10:0] sample_div=0;wire take=live && !paused && primed && sample_div==0;
    always @(posedge gc)if(!rst)sample_div<=0;else sample_div<=sample_div==1041 ? 0:sample_div+1'b1;
    wire signed [23:0] pcm;wire [20:0] position;wire advance,underflow;
    m2v_demo_audio audio(.rst_n(rst),.sd_clk(sc),.game_clk(gc),.session_live(live),.media_ready(1'b1),
        .take(take),.song_select(1'b0),.intro_mode(1'b0),.menu_mode(1'b0),
        .dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),
        .sector_req(audio_req),.sector_addr(audio_addr),.sector_data(data),
        .sector_valid(valid && owner),.sector_end(eos && owner),.busy(),.pcm(pcm),
        .sample_position(position),.sample_advance(advance),.primed(primed),.underflow(underflow));
    function [15:0] pcm_at(input integer n);pcm_at=(n*37)^16'h5a93;endfunction
    integer pcm_checks=0,last_position=-1;
    always @(posedge gc)if(rst && advance)begin
        if(pcm!=={pcm_at(position),8'd0})$fatal(1,"PCM mismatch at %0d",position);
        if(last_position!=-1 && position!=last_position+1)$fatal(1,"PCM reset or skipped during zoom");
        last_position=position;pcm_checks=pcm_checks+1;
    end
    localparam BYTES=3686454;
    function [7:0] bmp_byte(input integer n);
        integer p,x,y;
        begin
            if(n>=54 && n<BYTES)begin p=(n-54)/3;x=p%1280;y=p/1280;
                case((n-54)%3)0:bmp_byte=x^y;1:bmp_byte=y;2:bmp_byte=x;endcase
            end else if(n>=2 && n<6)bmp_byte=BYTES>>((n-2)*8);
            else case(n)0:bmp_byte="B";1:bmp_byte="M";10:bmp_byte=54;14:bmp_byte=40;
                19:bmp_byte=5;22:bmp_byte=192;23:bmp_byte=3;26:bmp_byte=1;28:bmp_byte=24;
                default:bmp_byte=0;endcase
        end
    endfunction
    integer j,n,transactions=0,audio_transactions=0,image_transactions=0;reg selected_owner;reg [31:0] selected_addr;
    initial begin wait(rst);forever begin
        wait(req);selected_owner=owner;selected_addr=addr;transactions=transactions+1;
        if(selected_owner)audio_transactions=audio_transactions+1;else image_transactions=image_transactions+1;
        repeat(5)@(negedge sc);
        for(j=0;j<512;j=j+1)begin
            n=selected_owner ? (selected_addr-8192)*512+j:selected_addr*512+j;
            data=selected_owner ? (j[0] ? pcm_at(n/2)>>8:pcm_at(n/2)):bmp_byte(n);
            valid=1;@(negedge sc);valid=0;repeat(1)@(negedge sc);
        end
        eos=1;@(negedge sc);eos=0;repeat(5)@(negedge sc);
    end end
    wire init_done,refresh_busy,sdr_busy,wr_en,rd_en,ref_req,rd_valid;
    wire [20:0] wr_addr,rd_addr;wire [31:0] wr_data,rd_data;wire [3:0] wr_dm;
    wire sdram_clk,ras,cas,we;wire [1:0] ba;wire [10:0] address;wire [3:0] dqm;wire [31:0] dq;
    m2v_sdram_framebuffer #(.SDRAM_CLK_HZ(50000000),.ALLOW_BACK_REWRITE(1)) fb(
        .rst_n(rst),.write_clk(sc),.mem_clk(gc),.pix_clk(pc),.write_req(wr_req),.write_req_ack(wr_ack),
        .write_valid(wr_valid),.write_rgb(wr_rgb),.write_done(wr_done),.pix_frame_start(frame),.pix_de(de),
        .manual_next(page_commit),.auto_enable(1'b0),.auto_tick(1'b0),
        .pixel_rgb(pixel),.pixel_valid(pixel_valid),.display_valid(display_valid),.display_bank(bank),
        .init_done(init_done),.refresh_busy(refresh_busy),.sdr_busy(sdr_busy),
        .app_wr_en(wr_en),.app_wr_addr(wr_addr),.app_wr_data(wr_data),.app_wr_dm(wr_dm),
        .app_rd_en(rd_en),.app_rd_addr(rd_addr),.app_ref_req(ref_req),.rd_valid(rd_valid),.rd_data(rd_data),
        .write_overflow(wo),.read_underflow(ru),.protocol_error(pe));
    sdr_as_ram #(.self_refresh_open(0)) controller(.Sdr_clk(gc),.Sdr_clk_sft(shifted),.Rst(!rst),
        .Sdr_init_done(init_done),.Sdr_init_ref_vld(refresh_busy),.Sdr_busy(sdr_busy),.App_ref_req(ref_req),
        .App_wr_en(wr_en),.App_wr_addr(wr_addr),.App_wr_dm(wr_dm),.App_wr_din(wr_data),
        .App_rd_en(rd_en),.App_rd_addr(rd_addr),.Sdr_rd_en(rd_valid),.Sdr_rd_dout(rd_data),
        .SDRAM_CLK(sdram_clk),.SDR_RAS(ras),.SDR_CAS(cas),.SDR_WE(we),.SDR_BA(ba),.SDR_ADDR(address),.SDR_DM(dqm),.SDR_DQ(dq));
    IS42s32200 memory(.Dq(dq),.Addr(address),.Ba(ba),.Clk(sdram_clk),.Cke(1'b1),.Cs_n(1'b0),.Ras_n(ras),.Cas_n(cas),.We_n(we),.Dqm(dqm));
    integer bank_mode[0:1],frames[0:3],pixels=0,checks=0,writes=0,mode_now=0,x,y,sx,sy,saved_position;
    reg sampled_de,sampled_valid,sampled_bank;reg [23:0] expected;
    always @(posedge sc)if(rst)begin
        if(wr_done)begin bank_mode[writes%2]=mode_now;writes=writes+1;end
        if(wo || pe || failed || underflow)$fatal(1,"Background/audio fault");
    end
    always @(posedge pc)begin
        if(frame)pixels=0;
        sampled_de=de;sampled_valid=display_valid;sampled_bank=bank;
        #1;if(rst && ru)$fatal(1,"Display underflow during zoom loading");
        if(rst && sampled_de && sampled_valid)begin
            x=pixels%640;y=479-pixels/640;
            sx=x+(bank_mode[sampled_bank]%2)*640;
            sy=y+(bank_mode[sampled_bank]<2 ? 480:0);
            expected={8'(sx),8'(sy),8'(sx^sy)};
            if(!pixel_valid || pixel!==expected)$fatal(1,"Visible pixel mismatch mode%0d x%0d y%0d got%h expected%h",bank_mode[sampled_bank],x,y,pixel,expected);
            pixels=pixels+1;checks=checks+1;
            if(pixels==307200)frames[bank_mode[sampled_bank]]=frames[bank_mode[sampled_bank]]+1;
        end
    end
    initial begin
        frames[0]=0;frames[1]=0;frames[2]=0;frames[3]=0;bank_mode[0]=0;bank_mode[1]=0;
        repeat(10)@(negedge sc);rst=1;wait(init_done);boot=1;@(negedge sc);boot=0;
        wait(frames[0]>=1 && idle && dec_ready);live=1;wait(pcm_checks>=1000);
        @(negedge sc);mode_now=1;desired=32'h60000000;due=0;
        wait(writes==2 && loader.state==3);repeat(2)@(posedge frame);
        if(committed!=32'h20000000 || frames[1]!=0)$fatal(1,"Prefetch published page before deadline");
        @(negedge sc);due=1;wait(committed==32'h60000000 && idle && frames[1]>=1 && fade.page_transition.phase==0);
        @(negedge gc);paused=1;repeat(3)@(negedge gc);saved_position=position;
        mode_now=2;desired=32'ha0000000;due=0;
        wait(writes==3 && loader.state==3);repeat(2)@(posedge frame);
        if(position!=saved_position || committed!=32'h60000000)$fatal(1,"Paused prefetch moved audio/page");
        @(negedge sc);paused=0;due=1;wait(committed==32'ha0000000 && idle && frames[2]>=1 && fade.page_transition.phase==0);
        @(negedge sc);mode_now=3;desired=32'he0000000;
        wait(writes==4 && committed==32'he0000000 && idle && dec_ready && frames[3]>=1 && fade.page_transition.phase==0);
        if(pcm_checks<10000 || audio_transactions<10 || image_transactions<28000 || page_commits!=3 || wipe_phases!=15 || cover_steps!=255 || reveal_steps!=254 || fx_count<10000 || covered_checks<1000 || revealed_checks<1000)$fatal(1,"Insufficient page/media coverage");
        $display("PASS: PIANO PAGES real SDRAM50MHz/+8ns four quadrants, exact visible pixels=%0d, paper-wipe RGB checks=%0d, contiguous PCM=%0d, audio sectors=%0d, image sectors=%0d, three covered/vblank commits, pause and prefetch",checks,fx_count,pcm_checks,audio_transactions,image_transactions);$finish;
    end
    initial forever begin
        #50000000;
        $display("INFO: PAGES t=%0t writes=%0d decoder=%0d loader=%0d BMP=%0d PCM=%0d",$time,writes,decoder.state,loader.state,image_transactions,pcm_checks);
    end
    initial begin #2000000000;$fatal(1,"Piano pages media watchdog writes%0d dec%0d loader%0d",writes,decoder.state,loader.state);end
endmodule
