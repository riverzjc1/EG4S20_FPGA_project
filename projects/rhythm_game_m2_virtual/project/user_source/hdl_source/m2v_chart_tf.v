// Raw TF boot/selected-chart reader. The production chart parser remains the sole
// grammar/CRC/commit authority. One official synchronous-read async FIFO.
module m2v_chart_tf #(
    parameter integer CLK_HZ=50_000_000,SD_CLK_HZ=100_000_000,
    parameter integer TIMEOUT_CYCLES=CLK_HZ*3,SD_TIMEOUT_CYCLES=SD_CLK_HZ*2,
    parameter [31:0] SLOT_A=131072,SLOT_B=131088,
    parameter integer LIBRARY_ENABLE=0,BOOT_AUTOSTART=1,EVENT_ENABLE=0,PIANO_ENABLE=0
)(
    input wire rst_n,clk,sd_clk,sd_initialized,
    input wire [7:0] sector_data,input wire sector_valid,sector_end,
    output wire sector_req,output reg [31:0] sector_addr,
    output wire busy_sd,output reg sd_recover,
    output reg boot_busy,fault,output reg [7:0] boot_data,
    output reg boot_valid,boot_abort,
    input wire chart_prepared,chart_committed,chart_failed,chart_idle,
    input wire load_start,load_package,header_only,input wire [31:0] load_slot_a,load_slot_b,
    output wire [22:0] packet_samples,output reg record_valid,
    output reg [22:0] audio_samples,output reg [31:0] audio_lba,
    output reg [(PIANO_ENABLE ? 3:2)-1:0] capabilities,output reg [7:0] event_count,output reg [2:0] image_count,
    output reg event_write,output reg [9:0] event_address,output reg [7:0] event_data,
    output reg piano_write,output reg [10:0] piano_address,output reg [7:0] piano_data,
    output wire [7:0] piano_groups,output wire piano_paged
);
    function [15:0] crc_byte;
        input [15:0] c;input [7:0] d;reg [15:0] v;integer b;
        begin v=c^{d,8'd0};for(b=0;b<8;b=b+1)v=v[15] ? (v<<1)^16'h1021:v<<1;crc_byte=v;end
    endfunction
    reg [1:0] game_release,sd_release;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)game_release<=0;else game_release<={game_release[0],1'b1};
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)sd_release<=0;else sd_release<={sd_release[0],1'b1};
    wire game_reset_n=game_release[1],sd_reset_n=sd_release[1];
    // Address is held from request toggle until the corresponding complete
    // sector is drained. Three-stage toggle synchronization precedes capture.
    reg request_toggle;reg [31:0] request_address;
    (* syn_preserve=1 *) reg [2:0] request_sync,busy_sync;
    reg request_seen,flight,requesting,done_toggle,overflow_sd;
    reg [8:0] write_index;
    reg [$clog2(SD_TIMEOUT_CYCLES+1)-1:0] sd_timer;
    wire fifo_full,fifo_empty,fifo_valid;
    wire [8:0] fifo_data;
    reg fifo_read;
    assign busy_sd=busy_sync[2] || flight;
    assign sector_req=requesting && sd_initialized;
    wire fifo_write=flight && sector_valid && !fifo_full;
    rfifo_32_32_512 #(.DATA_WIDTH_W(9),.DATA_WIDTH_R(9),.ADDR_WIDTH_W(9),.ADDR_WIDTH_R(9),
        .AL_FULL_NUM(509),.AL_EMPTY_NUM(2),.SHOW_AHEAD_EN(1'b0),.OUTREG_EN("NOREG")) bytes_fifo(
        .rst(!rst_n),.clkw(sd_clk),.clkr(clk),.we(fifo_write),.di({write_index==511,sector_data}),
        .re(fifo_read),.dout(fifo_data),.valid(fifo_valid),.full_flag(fifo_full),.empty_flag(fifo_empty),
        .afull(),.aempty(),.wrusedw(),.rdusedw());
    always @(posedge sd_clk or negedge sd_reset_n)
        if(!sd_reset_n)begin
            request_sync<=0;busy_sync<=7;request_seen<=0;flight<=0;requesting<=0;
            done_toggle<=0;write_index<=0;sd_timer<=0;overflow_sd<=0;sd_recover<=0;sector_addr<=SLOT_A;
        end else begin
            request_sync<={request_sync[1:0],request_toggle};busy_sync<={busy_sync[1:0],boot_busy};sd_recover<=0;
            if(!busy_sync[2] && !flight)overflow_sd<=0;
            if(!flight && request_sync[2]!=request_seen && busy_sync[2])begin
                request_seen<=request_sync[2];sector_addr<=request_address;flight<=1;requesting<=1;write_index<=0;sd_timer<=0;
            end else if(flight)begin
                if(sector_valid)begin requesting<=0;write_index<=write_index+1'b1;if(fifo_full)overflow_sd<=1;end
                if(sector_end)begin flight<=0;requesting<=0;done_toggle<=~done_toggle;sd_timer<=0;end
                else if(sd_timer==SD_TIMEOUT_CYCLES-1)begin
                    flight<=0;requesting<=0;done_toggle<=~done_toggle;overflow_sd<=1;sd_recover<=1;
                end else sd_timer<=sd_timer+1'b1;
            end
        end
    (* syn_preserve=1 *) reg [2:0] done_sync,overflow_sync;
    always @(posedge clk or negedge game_reset_n)
        if(!game_reset_n)begin done_sync<=0;overflow_sync<=0;end
        else begin done_sync<={done_sync[1:0],done_toggle};overflow_sync<={overflow_sync[1:0],overflow_sd};end
    localparam HA=0,HB=1,CHOOSE=2,LOAD=3,PACKET=4,READY=5,COMMIT=6,DONE=7,
        FALLBACK=8,CLEAN=9,IDLE=10,SECTOR=11,TIMEOUT_FINISH=12,EVENT_LOAD=13,EVENT_SECTOR=14;
    reg [3:0] state,purpose;
    reg valid_a,valid_b,deleted_a,deleted_b,bad_header,header_present;
    reg [12:0] length_a,length_b;
    reg [15:0] audio_sectors_a,audio_sectors_b;
    reg [31:0] active_slot_a,active_slot_b;
    reg package_mode,probe_only;
    reg [31:0] sequence_a,sequence_b;
    reg [15:0] header_crc,stored_crc;
    reg header_extended,header_piano;
    reg [15:0] ext_crc,ext_stored,event_crc_a,event_crc_b,event_crc;
    reg [2:0] cap_a,cap_b;
    reg [7:0] groups_a,groups_b;
    reg single_a,single_b,paged_a,paged_b;
    reg [15:0] piano_crc_a,piano_crc_b,piano_crc;
    reg [127:0] piano_word;
    reg [31:0] piano_previous_end;
    reg [7:0] events_a,events_b;
    reg [2:0] images_a,images_b;
    reg [9:0] event_index;
    reg [63:0] event_word;
    reg [22:0] event_previous;
    reg candidate,fallback_available,packet_bad,committed_seen;
    reg [12:0] remaining,packet_index;
    reg [7:0] packet_payload_low;
    reg [8:0] byte_index;
    reg [31:0] next_sector;
    reg last_seen,sector_done_seen,done_seen,read_pending;
    reg [5:0] pause_count;
    reg [2:0] command_index;
    reg [$clog2(TIMEOUT_CYCLES+1)-1:0] timer;
    wire [31:0] delta=sequence_b-sequence_a;
    wire [12:0] candidate_length=candidate ? length_b:length_a;
    wire candidate_deleted=candidate ? deleted_b:deleted_a;
    wire [15:0] candidate_sectors=candidate ? audio_sectors_b:audio_sectors_a;
    wire [2:0] candidate_cap=candidate ? cap_b:cap_a;
    assign piano_groups=candidate ? groups_b:groups_a;
    assign piano_paged=PIANO_ENABLE && (candidate ? paged_b:paged_a);
    wire [15:0] candidate_piano_crc=candidate ? piano_crc_b:piano_crc_a;
    wire [127:0] completed_piano={fifo_data[7:0],piano_word[127:8]};
    wire [31:0] piano_start=completed_piano[31:0],piano_duration=completed_piano[63:32];
    wire [31:0] piano_mask=completed_piano[95:64];
    wire piano_syntax_ok=piano_start[31:23]==0 && piano_duration[31:23]==0 && piano_start>=piano_previous_end && piano_duration>0 &&
        piano_start+piano_duration+32'd7200<{9'd0,packet_samples} &&
        piano_mask!=0 && piano_mask[31:25]==0 && completed_piano[111:96]<640 &&
        completed_piano[127:120]<4;
    wire [7:0] candidate_events=candidate ? events_b:events_a;
    wire [2:0] candidate_images=candidate ? images_b:images_a;
    wire [15:0] candidate_event_crc=candidate ? event_crc_b:event_crc_a;
    wire extension_ok=!header_extended || (ext_crc==ext_stored && (!header_piano ||
        ((purpose==HA ? cap_a:cap_b)==4 && (purpose==HA ? events_a:events_b)==0 &&
         (purpose==HA ? images_a:images_b)==1 &&
         (purpose==HA ? single_a:single_b)==(purpose==HA ? paged_a:paged_b) &&
         (purpose==HA ? audio_sectors_a:audio_sectors_b)<=((purpose==HA ? paged_a:paged_b) ? 25551:15475))));
    wire [63:0] completed_event={fifo_data[7:0],event_word[63:8]};
    wire [31:0] event_time=completed_event[31:0];
    wire [7:0] event_type=completed_event[39:32],event_mode=completed_event[47:40];
    wire [15:0] event_arg=completed_event[63:48];
    wire event_syntax_ok=event_time>={9'd0,event_previous} && event_time<{9'd0,packet_samples} &&
        event_mode>=1 && event_mode<=3 && (event_mode & {5'd0,candidate_cap})==event_mode &&
        ((event_type==1 && event_arg<{13'd0,candidate_images}) ||
         (event_type==2 && event_arg<=1) || (event_type==3 && event_arg<=2) ||
         (event_type==4 && event_arg>=1 && event_arg<=2000));
    assign packet_samples={candidate_sectors[14:0],8'd0};
    wire audio_length_ok=!package_mode || (candidate_sectors>=57 && candidate_sectors<=22500);
    wire header_length_ok=purpose==HA ?
        (deleted_a ? (length_a==0 && audio_sectors_a==0):(cap_a[2] ? (length_a=={1'b0,groups_a,4'd0} && groups_a>=1 && groups_a<=128):(!cap_a[0] ? length_a==0:(length_a>=26 && length_a<=6164)))):
        (deleted_b ? (length_b==0 && audio_sectors_b==0):(cap_b[2] ? (length_b=={1'b0,groups_b,4'd0} && groups_b>=1 && groups_b<=128):(!cap_b[0] ? length_b==0:(length_b>=26 && length_b<=6164))));
    task request_sector;
        input [31:0] address;input [3:0] kind;
        begin request_address<=address;request_toggle<=~request_toggle;done_seen<=done_sync[2];
            purpose<=kind;state<=SECTOR;byte_index<=0;last_seen<=0;sector_done_seen<=0;timer<=0;end
    endtask
    always @(posedge clk or negedge game_reset_n)
        if(!game_reset_n)begin
            state<=BOOT_AUTOSTART ? HA:IDLE;purpose<=HA;request_toggle<=0;request_address<=SLOT_A;boot_busy<=BOOT_AUTOSTART;fault<=0;
            active_slot_a<=SLOT_A;active_slot_b<=SLOT_B;package_mode<=0;probe_only<=0;
            audio_sectors_a<=0;audio_sectors_b<=0;audio_lba<=0;audio_samples<=0;record_valid<=0;
            capabilities<=3;event_count<=0;image_count<=0;event_write<=0;event_address<=0;event_data<=0;
            piano_write<=0;piano_address<=0;piano_data<=0;groups_a<=0;groups_b<=0;
            single_a<=0;single_b<=0;paged_a<=0;paged_b<=0;
            piano_crc_a<=16'hffff;piano_crc_b<=16'hffff;piano_crc<=16'hffff;piano_word<=0;piano_previous_end<=0;header_piano<=0;
            cap_a<=3;cap_b<=3;events_a<=0;events_b<=0;images_a<=0;images_b<=0;
            event_crc_a<=16'hffff;event_crc_b<=16'hffff;header_extended<=0;ext_crc<=16'hffff;ext_stored<=0;
            event_crc<=16'hffff;event_index<=0;event_word<=0;event_previous<=0;
            boot_data<=0;boot_valid<=0;boot_abort<=0;fifo_read<=0;read_pending<=0;
            valid_a<=0;valid_b<=0;deleted_a<=0;deleted_b<=0;bad_header<=0;header_present<=0;
            length_a<=0;length_b<=0;sequence_a<=0;sequence_b<=0;header_crc<=16'hffff;stored_crc<=0;
            candidate<=0;fallback_available<=0;packet_bad<=0;committed_seen<=0;
            remaining<=0;packet_index<=0;packet_payload_low<=0;byte_index<=0;next_sector<=0;last_seen<=0;sector_done_seen<=0;done_seen<=0;
            pause_count<=0;command_index<=0;timer<=0;
        end else begin
            boot_valid<=0;boot_abort<=0;fifo_read<=0;event_write<=0;piano_write<=0;
            if(pause_count!=0)pause_count<=pause_count-1'b1;
            if(boot_busy)begin
                if(fifo_valid || boot_valid)timer<=0;
                else if(timer<TIMEOUT_CYCLES-1)timer<=timer+1'b1;
            end
            if(boot_busy && state!=TIMEOUT_FINISH && (timer==TIMEOUT_CYCLES-1 || overflow_sync[2]))begin
                boot_abort<=1;fault<=1;pause_count<=32;state<=TIMEOUT_FINISH;
            end else case(state)
                HA:begin
                    header_present<=0;bad_header<=0;header_crc<=16'hffff;stored_crc<=0;
                    header_extended<=0;ext_crc<=16'hffff;ext_stored<=0;cap_a<=3;events_a<=0;images_a<=0;event_crc_a<=16'hffff;
                    request_sector(active_slot_a,HA);
                end
                HB:begin
                    header_present<=0;bad_header<=0;header_crc<=16'hffff;stored_crc<=0;
                    header_extended<=0;ext_crc<=16'hffff;ext_stored<=0;cap_b<=3;events_b<=0;images_b<=0;event_crc_b<=16'hffff;
                    request_sector(active_slot_b,HB);
                end
                CHOOSE:if(!valid_a && !valid_b)begin boot_busy<=0;state<=IDLE;end
                    else begin candidate<=valid_b && (!valid_a || (delta!=0 && !delta[31]));fallback_available<=valid_a && valid_b;state<=LOAD;end
                LOAD:if(candidate_deleted)begin boot_busy<=0;state<=IDLE;end
                    else if(!audio_length_ok)state<=FALLBACK;
                    else if(probe_only)begin
                        record_valid<=1;audio_samples<=packet_samples;audio_lba<=(candidate ? active_slot_b:active_slot_a)+16;
                        capabilities<=candidate_cap;event_count<=candidate_events;image_count<=candidate_images;
                        boot_busy<=0;state<=IDLE;
                    end
                    else if(!candidate_cap[0] && !candidate_cap[2])begin packet_bad<=0;state<=EVENT_LOAD;end
                    else begin remaining<=candidate_length;packet_index<=0;packet_bad<=0;
                        piano_crc<=16'hffff;piano_word<=0;piano_previous_end<=0;
                        next_sector<=(candidate ? active_slot_b:active_slot_a)+1;request_sector(candidate ? active_slot_b:active_slot_a,PACKET);end
                SECTOR:begin
                    if(done_sync[2]!=done_seen)sector_done_seen<=1;
                    if(purpose==PACKET && !candidate_cap[2] && packet_index>=18 && chart_failed)packet_bad<=1;
                    if(!last_seen && !read_pending && !fifo_empty && pause_count==0)begin fifo_read<=1;read_pending<=1;end
                    if(fifo_valid)begin
                        read_pending<=0;byte_index<=byte_index+1'b1;
                        if(fifo_data[8])last_seen<=1;
                        if(purpose==HA || purpose==HB)begin
                            if(byte_index<14)header_crc<=crc_byte(header_crc,fifo_data[7:0]);
                            case(byte_index)
                                // Raw-card reserved space is not necessarily
                                // erased. Ignore unrelated old bytes; only a
                                // recognized M6TF record can report corruption.
                                // bad_header still rejects every non-M6TF bank.
                                0:begin header_present<=fifo_data[7:0]==8'h4d;if(fifo_data[7:0]!=8'h4d)bad_header<=1;end
                                1:if(fifo_data[7:0]!=8'h36)begin bad_header<=1;header_present<=0;end
                                2:if(fifo_data[7:0]!=8'h54)begin bad_header<=1;header_present<=0;end
                                3:if(fifo_data[7:0]!=8'h46)begin bad_header<=1;header_present<=0;end
                                4:begin
                                    header_extended<=EVENT_ENABLE && package_mode && (fifo_data[7:0]==3 || (PIANO_ENABLE && fifo_data[7:0]==4));
                                    header_piano<=PIANO_ENABLE && fifo_data[7:0]==4;
                                    if(fifo_data[7:0]!=(package_mode ? 2:1) && !(EVENT_ENABLE && package_mode && (fifo_data[7:0]==3 || (PIANO_ENABLE && fifo_data[7:0]==4))))bad_header<=1;
                                end
                                5:begin if(fifo_data[7:0]>1)bad_header<=1;if(purpose==HA)deleted_a<=fifo_data[0];else deleted_b<=fifo_data[0];end
                                6:if(purpose==HA)length_a[7:0]<=fifo_data[7:0];else length_b[7:0]<=fifo_data[7:0];
                                7:begin if(fifo_data[7:5]!=0)bad_header<=1;if(purpose==HA)length_a[12:8]<=fifo_data[4:0];else length_b[12:8]<=fifo_data[4:0];end
                                8,9,10,11:if(purpose==HA)sequence_a[(byte_index-8)*8+:8]<=fifo_data[7:0];else sequence_b[(byte_index-8)*8+:8]<=fifo_data[7:0];
                                12,13:begin
                                    if(!package_mode && fifo_data[7:0]!=0)bad_header<=1;
                                    if(purpose==HA)audio_sectors_a[(byte_index-12)*8+:8]<=fifo_data[7:0];
                                    else audio_sectors_b[(byte_index-12)*8+:8]<=fifo_data[7:0];
                                end
                                14:stored_crc[7:0]<=fifo_data[7:0];
                                15:stored_crc[15:8]<=fifo_data[7:0];
                                16:if(fifo_data[7:0]!=8'ha5)bad_header<=1;
                                default:begin end
                            endcase
                            if(header_extended)begin
                                if(byte_index>=32 && byte_index<62)ext_crc<=crc_byte(ext_crc,fifo_data[7:0]);
                                case(byte_index)
                                    32:if(fifo_data[7:0]!=8'h4d)bad_header<=1;
                                    33:if(fifo_data[7:0]!=8'h36)bad_header<=1;
                                    34:if(fifo_data[7:0]!=8'h45)bad_header<=1;
                                    35:if(fifo_data[7:0]!=8'h56)bad_header<=1;
                                    36:if(fifo_data[7:0]!=(header_piano ? 2:1))bad_header<=1;
                                    37:begin
                                        if(header_piano ? fifo_data[7:0]!=4:(fifo_data[7:0]<1 || fifo_data[7:0]>3))bad_header<=1;
                                        if(purpose==HA)cap_a<=fifo_data[2:0];else cap_b<=fifo_data[2:0];
                                    end
                                    38:begin if(fifo_data[7:0]>128)bad_header<=1;if(purpose==HA)events_a<=fifo_data[7:0];else events_b<=fifo_data[7:0];end
                                    39:begin if(fifo_data[7:0]>5)bad_header<=1;if(purpose==HA)images_a<=fifo_data[2:0];else images_b<=fifo_data[2:0];end
                                    40:if(purpose==HA)event_crc_a[7:0]<=fifo_data[7:0];else event_crc_b[7:0]<=fifo_data[7:0];
                                    41:if(purpose==HA)event_crc_a[15:8]<=fifo_data[7:0];else event_crc_b[15:8]<=fifo_data[7:0];
                                    42:if(PIANO_ENABLE && (purpose==HA ? cap_a[2]:cap_b[2]))begin
                                        if(purpose==HA)groups_a<=fifo_data[7:0];else groups_b<=fifo_data[7:0];
                                    end else if(fifo_data[7:0]!=0)bad_header<=1;
                                    43:if(fifo_data[7:0]!=0)bad_header<=1;
                                    47:begin
                                        if(header_piano ? fifo_data[7:0]>1:fifo_data[7:0]!=0)bad_header<=1;
                                        if(purpose==HA)paged_a<=header_piano && fifo_data[0];else paged_b<=header_piano && fifo_data[0];
                                    end
                                    44,45:if(PIANO_ENABLE && (purpose==HA ? cap_a[2]:cap_b[2]))begin
                                        if(purpose==HA)piano_crc_a[(byte_index-44)*8+:8]<=fifo_data[7:0];else piano_crc_b[(byte_index-44)*8+:8]<=fifo_data[7:0];
                                    end else if(fifo_data[7:0]!=0)bad_header<=1;
                                    46:begin
                                        if(header_piano ? (fifo_data[7:0]!=2 && fifo_data[7:0]!=3):fifo_data[7:0]!=0)bad_header<=1;
                                        if(purpose==HA)single_a<=header_piano && fifo_data[7:0]==2;else single_b<=header_piano && fifo_data[7:0]==2;
                                    end
                                    62:ext_stored[7:0]<=fifo_data[7:0];
                                    63:ext_stored[15:8]<=fifo_data[7:0];
                                    default:if(byte_index>=42 && byte_index<62 && fifo_data[7:0]!=0)bad_header<=1;
                                endcase
                            end
                        end else if(purpose==EVENT_SECTOR)begin
                            if(remaining!=0)begin
                                remaining<=remaining-1'b1;event_index<=event_index+1'b1;
                                event_crc<=crc_byte(event_crc,fifo_data[7:0]);event_word<=completed_event;
                                event_write<=1;event_address<=event_index;event_data<=fifo_data[7:0];
                                if(event_index[2:0]==7)begin
                                    event_previous<=event_time[22:0];
                                    if(!event_syntax_ok)packet_bad<=1;
                                end
                            end
                        end else if(PIANO_ENABLE && candidate_cap[2] && purpose==PACKET && remaining!=0 && (packet_index!=0 || byte_index>=256))begin
                            remaining<=remaining-1'b1;packet_index<=packet_index+1'b1;
                            piano_crc<=crc_byte(piano_crc,fifo_data[7:0]);piano_word<=completed_piano;
                            piano_write<=1;piano_address<=packet_index[10:0];piano_data<=fifo_data[7:0];
                            if(packet_index[3:0]==15)begin
                                piano_previous_end<=piano_start+piano_duration+32'd14400;
                                if(!piano_syntax_ok)packet_bad<=1;
                            end
                        end else if(remaining!=0 && (packet_index!=0 || byte_index>=256))begin
                            remaining<=remaining-1'b1;packet_index<=packet_index+1'b1;
                            // The TF envelope contains exactly one M6CT frame.
                            // Never let padding or nested packets become commands.
                            case(packet_index)
                                0:if(fifo_data[7:0]!=8'h4d)packet_bad<=1;
                                1:if(fifo_data[7:0]!=8'h36)packet_bad<=1;
                                2:if(fifo_data[7:0]!=8'h43)packet_bad<=1;
                                3:if(fifo_data[7:0]!=8'h54)packet_bad<=1;
                                8:packet_payload_low<=fifo_data[7:0];
                                9:if({3'd0,candidate_length}!={fifo_data[7:0],packet_payload_low}+16'd20)packet_bad<=1;
                                default:begin end
                            endcase
                            if(!packet_bad)begin boot_data<=fifo_data[7:0];boot_valid<=1;end
                            if(packet_index==17)pause_count<=32;
                        end
                    end
                    if(last_seen && sector_done_seen && !read_pending)begin
                        if(purpose==HA)begin if(header_present && (bad_header || header_crc!=stored_crc || !header_length_ok || !extension_ok))fault<=1;valid_a<=!bad_header && header_crc==stored_crc && header_length_ok && extension_ok;state<=HB;end
                        else if(purpose==HB)begin if(header_present && (bad_header || header_crc!=stored_crc || !header_length_ok || !extension_ok))fault<=1;valid_b<=!bad_header && header_crc==stored_crc && header_length_ok && extension_ok;state<=CHOOSE;end
                        else if(packet_bad)state<=FALLBACK;
                        else if(purpose==EVENT_SECTOR && remaining==0)begin
                            if(event_crc!=candidate_event_crc)state<=FALLBACK;
                            else begin pause_count<=63;state<=READY;end
                        end else if(remaining==0)begin
                            if(PIANO_ENABLE && candidate_cap[2] && piano_crc!=candidate_piano_crc)state<=FALLBACK;
                            else state<=EVENT_LOAD;
                        end
                        else begin request_sector(next_sector,purpose==EVENT_SECTOR ? EVENT_SECTOR:PACKET);next_sector<=next_sector+1'b1;end
                    end
                end
                EVENT_LOAD:begin
                    if(!EVENT_ENABLE || candidate_events==0)begin
                        if(EVENT_ENABLE && candidate_event_crc!=16'hffff)state<=FALLBACK;
                        else begin pause_count<=63;state<=READY;end
                    end else begin
                        remaining<={2'd0,candidate_events,3'd0};event_index<=0;event_crc<=16'hffff;event_word<=0;event_previous<=0;
                        next_sector<=(candidate ? active_slot_b:active_slot_a)+14;
                        request_sector((candidate ? active_slot_b:active_slot_a)+13,EVENT_SECTOR);
                    end
                end
                READY:if(!candidate_cap[0])state<=DONE;
                    else if(chart_prepared)begin command_index<=0;committed_seen<=0;state<=COMMIT;end
                    else if(chart_failed || pause_count==0)state<=FALLBACK;
                COMMIT:begin
                    boot_valid<=1;
                    case(command_index)0:boot_data<=8'h43;1:boot_data<=8'h4d;2:boot_data<=8'h49;default:boot_data<=8'h54;endcase
                    command_index<=command_index+1'b1;
                    if(command_index==3)begin pause_count<=63;state<=DONE;end
                end
                DONE:begin
                    if(chart_committed)committed_seen<=1;
                    if(!candidate_cap[0] || (committed_seen && chart_idle))begin
                        record_valid<=1;audio_samples<=packet_samples;audio_lba<=(candidate ? active_slot_b:active_slot_a)+16;
                        capabilities<=candidate_cap;event_count<=candidate_events;image_count<=candidate_images;
                        boot_busy<=0;state<=IDLE;
                    end
                    else if(pause_count==0)state<=FALLBACK;
                end
                FALLBACK:begin boot_abort<=1;fault<=1;pause_count<=32;state<=CLEAN;end
                CLEAN:if(pause_count==0 && chart_idle)begin
                    if(fallback_available)begin candidate<=~candidate;fallback_available<=0;state<=LOAD;end
                    else begin boot_busy<=0;state<=IDLE;end
                end
                TIMEOUT_FINISH:if(pause_count==0 && chart_idle)begin boot_busy<=0;state<=IDLE;end
                IDLE:begin
                    if(fifo_valid)read_pending<=0;
                    if(!read_pending && !fifo_empty)begin fifo_read<=1;read_pending<=1;end
                    if(LIBRARY_ENABLE && load_start && chart_idle && fifo_empty && !read_pending)begin
                    active_slot_a<=load_slot_a;active_slot_b<=load_slot_b;package_mode<=load_package;probe_only<=header_only;
                    boot_busy<=1;fault<=0;record_valid<=0;valid_a<=0;valid_b<=0;timer<=0;state<=HA;
                    fallback_available<=0;packet_bad<=0;committed_seen<=0;pause_count<=0;
                end
                end
                default:begin boot_busy<=0;fault<=1;boot_abort<=1;state<=IDLE;end
            endcase
        end
endmodule
