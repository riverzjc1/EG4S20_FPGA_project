`timescale 1ns/1ps
// Final formal-media path, real SD SPI, official SDRAM controller/reference RAM.
module tb_m2v_s4_op_media #(parameter FORMAL_SONG=1,parameter FULLSCREEN=1,parameter M51_CHECKS=1,parameter TF_CUSTOM_ENABLE=1);
    // Three deliberately short deadlines stress late-fill audio priority.
    // Production all48 deadlines are separately tested with its exact event ROM.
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
    m2v_system_top #(.SONG2_OP(1),.SONG2_OP_EVENTS(3),.EVENT_ENABLE(1),.CLEAN_SELECT(1),.DISPLAY_ASSETS(1),.LIBRARY_ENABLE(1),.TF_CUSTOM_ENABLE(TF_CUSTOM_ENABLE),.CUSTOM_ENABLE(1),.DEFER_SONG_BACKGROUND(1),.SCENE_VISUAL(1),.SONG2_STATIC_LBA(112640),.CORE_ANIMATION(1),.LOCAL_FRAMES(120),.LOCAL_LBA(94208),.INTRO_LOCAL_LBA(94208),.STATIC_LBA(110592),.INTRO_WARMUP_MS(10),.MENU_AUDIO(1),.MENU_SAMPLES(3200),.MENU_AUDIO_LBA(106496),.SFX_AUDIO(1),.INTRO_AUDIO(M51_CHECKS),.INTRO_SAMPLES(3200),.M51_VISUAL(M51_CHECKS),.SONG2_FORMAL(M51_CHECKS),.COUNT_BITS(11),.HYBRID_VISUAL(1),.JUDGE_BOTTOM(1),.WATCH_ENABLE(1),.THEMED_UI(1),.BACKGROUND_ANIMATION(0),.SONG2_ENABLE(1),.SAMPLE_BITS(23),.ANIMATION_FPS(2),.SDRAM_CLK_HZ(50000000),.PRACTICE(1),.FORMAL_MEDIA(1),.FORMAL_SONG(FORMAL_SONG),.INTRO_MS(1),.SPI_LOW_DIV(0)) dut(.auto_mode(1'b1),.uart_rx(uart_rx),.uart_tx(uart_tx),.upload_status(upload_status),
        .rst_n(rst_n),.game_clk(game_clk),.sd_clk(sd_clk),.mem_clk(mem_clk),.mem_clk_shifted(shifted),
        .pix_clk(pix_clk),.serial_clk(serial_clk),.cmd_start(start),.cmd_next(next_song),.cmd_pause(pause),.key_rise(keys),
        .load_start(load),.load_sector(32'd110592),.load_ready(ready),.write_done(written),.sd_initialized(initialized),
        .manual_next(1'b0),.auto_enable(1'b0),.auto_tick(1'b0),.sd_cs(cs),.sd_sck(sck),.sd_mosi(mosi),.sd_miso(miso),
        .sdram_clk(sdram_clk),.ras_n(ras),.cas_n(cas),.we_n(we),.ba(ba),.address(address),.dqm(dqm),.dq(dq),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.ddc_scl(),.ddc_sda(sda),.game_ui_state(state),.game_time_ms(ms),
        .display_valid(displayed),.display_bank(),.write_overflow(wo),.read_underflow(ru),.protocol_error(pe),.audio_overflow(ao));
    m2v_sd_card_model #(.OP_FIXTURE(1),.VISUAL_FIXTURE(0),.SONG_LIBRARY(1),.TF_CUSTOM(TF_CUSTOM_ENABLE),.SONG2_SUPPORT(1),.CORE_PROFILE(1),.MENU_FIXTURE(1),.INTRO_FIXTURE(M51_CHECKS),.FORMAL_MEDIA(1),.FULLSCREEN(FULLSCREEN),.ANIMATION(0),.HYBRID_SUPPORT(1),.WATCH_SUPPORT(0),.TOKEN_DELAY(13)) card(.cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands());
    IS42s32200 memory(.Dq(dq),.Addr(address),.Ba(ba),.Clk(sdram_clk),.Cke(1'b1),.Cs_n(1'b0),.Ras_n(ras),.Cas_n(cas),.We_n(we),.Dqm(dqm));
    wire [31:0] hdmi_pixels,hdmi_lines,hdmi_audio,acr_packets,info_packets,serial_checked;
    m2v_hdmi_sink sink(.clk(pix_clk),.rst_n(dut.pix_rst_n),.c0(dut.c0),.c1(dut.c1),.c2(dut.c2),
        .video_valid(dut.axis_valid),.video_ready(dut.axis_ready),.video_user(dut.axis_user),.video_last(dut.axis_last),.video_data(dut.axis_data),
        .audio_valid(dut.audio_valid),.audio_left(dut.audio_left),.audio_right(dut.audio_right),
        .pixels(hdmi_pixels),.lines(hdmi_lines),.audio_samples(hdmi_audio),.acr_packets(acr_packets),.info_packets(info_packets));
    m2v_hdmi_serial_check serial_check(.rst_n(dut.pix_rst_n),.pix_clk(pix_clk),.serial_clk(serial_clk),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.c0(dut.c0),.c1(dut.c1),.c2(dut.c2),.cc(dut.cc),.checked(serial_checked));
    integer samples=0,loads=0,writes=0,pixels=0,offset,base,loading=-1;
    integer bank_image[0:1];reg monitor_audio=0;
    reg [23:0] expected;reg [5:0] observed_images=0;reg [3:0] effects=0;
    initial begin bank_image[0]=-1;bank_image[1]=-1;end
    always @(posedge sd_clk)if(dut.write_req && dut.write_ack)begin
        if(dut.animation_sector>=147456 && dut.animation_sector<152859)
            loading=(dut.animation_sector-147456)/1801;
        else if(dut.animation_sector>=190680 && dut.animation_sector<196083)
            loading=3+(dut.animation_sector-190680)/1801;
        else loading=dut.animation_sector==112640 ? -2:-1;
        writes=0;
    end
    always @(posedge sd_clk)if(rst_n && dut.write_valid)begin
        offset=54+writes*3;
        base=loading>=0 ? loading*922112:loading==-2 ? 921654:0;
        expected=loading>=0 ? {card.op_media[base+offset+2],card.op_media[base+offset+1],card.op_media[base+offset]}:
            {card.image[base+offset+2],card.image[base+offset+1],card.image[base+offset]};
        if(dut.write_rgb!==expected)$fatal(1,"OP real BMP write image=%0d pixel=%0d",loading,writes);
        writes=writes+1;
    end
    always @(posedge sd_clk)if(written)begin
        if(writes!=307200)$fatal(1,"OP partial frame");
        bank_image[dut.framebuffer.write_bank]=loading;loads=loads+1;
        $display("INFO: OP complete image=%0d samples=%0d loads=%0d",loading,samples,loads);$fflush();
    end
    integer current_image;
    always @(posedge pix_clk)begin
        #2;if(rst_n && dut.pixel_valid)begin
            current_image=bank_image[dut.display_bank];
            offset=54+((479-dut.pixel_y)*640+dut.pixel_x)*3;
            base=current_image>=0 ? current_image*922112:current_image==-2 ? 921654:0;
            expected=current_image>=0 ? {card.op_media[base+offset+2],card.op_media[base+offset+1],card.op_media[base+offset]}:
                {card.image[base+offset+2],card.image[base+offset+1],card.image[base+offset]};
            if(dut.background_rgb!==expected)$fatal(1,"OP SDRAM front pixel image=%0d xy=%0d,%0d",current_image,dut.pixel_x,dut.pixel_y);
            if(current_image>=0)observed_images[current_image]=1;
            pixels=pixels+1;
        end
    end
    always @(posedge game_clk)if(rst_n)begin
        if(wo||ru||pe||ao)$fatal(1,"OP sticky media fault wo=%b ru=%b pe=%b ao=%b",wo,ru,pe,ao);
        if(monitor_audio && dut.audio_advance)begin
            if(dut.audio_position!=samples)$fatal(1,"OP sample master timeline discontinuity");
            if(dut.demo_pcm!=={card.pcm2[samples*2+1],card.pcm2[samples*2],8'd0})
                $fatal(1,"OP Song02 PCM mismatch sample=%0d",samples);
            samples=samples+1;
        end
        if(dut.visual_state[0])effects[0]=1;
        if(dut.visual_state[2:1]==1)effects[1]=1;
        if(dut.visual_state[2:1]==2)effects[2]=1;
        if(dut.visual_state[7])effects[3]=1;
    end
    task command(input integer p);
        begin @(negedge game_clk);if(p)pause=1;else start=1;
            @(negedge game_clk);pause=0;start=0;end
    endtask
    task choose_two;
        integer n;
        begin n=0;
            while(dut.library_selected!=1 && n<20)begin
                wait(!dut.tf_boot_busy);@(negedge game_clk);next_song=1;@(negedge game_clk);next_song=0;
                repeat(80)@(negedge game_clk);wait(!dut.tf_boot_busy);n=n+1;
            end
            wait(dut.library_ready && !dut.tf_boot_busy);repeat(80)@(negedge game_clk);
            if(dut.library_selected!=1 || dut.tf_fault || dut.library_events!=0)$fatal(1,"OP directory/CRC/metadata");
        end
    endtask
    integer saved;
    initial begin
        #103;rst_n=1;wait(initialized);wait(ready);@(negedge sd_clk);load=1;@(negedge sd_clk);load=0;
        wait(written);wait(state==1);command(0);wait(state==2);
        if(dut.library_available!=32'h0010000f || dut.library_selected!=0)$fatal(1,"OP directory/custom hiding");
        choose_two;monitor_audio=1;command(0);wait(state==3);
        wait(samples>=10000);command(1);wait(state==4);saved=samples;
        repeat(5000)@(negedge game_clk);if(samples!=saved)$fatal(1,"OP pause timeline drift");
        command(1);wait(state==3);wait(samples>=46000 && observed_images[2:0]==7);
        monitor_audio=0;
        if(dut.visual_events.player.executed_count!=3)$fatal(1,"OP missing real-time event");
        force dut.audio_position=23'd4320000;repeat(4)@(negedge game_clk);release dut.audio_position;
        if(state!=5)$fatal(1,"OP RESULT");command(0);wait(state==2);repeat(100)@(negedge game_clk);
        samples=0;monitor_audio=1;keys=4;command(0);keys=0;wait(state==6);
        wait(samples>=10000);command(1);wait(state==7);saved=samples;
        repeat(5000)@(negedge game_clk);if(samples!=saved)$fatal(1,"OP LISTEN pause drift");
        command(1);wait(state==6);wait(samples>=46000 && observed_images==63);monitor_audio=0;
        if(dut.visual_state[0] || dut.scene.perfect_count || dut.scene.good_count || dut.scene.miss_count)$fatal(1,"OP LISTEN replay");
        if(hdmi_pixels<1000000 || hdmi_audio<50000 || serial_checked<1000000)$fatal(1,"OP media coverage");
        $display("PASS: OP real SPI Song02 PCM/BMP6/SDRAM/HDMI/serial/continuous-audio/prefetch/Pause/Result/LISTEN/Replay samples=%0d pixels=%0d hdmi=%0d serial=%0d",samples,pixels,hdmi_pixels,serial_checked);$finish;
    end
    always #50000000 begin $display("INFO: OP progress ui=%0d samples=%0d loads=%0d images=%b pos=%0d",state,samples,loads,observed_images,dut.audio_position);$display("INFO: EVENT ready=%b count=%0d execute=%0d state=%0d word=%h bg=%b/%0d sd=%b/%0d held=%h req=%b ack=%b seq=%0d idle=%b sector=%0d ready=%b primed=%b live=%b tf=%b addr=%0d",
            dut.library_ready,dut.library_events,dut.visual_events.player.executed_count,dut.visual_events.player.state,dut.visual_events.player.word,
            dut.event_background_valid,dut.event_background_id,dut.event_background_sd,dut.event_lba_sd,dut.visual_events.held,dut.visual_events.request,dut.visual_events.ack,
            dut.animated_background.u_sequence.state,dut.animation_idle,dut.animation_sector,dut.load_ready,dut.demo_primed,dut.audio_session_live,dut.tf_boot_busy,dut.sector_addr);$fflush();end
    initial begin #(64'd4000000000);$fatal(1,"OP media timeout");end
endmodule
