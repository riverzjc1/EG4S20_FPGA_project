`timescale 1ns/1ps
// Official BMP decoder -> asynchronous FIFOs -> official SDRAM controller ->
// unmodified APUG011 model -> asynchronous pixel FIFO -> official raster.
// Sector delivery is accelerated and modelled; SPI/TMDS and routed timing are
// separate validation layers. No memory-model array is read or preloaded here.
module tb_m2v_sdram_framebuffer #(parameter MANUAL_REFRESH=1, parameter ENABLE_OSD=0, parameter BACK_REWRITE=0,
                                parameter SDRAM_CLK_HZ=125_000_000);
    localparam integer WIDTH=640, HEIGHT=480, PIXELS=WIDTH*HEIGHT;
    localparam integer IMAGE_BYTES=54+PIXELS*3;

    reg write_clk=0, mem_clk=0, pix_clk=0, sdr_clk_shifted=0;
    reg rst_n=0;
    always #10 write_clk=~write_clk;
    always #(1_000_000_000/(2*SDRAM_CLK_HZ)) mem_clk=~mem_clk;
    initial begin #3; forever #20 pix_clk=~pix_clk; end
    // Same two profiles as production: legacy 125 MHz/+6 ns and board 50 MHz/+8 ns.
    always @(mem_clk) sdr_clk_shifted <= #(SDRAM_CLK_HZ==50_000_000 ? 8:6) mem_clk;

    reg load_start=0;
    reg [31:0] load_sector=0;
    reg sector_valid=0, sector_end=0;
    reg [7:0] sector_data=0;
    wire bmp_ready, write_req, write_req_ack, write_valid, write_done;
    wire [23:0] write_rgb;
    wire sector_req;
    wire [31:0] sector_addr;
    reg [7:0] card [0:2*IMAGE_BYTES-1];

    wire hs, vs, de;
    reg vs_delayed=1;
    wire pix_frame_start=vs_delayed && !vs;
    reg manual_next=0, auto_enable=0, auto_tick=0;
    wire [23:0] pixel_rgb;
    wire pixel_valid, display_valid, display_bank;
    wire write_overflow, read_underflow, protocol_error;

    wire init_done, refresh_busy, controller_busy;
    reg service_stall=0;
    wire app_wr_en, app_rd_en, app_ref_req, rd_valid;
    wire [20:0] app_wr_addr, app_rd_addr;
    wire [31:0] app_wr_data, rd_data;
    wire [3:0] app_wr_dm;
    wire sdram_clk, ras_n, cas_n, we_n;
    wire [1:0] ba;
    wire [10:0] address;
    wire [3:0] dqm;
    wire [31:0] dq;

    integer file_handle, file_bytes;
    string image0_path="../../assets/card_image_0.bmp";
    string image1_path="../../assets/card_image_1.bmp";
    integer active_image=0, expected_write_bank=0, decoded_pixels=0;
    integer source_loads=0, completed_writes=0, sector_requests=0;
    integer app_writes=0, app_reads=0, read_returns=0, refreshes=0;
    integer stall_count=0, admission_wait_cycles=0;
    integer checked_pixels=0, frame_pixels=0, frames0=0, frames1=0;
    integer display_commits=0;
    integer sectors_index, sector_image_base, sector_byte;
    integer source_reference_index, pixel_reference_index, pixel_index;
    integer first_bank0_frames;
    reg overstall=0, long_stall_started=0, early_manual_sent=0;
    reg previous_display_valid=0, previous_display_bank=0;
    reg sampled_de, sampled_display_valid, sampled_bank;
    reg frame_bank=0, frame_has_display=0;
    reg [23:0] expected_rgb;

    // Coordinates follow the same one-edge delay as framebuffer.pixel_rgb.
    integer scan_index=0;
    reg [9:0] scene_x=0,scene_y=0;
    always @(posedge pix_clk) begin
        if (!rst_n || pix_frame_start) scan_index=0;
        if (rst_n && de) begin
            scene_x<=scan_index%WIDTH;
            scene_y<=scan_index/WIDTH;
            scan_index=scan_index+1;
        end
    end
    integer osd_background_checks=0,osd_judge_checks=0,osd_spectrum_checks=0;
    reg scene_done=0;
    generate if (ENABLE_OSD) begin: s3
        reg enable=0;
        reg [3:0] keys=0;
        wire [23:0] rgb;
        wire [15:0] game_ms;
        m2v_game_scene #(.GAME_CLK_HZ(960000)) scene (.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(),.upload_status(),
        .menu_mode(),.auto_mode(1'b0),
            .rst_n(rst_n),.game_clk(write_clk),.pix_clk(pix_clk),.enable(enable),.key_rise(keys),
            .cmd_start(1'b0),.cmd_next(1'b0),.cmd_pause(1'b0),.game_ui_state(),.selected_song(),.pix_frame_start(pix_frame_start),.pixel_x(scene_x),.pixel_y(scene_y),
            .audio_take(),.audio_session_live(),.audio_position(21'd0),.audio_advance(1'b0),.demo_pcm(24'sd0),.background_rgb(pixel_rgb),.pixel_rgb(rgb),.pcm_valid(),.pcm_left(),.pcm_right(),.game_time_ms(game_ms)
        );
        task hit(input integer at_ms,input integer lane);
            begin
                wait(game_ms==at_ms);@(negedge write_clk);keys=1<<lane;
                @(negedge write_clk);keys=0;
            end
        endtask
        initial begin
            wait(display_valid);@(negedge write_clk);enable=1;
            hit(950,0);hit(1500,1);
            @(negedge write_clk);enable=0;
            repeat(1000) @(negedge write_clk);
            enable=1;hit(2050,2);
            wait(game_ms>=2600);@(negedge write_clk);enable=0;
            if(scene.perfect_count!=1 || scene.good_count!=2 || scene.miss_count!=1 || scene.note_active!=0)
                $fatal(1,"S3 real framebuffer game outcome");
            scene_done=1;
        end
        reg [107:0] previous=0;
        reg boundary;
        reg [23:0] feedback_color,bar_color;
        reg [7:0] level;
        integer lane_index;
        always @(posedge pix_clk) begin
            boundary=pix_frame_start;
            #2;
            if(rst_n) begin
                if(scene.u_snapshot.visible_bundle!==previous && !boundary)
                    $fatal(1,"S3 real raster mid-frame snapshot");
                if(pixel_valid && (scene.pix_ui_state==3 || scene.pix_ui_state==4)) begin
                    if((^rgb)===1'bx) $fatal(1,"S3 unknown composite pixel");
                    if(scene_x<112 && scene_y>=48) begin
                        if(rgb!==pixel_rgb) $fatal(1,"S3 background coordinate alignment");
                        osd_background_checks=osd_background_checks+1;
                    end
                    if(scene_y==388 && (scene_x==160 || scene_x==256 || scene_x==352 || scene_x==448)) begin
                        lane_index=(scene_x-160)/96;
                        if(scene.pix_flash!=0 && scene.pix_judge_lane==lane_index) begin
                            case(scene.pix_judge_type)
                                1: feedback_color=24'h6ef5ff;
                                2: feedback_color=24'hffd055;
                                3: feedback_color=24'hff728b;
                                default: feedback_color=24'h162243;
                            endcase
                            if(rgb!==feedback_color) $fatal(1,"S3 SDRAM judgement pixel");
                            osd_judge_checks=osd_judge_checks+1;
                        end
                    end
                    if(scene_y==470 && (scene_x==160 || scene_x==256 || scene_x==352 || scene_x==448)) begin
                        case(scene_x)
                            160: begin level=scene.pix_spectrum[7:0];bar_color=24'hff648a;end
                            256: begin level=scene.pix_spectrum[15:8];bar_color=24'hffb74d;end
                            352: begin level=scene.pix_spectrum[23:16];bar_color=24'h5ce1e6;end
                            default: begin level=scene.pix_spectrum[31:24];bar_color=24'haa8cff;end
                        endcase
                        if(rgb!==(level>=16 ? bar_color:pixel_rgb)) $fatal(1,"S3 SDRAM spectrum pixel");
                        osd_spectrum_checks=osd_spectrum_checks+1;
                    end
                end
            end
            previous=scene.u_snapshot.visible_bundle;
        end
    end else begin: no_s3
        initial scene_done=1;
    end endgenerate

    bmp_read decoder (
        .clk(write_clk), .rst(!rst_n), .ready(bmp_ready),
        .scan_start(1'b0), .scan_start_sector(32'd0),
        .scan_max_sector(32'd0), .scan_target_count(3'd1),
        .scan_done(), .scan_found_valid(), .scan_found_sector(),
        .scan_found_total(), .state_code(),
        .load_start(load_start), .load_sector(load_sector),
        .sd_init_done(1'b1), .bmp_width(16'd640), .bmp_height(16'd480),
        .write_req(write_req), .write_req_ack(write_req_ack),
        .sd_sec_read(sector_req), .sd_sec_read_addr(sector_addr),
        .sd_sec_read_data(sector_data),
        .sd_sec_read_data_valid(sector_valid), .sd_sec_read_end(sector_end),
        .bmp_data_wr_en(write_valid), .bmp_data(write_rgb)
    );

    color_bar timing (
        .clk(pix_clk), .rst(!rst_n), .hs(hs), .vs(vs), .de(de),
        .rgb_r(), .rgb_g(), .rgb_b()
    );
    always @(posedge pix_clk or negedge rst_n)
        if (!rst_n) vs_delayed<=1'b1;
        else vs_delayed<=vs;

    m2v_sdram_framebuffer #(.ALLOW_BACK_REWRITE(BACK_REWRITE),.MANAGE_REFRESH(MANUAL_REFRESH),.SDRAM_CLK_HZ(SDRAM_CLK_HZ)) framebuffer (
        .rst_n(rst_n), .write_clk(write_clk), .mem_clk(mem_clk),
        .pix_clk(pix_clk), .write_req(write_req),
        .write_req_ack(write_req_ack), .write_valid(write_valid),
        .write_rgb(write_rgb), .write_done(write_done),
        .pix_frame_start(pix_frame_start), .pix_de(de),
        .manual_next(manual_next), .auto_enable(auto_enable),
        .auto_tick(auto_tick), .pixel_rgb(pixel_rgb), .pixel_valid(pixel_valid),
        .display_valid(display_valid), .display_bank(display_bank),
        .init_done(init_done), .refresh_busy(refresh_busy),
        .sdr_busy(controller_busy || service_stall),
        .app_wr_en(app_wr_en), .app_wr_addr(app_wr_addr),
        .app_wr_data(app_wr_data), .app_wr_dm(app_wr_dm),
        .app_rd_en(app_rd_en), .app_rd_addr(app_rd_addr),
        .app_ref_req(app_ref_req),
        .rd_valid(rd_valid), .rd_data(rd_data),
        .write_overflow(write_overflow), .read_underflow(read_underflow),
        .protocol_error(protocol_error)
    );

    sdr_as_ram #(.self_refresh_open(1-MANUAL_REFRESH)) controller (
        .Sdr_clk(mem_clk), .Sdr_clk_sft(sdr_clk_shifted), .Rst(!rst_n),
        .Sdr_init_done(init_done), .Sdr_init_ref_vld(refresh_busy),
        .Sdr_busy(controller_busy), .App_ref_req(app_ref_req),
        .App_wr_en(app_wr_en), .App_wr_addr(app_wr_addr),
        .App_wr_dm(app_wr_dm), .App_wr_din(app_wr_data),
        .App_rd_en(app_rd_en), .App_rd_addr(app_rd_addr),
        .Sdr_rd_en(rd_valid), .Sdr_rd_dout(rd_data),
        .SDRAM_CLK(sdram_clk), .SDR_RAS(ras_n), .SDR_CAS(cas_n),
        .SDR_WE(we_n), .SDR_BA(ba), .SDR_ADDR(address),
        .SDR_DM(dqm), .SDR_DQ(dq)
    );
    IS42s32200 memory (
        .Dq(dq), .Addr(address), .Ba(ba), .Clk(sdram_clk),
        .Cke(1'b1), .Cs_n(1'b0), .Ras_n(ras_n), .Cas_n(cas_n),
        .We_n(we_n), .Dqm(dqm)
    );

    // A file begins at sector 0 or 4096. Deliver one byte per two write
    // clocks with occasional gaps: at most 25 MB/s, 8.33 M decoded pixels/s.
    // This is intentionally faster than the actual 25 MHz one-bit SPI link.
    initial begin
        wait(rst_n);
        forever begin
            wait(sector_req);
            sectors_index=sector_addr;
            if (sectors_index>=4096) begin
                sectors_index=sectors_index-4096;
                sector_image_base=IMAGE_BYTES;
            end else sector_image_base=0;
            if (sectors_index<0 || sectors_index>((IMAGE_BYTES+511)/512))
                $fatal(1,"sector address outside fixture %0d",sector_addr);
            sector_requests=sector_requests+1;
            repeat(3+(sectors_index%7)) @(negedge write_clk);
            for (sector_byte=0; sector_byte<512; sector_byte=sector_byte+1) begin
                @(negedge write_clk);
                sector_valid=1;
                if (sectors_index*512+sector_byte<IMAGE_BYTES)
                    sector_data=card[sector_image_base+sectors_index*512+sector_byte];
                else sector_data=8'hff;
                @(negedge write_clk); sector_valid=0;
                if (sector_byte%31==0) repeat(2) @(negedge write_clk);
            end
            @(negedge write_clk); sector_end=1;
            @(negedge write_clk); sector_end=0;
            repeat(3) @(negedge write_clk);
        end
    end

    // The source decoder is checked independently before storage as well.
    always @(posedge write_clk) if (rst_n) begin
        if (write_valid) begin
            if (decoded_pixels>=PIXELS) $fatal(1,"excess BMP pixels");
            source_reference_index=active_image*IMAGE_BYTES+54+decoded_pixels*3;
            if (write_rgb !== {card[source_reference_index+2],card[source_reference_index+1],card[source_reference_index]})
                $fatal(1,"BMP decoder mismatch image=%0d pixel=%0d",active_image,decoded_pixels);
            decoded_pixels=decoded_pixels+1;
        end
        if (write_done) begin
            completed_writes=completed_writes+1;
            if (decoded_pixels!=PIXELS)
                $fatal(1,"write_done before all pixels: %0d",decoded_pixels);
            $display("INFO: committed write %0d bank=%0d at %0t",completed_writes,expected_write_bank,$time);
        end
        if (write_req && display_valid && display_bank==expected_write_bank) begin
            admission_wait_cycles=admission_wait_cycles+1;
            if (write_req_ack) $fatal(1,"admitted source into displayed buffer %0d",display_bank);
        end
        #1;
        if (write_overflow) $fatal(1,"write FIFO overflow");
    end

    always @(posedge mem_clk) if (rst_n) begin
        if (app_wr_en && app_rd_en) $fatal(1,"simultaneous SDRAM read/write");
        if (app_wr_en) begin
            if (app_wr_addr>=2*PIXELS || app_wr_dm!==4'b0000)
                $fatal(1,"write address/mask invalid");
            if (display_valid && ((app_wr_addr>=PIXELS)==display_bank))
                $fatal(1,"write into currently displayed buffer address=%h",app_wr_addr);
            app_writes=app_writes+1;
        end
        if (app_rd_en) begin
            if (app_rd_addr>=2*PIXELS) $fatal(1,"read address invalid");
            app_reads=app_reads+1;
        end
        if (rd_valid) read_returns=read_returns+1;
        #1;
        if (protocol_error) $fatal(1,"framebuffer protocol error");
    end
    time last_refresh_time=0;
    integer trace_head=0, trace_i;
    time trace_time[0:31];
    reg [2:0] trace_cmd[0:31];
    reg [3:0] trace_flags[0:31];
    always @(posedge sdram_clk) if (rst_n) begin
        trace_time[trace_head]=$time;
        trace_cmd[trace_head]={ras_n,cas_n,we_n};
        trace_flags[trace_head]={app_wr_en,app_rd_en,refresh_busy,controller_busy};
        trace_head=(trace_head+1)%32;
        if ({ras_n,cas_n,we_n}==3'b001) begin
            if (last_refresh_time!=0 && $time-last_refresh_time<70) begin
                $display("INFO: REFRESH_GAP=%0t previous=%0t now=%0t",$time-last_refresh_time,last_refresh_time,$time);
                for(trace_i=0;trace_i<32;trace_i=trace_i+1)
                    $display("TRACE: %0t CMD=%b WR_RD_REF_BUSY=%b",trace_time[(trace_head+trace_i)%32],trace_cmd[(trace_head+trace_i)%32],trace_flags[(trace_head+trace_i)%32]);
                $fatal(1,"REFRESH_GAP: consecutive refreshes violate model tRC=70 ns");
            end
            if (MANUAL_REFRESH && last_refresh_time!=0 && $time-last_refresh_time>31248)
                $fatal(1,"REFRESH_LATE: interval=%0t exceeds 31.248 us budget",$time-last_refresh_time);
            last_refresh_time=$time;
            refreshes=refreshes+1;
        end
    end

    // Capture DE and frame identity before the edge's registered outputs
    // settle. The expected pixels always come from the original BMP bytes.
    always @(posedge pix_clk) begin
        if (!rst_n) begin
            frame_pixels=0;
            frame_has_display=0;
            previous_display_valid=0;
            previous_display_bank=0;
        end else begin
            if (pix_frame_start) begin
                if (frame_has_display && frame_pixels!=PIXELS)
                    $fatal(1,"short displayed frame pixels=%0d",frame_pixels);
                frame_pixels=0;
                frame_has_display=0;
            end
            sampled_de=de;
            sampled_display_valid=display_valid;
            sampled_bank=display_bank;
            pixel_index=frame_pixels;
            #1;
            if (read_underflow) begin
                if (overstall && long_stall_started)
                    $fatal(1,"EXPECTED_UNDERFLOW: 200 us service stall reached pixel FIFO");
                else $fatal(1,"read FIFO underflow under bounded service stall");
            end
            if ((display_valid!=previous_display_valid) ||
                (display_valid && display_bank!=previous_display_bank)) begin
                if (sampled_de || (frame_pixels>0 && frame_pixels<PIXELS))
                    $fatal(1,"display selection changed inside active frame");
                if (display_valid) begin
                    if (completed_writes<display_commits+1)
                        $fatal(1,"incomplete buffer displayed");
                    if (display_bank!==display_commits[0])
                        $fatal(1,"unexpected display bank order commit=%0d bank=%b",
                            display_commits+1,display_bank);
                    display_commits=display_commits+1;
                    $display("INFO: display commit %0d bank=%0d at %0t",display_commits,display_bank,$time);
                end
            end
            previous_display_valid=display_valid;
            previous_display_bank=display_bank;
            if (sampled_de && sampled_display_valid) begin
                if (pixel_index>=PIXELS) $fatal(1,"too many active pixels");
                if (!frame_has_display) begin
                    frame_has_display=1;
                    frame_bank=sampled_bank;
                end
                if (sampled_bank!=frame_bank) $fatal(1,"mixed display bank in one frame");
                pixel_reference_index=sampled_bank*IMAGE_BYTES+54+
                    ((HEIGHT-1-pixel_index/WIDTH)*WIDTH+pixel_index%WIDTH)*3;
                expected_rgb={card[pixel_reference_index+2],card[pixel_reference_index+1],card[pixel_reference_index]};
                if (pixel_valid!==1'b1 || pixel_rgb!==expected_rgb)
                    $fatal(1,"pixel mismatch bank=%0d x=%0d y=%0d valid=%b got=%h expected=%h",
                        sampled_bank,pixel_index%WIDTH,pixel_index/WIDTH,
                        pixel_valid,pixel_rgb,expected_rgb);
                frame_pixels=frame_pixels+1;
                checked_pixels=checked_pixels+1;
                if (frame_pixels==PIXELS) begin
                    if (sampled_bank) frames1=frames1+1;
                    else frames0=frames0+1;
                    $display("PASS: full SDRAM frame bank=%0d pixels=%0d bank_frames=%0d at %0t",
                        sampled_bank,frame_pixels,sampled_bank ? frames1 : frames0,$time);
                end
            end else if (pixel_valid!==1'b0)
                $fatal(1,"pixel_valid outside valid display/DE");
        end
    end

    // An injected busy prevents NEW transactions; any already issued burst
    // is allowed to complete, matching the documented service contract.
    initial begin
        overstall=$test$plusargs("overstall");
        wait(init_done);
        if (overstall) begin
            wait(display_valid && de);
            repeat(128) @(negedge pix_clk);
            @(negedge mem_clk);
            long_stall_started=1;
            service_stall=1;
            $display("INFO: beginning 200 us over-budget stall at %0t",$time);
            #200_000;
            @(negedge mem_clk); service_stall=0;
            #40_000;
            $fatal(1,"negative test failed to detect underflow");
        end else begin
            forever begin
                #92_000;
                @(negedge mem_clk); service_stall=1;
                stall_count=stall_count+1;
                repeat(SDRAM_CLK_HZ/125_000) @(negedge mem_clk); // 8 us in either profile
                service_stall=0;
            end
        end
    end

    task load_image(input integer which, input integer target_bank);
        integer previous_done;
        begin
            wait(bmp_ready);
            @(negedge write_clk);
            previous_done=completed_writes;
            active_image=which;
            expected_write_bank=target_bank;
            decoded_pixels=0;
            load_sector=which==0 ? 0 : 4096;
            source_loads=source_loads+1;
            load_start=1;
            @(negedge write_clk); load_start=0;
            wait(!bmp_ready);
            wait(bmp_ready);
            @(negedge write_clk);
            if (decoded_pixels!=PIXELS)
                $fatal(1,"wrong source pixel count %0d",decoded_pixels);
            wait(completed_writes==previous_done+1);
            $display("PASS: BMP image=%0d fully stored bank=%0d pixels=%0d",which,target_bank,decoded_pixels);
        end
    endtask

    initial begin
        if ($value$plusargs("image0=%s",image0_path)) begin end
        if ($value$plusargs("image1=%s",image1_path)) begin end
        file_handle=$fopen(image0_path,"rb");
        if (!file_handle) $fatal(1,"missing image0 %s",image0_path);
        file_bytes=$fread(card,file_handle,0,IMAGE_BYTES); $fclose(file_handle);
        if (file_bytes!=IMAGE_BYTES) $fatal(1,"short image0");
        file_handle=$fopen(image1_path,"rb");
        if (!file_handle) $fatal(1,"missing image1 %s",image1_path);
        file_bytes=$fread(card,file_handle,IMAGE_BYTES,IMAGE_BYTES); $fclose(file_handle);
        if (file_bytes!=IMAGE_BYTES) $fatal(1,"short image1");
        repeat(16) @(negedge write_clk); rst_n=1;
        load_image(0,0);
        wait(frames0>=1);
        if(BACK_REWRITE)begin
            // Complete a speculative back frame and cancel it without showing it.
            // The next BMP must overwrite this bank while front pixels stay exact.
            load_image(0,1);
            if(display_bank!=0 || display_commits!=1)$fatal(1,"cancelled back frame exposed");
        end
        fork
            load_image(1,1);
            begin
                wait(source_loads==(BACK_REWRITE ? 3:2) && decoded_pixels>=64);
                if (completed_writes!=(BACK_REWRITE ? 2:1)) $fatal(1,"manual request was not early");
                @(negedge pix_clk); manual_next=1;
                @(negedge pix_clk); manual_next=0;
                early_manual_sent=1;
                $display("INFO: manual switch requested before second image ready");
            end
        join
        // Issue the next load promptly. If the pending manual swap has not
        // completed yet, the displayed bank must not be admitted for writing.
        fork
            load_image(0,0);
            begin
                wait(display_valid && display_bank==1);
                wait(frames1>=1);
                @(negedge pix_clk); auto_enable=1; auto_tick=1;
                @(negedge pix_clk); auto_tick=0;
                $display("INFO: automatic switch requested for reloaded image0");
            end
        join
        wait(display_commits>=3 && display_valid && display_bank==0);
        first_bank0_frames=frames0;
        wait(frames0>first_bank0_frames);
        if (!early_manual_sent || frames1<1 || stall_count<10 || refreshes<10)
            $fatal(1,"insufficient manual/background/stall/refresh coverage");
        if (completed_writes!=(BACK_REWRITE ? 4:3) || app_writes!=(BACK_REWRITE ? 4:3)*PIXELS)
            $fatal(1,"wrong completed write totals frames=%0d words=%0d",completed_writes,app_writes);
        if(ENABLE_OSD) begin
            if(!scene_done || osd_background_checks<100000 || osd_judge_checks<1 || osd_spectrum_checks<8)
                $fatal(1,"S3 OSD insufficient coverage done=%b background=%0d judge=%0d spectrum=%0d",scene_done,osd_background_checks,osd_judge_checks,osd_spectrum_checks);
            $display("PASS: S3 real SDRAM OSD background_pixels=%0d judgement_pixels=%0d spectrum_pixels=%0d",osd_background_checks,osd_judge_checks,osd_spectrum_checks);
        end
        $display("PASS: real SDRAM framebuffer writes=%0d read_requests=%0d read_returns=%0d checked_pixels=%0d frames0=%0d frames1=%0d stalls=%0d refreshes=%0d ownership_wait=%0d",
            app_writes,app_reads,read_returns,checked_pixels,frames0,frames1,
            stall_count,refreshes,admission_wait_cycles);
        $finish;
    end
    initial begin #350_000_000; $fatal(1,"real SDRAM framebuffer timeout"); end
endmodule
