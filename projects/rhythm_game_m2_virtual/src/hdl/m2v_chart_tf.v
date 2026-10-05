// Raw TF boot/selected-chart reader. The production chart parser remains the sole
// grammar/CRC/commit authority. One official synchronous-read async FIFO.
module m2v_chart_tf #(
    parameter integer CLK_HZ=50_000_000,SD_CLK_HZ=100_000_000,
    parameter integer TIMEOUT_CYCLES=CLK_HZ*3,SD_TIMEOUT_CYCLES=SD_CLK_HZ*2,
    parameter [31:0] SLOT_A=131072,SLOT_B=131088,
    parameter integer LIBRARY_ENABLE=0,BOOT_AUTOSTART=1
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
    output reg [22:0] audio_samples,output reg [31:0] audio_lba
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
        FALLBACK=8,CLEAN=9,IDLE=10,SECTOR=11,TIMEOUT_FINISH=12;
    reg [3:0] state,purpose;
    reg valid_a,valid_b,deleted_a,deleted_b,bad_header,header_present;
    reg [12:0] length_a,length_b;
    reg [15:0] audio_sectors_a,audio_sectors_b;
    reg [31:0] active_slot_a,active_slot_b;
    reg package_mode,probe_only;
    reg [31:0] sequence_a,sequence_b;
    reg [15:0] header_crc,stored_crc;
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
    assign packet_samples={candidate_sectors[14:0],8'd0};
    wire audio_length_ok=!package_mode || (candidate_sectors>=57 && candidate_sectors<=22500);
    wire header_length_ok=purpose==HA ?
        (deleted_a ? (length_a==0 && audio_sectors_a==0):(length_a>=26 && length_a<=6164)):
        (deleted_b ? (length_b==0 && audio_sectors_b==0):(length_b>=26 && length_b<=6164));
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
            boot_data<=0;boot_valid<=0;boot_abort<=0;fifo_read<=0;read_pending<=0;
            valid_a<=0;valid_b<=0;deleted_a<=0;deleted_b<=0;bad_header<=0;header_present<=0;
            length_a<=0;length_b<=0;sequence_a<=0;sequence_b<=0;header_crc<=16'hffff;stored_crc<=0;
            candidate<=0;fallback_available<=0;packet_bad<=0;committed_seen<=0;
            remaining<=0;packet_index<=0;packet_payload_low<=0;byte_index<=0;next_sector<=0;last_seen<=0;sector_done_seen<=0;done_seen<=0;
            pause_count<=0;command_index<=0;timer<=0;
        end else begin
            boot_valid<=0;boot_abort<=0;fifo_read<=0;
            if(pause_count!=0)pause_count<=pause_count-1'b1;
            if(boot_busy)begin
                if(fifo_valid || boot_valid)timer<=0;
                else if(timer<TIMEOUT_CYCLES-1)timer<=timer+1'b1;
            end
            if(boot_busy && state!=TIMEOUT_FINISH && (timer==TIMEOUT_CYCLES-1 || overflow_sync[2]))begin
                boot_abort<=1;fault<=1;pause_count<=32;state<=TIMEOUT_FINISH;
            end else case(state)
                HA:begin header_present<=0;bad_header<=0;header_crc<=16'hffff;stored_crc<=0;request_sector(active_slot_a,HA);end
                HB:begin header_present<=0;bad_header<=0;header_crc<=16'hffff;stored_crc<=0;request_sector(active_slot_b,HB);end
                CHOOSE:if(!valid_a && !valid_b)begin boot_busy<=0;state<=IDLE;end
                    else begin candidate<=valid_b && (!valid_a || (delta!=0 && !delta[31]));fallback_available<=valid_a && valid_b;state<=LOAD;end
                LOAD:if(candidate_deleted)begin boot_busy<=0;state<=IDLE;end
                    else if(!audio_length_ok)state<=FALLBACK;
                    else if(probe_only)begin
                        record_valid<=1;audio_samples<=packet_samples;audio_lba<=(candidate ? active_slot_b:active_slot_a)+16;
                        boot_busy<=0;state<=IDLE;
                    end
                    else begin remaining<=candidate_length;packet_index<=0;packet_bad<=0;
                        next_sector<=(candidate ? active_slot_b:active_slot_a)+1;request_sector(candidate ? active_slot_b:active_slot_a,PACKET);end
                SECTOR:begin
                    if(done_sync[2]!=done_seen)sector_done_seen<=1;
                    if(purpose==PACKET && packet_index>=18 && chart_failed)packet_bad<=1;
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
                                4:if(fifo_data[7:0]!=(package_mode ? 2:1))bad_header<=1;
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
                        if(purpose==HA)begin if(header_present && (bad_header || header_crc!=stored_crc || !header_length_ok))fault<=1;valid_a<=!bad_header && header_crc==stored_crc && header_length_ok;state<=HB;end
                        else if(purpose==HB)begin if(header_present && (bad_header || header_crc!=stored_crc || !header_length_ok))fault<=1;valid_b<=!bad_header && header_crc==stored_crc && header_length_ok;state<=CHOOSE;end
                        else if(packet_bad)state<=FALLBACK;
                        else if(remaining==0)begin pause_count<=63;state<=READY;end
                        else begin request_sector(next_sector,PACKET);next_sector<=next_sector+1'b1;end
                    end
                end
                READY:if(chart_prepared)begin command_index<=0;committed_seen<=0;state<=COMMIT;end
                    else if(chart_failed || pause_count==0)state<=FALLBACK;
                COMMIT:begin
                    boot_valid<=1;
                    case(command_index)0:boot_data<=8'h43;1:boot_data<=8'h4d;2:boot_data<=8'h49;default:boot_data<=8'h54;endcase
                    command_index<=command_index+1'b1;
                    if(command_index==3)begin pause_count<=63;state<=DONE;end
                end
                DONE:begin
                    if(chart_committed)committed_seen<=1;
                    if(committed_seen && chart_idle)begin
                        record_valid<=1;audio_samples<=packet_samples;audio_lba<=(candidate ? active_slot_b:active_slot_a)+16;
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
