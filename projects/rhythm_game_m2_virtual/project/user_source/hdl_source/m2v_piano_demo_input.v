// One-key temporary piano and Auto share the real scan -> judge -> sound path.
// KEY4 plays the current score chord once; subsequent presses audition C3..C5.
// Events are paced for the existing two-word BRAM queue, preserving one
// onset timestamp. Four chord voices start within a few microseconds.
module m2v_piano_demo_input #(parameter MANUAL_SAMPLES=5760,WINDOW=7200)(
    input wire clk,rst_n,session,enable,auto_mode,key4_rise,
    input wire [22:0] sample_position,
    input wire [24:0] target_notes,
    input wire [22:0] target_onset,target_duration,
    input wire target_ready,input wire [7:0] group_token,
    input wire physical_valid,input wire [6:0] physical_note,
    input wire physical_pressed,input wire [22:0] physical_sample,
    output reg key_valid,output reg [6:0] key_note,
    output reg key_pressed,output reg [22:0] key_sample
);
    localparam IDLE=0,RELEASE=1,PRESS=2,HOLD=3;
    reg [1:0] state;
    reg [4:0] index,audition;
    reg [24:0] pending,held;
    reg [22:0] on_sample,off_sample;
    reg [23:0] release_at;
    reg consumed;
    reg [7:0] consumed_group;
    reg [2:0] cooldown;
    reg physical_pending;
    reg [30:0] physical_event;
    wire fresh_target=target_ready && (!consumed || consumed_group!=group_token);
    wire auto_trigger=auto_mode && fresh_target && sample_position>=target_onset;
    wire trigger=key4_rise || auto_trigger;
    wire use_target=fresh_target;
    wire signed [23:0] trigger_delta=$signed({1'b0,sample_position})-$signed({1'b0,target_onset});
    wire accepted_timing=trigger_delta>=-WINDOW && trigger_delta<=WINDOW;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            state<=IDLE;index<=0;audition<=0;pending<=0;held<=0;
            on_sample<=0;off_sample<=0;release_at<=0;consumed<=0;consumed_group<=0;
            cooldown<=0;physical_pending<=0;physical_event<=0;
            key_valid<=0;key_note<=48;key_pressed<=0;key_sample<=0;
        end else begin
            key_valid<=0;
            if(cooldown!=0)cooldown<=cooldown-1'b1;
            if(!session)begin
                state<=IDLE;index<=0;audition<=0;pending<=0;held<=0;
                consumed<=0;consumed_group<=0;
                cooldown<=0;physical_pending<=0;
            end else if(!enable)begin
                // Sound is muted and the engine queue cleared by their enable.
                // Keep consumed_group so resume does not score a chord twice.
                state<=IDLE;index<=0;pending<=0;held<=0;
                cooldown<=0;physical_pending<=0;
            end else begin
                // The HC165 scanner is slower than this five-clock service
                // interval. Retain an event arriving during generated notes.
                if(cooldown==0 && physical_pending)begin
                    key_valid<=1;key_note<=physical_event[6:0];
                    key_pressed<=physical_event[7];key_sample<=physical_event[30:8];
                    physical_pending<=0;cooldown<=4;
                end else if(cooldown==0)begin
                    case(state)
                        RELEASE:begin
                            if(held[index])begin
                                key_valid<=1;key_note<=7'd48+index;
                                key_pressed<=0;key_sample<=off_sample;held[index]<=0;
                                cooldown<=4;
                            end
                            if(index==24)begin index<=0;state<=pending!=0 ? PRESS:IDLE;end
                            else index<=index+1'b1;
                        end
                        PRESS:begin
                            if(pending[index])begin
                                key_valid<=1;key_note<=7'd48+index;
                                key_pressed<=1;key_sample<=on_sample;held[index]<=1;
                                cooldown<=4;
                            end
                            if(index==24)begin index<=0;state<=HOLD;end
                            else index<=index+1'b1;
                        end
                        HOLD:if({1'b0,sample_position}>=release_at)begin
                            state<=RELEASE;index<=0;pending<=0;off_sample<=sample_position;
                        end
                        default:begin end
                    endcase
                end
                if(physical_valid)begin
                    physical_pending<=1;
                    physical_event<={physical_sample,physical_pressed,physical_note};
                end
                if(trigger)begin
                    pending<=use_target ? target_notes:(25'd1<<audition);
                    on_sample<=auto_trigger && !key4_rise ? target_onset:sample_position;
                    off_sample<=sample_position;
                    release_at<=auto_trigger && !key4_rise ?
                        {1'b0,target_onset}+{1'b0,target_duration}:
                        {1'b0,sample_position}+MANUAL_SAMPLES;
                    state<=RELEASE;index<=0;
                    if(use_target)begin
                        if((auto_trigger && !key4_rise) || accepted_timing)begin consumed<=1;consumed_group<=group_token;end
                    end
                    else audition<=audition==24 ? 0:audition+1'b1;
                end
            end
        end
endmodule
