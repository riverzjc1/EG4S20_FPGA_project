// Formal sample-index chart. AUTO_PLAY feeds the same key-event judgement mux.
// +/-100ms PERFECT, +/-300ms GOOD retained from the board practice baseline.
module m2v_song_game #(parameter AUTO_PLAY=0, parameter integer PREVIEW_MS=600,
    parameter integer COUNT_BITS=8,SONG2_FORMAL=0,SONG2_PREVIEW_MS=400,CUSTOM_ENABLE=0,
    parameter integer SAMPLE_BITS=21,TIME_BITS=(SAMPLE_BITS>21 ? 17:16),SONG2_ENABLE=0,SERIAL_PREVIEW=1)(
    input wire clk,rst_n,enable,advance,auto_mode,song_select,
    input wire [SAMPLE_BITS-1:0] sample_position,
    input wire [3:0] key_rise,
    input wire custom_mode,
    input wire [91:0] custom_targets,
    input wire [43:0] custom_counts,
    input wire [3:0] custom_target_valid,
    output wire [43:0] custom_heads,
    output reg [TIME_BITS-1:0] game_time_ms,
    output reg [COUNT_BITS-1:0] perfect_count,good_count,miss_count,combo,max_combo,
    output reg [1:0] judge_type,judge_lane,
    output reg [7:0] judge_flash_ms,
    output wire [120:0] cues,
    output wire [3:0] auto_keys
);
    localparam [SAMPLE_BITS-1:0] PERFECT_SAMPLES=4800,GOOD_SAMPLES=14400;
    localparam integer HEAD_BITS=CUSTOM_ENABLE ? 11:8;
    reg [HEAD_BITS-1:0] head[0:3];
    wire [SAMPLE_BITS-1:0] target[0:3];
    wire [10:0] count[0:3];
    wire [3:0] target_ready;
    localparam COMPACT_BUILTINS=CUSTOM_ENABLE && SONG2_ENABLE && SONG2_FORMAL && SAMPLE_BITS==23;
    wire [91:0] builtin_targets;
    wire [43:0] builtin_counts;
    wire [3:0] builtin_valid;
    generate if(COMPACT_BUILTINS)begin : shared_builtin_rom
        m2v_builtin_chart rom(.clk(clk),.rst_n(rst_n),.song(song_select),.heads(custom_heads),
            .targets(builtin_targets),.counts(builtin_counts),.valid(builtin_valid));
    end else begin
        assign builtin_targets=0;assign builtin_counts=0;assign builtin_valid=0;
    end endgenerate
    reg [1:0] lane_judge[0:3];
    reg [7:0] lane_timer[0:3],press_timer[0:3];
    reg [7:0] milestone;
    reg [5:0] sub_ms;
    wire tick_ms=advance && sub_ms==47;
    localparam [SAMPLE_BITS-1:0] AUTO_JOIN_GUARD=6000; // 125 ms; skip targets at/before floor
    wire auto_requested=AUTO_PLAY || auto_mode;
    reg auto_previous;
    reg [SAMPLE_BITS-1:0] auto_floor;
    reg auto_floor_active;
    reg timeline_started;
    reg [7:0] mode_timer;
    // Also samples a mode change while paused; the musical position is frozen.
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin auto_previous<=0;auto_floor<=0;auto_floor_active<=0;timeline_started<=0;mode_timer<=0;end
        else begin
            if(enable && advance)timeline_started<=1;
            auto_previous<=auto_requested;
            if(auto_requested!=auto_previous)begin
                mode_timer<=240;
                if(auto_requested)begin auto_floor<=sample_position+AUTO_JOIN_GUARD;auto_floor_active<=(!CUSTOM_ENABLE || timeline_started) && sample_position!=0;end
            end else if(enable && tick_ms && mode_timer!=0)mode_timer<=mode_timer-1'b1;
        end
    end
    genvar l;
    generate for(l=0;l<4;l=l+1)begin : lanes
        wire [SAMPLE_BITS-1:0] builtin_target;
        wire [8:0] builtin_count;
        assign custom_heads[l*11+:11]=head[l];
        wire [20:0] song1_target;
        wire [5:0] song1_count;
        if(COMPACT_BUILTINS)begin : compact
            assign builtin_target=builtin_targets[l*23+:23];
            assign builtin_count=builtin_counts[l*11+:11];
        end else begin : combinational_rom
        m2v_chart_rom current_note(.lane(l[1:0]),.index(head[l][4:0]),.target(song1_target),.count(song1_count));
        if(SONG2_ENABLE)begin : second_song
            wire [22:0] song2_target;
            wire [8:0] song2_count;
            m2v_song02_chart_rom #(.FORMAL_CHART(SONG2_FORMAL)) note2(.lane(l[1:0]),.index(head[l][7:0]),.target(song2_target),.count(song2_count));
            assign builtin_target=song_select ? song2_target:{{(SAMPLE_BITS-21){1'b0}},song1_target};
            assign builtin_count=song_select ? song2_count:song1_count;
        end else begin
            assign builtin_target=song1_target;assign builtin_count=song1_count;
        end
        end
        assign count[l]=(CUSTOM_ENABLE && custom_mode) ? custom_counts[l*11+:11]:builtin_count;
        if(COMPACT_BUILTINS)begin : compact_cache
            assign target[l]=custom_mode ? custom_targets[l*23+:23]:builtin_target;
            assign target_ready[l]=custom_mode ? custom_target_valid[l]:builtin_valid[l];
        end else if(CUSTOM_ENABLE)begin : builtin_cache
            // Split ROM -> judgement -> 11-bit score carry path. Tagging the
            // head also prevents using the previous note for a second edge.
            // Audio timestamps/windows stay unchanged; refill takes 20ns.
            reg [SAMPLE_BITS-1:0] data;
            reg [HEAD_BITS-1:0] tag;
            reg song_tag,valid_tag;
            always @(posedge clk or negedge rst_n)
                if(!rst_n)begin data<=0;tag<=0;song_tag<=0;valid_tag<=0;end
                else begin data<=builtin_target;tag<=head[l];song_tag<=song_select;valid_tag<=1;end
            assign target[l]=custom_mode ? custom_targets[l*23+:23]:data;
            assign target_ready[l]=custom_mode ? custom_target_valid[l]:valid_tag && tag==head[l] && song_tag==song_select;
        end else begin
            assign target[l]=builtin_target;assign target_ready[l]=1;
        end
        assign auto_keys[l]=auto_requested && auto_previous && enable && advance && target_ready[l] && head[l]<count[l] &&
            (!auto_floor_active || target[l]>auto_floor) && sample_position>=target[l];
    end endgenerate
    wire [3:0] player_events=(key_rise & ((SONG2_ENABLE && song_select && !SONG2_FORMAL) ? 4'b1001:4'b1111)) | auto_keys;
    // Each lane byte: reserved[7:6], arrived[5], valid[4], approach[3:0].
    // 16 constant thresholds; only the current head is visible, never following.
    localparam integer PREVIEW_SAMPLES=PREVIEW_MS*48;
    function [7:0] cue;
        input [SAMPLE_BITS-1:0] t,pos;
        input short_preview;
        reg [SAMPLE_BITS-1:0] preview_samples;
        reg [SAMPLE_BITS-1:0] d;
        begin
            d=t>=pos ? t-pos:0;cue=0;
            preview_samples=short_preview ? SONG2_PREVIEW_MS*48:PREVIEW_SAMPLES;
            if(t<=pos)cue=8'h30;
            else if(d<=preview_samples*1/16)cue=8'h10;
            else if(d<=preview_samples*2/16)cue=8'h11;
            else if(d<=preview_samples*3/16)cue=8'h12;
            else if(d<=preview_samples*4/16)cue=8'h13;
            else if(d<=preview_samples*5/16)cue=8'h14;
            else if(d<=preview_samples*6/16)cue=8'h15;
            else if(d<=preview_samples*7/16)cue=8'h16;
            else if(d<=preview_samples*8/16)cue=8'h17;
            else if(d<=preview_samples*9/16)cue=8'h18;
            else if(d<=preview_samples*10/16)cue=8'h19;
            else if(d<=preview_samples*11/16)cue=8'h1a;
            else if(d<=preview_samples*12/16)cue=8'h1b;
            else if(d<=preview_samples*13/16)cue=8'h1c;
            else if(d<=preview_samples*14/16)cue=8'h1d;
            else if(d<=preview_samples*15/16)cue=8'h1e;
            else if(d<=preview_samples*16/16)cue=8'h1f;
        end
    endfunction
    wire [31:0] preview;
    integer i,j;
    generate if(COMPACT_BUILTINS && SERIAL_PREVIEW)begin : shared_preview
        // Only cosmetic approach positions are time-multiplexed. All four
        // lanes still judge key edges simultaneously at the original sample.
        // Register the mux before the shared subtract/threshold lookup.
        reg [1:0] lane,tag;
        reg [SAMPLE_BITS-1:0] target_q,position_q;
        reg valid_q,short_q;
        reg [31:0] visible;
        always @(posedge clk or negedge rst_n)
            if(!rst_n)begin
                lane<=0;tag<=0;target_q<=0;position_q<=0;valid_q<=0;short_q<=0;visible<=0;
            end else begin
                lane<=lane+1'b1;tag<=lane;
                target_q<=target[lane];position_q<=sample_position;
                valid_q<=target_ready[lane] && head[lane]<count[lane];
                short_q<=SONG2_FORMAL && song_select;
                visible[tag*8+:8]<=valid_q ? cue(target_q,position_q,short_q):8'd0;
            end
        assign preview=visible;
    end else begin : parallel_preview
        // Legacy parameter combinations and differential test reference.
        reg [31:0] visible;integer k;
        always @(*)begin
            visible=0;
            for(k=0;k<4;k=k+1)begin
                if(target_ready[k] && head[k]<count[k])visible[k*8+:8]=cue(target[k],sample_position,SONG2_FORMAL && song_select);
            end
        end
        assign preview=visible;
    end endgenerate
    assign cues={auto_requested,mode_timer,milestone,press_timer[3],press_timer[2],press_timer[1],press_timer[0],
        lane_timer[3],lane_timer[2],lane_timer[1],lane_timer[0],
        lane_judge[3],lane_judge[2],lane_judge[1],lane_judge[0],preview};
    // Compute simultaneous hits together; no last nonblocking assignment wins.
    reg [2:0] p_add,g_add,m_add;
    reg signed [SAMPLE_BITS:0] distance;
    reg [3:0] p_hit,g_hit,miss;
    // Four lanes can add at most four hits: decode distance to the next
    // milestone instead of routing the combo adder into the pulse timer CE.
    reg [2:0] milestone_hits_needed;
    (* syn_keep = 1 *) reg [3:0] max_hit;
    // The GOOD window includes PERFECT: count accepted lanes once so COMBO
    // does not wait for separate P/G classification and two serial additions.
    // Preserve the three four-input population-count outputs in TD mapping.
    (* syn_keep = 1 *) wire [2:0] hit_add;
    assign hit_add[0]=^max_hit;
    assign hit_add[1]=(max_hit[0] && max_hit[1]) ^ (max_hit[2] && max_hit[3]) ^
        ((max_hit[0] ^ max_hit[1]) && (max_hit[2] ^ max_hit[3]));
    assign hit_add[2]=&max_hit;
    always @(*)begin
        case(combo)
            6,16,26,46: milestone_hits_needed=4;
            7,17,27,47: milestone_hits_needed=3;
            8,18,28,48: milestone_hits_needed=2;
            9,19,29,49: milestone_hits_needed=1;
            default: milestone_hits_needed=0;
        endcase
    end
    wire [COUNT_BITS:0] next_combo={1'b0,combo}+hit_add;
    // Decode the distance from registered counts before hit calculation.
    // At most four hits can cross MAX; avoid ROM -> judgement -> combo
    // carry chain -> wide comparator on the same cycle. No output latency.
    reg [2:0] max_hits_needed;
    always @(*)begin
        case(max_combo-combo)
            0:max_hits_needed=1;
            1:max_hits_needed=2;
            2:max_hits_needed=3;
            3:max_hits_needed=4;
            default:max_hits_needed=0;
        endcase
    end
    // Max-score enable uses per-lane hit thresholds directly. Keep the
    // original hit counts and next_combo data path unchanged.
    wire max_pair01=max_hit[0] && max_hit[1];
    wire max_pair23=max_hit[2] && max_hit[3];
    wire max_any01=max_hit[0] || max_hit[1];
    wire max_any23=max_hit[2] || max_hit[3];
    reg max_hit_reached;
    always @(*)begin
        case(max_hits_needed)
            1:max_hit_reached=|max_hit;
            2:max_hit_reached=max_pair01 || max_pair23 || (max_any01 && max_any23);
            3:max_hit_reached=(max_pair01 && max_any23) || (max_pair23 && max_any01);
            4:max_hit_reached=&max_hit;
            default:max_hit_reached=0;
        endcase
    end
    always @(*)begin
        p_hit=0;g_hit=0;miss=0;distance=0;max_hit=0;
        for(j=0;j<4;j=j+1)begin
            if(enable && target_ready[j] && head[j]<count[j])begin
                distance=$signed({1'b0,sample_position})-$signed({1'b0,target[j]});
                p_hit[j]=player_events[j] && distance>=-4800 && distance<=4800;
                g_hit[j]=player_events[j] && !p_hit[j] && distance>=-14400 && distance<=14400;
                max_hit[j]=player_events[j] && distance>=-14400 && distance<=14400;
                miss[j]=!p_hit[j] && !g_hit[j] && distance>14400;
            end
        end
        p_add={2'b0,p_hit[0]}+p_hit[1]+p_hit[2]+p_hit[3];
        g_add={2'b0,g_hit[0]}+g_hit[1]+g_hit[2]+g_hit[3];
        m_add={2'b0,miss[0]}+miss[1]+miss[2]+miss[3];
    end
    // Delay only the cosmetic combo milestone by one game clock. Capture
    // the old combo threshold with its hit count; score/head judgement stays
    // on the original edge. The timer no longer receives the ROM-hit chain.
    reg milestone_pending;
    reg [2:0] milestone_hit_count,milestone_needed;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin milestone_pending<=0;milestone_hit_count<=0;milestone_needed<=0;milestone<=0;end
        else begin
            milestone_pending<=enable && m_add==0 && hit_add!=0;
            milestone_hit_count<=hit_add;milestone_needed<=milestone_hits_needed;
            if(enable)begin
                if(advance && tick_ms && milestone!=0)milestone<=milestone-1'b1;
                if(milestone_pending && milestone_needed!=0 && milestone_hit_count>=milestone_needed)milestone<=180;
            end
        end
    end
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            game_time_ms<=0;sub_ms<=0;perfect_count<=0;good_count<=0;miss_count<=0;
            combo<=0;max_combo<=0;judge_type<=0;judge_lane<=0;judge_flash_ms<=0;
            for(i=0;i<4;i=i+1)begin head[i]<=0;lane_judge[i]<=0;lane_timer[i]<=0;press_timer[i]<=0;end
        end else if(enable)begin
            if(advance)begin
                sub_ms<=tick_ms ? 0:sub_ms+1'b1;
                if(tick_ms)begin
                    game_time_ms<=game_time_ms+1'b1;
                    if(judge_flash_ms!=0)judge_flash_ms<=judge_flash_ms-1'b1;
                    for(i=0;i<4;i=i+1)begin
                        if(lane_timer[i]!=0)lane_timer[i]<=lane_timer[i]-1'b1;
                        if(press_timer[i]!=0)press_timer[i]<=press_timer[i]-1'b1;
                    end
                end
            end
            for(i=0;i<4;i=i+1)begin
                if(player_events[i])press_timer[i]<=60;
                if(p_hit[i] || g_hit[i])begin
                    head[i]<=head[i]+1'b1;lane_timer[i]<=180;
                    judge_lane<=i;judge_flash_ms<=180;
                    lane_judge[i]<=p_hit[i] ? 1:2;judge_type<=p_hit[i] ? 1:2;
                end else if(miss[i])begin
                    head[i]<=head[i]+1'b1;lane_timer[i]<=180;lane_judge[i]<=3;
                    judge_lane<=i;judge_flash_ms<=180;judge_type<=3;
                end
            end
            if(p_add!=0)perfect_count<=perfect_count+p_add;
            if(g_add!=0)good_count<=good_count+g_add;
            if(m_add!=0)begin miss_count<=miss_count+m_add;combo<=0;judge_type<=3;end
            else if(hit_add!=0)begin
                combo<=next_combo[COUNT_BITS-1:0];
            end
            if(!( |miss) && max_hit_reached)max_combo<=next_combo[COUNT_BITS-1:0];
        end
    end
endmodule
