`timescale 1ns/1ps
// Final formal-media path, real SD SPI, official SDRAM controller/reference RAM.
module tb_m2v_s4_library_media #(parameter FORMAL_SONG=1,parameter FULLSCREEN=1,parameter M51_CHECKS=1,parameter TF_CUSTOM_ENABLE=1);
    reg game_clk=0,sd_clk=0,mem_clk=0,pix_clk=0,serial_clk=0,shifted=0,rst_n=0;
    always #10 game_clk=~game_clk;
    always #5 sd_clk=~sd_clk;
    always #10 mem_clk=~mem_clk;
    // End-to-end media acceptance includes the physical TMDS serializer.
    always #4 serial_clk=~serial_clk;
    initial begin #3;forever #20 pix_clk=~pix_clk;end
    always @(mem_clk)shifted<=#8 mem_clk;
    reg start=0,pause=0,load=0,next_song=0,uart_rx=1;
    wire uart_tx;wire [2:0] upload_status;
    reg [3:0] keys=0;
    wire ready,written,initialized,cs,sck,mosi,miso;
    wire sdram_clk,ras,cas,we;wire [1:0] ba;wire [10:0] address;wire [3:0] dqm;wire [31:0] dq;
    wire [2:0] state;wire [16:0] ms;wire displayed,wo,ru,pe,ao;
    tri1 sda;wire d0,d1,d2,dc;
    m2v_system_top #(.EVENT_ENABLE(1),.CLEAN_SELECT(1),.DISPLAY_ASSETS(1),.LIBRARY_ENABLE(1),.TF_CUSTOM_ENABLE(TF_CUSTOM_ENABLE),.CUSTOM_ENABLE(1),.DEFER_SONG_BACKGROUND(1),.SCENE_VISUAL(1),.SONG2_STATIC_LBA(112640),.CORE_ANIMATION(1),.LOCAL_FRAMES(120),.LOCAL_LBA(94208),.INTRO_LOCAL_LBA(94208),.STATIC_LBA(110592),.INTRO_WARMUP_MS(10),.MENU_AUDIO(1),.MENU_SAMPLES(3200),.MENU_AUDIO_LBA(106496),.SFX_AUDIO(1),.INTRO_AUDIO(M51_CHECKS),.INTRO_SAMPLES(3200),.M51_VISUAL(M51_CHECKS),.SONG2_FORMAL(M51_CHECKS),.COUNT_BITS(11),.HYBRID_VISUAL(1),.JUDGE_BOTTOM(1),.WATCH_ENABLE(1),.THEMED_UI(1),.BACKGROUND_ANIMATION(0),.SONG2_ENABLE(1),.SAMPLE_BITS(23),.ANIMATION_FPS(2),.SDRAM_CLK_HZ(50000000),.PRACTICE(1),.FORMAL_MEDIA(1),.FORMAL_SONG(FORMAL_SONG),.INTRO_MS(1),.SPI_LOW_DIV(0)) dut(.auto_mode(1'b1),.uart_rx(uart_rx),.uart_tx(uart_tx),.upload_status(upload_status),
        .rst_n(rst_n),.game_clk(game_clk),.sd_clk(sd_clk),.mem_clk(mem_clk),.mem_clk_shifted(shifted),
        .pix_clk(pix_clk),.serial_clk(serial_clk),.cmd_start(start),.cmd_next(next_song),.cmd_pause(pause),.key_rise(keys),
        .load_start(load),.load_sector(32'd110592),.load_ready(ready),.write_done(written),.sd_initialized(initialized),
        .manual_next(1'b0),.auto_enable(1'b0),.auto_tick(1'b0),.sd_cs(cs),.sd_sck(sck),.sd_mosi(mosi),.sd_miso(miso),
        .sdram_clk(sdram_clk),.ras_n(ras),.cas_n(cas),.we_n(we),.ba(ba),.address(address),.dqm(dqm),.dq(dq),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.ddc_scl(),.ddc_sda(sda),.game_ui_state(state),.game_time_ms(ms),
        .display_valid(displayed),.display_bank(),.write_overflow(wo),.read_underflow(ru),.protocol_error(pe),.audio_overflow(ao));
    m2v_sd_card_model #(.SONG_LIBRARY(1),.TF_CUSTOM(TF_CUSTOM_ENABLE),.SONG2_SUPPORT(1),.CORE_PROFILE(1),.MENU_FIXTURE(1),.INTRO_FIXTURE(M51_CHECKS),.FORMAL_MEDIA(1),.FULLSCREEN(FULLSCREEN),.ANIMATION(0),.HYBRID_SUPPORT(1),.WATCH_SUPPORT(0),.TOKEN_DELAY(13)) card(.cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands());
    IS42s32200 memory(.Dq(dq),.Addr(address),.Ba(ba),.Clk(sdram_clk),.Cke(1'b1),.Cs_n(1'b0),.Ras_n(ras),.Cas_n(cas),.We_n(we),.Dqm(dqm));
    wire [31:0] hdmi_pixels,hdmi_lines,hdmi_audio,acr_packets,info_packets,serial_checked;
    m2v_hdmi_sink sink(.clk(pix_clk),.rst_n(dut.pix_rst_n),.c0(dut.c0),.c1(dut.c1),.c2(dut.c2),
        .video_valid(dut.axis_valid),.video_ready(dut.axis_ready),.video_user(dut.axis_user),.video_last(dut.axis_last),.video_data(dut.axis_data),
        .audio_valid(dut.audio_valid),.audio_left(dut.audio_left),.audio_right(dut.audio_right),
        .pixels(hdmi_pixels),.lines(hdmi_lines),.audio_samples(hdmi_audio),.acr_packets(acr_packets),.info_packets(info_packets));
    m2v_hdmi_serial_check serial_check(.rst_n(dut.pix_rst_n),.pix_clk(pix_clk),.serial_clk(serial_clk),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.c0(dut.c0),.c1(dut.c1),.c2(dut.c2),.cc(dut.cc),.checked(serial_checked));
    // Compare the new production renderer with the frozen compositor on the
    // actual SPI/BMP/SDRAM/local stream, including real horizontal blanks.
    wire [23:0] display_reference;
    m2v_ui_compositor #(.LIBRARY_ENABLE(1),.CUSTOM_ENABLE(1),.COUNT_BITS(11),.SONG2_FORMAL(1),
        .SCENE_VISUAL(1),.M51_VISUAL(1),.JUDGE_BOTTOM(1),.THEMED_UI(1),.WATCH_ENABLE(1),
        .SONG2_ENABLE(1),.PRACTICE(1),.FORMAL_SONG(1),.MUSIC_VISUAL(1)) display_oracle(
        .pix_clk(pix_clk),.pix_rst_n(rst_n),.snapshot_update(dut.scene.pix_update),
        .pixel_x(dut.pixel_x),.pixel_y(dut.pixel_y),
        .background_rgb(dut.local_visible ? dut.local_rgb:(dut.pixel_valid ? dut.background_rgb:24'd0)),
        .cues(dut.scene.pix_cues),.library_song(dut.scene.pix_library_song),.library_available(dut.scene.pix_library_available),
        .ui_state(dut.scene.pix_ui_state),.selected_song(dut.scene.pix_selected_song),.ui_time_ms(dut.scene.pix_time_ms),
        .perfect_count(dut.scene.pix_perfect),.good_count(dut.scene.pix_good),.miss_count(dut.scene.pix_miss),
        .combo(dut.scene.pix_combo),.max_combo(dut.scene.pix_max_combo),.note_active(dut.scene.pix_ui_state==2 ? {dut.scene.pix_note_active[3:1],1'b0}:dut.scene.pix_note_active),
        .judge_type(dut.scene.pix_judge_type),.judge_lane(dut.scene.pix_judge_lane),.judge_flash_ms(dut.scene.pix_flash),
        .spectrum(dut.scene.pix_spectrum),.pixel_rgb(display_reference));
    reg [23:0] display0,display1,display2,display3;
    reg [3:0] display_de=0;integer display_checks=0;
    always @(posedge pix_clk)begin
        display0<=display_reference;display1<=display0;display2<=display1;display3<=display2;
        display_de<={display_de[2:0],dut.de_d && rst_n};
        #4;if(display_de[3])begin
            if(dut.rgb!==display3)$fatal(1,"LIBRARY asset/real-media frozen pixel expected=%h actual=%h ui=%0d xy=%0d,%0d",display3,dut.rgb,dut.scene.pix_ui_state,dut.pixel_x,dut.pixel_y);
            if(!dut.asset_de[3])$fatal(1,"LIBRARY asset HDMI DE alignment");
            display_checks=display_checks+1;
        end
    end
    always #100000000 begin $display("INFO: LIBRARY progress t=%t ui=%0d samples=%0d pos=%0d target=%0d desired=%0d local_state=%0d owner=%0d busy=%0d req=%0d TF=%0d/%0d/%0d",$time,state,samples,dut.audio_position,dut.hybrid_visual.local_layer.target,dut.hybrid_visual.local_layer.desired,dut.hybrid_visual.local_layer.state,dut.hybrid_sectors.owner,dut.hybrid_sectors.arbiter.busy,dut.sector_req,dut.tf_boot_busy,dut.tf_busy_sd,dut.scene.custom_note_count);$fflush();end
    initial begin
        wait(dut.audio_position>=1800);
        $display("INFO: HYBRID wiring active=%b paused=%b advance=%b input_pos=%0d deadline=%0d frames=%0d spf=%0d reset=%b clock=%b",dut.hybrid_visual.local_layer.active,dut.hybrid_visual.local_layer.paused,dut.hybrid_visual.local_layer.sample_advance,dut.hybrid_visual.local_layer.sample_position,dut.hybrid_visual.local_layer.next_deadline,dut.hybrid_visual.local_layer.FRAMES,dut.hybrid_visual.local_layer.SAMPLES_PER_FRAME,dut.hybrid_visual.local_layer.game_reset_n,dut.hybrid_visual.local_layer.game_clk);
        if(dut.hybrid_visual.local_layer.target==0)$fatal(1,"HYBRID absolute frame target stalled");
    end
    integer local_previous=0;
    always @(posedge sd_clk)if(dut.hybrid_visual.local_layer.loaded_frames!=local_previous)begin
        local_previous=dut.hybrid_visual.local_layer.loaded_frames;
        $display("INFO: HYBRID loaded=%0d displayed=%0d samples=%0d",local_previous,dut.hybrid_visual.local_layer.displayed_frame,samples);
    end
    integer patch_checks=0;
    reg [15:0] local_expected;integer local_offset;
    always @(posedge pix_clk)begin
        #3;
        if(dut.local_visible && dut.pixel_valid)begin
            local_offset=dut.hybrid_visual.local_layer.displayed_frame*8704+512+((dut.pixel_y-160)/2*64+(dut.pixel_x-256)/2)*2;
            local_expected=state!=0 && dut.song_selected_game ? {card.local_media2[local_offset+1],card.local_media2[local_offset]}:{card.local_media[local_offset+1],card.local_media[local_offset]};
            if(dut.local_rgb!=={local_expected[15:11],local_expected[15:13],local_expected[10:5],local_expected[10:9],local_expected[4:0],local_expected[4:2]})$fatal(1,"HYBRID integrated pixel alignment xy=%0d/%0d rgb=%h expected=%h song=%b intro=%b sd_song=%b frame=%0d",dut.pixel_x,dut.pixel_y,dut.local_rgb,local_expected,dut.song_selected_game,dut.hybrid_visual.local_layer.sd_intro,dut.hybrid_visual.local_layer.sd_song,dut.hybrid_visual.local_layer.displayed_frame);
            patch_checks=patch_checks+1;
        end
    end
    integer writes=0,pixels=0,samples=0,offset,saved,saved_ms,frame_base,animated_pixels=0;
    integer load_count=0,frame_writes=0;
    realtime load_begin,load_end;
    integer loading_image=0;
    integer bank_image[0:1];
    initial begin bank_image[0]=0;bank_image[1]=0;end
    always @(posedge sd_clk)if(dut.write_req && dut.write_ack)begin load_begin=$realtime;
        loading_image=dut.animation_sector==112640 ? 1:0;
    end
    always @(posedge sd_clk)if(written)begin load_count=load_count+1;load_end=$realtime;bank_image[dut.framebuffer.write_bank]=loading_image;
        $display("INFO: M5 frame load %0d ms=%0.3f",load_count,(load_end-load_begin)/1000000.0);end
    reg monitor_audio=0;
    reg [23:0] expected;
    always @(posedge sd_clk)if(rst_n && dut.write_valid)begin
        frame_base=loading_image*921654;
        offset=frame_base+54+(writes%307200)*3;
        if(dut.write_rgb!=={card.image[offset+2],card.image[offset+1],card.image[offset]})$fatal(1,"WATCH BMP decode write=%0d image=%0d rgb=%h expected=%h sector=%0d",writes,loading_image,dut.write_rgb,{card.image[offset+2],card.image[offset+1],card.image[offset]},dut.animation_sector);
        writes=writes+1;
    end
    always @(posedge pix_clk)begin
        #2;
        if(rst_n && dut.pixel_valid)begin
            frame_base=bank_image[dut.display_bank]*921654;
            offset=frame_base+54+((479-dut.pixel_y)*640+dut.pixel_x)*3;
            if(frame_base!=0)animated_pixels=animated_pixels+1;
            expected={card.image[offset+2],card.image[offset+1],card.image[offset]};
            if(dut.background_rgb!==expected)$fatal(1,"M1 formal SDRAM pixel");
            pixels=pixels+1;
        end
    end
    always @(posedge game_clk)if(rst_n)begin
        if(wo||ru||pe||ao)$fatal(1,"M1 sticky fault");
        if(monitor_audio && dut.audio_advance)begin
            expected=dut.library_selected==2 ? {card.library_pcm3[samples*2+1],card.library_pcm3[samples*2],8'b0}:dut.library_selected==3 ? {card.library_pcm4[samples*2+1],card.library_pcm4[samples*2],8'b0}:{card.pcm2[samples*2+1],card.pcm2[samples*2],8'b0};
            if(dut.demo_pcm!==expected)$fatal(1,"LIBRARY real PCM wrong slot=%0d sample=%0d got=%h expected=%h",dut.library_selected,samples,dut.demo_pcm,expected);
            samples=samples+1;
        end
    end
    task command(input integer p);
        begin @(negedge game_clk);if(p)pause=1;else start=1;
            @(negedge game_clk);pause=0;start=0;end
    endtask
    wire [7:0] ack_data;wire ack_valid;
    m2v_uart host_receiver(.clk(game_clk),.rst_n(rst_n),.rx(uart_tx),.rx_data(ack_data),.rx_valid(ack_valid),.rx_error(),.tx_data(8'd0),.tx_valid(1'b0),.tx_ready(),.tx());
    reg [7:0] ack[0:9];integer ack_index=0,acks=0,read_acks=0;
    reg [15:0] ack_crc=16'hffff;
    function [15:0] crc_byte(input [15:0] c,input [7:0] d);
        reg [15:0] v;integer b;
        begin v=c^{d,8'd0};for(b=0;b<8;b=b+1)v=v[15] ? (v<<1)^16'h1021:v<<1;crc_byte=v;end
    endfunction
    always @(posedge game_clk)if(ack_valid)begin
        ack[ack_index]=ack_data;if(ack_index<8)ack_crc=crc_byte(ack_crc,ack_data);
        if(ack_index==9)begin if({ack[9],ack[8]}!=ack_crc)$fatal(1,"UART ACK CRC");acks=acks+1;ack_index=0;ack_crc=16'hffff;end
        else ack_index=ack_index+1;
    end
    task uart_byte(input [7:0] value);
        integer b;
        begin
            @(negedge game_clk);uart_rx=0;repeat(434)@(negedge game_clk);
            for(b=0;b<8;b=b+1)begin uart_rx=value[b];repeat(434)@(negedge game_clk);end
            uart_rx=1;repeat(440)@(negedge game_clk);
        end
    endtask
    task uart_ack(input [7:0] code);
        begin wait(acks!=read_acks);if(ack[2]!=code || ack[3]!=0)$fatal(1,"UART ACK rejected %h/%h",ack[2],ack[3]);read_acks=acks;end
    endtask
    task upload_custom;
        reg [7:0] packet[0:43];integer b;
        begin
            $readmemh("s4.hex",packet,0,43);
            for(b=0;b<18;b=b+1)uart_byte(packet[b]);uart_ack(8'h10);
            for(b=18;b<44;b=b+1)uart_byte(packet[b]);uart_ack(8'h11);
            if(dut.scene.custom_valid)$fatal(1,"premature commit");
            uart_byte("C");uart_byte("M");uart_byte("I");uart_byte("T");uart_ack(8'h12);
            if(!dut.scene.use_custom || dut.scene.custom_note_count!=4)$fatal(1,"UART did not activate custom");
            $display("INFO: M6 real UART custom4 committed; no reset/rebuild after serial data");
        end
    endtask
    always @(posedge sd_clk)if(rst_n && TF_CUSTOM_ENABLE && dut.tf_busy_sd && ready)$fatal(1,"TF boot/recovery must defer one-shot board BMP load");
    integer menu_pops=0,previous_pops,n;
    always @(posedge game_clk)if(rst_n && state==2 && dut.audio_advance)menu_pops=menu_pops+1;
    always @(posedge game_clk)if(rst_n && state==3 && !dut.background_committed_game && dut.audio_advance)$fatal(1,"song consumed before matching background commit");

    task choose(input integer slot);
        integer tries;
        begin tries=0;
            while(dut.library_selected!=slot && tries<21)begin
                wait(!dut.tf_boot_busy);@(negedge game_clk);next_song=1;@(negedge game_clk);next_song=0;
                repeat(40)@(negedge game_clk);wait(!dut.tf_boot_busy);repeat(40)@(negedge game_clk);tries=tries+1;
            end
            if(dut.library_selected!=slot)$fatal(1,"real SPI song not reachable");
            wait(!dut.tf_boot_busy && dut.library_ready);repeat(40)@(negedge game_clk);
            if(dut.tf_fault || dut.upload_status!=3)
                $fatal(1,"real SPI unused dirty bank falsely reports TF FAIL slot=%0d status=%0d",slot,dut.upload_status);
        end
    endtask
    task real_play(input integer slot,input integer count,input bit listen);
        begin
            choose(slot);
            if(dut.scene.custom_note_count!=60 || !dut.scene.use_custom)$fatal(1,"music/chart not paired");
            if(dut.library_samples!=(slot==2 ? 4320000:4800000))$fatal(1,"library duration");
            samples=0;monitor_audio=1;keys=listen ? 4:0;command(0);keys=0;
            wait(state==(listen ? 6:3));wait(samples>=count/2);command(1);wait(state==(listen ? 7:4));
            saved=samples;repeat(5000)@(negedge game_clk);if(samples!=saved)$fatal(1,"library pause drift");
            command(1);wait(state==(listen ? 6:3));wait(samples>=count);monitor_audio=0;
            if(listen && (dut.scene.perfect_count || dut.scene.good_count || dut.scene.miss_count))$fatal(1,"LISTEN judged notes");
            force dut.audio_position=23'd5760000;repeat(4)@(negedge game_clk);release dut.audio_position;
            if(state!=5)$fatal(1,"library RESULT metadata threshold");
            command(0);wait(state==2);repeat(100)@(negedge game_clk);
        end
    endtask
    initial begin
        #103;rst_n=1;wait(initialized);wait(ready);@(negedge sd_clk);load=1;@(negedge sd_clk);load=0;
        wait(written);wait(state==1);command(0);wait(state==2);
        if(dut.library_available!=32'h0010000f)$fatal(1,"real SPI directory mask=%08x",dut.library_available);
        wait(dut.demo_busy);real_play(2,3000,0);
        if(load_count!=2)$fatal(1,"Song03 background source compatibility");
        wait(dut.demo_busy);real_play(3,3000,0);
        if(load_count!=2)$fatal(1,"Song04 unnecessary background reload");
        real_play(3,1000,1);
        if(wo||ru||pe||ao)$fatal(1,"library sticky media fault");
        if(display_checks<1000000 || hdmi_pixels<1000000 || hdmi_audio<7000 || acr_packets<10 || info_packets<2 || serial_checked<1000000)
            $fatal(1,"LIBRARY end-to-end media coverage too short");
        $display("PASS: LIBRARY asset frozen pixels=%0d HDMI pixels=%0d audio=%0d ACR=%0d info=%0d serialized_words=%0d",display_checks,hdmi_pixels,hdmi_audio,acr_packets,info_packets,serial_checked);
        $display("PASS: LIBRARY real SPI directory/PCM03-04/menu-sector handoff/SDRAM/pixels/Pause/Replay/LISTEN samples=7000 loads=%0d pixels=%0d local_checks=%0d",load_count,pixels,patch_checks);$finish;
    end
    initial begin #2000000000;$fatal(1,"LIBRARY media timeout");end
endmodule
