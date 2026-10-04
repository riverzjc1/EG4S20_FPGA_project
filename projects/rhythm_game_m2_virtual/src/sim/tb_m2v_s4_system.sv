`timescale 1ns/1ps
module tb_m2v_s4_system;
    reg game_clk=0,sd_clk=0,mem_clk=0,pix_clk=0,serial_clk=0,shifted=0,rst_n=0;
    always #10 game_clk=~game_clk;
    always #5 sd_clk=~sd_clk;
    always #4 mem_clk=~mem_clk;
    always #4 serial_clk=~serial_clk;
    initial begin #3;forever #20 pix_clk=~pix_clk;end
    always @(mem_clk)shifted<=#6 mem_clk;
    reg start=0,next_song=0,pause=0,load_start=0,manual=0,auto_enable=0,auto_tick=0;
    reg [3:0] keys=0;
    reg [31:0] sector=0;
    wire load_ready,write_done,initialized,cs,sck,mosi,miso;
    wire sdram_clk,ras_n,cas_n,we_n;wire [1:0] ba;wire [10:0] address;wire [3:0] dqm;wire [31:0] dq;
    wire d0,d1,d2,dc,scl;tri1 sda;
    wire [2:0] state;wire [15:0] game_ms;
    wire display_valid,display_bank,overflow,underflow,protocol_error,audio_overflow;
    m2v_system_top #(.INTRO_MS(10)) dut(
        .uart_rx(1'b1),.uart_tx(),.upload_status(),
        .auto_mode(1'b0),
        .rst_n(rst_n),.game_clk(game_clk),.sd_clk(sd_clk),.mem_clk(mem_clk),.mem_clk_shifted(shifted),.pix_clk(pix_clk),.serial_clk(serial_clk),
        .cmd_start(start),.cmd_next(next_song),.cmd_pause(pause),.key_rise(keys),
        .load_start(load_start),.load_sector(sector),.load_ready(load_ready),.write_done(write_done),.sd_initialized(initialized),
        .manual_next(manual),.auto_enable(auto_enable),.auto_tick(auto_tick),
        .sd_cs(cs),.sd_sck(sck),.sd_mosi(mosi),.sd_miso(miso),
        .sdram_clk(sdram_clk),.ras_n(ras_n),.cas_n(cas_n),.we_n(we_n),.ba(ba),.address(address),.dqm(dqm),.dq(dq),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.ddc_scl(scl),.ddc_sda(sda),.game_ui_state(state),.game_time_ms(game_ms),
        .display_valid(display_valid),.display_bank(display_bank),.write_overflow(overflow),.read_underflow(underflow),.protocol_error(protocol_error),.audio_overflow(audio_overflow));
    wire [31:0] read_commands;
    m2v_sd_card_model card(.cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands(read_commands));
    IS42s32200 memory(.Dq(dq),.Addr(address),.Ba(ba),.Clk(sdram_clk),.Cke(1'b1),.Cs_n(1'b0),.Ras_n(ras_n),.Cas_n(cas_n),.We_n(we_n),.Dqm(dqm));
    wire [31:0] hdmi_pixels,hdmi_lines,hdmi_audio,acr_packets,info_packets,serial_checked;
    m2v_hdmi_sink sink(.clk(pix_clk),.rst_n(dut.pix_rst_n),.c0(dut.c0),.c1(dut.c1),.c2(dut.c2),
        .video_valid(dut.axis_valid),.video_ready(dut.axis_ready),.video_user(dut.axis_user),.video_last(dut.axis_last),.video_data(dut.axis_data),
        .audio_valid(dut.audio_valid),.audio_left(dut.audio_left),.audio_right(dut.audio_right),
        .pixels(hdmi_pixels),.lines(hdmi_lines),.audio_samples(hdmi_audio),.acr_packets(acr_packets),.info_packets(info_packets));
    m2v_hdmi_serial_check serial_check(.rst_n(dut.pix_rst_n),.pix_clk(pix_clk),.serial_clk(serial_clk),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.c0(dut.c0),.c1(dut.c1),.c2(dut.c2),.cc(dut.cc),.checked(serial_checked));
    integer writes=0,write_pixels=0,total_write_pixels=0,background_pixels=0,frames0=0,frames1=0,frame_pixels=0;
    integer loading_image=0,offset,index,commits=0,refreshes=0;
    reg prev_bank=0,prev_valid=0;
    reg [23:0] expected_rgb;
    reg [107:0] previous_snapshot=0;
    reg boundary;
    time last_refresh=0;
    reg [47:0] pcm_queue[0:31];integer pcm_sent=0,pcm_received=0,silent_samples=0,sounding_samples=0;
    always @(posedge game_clk)if(rst_n && dut.pcm_valid)begin
        pcm_queue[pcm_sent%32]={dut.pcm_right,dut.pcm_left};pcm_sent=pcm_sent+1;
        if(dut.pcm_left==0 && dut.pcm_right==0)silent_samples=silent_samples+1;else sounding_samples=sounding_samples+1;
    end
    always @(posedge sd_clk)if(rst_n)begin
        if(dut.write_valid)begin
            offset=loading_image*(54+640*480*3)+54+write_pixels*3;
            if(dut.write_rgb!=={card.image[offset+2],card.image[offset+1],card.image[offset]})$fatal(1,"S4_SPI_BMP_PIXEL");
            write_pixels=write_pixels+1;total_write_pixels=total_write_pixels+1;
        end
        if(write_done)begin
            if(write_pixels!=307200)$fatal(1,"S4_WRITE_SHORT");writes=writes+1;
            $display("PASS: S4 SPI BMP stored image=%0d writes=%0d sectors=%0d at %0t",loading_image,writes,read_commands,$time);
        end
    end
    always @(posedge mem_clk)if(rst_n)begin
        #1;if(overflow || underflow || protocol_error || audio_overflow)$fatal(1,"S4_STICKY_ERROR");
    end
    always @(posedge sdram_clk)if(rst_n && {ras_n,cas_n,we_n}==3'b001)begin
        if(last_refresh!=0 && ($time-last_refresh<70 || $time-last_refresh>31248))$fatal(1,"S4_REFRESH_INTERVAL");
        last_refresh=$time;refreshes=refreshes+1;
    end
    always @(posedge pix_clk)begin
        boundary=dut.frame_start;
        if(rst_n && dut.audio_valid)begin
            if(pcm_received>=pcm_sent || {dut.audio_right,dut.audio_left}!==pcm_queue[pcm_received%32])$fatal(1,"S4_PCM_CDC_DATA");
            pcm_received=pcm_received+1;
        end
        #2;
        if(rst_n)begin
            if(dut.scene.u_snapshot.visible_bundle!==previous_snapshot && !boundary)$fatal(1,"S4_SNAPSHOT_TEAR");
            if(display_valid && (!prev_valid || display_bank!=prev_bank))begin
                if(dut.de_d)$fatal(1,"S4_BUFFER_TEAR");commits=commits+1;
                if(display_bank!==commits[0]^1'b1)$fatal(1,"S4_BUFFER_ORDER");
            end
            if(dut.pixel_valid)begin
                index=dut.pixel_y*640+dut.pixel_x;
                if(index!=frame_pixels)$fatal(1,"S4_SCAN_COORDINATE expected=%0d actual=%0d",frame_pixels,index);
                offset=display_bank*(54+640*480*3)+54+((479-dut.pixel_y)*640+dut.pixel_x)*3;
                expected_rgb={card.image[offset+2],card.image[offset+1],card.image[offset]};
                if(dut.background_rgb!==expected_rgb)$fatal(1,"S4_BACKGROUND_PIXEL bank=%b index=%0d",display_bank,index);
                frame_pixels=frame_pixels+1;background_pixels=background_pixels+1;
                if(frame_pixels==307200)begin
                    if(display_bank)frames1=frames1+1;else frames0=frames0+1;
                    frame_pixels=0;
                    if((frames0+frames1)%10==0)$display("INFO: S4 frames=%0d HDMI pixels=%0d samples=%0d",frames0+frames1,hdmi_pixels,hdmi_audio);
                end
            end
            prev_bank=display_bank;prev_valid=display_valid;
        end
        previous_snapshot=dut.scene.u_snapshot.visible_bundle;
    end
    task command(input integer which);
        begin @(negedge game_clk);if(which==0)start=1;else if(which==1)next_song=1;else pause=1;
            @(negedge game_clk);start=0;next_song=0;pause=0;end
    endtask
    task load(input integer image_no);
        integer old_writes;
        begin
            wait(load_ready);@(negedge sd_clk);old_writes=writes;loading_image=image_no;write_pixels=0;
            sector=image_no==0 ? 0:4096;load_start=1;
            @(negedge sd_clk);load_start=0;wait(writes==old_writes+1);
        end
    endtask
    integer before_frames,paused_ms;
    initial begin
        repeat(20)@(negedge game_clk);rst_n=1;
        wait(initialized);load(0);wait(frames0>=1);
        wait(state==1);command(0);wait(state==2);command(1);command(0);wait(state==3);
        fork
            load(1);
            begin
                repeat(1000)@(negedge sd_clk);
                @(negedge pix_clk);manual=1;@(negedge pix_clk);manual=0;
                wait(game_ms>=50);command(2);wait(state==4);@(negedge game_clk);paused_ms=game_ms;
                #50_000_000;
                if(game_ms!=paused_ms)$fatal(1,"S4_PAUSE_TIME");command(2);wait(state==3);
            end
        join
        wait(display_bank==1 && frames1>=1);
        fork
            load(0);
            begin @(negedge pix_clk);auto_enable=1;auto_tick=1;@(negedge pix_clk);auto_tick=0;end
        join
        wait(commits==3 && display_bank==0);before_frames=frames0;wait(frames0>before_frames);
        if(writes!=3 || total_write_pixels!=921600 || hdmi_pixels<background_pixels || hdmi_audio<10000 || serial_checked<1000000 || silent_samples<1000 || sounding_samples<1000)
            $fatal(1,"S4_SYSTEM_COVERAGE");
        $display("PASS: S4 system SPI sectors=%0d writes=%0d background_pixels=%0d frames0=%0d frames1=%0d HDMI_pixels=%0d audio=%0d serial_words=%0d ACR=%0d info=%0d refreshes=%0d silent=%0d sounding=%0d",
            read_commands,writes,background_pixels,frames0,frames1,hdmi_pixels,hdmi_audio,serial_checked,acr_packets,info_packets,refreshes,silent_samples,sounding_samples);
        $finish;
    end
    initial begin #2_000_000_000;$fatal(1,"S4_SYSTEM_TIMEOUT");end
endmodule
