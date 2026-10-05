`timescale 1ns/1ps
module tb_m2v_m6_library;
    reg clk=0,sd_clk=0,pix_clk=0,rst_n=0;
    always #10 clk=~clk;always #5 sd_clk=~sd_clk;always #19 pix_clk=~pix_clk;
    reg cmd_start=0,cmd_next=0,cmd_pause=0,auto_mode=0;
    reg [3:0] keys=0;reg [22:0] position=0;reg advance=0;
    wire [2:0] ui,status;wire [4:0] selected;
    wire busy,ready,package_mode,prepared,committed,failed,idle,tf_req,busy_sd,recover,fault,boot_valid,boot_abort;
    wire [31:0] available;wire [7:0] boot_data;wire [22:0] packet_samples,samples;wire [31:0] audio_lba,addr;
    reg [7:0] data=0;reg sector_valid=0,sector_end=0;
    reg [7:0] card3[0:16383],card4[0:16383],custom[0:16383];
    m2v_song_library #(.CLK_HZ(921600),.TIMEOUT_CYCLES(30000),.SD_TIMEOUT_CYCLES(40000)) catalog(.selected_capabilities(),.selected_events(),.selected_image_lba(),.event_write(),.event_address(),.event_data(),
        .rst_n(rst_n),.clk(clk),.sd_clk(sd_clk),.sd_initialized(1'b1),.sector_data(data),.sector_valid(sector_valid),.sector_end(sector_end),
        .sector_req(tf_req),.sector_addr(addr),.busy_sd(busy_sd),.sd_recover(recover),.selected(selected),.ui_state(ui),
        .chart_prepared(prepared),.chart_committed(committed),.chart_failed(failed),.chart_idle(idle),
        .boot_data(boot_data),.boot_valid(boot_valid),.boot_abort(boot_abort),.boot_busy(busy),.fault(fault),
        .available(available),.selected_ready(ready),.packet_package(package_mode),.packet_samples(packet_samples),
        .selected_samples(samples),.selected_audio_lba(audio_lba),.load_committed());
    integer frame=0;reg frame_start=0;
    always @(negedge pix_clk)begin frame=frame+1;frame_start=frame%101==0;end
    m2v_game_scene #(.LIBRARY_ENABLE(1),.TF_CUSTOM_ENABLE(1),.CUSTOM_ENABLE(1),.GAME_CLK_HZ(921600),.INTRO_MS(1),
        .LIFECYCLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),.SONG2_ENABLE(1),.SONG2_FORMAL(1),.SAMPLE_BITS(23),.COUNT_BITS(11),.WATCH_ENABLE(1)) scene(.library_capabilities(2'd3),.visual_state(8'd0),
        .rst_n(rst_n),.game_clk(clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(keys),.cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),.auto_mode(auto_mode),
        .uart_rx(1'b1),.uart_tx(),.upload_status(status),.tf_boot_busy(busy),.tf_boot_valid(boot_valid),.tf_boot_abort(boot_abort),.tf_fault(fault),.tf_boot_data(boot_data),
        .tf_prepared(prepared),.tf_committed(committed),.tf_failed(failed),.tf_idle(idle),.library_available(available),.library_ready(ready && !busy),
        .package_mode(package_mode),.package_packet_samples(packet_samples),.library_samples(samples),.library_selected(selected),
        .pix_frame_start(frame_start),.pixel_x(10'd112),.pixel_y(10'd176),.background_rgb(24'h123456),.demo_pcm(24'd0),
        .audio_position(position),.audio_advance(advance),.audio_take(),.audio_session_live(),.menu_mode(),.pixel_rgb(),.pcm_valid(),.pcm_left(),.pcm_right(),.game_time_ms(),.game_ui_state(ui),.selected_song());
    integer base=0,index=0,wait_byte=0,reads=0;reg flight=0,all_slots=0;reg [31:0] accepted;
    always @(negedge sd_clk)begin
        sector_valid=0;sector_end=0;
        if(!rst_n || recover)flight=0;
        else if(!flight && tf_req)begin accepted=addr;index=0;wait_byte=0;flight=1;reads=reads+1;end
        else if(flight)begin
            wait_byte=wait_byte+1;
            if(wait_byte==8)begin
                wait_byte=0;sector_valid=1;data=8'hff;
                if(accepted>=131072 && accepted<=131103)data=custom[(accepted-131072)*512+index];
                if(accepted>=262144 && accepted<262160)data=card3[(accepted-262144)*512+index];
                if(accepted>=294912 && accepted<294928)data=card3[8192+(accepted-294912)*512+index];
                if(accepted>=327680 && accepted<327696)data=card4[(accepted-327680)*512+index];
                if(accepted>=360448 && accepted<360464)data=card4[8192+(accepted-360448)*512+index];
                if(all_slots && accepted>=393216 && accepted<1441792 && ((accepted-262144)%65536)<16)
                    data=card3[((accepted-262144)%65536)*512+index];
                index=index+1;if(index==512)begin sector_end=1;flight=0;end
            end
        end
    end
    task stable;
        integer w;
        begin w=0;repeat(6)@(negedge clk);
            while((busy || !ready) && w<100000)begin @(negedge clk);w=w+1;end
            if(busy || !ready)$fatal(1,"library deadlock job=%0d state=%0d selected=%0d av=%02x reader=%0d",catalog.job,catalog.state,selected,available,catalog.reader.state);
            repeat(30)@(negedge clk);
        end
    endtask
    task press(input bit previous);
        begin @(negedge clk);cmd_next=!previous;keys=previous ? 1:0;
            @(negedge clk);cmd_next=0;keys=0;stable;
        end
    endtask
    task select_song(input integer s);
        integer w;begin w=0;while(selected!=s && w<21)begin press(0);w=w+1;end
            if(selected!=s)$fatal(1,"selection %0d unreachable",s);stable;
        end
    endtask
    task pause_test;
        integer p;
        begin p=scene.perfect_count;@(negedge clk);cmd_pause=1;@(negedge clk);cmd_pause=0;
            repeat(12)@(negedge clk);if(ui!=4)$fatal(1,"package pause missing");
            advance=1;keys=15;repeat(20)@(negedge clk);advance=0;keys=0;
            if(scene.perfect_count!=p)$fatal(1,"paused score advanced");
            cmd_pause=1;@(negedge clk);cmd_pause=0;repeat(12)@(negedge clk);
        end
    endtask
    integer rounds=0;
    task play(input integer count,input integer mode);
        integer n,l,chosen,expected;reg [22:0] t;
        begin
            position=0;auto_mode=mode==0;@(negedge clk);cmd_start=1;@(negedge clk);cmd_start=0;
            repeat(30)@(negedge clk);if(ui!=3)$fatal(1,"PLAY blocked selected=%0d ready=%0d",selected,ready);
            for(n=0;n<count;n=n+1)begin
                repeat(12)@(negedge clk);chosen=-1;t=23'h7fffff;
                for(l=0;l<4;l=l+1)if(scene.song_game.engine.head[l]<scene.song_game.engine.count[l] && scene.song_game.engine.target[l]<t)
                    begin chosen=l;t=scene.song_game.engine.target[l];end
                if(chosen<0)$fatal(1,"chart exhausted early");
                position=t+(mode==2 ? 4801:mode==3 ? 14401:0);
                advance=mode==0;keys=(mode==1 || mode==2) ? 1<<chosen:0;
                @(negedge clk);advance=0;keys=0;
                repeat(12)@(negedge clk);
                if(mode==0)n=scene.perfect_count-1;
                if(n==count/2)pause_test;
            end
            position=selected>=2 && selected<20 ? samples:(scene.selected_song ? 4320000:1920000);
            repeat(12)@(negedge clk);
            if(ui!=5 || scene.perfect_count!=(mode<2 ? count:0) || scene.good_count!=(mode==2 ? count:0) || scene.miss_count!=(mode==3 ? count:0))
                $fatal(1,"RESULT wrong song=%0d P/G/M=%0d/%0d/%0d",selected,scene.perfect_count,scene.good_count,scene.miss_count);
            if(scene.max_combo!=(mode<3 ? count:0) || scene.combo!=(mode<3 ? count:0))
                $fatal(1,"RESULT Combo/Max overflow song=%0d combo=%0d max=%0d",selected,scene.combo,scene.max_combo);
            repeat(700)@(negedge clk);
            if(scene.pix_library_song!=selected || scene.pix_library_available!=available)$fatal(1,"library snapshot CDC");
            cmd_start=1;@(negedge clk);cmd_start=0;position=0;repeat(20)@(negedge clk);
            if(ui!=2)$fatal(1,"second PLAY return");rounds=rounds+1;
        end
    endtask
    integer i;
    initial begin
        for(i=0;i<16384;i=i+1)begin card3[i]=8'hff;card4[i]=8'hff;custom[i]=8'hff;end
        $readmemh("record3.hex",card3,0,8191);$readmemh("record4.hex",card4,0,8191);$readmemh("record_custom.hex",custom,0,8191);
        repeat(7)@(negedge clk);rst_n=1;stable;
        if(available!=32'h0010000f || selected!=20)$fatal(1,"directory %02x selected=%0d",available,selected);
        if(scene.custom_song!=0 || scene.selected_song!=0)$fatal(1,"CUSTOM restored wrong music binding");
        cmd_start=1;@(negedge clk);cmd_start=0;repeat(20)@(negedge clk);if(ui!=2)$fatal(1,"SELECT");
        select_song(0);play(84,1);select_song(1);play(226,0);
        select_song(2);if(samples!=4320000 || audio_lba!=262160)$fatal(1,"Song03 PCM metadata");play(60,1);play(60,0);
        press(0);if(selected!=3 || samples!=4800000 || audio_lba!=327696)$fatal(1,"Song04 PCM metadata");play(60,0);play(60,2);play(60,3);
        press(0);if(selected!=20)$fatal(1,"empty Song05/06/07 not skipped");play(4,1);
        press(1);if(selected!=3)$fatal(1,"previous page missing");press(1);if(selected!=2)$fatal(1,"previous song missing");
        // Unused raw-card banks can contain FAT/data remnants rather than FF.
        // Only an M6TF record belongs to this loader. Valid A must load without
        // reporting TF FAIL merely because the unused B bank is not erased.
        for(i=0;i<40;i=i+1)begin
            case(i%4)
                0:begin card3[8192+i]=8'h2e+i/4;card4[8192+i]=8'hc3+i/4;end
                1:begin card3[8192+i]=8'h8c;card4[8192+i]=8'h88;end
                2:begin card3[8192+i]=8'hb4;card4[8192+i]=8'hb4;end
                3:begin card3[8192+i]=8'h02;card4[8192+i]=8'h02;end
            endcase
        end
        select_song(3);
        if(fault || status!=3 || audio_lba!=327696 || scene.custom_note_count!=60)
            $fatal(1,"unused dirty Song04 bank falsely reports TF FAIL fault=%0d status=%0d",fault,status);
        play(60,0);
        select_song(2);
        if(fault || status!=3 || audio_lba!=262160 || scene.custom_note_count!=60)
            $fatal(1,"unused dirty Song03 bank falsely reports TF FAIL fault=%0d status=%0d",fault,status);
        play(60,1);
        // Corrupt newest B chart while its directory header stays valid: old A
        // must supply BOTH the chart and matching audio bank.
        for(i=0;i<8192;i=i+1)card3[8192+i]=card3[i];
        card3[8192+8]=2;begin reg [15:0] c;c=16'hffff;for(i=8192;i<8206;i=i+1)c=scene.custom_chart.store.crc_byte(c,card3[i]);card3[8206]=c[7:0];card3[8207]=c[15:8];end
        card3[8192+256+25]=card3[8192+256+25]^1;
        select_song(3);select_song(2);
        if(audio_lba!=262160 || !fault)$fatal(1,"bad package failed to fall back with audio/chart atomic pair");play(60,0);
        // Fill all eighteen added slot headers, cold boot, select the final
        // entry, then traverse the complete twenty-song list in both directions.
        all_slots=1;rst_n=0;cmd_start=0;cmd_next=0;keys=0;position=0;advance=0;
        repeat(7)@(negedge clk);rst_n=1;stable;
        if(available!=32'h001fffff)$fatal(1,"twenty-song directory mask %08x",available);
        cmd_start=1;@(negedge clk);cmd_start=0;repeat(20)@(negedge clk);
        press(1);if(selected!=19 || audio_lba!=1376272)$fatal(1,"Song20 slot/address unreachable %0d %0d",selected,audio_lba);play(60,0);
        for(i=0;i<21;i=i+1)press(0);
        if(selected!=19)$fatal(1,"full list forward wrap");
        for(i=0;i<21;i=i+1)press(1);
        if(selected!=19)$fatal(1,"full list backward wrap");
        select_song(0);
        $readmemh("record_library_stress.hex",card3,0,8191);
        select_song(2);
        if(samples!=5760000 || scene.custom_note_count!=1024)$fatal(1,"120s/1024 package capacity");
        play(1024,1);play(1024,0);play(1024,3);
        // Restore the approved Song03 fixture for the independent deletion test.
        $readmemh("record3.hex",card3,0,8191);
        // A committed delete hides only its slot at the next cold directory scan.
        $readmemh("record_deleted.hex",card4,8192,16383);all_slots=0;
        rst_n=0;cmd_start=0;cmd_next=0;keys=0;position=0;advance=0;
        repeat(7)@(negedge clk);rst_n=1;stable;
        if(available!=32'h00100007)$fatal(1,"deleted Song04 remained visible or erased others");
        cmd_start=1;@(negedge clk);cmd_start=0;repeat(20)@(negedge clk);
        select_song(2);play(60,0);press(0);
        if(selected!=20)$fatal(1,"deleted slot not skipped");
        $display("PASS: M6 LIBRARY directory/left-right/empty-skip/builtin84-226/Song03-04/Manual/Auto/P-G-M/Pause/Result/Replay/CRC-fallback/delete rounds=%0d reads=%0d",rounds,reads);$finish;
    end
    initial begin #30000000;$fatal(1,"library timeout");end
endmodule
