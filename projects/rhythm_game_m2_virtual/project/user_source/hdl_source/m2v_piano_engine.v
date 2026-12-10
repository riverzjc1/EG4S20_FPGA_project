// M6.5 first candidate: <=128 non-overlapping onset groups, MIDI48..72.
// PC supplies shared-duration chord masks and score coordinates. Audio
// consumption sample_position is the sole judgement timeline.
module m2v_piano_engine #(parameter WINDOW=7200,TIMING_OK=2400,PERFORMANCE_ONLY=0)(
    input wire clk,rst_n,session,enable,
    input wire [22:0] sample_position,
    input wire [7:0] group_count,
    input wire load_write,input wire [10:0] load_address,input wire [7:0] load_data,
    input wire key_valid,input wire [6:0] key_note,input wire key_pressed,input wire [22:0] key_sample,
    output reg [10:0] total,correct,wrong,missed,extra,short_notes,
    output reg [10:0] early_count,late_count,complete_chords,chord_count,
    output reg [10:0] perfect_count,good_count,combo,max_combo,
    output wire [24:0] target_notes,
    output wire [22:0] target_onset,target_duration,
    output wire target_ready,output wire [7:0] group_token,
    output reg finished,output reg [3:0] feedback,
    output wire [120:0] visual,
    output wire input_overflow
);
    localparam FETCH=0,WAIT_DATA=1,ACTIVE=2,FINALIZE=3,FINISH=4;
    reg [2:0] state;
    reg [7:0] group_index;
    reg [3:0] fetch_index;
    reg [127:0] record;
    reg [7:0] byte_low;
    wire [15:0] q;
    m2v_bram32k events(.clk_a(clk),.en_a(load_write && load_address[0]),.write_a(1'b1),
        .address_a({1'b0,load_address[10:1]}),.data_a({load_data,byte_low}),.q_a(),
        .clk_b(clk),.en_b(state==FETCH),.write_b(1'b0),
        .address_b({1'b0,group_index[6:0],fetch_index[2:0]}),.data_b(16'd0),.q_b(q));
    always @(posedge clk)if(load_write && !load_address[0])byte_low<=load_data;
    wire [22:0] onset=record[22:0],duration=record[54:32];
    wire [24:0] target=record[88:64];
    assign target_notes=target;
    assign target_onset=onset;assign target_duration=duration;
    assign target_ready=session && state==ACTIVE;
    assign group_token=group_index;
    wire [9:0] score_x=record[105:96];
    wire [7:0] score_y=record[119:112],measure=record[127:120];
    reg [24:0] hit,held,short_mask;
    reg [4:0] finalize_note;
    reg [15:0] flash;
    reg [22:0] last_sample;
    wire pop=enable && state==ACTIVE;
    wire queued_valid,queue_empty;
    wire [31:0] queued;
    generate if(!PERFORMANCE_ONLY)begin : judgement_input
    m2v_piano_queue input_queue(.clk(clk),.rst_n(rst_n),.clear(!session || !enable),
        .push(key_valid && enable && session),.note(key_note),.pressed(key_pressed),.timestamp(key_sample),
        .pop(pop),.valid(queued_valid),.event_data(queued),.empty(queue_empty),.overflow(input_overflow));
    end else begin
        assign queued_valid=0;assign queued=0;assign queue_empty=1;assign input_overflow=0;
    end endgenerate
    wire [6:0] note=queued[7:1];
    wire pressed=queued[8];
    wire [22:0] stamp=queued[31:9];
    wire pitch_ok=note>=48 && note<=72;
    wire [24:0] bit_mask=25'd1 << (note-7'd48);
    wire signed [23:0] delta=$signed({1'b0,stamp})-$signed({1'b0,onset});
    wire in_window=delta>=-WINDOW && delta<=WINDOW;
    wire [23:0] close_sample={1'b0,onset}+{1'b0,duration};
    wire deadline={1'b0,sample_position}>close_sample+WINDOW;
    // Feedback 1 OK,2 WRONG,3 EARLY,4 LATE,5 MISSING,6 SHORT,7 EXTRA.
    assign visual={1'd0,feedback,score_x,score_y,measure[1:0],target,hit,
        early_count,late_count,complete_chords,chord_count,2'd0};
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            state<=FETCH;group_index<=0;fetch_index<=0;record<=0;
            total<=0;correct<=0;wrong<=0;missed<=0;extra<=0;short_notes<=0;
            early_count<=0;late_count<=0;complete_chords<=0;chord_count<=0;
            perfect_count<=0;good_count<=0;combo<=0;max_combo<=0;
            finished<=0;feedback<=0;hit<=0;held<=0;short_mask<=0;finalize_note<=0;flash<=0;last_sample<=0;
        end else if(!session)begin
            state<=FETCH;group_index<=0;fetch_index<=0;record<=0;
            total<=0;correct<=0;wrong<=0;missed<=0;extra<=0;short_notes<=0;
            early_count<=0;late_count<=0;complete_chords<=0;chord_count<=0;
            perfect_count<=0;good_count<=0;combo<=0;max_combo<=0;
            finished<=0;feedback<=0;hit<=0;held<=0;short_mask<=0;finalize_note<=0;flash<=0;last_sample<=0;
        end else begin
            if(!enable)held<=0; // paused key changes cannot create a stale release
            if(enable && sample_position!=last_sample)begin
                last_sample<=sample_position;
                if(flash!=0)flash<=flash-1'b1;else feedback<=0;
            end
            case(state)
                FETCH:if(group_index>=group_count)begin finished<=1;state<=FINISH;end
                    else if(fetch_index==8)begin record[127:112]<=q;fetch_index<=0;state<=ACTIVE;hit<=0;held<=0;short_mask<=0;end
                    else begin
                        if(fetch_index!=0)record[(fetch_index-1)*16+:16]<=q;
                        fetch_index<=fetch_index+1'b1;
                    end
                ACTIVE:if(enable)begin
                    if(PERFORMANCE_ONLY)begin
                        // Read only the next musical event. There is no timing
                        // judgement, score, input queue or cursor in this mode.
                        if({1'b0,sample_position}>close_sample)begin
                            group_index<=group_index+1'b1;state<=FETCH;fetch_index<=0;
                        end
                    end else if(deadline && queue_empty && !queued_valid)begin finalize_note<=0;state<=FINALIZE;end
                    else if(queued_valid)begin
                        flash<=24000;
                        if(pressed)begin
                            if(pitch_ok && (target & bit_mask)!=0 && (hit & bit_mask)==0 && in_window)begin
                                hit<=hit|bit_mask;held<=held|bit_mask;correct<=correct+1'b1;
                                combo<=combo+1'b1;
                                if(combo>=max_combo)max_combo<=combo+1'b1;
                                if(delta>=-TIMING_OK && delta<=TIMING_OK)perfect_count<=perfect_count+1'b1;
                                else good_count<=good_count+1'b1;
                                if(delta< -TIMING_OK)begin feedback<=3;early_count<=early_count+1'b1;end
                                else if(delta>TIMING_OK)begin feedback<=4;late_count<=late_count+1'b1;end
                                else feedback<=1;
                            end else if(!in_window || (hit & bit_mask)!=0)begin extra<=extra+1'b1;combo<=0;feedback<=delta< -WINDOW ? 3:delta>WINDOW ? 4:7;end
                            else begin wrong<=wrong+1'b1;combo<=0;feedback<=2;end
                        end else if(pitch_ok && (held & bit_mask)!=0)begin
                            held<=held & ~bit_mask;
                            if({1'b0,stamp}+TIMING_OK<close_sample)begin
                                short_notes<=short_notes+1'b1;short_mask<=short_mask|bit_mask;feedback<=6;
                            end
                        end
                    end
                end
                FINALIZE:if(enable)begin
                    if(target[finalize_note])begin
                        total<=total+1'b1;
                        if(!hit[finalize_note])begin missed<=missed+1'b1;combo<=0;feedback<=5;flash<=24000;end
                    end
                    if(finalize_note==24)begin
                        if((target & (target-1'b1))!=0)begin
                            chord_count<=chord_count+1'b1;
                            if(hit==target)complete_chords<=complete_chords+1'b1;
                        end
                        group_index<=group_index+1'b1;state<=FETCH;fetch_index<=0;
                    end else finalize_note<=finalize_note+1'b1;
                end
                FINISH:begin end
                default:begin state<=FETCH;fetch_index<=0;end
            endcase
        end
endmodule
