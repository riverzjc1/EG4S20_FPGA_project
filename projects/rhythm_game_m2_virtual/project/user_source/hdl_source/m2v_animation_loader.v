// Prefetch one full BMP into the existing back bank, then request a blank commit.
// All inputs are in load_clk (display bank/valid must be synchronized upstream).
// Leaving animation restores the song's static frame before granting audio.
module m2v_animation_loader #(
    parameter [31:0] STATIC_SECTOR=4096,FIRST_SECTOR=16384,
    parameter integer FRAME_SECTORS=1801,FRAME_COUNT=4,LOOP=1,DYNAMIC_STATIC=0,DYNAMIC_SEQUENCE=0,DEADLINE_STATIC=0
)(input wire clk,rst_n,enable,paused,tick,
  input wire [31:0] static_sector,sequence_sector,
  input wire static_due,static_prefetch,
  input wire decoder_ready,write_started,write_done,display_valid,display_bank,
  output reg load_start,output reg [31:0] load_sector,
  output reg switch_toggle,output wire idle,
  output reg [7:0] current_frame,output reg [31:0] late_ticks,
  output reg failed,output wire [2:0] state_debug,
  output wire [31:0] committed_sector,output wire committed_valid);
    localparam INIT=0,IDLE=1,LOAD=2,READY=3,COMMIT=4;
    reg [2:0] state;
    reg [7:0] prepared_frame;
    reg old_bank,due,busy_seen,write_seen;
    reg static_valid,prepared_static,prepared_timed;
    reg [31:0] current_static,prepared_sector;
    wire [31:0] requested_static=DYNAMIC_STATIC ? static_sector:STATIC_SECTOR;
    wire [31:0] requested_sequence=DYNAMIC_SEQUENCE ? sequence_sector:FIRST_SECTOR;
    // Preserve parallel two-bit matches and their balanced reductions.
    (* keep = "true" *) wire [15:0] current_matches_pair;
    (* keep = "true" *) wire [3:0] current_matches_byte;
    genvar current_matches_i;
    generate
    for(current_matches_i=0;current_matches_i<16;current_matches_i=current_matches_i+1)begin : current_matches_pairs
        assign current_matches_pair[current_matches_i]=current_static[current_matches_i*2+:2]==requested_static[current_matches_i*2+:2];
    end
    for(current_matches_i=0;current_matches_i<4;current_matches_i=current_matches_i+1)begin : current_matches_bytes
        assign current_matches_byte[current_matches_i]=&current_matches_pair[current_matches_i*4+:4];
    end
    endgenerate
    wire current_matches=&current_matches_byte;
    wire run=enable && !failed;
    wire last_frame=(current_frame==FRAME_COUNT-1);
    wire [7:0] next_frame=last_frame ? 8'd0:current_frame+1'b1;
    assign idle=(state==IDLE && current_frame==0 && !run && static_valid && current_matches);
    assign state_debug=state;
    assign committed_sector=current_static;
    assign committed_valid=static_valid;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            state<=INIT;load_start<=0;load_sector<=STATIC_SECTOR;
            static_valid<=1;prepared_static<=0;prepared_timed<=0;current_static<=STATIC_SECTOR;prepared_sector<=STATIC_SECTOR;
            switch_toggle<=0;current_frame<=0;prepared_frame<=0;
            old_bank<=0;due<=0;late_ticks<=0;failed<=0;busy_seen<=0;write_seen<=0;
        end else begin
            load_start<=0;
            if(tick && run && !paused)begin
                due<=1;
                if(state!=READY)late_ticks<=late_ticks+1'b1;
            end
            case(state)
                INIT:if(display_valid)state<=IDLE;
                IDLE:begin
                    due<=0;
                    if(decoder_ready && !paused &&
                       ((run && (LOOP || !last_frame)) || (!run && (!static_valid || !current_matches))))begin
                        prepared_frame<=run ? next_frame:8'd0;
                        load_sector<=run ? requested_sequence+next_frame*FRAME_SECTORS:requested_static;
                        prepared_static<=!run;prepared_sector<=requested_static;
                        prepared_timed<=DEADLINE_STATIC && static_prefetch;
                        busy_seen<=0;write_seen<=0;
                        load_start<=1;state<=LOAD;
                    end
                end
                LOAD:begin
                    if(!decoder_ready)busy_seen<=1;
                    if(write_started)write_seen<=1;
                    if(write_done)state<=READY;
                    else if(busy_seen && decoder_ready && !write_seen)begin
                        // Decoder rejected a missing/invalid BMP header: front untouched.
                        failed<=1;state<=IDLE;due<=0;
                        if(prepared_static)begin current_frame<=0;static_valid<=1;current_static<=prepared_sector;end
                    end
                end
                READY:if(prepared_timed && prepared_static && requested_static!=prepared_sector)begin
                    // A cancelled session or a coalesced request must not expose its stale back bank.
                    state<=IDLE;due<=0;
                end else if(!paused && (due || (!run && (!prepared_timed || static_due))))begin
                    old_bank<=display_bank;switch_toggle<=~switch_toggle;state<=COMMIT;due<=0;
                end
                COMMIT:if(display_bank!=old_bank)begin
                    current_frame<=prepared_frame;state<=IDLE;static_valid<=prepared_static;
                    if(prepared_static)current_static<=prepared_sector;
                end
                default:state<=INIT;
            endcase
        end
    end
endmodule
