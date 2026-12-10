`timescale 1ns/1ps
module tb_m2v_piano_paged_library;
    reg clk=0,sd_clk=0,pix_clk=0,rst_n=0;
    always #10 clk=~clk;always #5 sd_clk=~sd_clk;always #19 pix_clk=~pix_clk;
    reg start=0,next=0,pause=0;reg [3:0] keys=0;reg [22:0] position=0;
    reg key_valid=0,key_pressed=0;reg [6:0] key_note=60;reg [22:0] key_sample=0;
    wire [2:0] ui,caps;wire [4:0] selected;
    wire busy,ready,package_mode,prepared,committed,failed,idle,req,busy_sd,recover,fault,boot_valid,boot_abort;
    wire [31:0] available,available_play,available_listen,available_piano,audio_lba,image_lba,addr;
    wire [7:0] boot_data,event_count,event_data,piano_data,groups;
    wire [22:0] packet_samples,samples;wire [9:0] event_address;wire [10:0] piano_address;
    wire event_write,piano_write,piano_mode,practice,paged;
    reg [7:0] data=0,card[0:16383];reg sector_valid=0,sector_end=0;
    localparam BASE=32'd1376256; // Song20 = existing eighteenth TF slot
    m2v_song_library #(.PIANO_ENABLE(1),.EVENT_ENABLE(1),.CLK_HZ(921600),.TIMEOUT_CYCLES(30000),.SD_TIMEOUT_CYCLES(40000)) catalog(
        .rst_n(rst_n),.clk(clk),.sd_clk(sd_clk),.sd_initialized(1'b1),.sector_data(data),.sector_valid(sector_valid),.sector_end(sector_end),
        .sector_req(req),.sector_addr(addr),.busy_sd(busy_sd),.sd_recover(recover),.selected(selected),.ui_state(ui),
        .chart_prepared(prepared),.chart_committed(committed),.chart_failed(failed),.chart_idle(idle),
        .boot_data(boot_data),.boot_valid(boot_valid),.boot_abort(boot_abort),.boot_busy(busy),.fault(fault),
        .available(available),.selected_ready(ready),.packet_package(package_mode),.packet_samples(packet_samples),
        .available_play(available_play),.available_listen(available_listen),.available_piano(available_piano),
        .selected_samples(samples),.selected_audio_lba(audio_lba),.load_committed(),
        .selected_capabilities(caps),.selected_events(event_count),.selected_image_lba(image_lba),
        .event_write(event_write),.event_address(event_address),.event_data(event_data),
        .piano_write(piano_write),.piano_address(piano_address),.piano_data(piano_data),.selected_piano_groups(groups),.selected_piano_paged(paged));
    m2v_game_scene #(.PIANO_ENABLE(1),.DISPLAY_ASSETS(1),.EVENT_ENABLE(1),.CLEAN_SELECT(1),.LIBRARY_ENABLE(1),.TF_CUSTOM_ENABLE(1),.CUSTOM_ENABLE(1),.GAME_CLK_HZ(921600),.INTRO_MS(1),
        .LIFECYCLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),.SONG2_ENABLE(1),.SONG2_FORMAL(1),.SAMPLE_BITS(23),.COUNT_BITS(11),.WATCH_ENABLE(1)) scene(
        .rst_n(rst_n),.game_clk(clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(keys),.cmd_start(start),.cmd_next(next),.cmd_pause(pause),.auto_mode(1'b0),
        .uart_rx(1'b1),.uart_tx(),.upload_status(),.tf_boot_busy(busy),.tf_boot_valid(boot_valid),.tf_boot_abort(boot_abort),.tf_fault(fault),.tf_boot_data(boot_data),
        .tf_prepared(prepared),.tf_committed(committed),.tf_failed(failed),.tf_idle(idle),.library_available(available),.library_available_play(available_play),.library_available_listen(available_listen),.library_available_piano(available_piano),.library_ready(ready && !busy),
        .library_capabilities(caps),.visual_state(8'd0),.package_mode(package_mode),.package_packet_samples(packet_samples),.library_samples(samples),.library_selected(selected),
        .piano_write(piano_write),.piano_address(piano_address),.piano_data(piano_data),.piano_groups(groups),
        .piano_key_valid(key_valid),.piano_key_note(key_note),.piano_key_pressed(key_pressed),.piano_key_sample(key_sample),.piano_mode(piano_mode),.piano_practice(practice),
        .pix_frame_start(1'b0),.pixel_x(10'd0),.pixel_y(10'd0),.background_rgb(24'd0),.demo_pcm(24'd0),
        .audio_position(position),.audio_advance(1'b0),.audio_take(),.audio_session_live(),.menu_mode(),.pixel_rgb(),.pcm_valid(),.pcm_left(),.pcm_right(),.game_time_ms(),.game_ui_state(ui),.selected_song());
    integer index=0,wait_byte=0;reg flight=0;reg [31:0] accepted;
    always @(posedge clk)if(catalog.reader.state==8)$display("Piano bank rejected: candidate=%0d bad=%0d crc=%h expected=%h index=%0d",catalog.reader.candidate,catalog.reader.packet_bad,catalog.reader.piano_crc,catalog.reader.candidate_piano_crc,catalog.reader.packet_index);
    always @(posedge clk)if(catalog.reader.fifo_valid && catalog.reader.purpose==4 && catalog.reader.packet_index[3:0]==15 && !catalog.reader.piano_syntax_ok)
        $display("Rejected group: index=%0d start=%d dur=%d mask=%h previous=%d samples=%d xy=%h",catalog.reader.packet_index,catalog.reader.piano_start,catalog.reader.piano_duration,catalog.reader.piano_mask,catalog.reader.piano_previous_end,catalog.reader.packet_samples,catalog.reader.completed_piano[127:96]);
    always @(negedge sd_clk)begin
        sector_valid=0;sector_end=0;
        if(!rst_n || recover)flight=0;
        else if(!flight && req)begin accepted=addr;index=0;wait_byte=0;flight=1;end
        else if(flight)begin
            wait_byte=wait_byte+1;
            if(wait_byte==8)begin
                wait_byte=0;sector_valid=1;data=8'hff;
                if(accepted>=BASE && accepted<BASE+16)data=card[(accepted-BASE)*512+index];
                if(accepted>=BASE+32768 && accepted<BASE+32784)data=card[8192+(accepted-BASE-32768)*512+index];
                index=index+1;if(index==512)begin sector_end=1;flight=0;end
            end
        end
    end
    task stable;integer n;
        begin repeat(8)@(negedge clk);n=0;while((busy || !ready) && n<150000)begin @(negedge clk);n=n+1;end
            if(busy || !ready)$fatal(1,"catalog stuck state=%d reader=%d selected=%d available=%h valid=%b/%b",catalog.state,catalog.reader.state,selected,available,catalog.reader.valid_a,catalog.reader.valid_b);repeat(40)@(negedge clk);end
    endtask
    task button;input integer kind;
        begin @(negedge clk);start=kind==0 || kind==3;next=kind==1;pause=kind==2;keys=kind==3 ? 4:0;
            @(negedge clk);start=0;next=0;pause=0;keys=0;repeat(40)@(negedge clk);end
    endtask
    integer i;
    task select_song;begin
        rst_n=0;repeat(8)@(negedge clk);rst_n=1;stable;
        while(ui!=1)@(negedge clk);button(0);stable;button(1);stable;button(1);stable;
        if(selected!=19 || caps!=4)$fatal(1,"Piano slot selection");
    end endtask
    initial begin
        for(i=0;i<16384;i=i+1)card[i]=8'hff;
        $readmemh("piano-old-header.hex",card,0,8191);
        $readmemh("piano-paged-header.hex",card,8192,16383);
        select_song();
        if(!paged || groups!=128 || samples!=4336128 || audio_lba!=BASE+32768+16 || image_lba!=BASE+32768+16+16938 || fault)
            $fatal(1,"Paged Piano metadata groups=%0d samples=%0d audio=%0d image=%0d flags=%b fault=%b",groups,samples,audio_lba,image_lba,paged,fault);
        // The newer staged bank must never hide the last good track.
        card[8192+256]=card[8192+256]^1;select_song();
        if(paged || groups!=64 || samples!=2083328 || audio_lba!=BASE+16 || image_lba!=BASE+16+16276 || !fault)$fatal(1,"Piano bad-packet fallback");
        $readmemh("piano-paged-header.hex",card,8192,16383);card[8192+16]=8'hff;select_song();
        if(paged || groups!=64 || audio_lba!=BASE+16)$fatal(1,"Uncommitted paged bank became active");
        $readmemh("piano-bad-layout.hex",card,8192,16383);select_song();
        if(paged || groups!=64 || audio_lba!=BASE+16)$fatal(1,"Inconsistent Piano layout accepted");
        $display("PASS: real v4 two-bank Piano loader, 90.336s/128 groups/single-stream HD score LBA, corrupt/uncommitted/layout fallback to old 43s track");$finish;
    end
    initial begin #30000000;$fatal(1,"Piano catalog timeout");end
endmodule
