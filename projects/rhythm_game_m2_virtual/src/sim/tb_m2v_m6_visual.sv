`timescale 1ns/1ps
module tb_m2v_m6_visual;
    reg clk=0,sd_clk=0,pix_clk=0,rst_n=0;
    always #10 clk=~clk;always #5 sd_clk=~sd_clk;always #19 pix_clk=~pix_clk;
    reg cmd_start=0,cmd_next=0,cmd_pause=0,auto_mode=0;
    reg [3:0] keys=0;reg [22:0] position=0;reg advance=0;
    wire [2:0] ui,status;wire [4:0] selected;
    wire busy,ready,package_mode,prepared,committed,failed,idle,tf_req,busy_sd,recover,fault,boot_valid,boot_abort;
    wire [31:0] available;wire [7:0] boot_data;wire [22:0] packet_samples,samples;wire [31:0] audio_lba,addr;
    reg [7:0] data=0;reg sector_valid=0,sector_end=0;
    reg [7:0] card3[0:16383],card4[0:16383],custom[0:16383];
    wire [1:0] caps;wire [7:0] event_count,event_data,visual_state,executed;
    wire [31:0] image_lba;wire event_write,bg_valid;wire [9:0] event_address;wire [2:0] bg_id;
    m2v_song_library #(.EVENT_ENABLE(1),.CLK_HZ(921600),.TIMEOUT_CYCLES(30000),.SD_TIMEOUT_CYCLES(40000)) catalog(.selected_capabilities(caps),.selected_events(event_count),.selected_image_lba(image_lba),.event_write(event_write),.event_address(event_address),.event_data(event_data),
        .rst_n(rst_n),.clk(clk),.sd_clk(sd_clk),.sd_initialized(1'b1),.sector_data(data),.sector_valid(sector_valid),.sector_end(sector_end),
        .sector_req(tf_req),.sector_addr(addr),.busy_sd(busy_sd),.sd_recover(recover),.selected(selected),.ui_state(ui),
        .chart_prepared(prepared),.chart_committed(committed),.chart_failed(failed),.chart_idle(idle),
        .boot_data(boot_data),.boot_valid(boot_valid),.boot_abort(boot_abort),.boot_busy(busy),.fault(fault),
        .available(available),.selected_ready(ready),.packet_package(package_mode),.packet_samples(packet_samples),
        .selected_samples(samples),.selected_audio_lba(audio_lba),.load_committed());
    m2v_visual_events player(.builtin_script(1'b0),.prepare_accepted(1'b1),.prepare_valid(),.prepare_id(),.prepare_due(),.clk(clk),.rst_n(rst_n),.load_busy(busy),.selected_ready(ready),
        .event_write(event_write),.event_address(event_address),.event_data(event_data),.event_count(event_count),
        .ui_state(ui),.sample_position(position),.background_valid(bg_valid),.background_id(bg_id),
        .blackout(visual_state[0]),.spectrum_mode(visual_state[2:1]),.wave(visual_state[7:3]),.executed_count(executed));
    integer frame=0;reg frame_start=0;
    always @(negedge pix_clk)begin frame=frame+1;frame_start=frame%101==0;end
    m2v_game_scene #(.EVENT_ENABLE(1),.CLEAN_SELECT(1),.LIBRARY_ENABLE(1),.TF_CUSTOM_ENABLE(1),.CUSTOM_ENABLE(1),.GAME_CLK_HZ(921600),.INTRO_MS(1),
        .LIFECYCLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),.SONG2_ENABLE(1),.SONG2_FORMAL(1),.SAMPLE_BITS(23),.COUNT_BITS(11),.WATCH_ENABLE(1)) scene(.library_capabilities(caps),.visual_state(visual_state),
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
            if(scene.pix_library_song!=selected || scene.pix_library_available!=(available & 32'h000fffff))$fatal(1,"library snapshot CDC");
            cmd_start=1;@(negedge clk);cmd_start=0;position=0;repeat(20)@(negedge clk);
            if(ui!=2)$fatal(1,"second PLAY return");rounds=rounds+1;
        end
    endtask
    task start_listen;
        begin position=0;keys=4;cmd_start=1;@(negedge clk);keys=0;cmd_start=0;repeat(60)@(negedge clk);
            if(ui!=6 || !bg_valid || bg_id!=0)$fatal(1,"LISTEN event start");end
    endtask
    integer i,saved;
    initial begin
        for(i=0;i<16384;i=i+1)begin card3[i]=8'hff;card4[i]=8'hff;custom[i]=8'hff;end
        $readmemh("visual.hex",card3,0,8191);$readmemh("listen.hex",card4,0,8191);
        $readmemh("record_custom.hex",custom,0,8191);
        repeat(7)@(negedge clk);rst_n=1;stable;
        if(available!=32'h0010000f || selected!=0)$fatal(1,"CUSTOM must stay stored but hidden");
        cmd_start=1;@(negedge clk);cmd_start=0;repeat(20)@(negedge clk);
        select_song(2);if(caps!=3 || event_count!=8 || image_lba!=263098)$fatal(1,"EVENT metadata");
        play(1,1);play(1,0);select_song(3);
        if(caps!=2 || samples!=240128)$fatal(1,"LISTEN-only metadata");
        cmd_start=1;@(negedge clk);cmd_start=0;repeat(30)@(negedge clk);
        if(ui!=2)$fatal(1,"LISTEN-only admitted PLAY with stale chart");
        start_listen;
        position=24000;repeat(40)@(negedge clk);
        if(!visual_state[0])$fatal(1,"BLACKOUT deadline");
        cmd_pause=1;@(negedge clk);cmd_pause=0;repeat(20)@(negedge clk);
        if(ui!=7)$fatal(1,"LISTEN pause");saved=executed;
        position=72000;repeat(100)@(negedge clk);
        if(executed!=saved || !visual_state[0])$fatal(1,"paused event advanced");
        cmd_pause=1;@(negedge clk);cmd_pause=0;repeat(100)@(negedge clk);
        if(ui!=6 || visual_state[0] || visual_state[2:1]!=1)$fatal(1,"LISTEN resume");
        position=96000;repeat(50)@(negedge clk);
        if(visual_state[2:1]!=2)$fatal(1,"spectrum mode");
        position=120000;repeat(50)@(negedge clk);
        if(!visual_state[7])$fatal(1,"WAVE missing");
        repeat(700)@(negedge clk);
        if(scene.pix_visual!={caps,visual_state})$fatal(1,"visual snapshot CDC");
        position=192000;repeat(200)@(negedge clk);
        if(bg_id!=2 || executed!=8)$fatal(1,"three background events");
        if(scene.perfect_count || scene.good_count || scene.miss_count)$fatal(1,"LISTEN changed score");
        position=samples;repeat(30)@(negedge clk);
        if(ui!=5 || visual_state!=0 || bg_valid)$fatal(1,"RESULT failed to reset visuals");
        cmd_start=1;@(negedge clk);cmd_start=0;position=0;repeat(40)@(negedge clk);
        if(ui!=2)$fatal(1,"LISTEN Result return");start_listen;
        position=samples;repeat(30)@(negedge clk);cmd_start=1;@(negedge clk);cmd_start=0;position=0;repeat(30)@(negedge clk);
        press(0);if(selected!=0)$fatal(1,"hidden CUSTOM forward wrap");press(1);if(selected!=3)$fatal(1,"hidden CUSTOM backward wrap");
        select_song(0);$readmemh("play.hex",card3,0,8191);select_song(2);
        keys=4;cmd_start=1;@(negedge clk);keys=0;cmd_start=0;repeat(30)@(negedge clk);
        if(ui!=2 || caps!=1)$fatal(1,"PLAY-only admitted LISTEN");play(1,0);
        select_song(0);play(84,1);select_song(1);play(226,0);
        $display("PASS: M6 VISUAL catalog/capability/hidden-CUSTOM/PLAY/Manual/Auto/LISTEN-only/Pause/Replay/Result/three-BG/events/snapshot-CDC/builtin");$finish;
    end
    initial begin #30000000;$fatal(1,"visual integration timeout");end
endmodule
