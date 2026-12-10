// The eighteen TF slot headers are the directory. Reuse the M6 parser and its RAM
// for the selected chart. Formal ROM charts remain physically independent.
module m2v_song_library #(
    parameter integer CLK_HZ=50_000_000,TIMEOUT_CYCLES=CLK_HZ*3,SD_TIMEOUT_CYCLES=200_000_000,EVENT_ENABLE=0,PIANO_ENABLE=0
)(
    input wire rst_n,clk,sd_clk,sd_initialized,
    input wire [7:0] sector_data,input wire sector_valid,sector_end,
    output wire sector_req,output wire [31:0] sector_addr,
    output wire busy_sd,sd_recover,
    input wire [4:0] selected,input wire [2:0] ui_state,
    input wire chart_prepared,chart_committed,chart_failed,chart_idle,
    output wire [7:0] boot_data,output wire boot_valid,boot_abort,
    output reg boot_busy,output wire fault,
    output reg [31:0] available,
    output reg [31:0] available_play,available_listen,available_piano,
    output wire selected_ready,packet_package,output wire [22:0] packet_samples,
    output reg [22:0] selected_samples,output reg [31:0] selected_audio_lba,
    output wire load_committed,
    output wire [(PIANO_ENABLE ? 3:2)-1:0] selected_capabilities,output wire [7:0] selected_events,
    output reg [31:0] selected_image_lba,
    output wire event_write,output wire [9:0] event_address,output wire [7:0] event_data,
    output wire piano_write,output wire [10:0] piano_address,output wire [7:0] piano_data,
    output wire [7:0] selected_piano_groups,output reg selected_piano_paged
);
    localparam START=0,WAIT=1,GAP=2,RUN=3,FINISH=4;
    reg [2:0] state;
    reg [4:0] job,loaded_index;
    reg scanning,loaded_valid,load_error;
    reg [5:0] gap;
    wire reader_busy,reader_fault,record_valid;
    wire [22:0] reader_samples;
    wire [31:0] reader_audio_lba;
    wire [(PIANO_ENABLE ? 3:2)-1:0] reader_capabilities;
    wire [7:0] reader_events;
    reg [2:0] loaded_capabilities;
    wire loaded_piano_capability;
    generate if(PIANO_ENABLE)assign loaded_piano_capability=reader_capabilities[2];
        else assign loaded_piano_capability=0;endgenerate
    wire [7:0] reader_piano_groups;
    wire reader_piano_paged;
    reg [7:0] loaded_piano_groups;
    assign selected_piano_groups=loaded_piano_groups;
    reg [7:0] loaded_events;
    assign selected_capabilities=EVENT_ENABLE && selected>=2 && selected<20 ? loaded_capabilities:2'd3;
    assign selected_events=EVENT_ENABLE && selected>=2 && selected<20 ? loaded_events:8'd0;
    wire package_job=job<18;
    wire [31:0] slot_a=package_job ? 32'd262144+{job,16'd0}:32'd131072;
    wire [31:0] slot_b=slot_a+(package_job ? 32'd32768:32'd16);
    assign fault=load_error || reader_fault;
    assign packet_package=package_job && boot_busy;
    assign load_committed=chart_committed && boot_busy;
    assign selected_ready=selected<2 || (loaded_valid && loaded_index==selected && available[selected]);
    m2v_chart_tf #(.CLK_HZ(CLK_HZ),.TIMEOUT_CYCLES(TIMEOUT_CYCLES),.SD_TIMEOUT_CYCLES(SD_TIMEOUT_CYCLES),
        .LIBRARY_ENABLE(1),.EVENT_ENABLE(EVENT_ENABLE),.PIANO_ENABLE(PIANO_ENABLE),.BOOT_AUTOSTART(0)) reader(
        .rst_n(rst_n),.clk(clk),.sd_clk(sd_clk),.sd_initialized(sd_initialized),
        .sector_data(sector_data),.sector_valid(sector_valid),.sector_end(sector_end),
        .sector_req(sector_req),.sector_addr(sector_addr),.busy_sd(busy_sd),.sd_recover(sd_recover),
        .boot_busy(reader_busy),.fault(reader_fault),.boot_data(boot_data),.boot_valid(boot_valid),.boot_abort(boot_abort),
        .chart_prepared(chart_prepared),.chart_committed(chart_committed),.chart_failed(chart_failed),.chart_idle(chart_idle),
        .load_start(state==START),.load_package(package_job),.header_only(scanning && package_job),
        .load_slot_a(slot_a),.load_slot_b(slot_b),.packet_samples(packet_samples),.record_valid(record_valid),
        .audio_samples(reader_samples),.audio_lba(reader_audio_lba),
        .capabilities(reader_capabilities),.event_count(reader_events),.image_count(),
        .event_write(event_write),.event_address(event_address),.event_data(event_data),
        .piano_write(piano_write),.piano_address(piano_address),.piano_data(piano_data),.piano_groups(reader_piano_groups),.piano_paged(reader_piano_paged));
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            state<=START;job<=0;loaded_index<=0;scanning<=1;loaded_valid<=0;load_error<=0;gap<=0;
            available<=32'd3;available_play<=32'd3;available_listen<=32'd3;available_piano<=0;
            selected_samples<=0;selected_audio_lba<=0;boot_busy<=1;
            loaded_capabilities<=3;loaded_events<=0;selected_image_lba<=0;loaded_piano_groups<=0;selected_piano_paged<=0;
        end else begin
            // Register the source flag before either downstream clock crossing.
            boot_busy<=state!=RUN || reader_busy;
            case(state)
            START:if(reader_busy)state<=WAIT;
            WAIT:if(!reader_busy)begin
                if(package_job)begin
                    available[job+2]<=record_valid;
                    available_play[job+2]<=record_valid && reader_capabilities[0];
                    available_listen[job+2]<=record_valid && reader_capabilities[1];
                    available_piano[job+2]<=record_valid && loaded_piano_capability;
                end else begin
                    available[20]<=record_valid;
                    available_play[20]<=record_valid;available_listen[20]<=record_valid;available_piano[20]<=0;
                end
                if(scanning && job<18)begin job<=job+1'b1;gap<=32;state<=GAP;end
                else begin
                    scanning<=0;loaded_index<=package_job ? job+2:20;loaded_valid<=record_valid;
                    selected_samples<=reader_samples;selected_audio_lba<=reader_audio_lba;
                    loaded_capabilities<=reader_capabilities;loaded_events<=reader_events;
                    loaded_piano_groups<=reader_piano_groups;
                    selected_piano_paged<=reader_piano_paged;
                    selected_image_lba<=reader_audio_lba+((PIANO_ENABLE && loaded_piano_capability && !reader_piano_paged) ? {16'd0,reader_samples[22:8],1'b0}:{17'd0,reader_samples[22:8]});
                    load_error<=reader_fault || (package_job && !record_valid);gap<=32;state<=FINISH;
                end
            end
            GAP:if(gap==0)state<=START;else gap<=gap-1'b1;
            FINISH:if(gap==0)state<=RUN;else gap<=gap-1'b1;
            RUN:begin
                if(chart_committed)begin available[20]<=1;available_play[20]<=1;available_listen[20]<=1;loaded_index<=20;loaded_valid<=1;end
                else if(ui_state==2 && selected>=2 && available[selected] &&
                        (!loaded_valid || loaded_index!=selected))begin
                    job<=selected==20 ? 18:selected-2;loaded_valid<=0;load_error<=0;gap<=32;state<=GAP;
                end
            end
            default:begin state<=RUN;load_error<=1;loaded_valid<=0;end
            endcase
        end
endmodule
