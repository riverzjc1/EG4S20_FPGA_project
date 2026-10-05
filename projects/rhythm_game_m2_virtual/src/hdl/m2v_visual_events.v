// One shared, byte-wide event memory. Only SELECT loads; an accepted descriptor
// enables playback. Bytes use one ERAM9K instead of a poorly packed 128x64 ROM.
module m2v_visual_events(
    input wire clk,rst_n,load_busy,selected_ready,
    input wire event_write,input wire [9:0] event_address,input wire [7:0] event_data,event_count,
    input wire [2:0] ui_state,input wire [22:0] sample_position,
    output reg background_valid,output reg [2:0] background_id,
    output reg blackout,output reg [1:0] spectrum_mode,
    output wire [4:0] wave,
    output reg [7:0] executed_count
);
    reg [7:0] memory[0:1023];
    reg [9:0] read_address;
    reg [7:0] read_data;
    always @(posedge clk)begin
        if(event_write && load_busy)memory[event_address]<=event_data;
        read_data<=memory[read_address];
    end
    localparam FETCH=0,WAIT_READ=1,BYTE=2,DUE=3,END_EVENTS=4;
    reg [2:0] state;
    reg [2:0] byte_index;
    reg [7:0] index;
    reg [63:0] word;
    reg wave_active;
    reg [3:0] wave_phase;
    reg [22:0] wave_deadline;
    reg [12:0] wave_step;
    assign wave={wave_active,wave_phase};
    wire session=ui_state==3 || ui_state==4 || ui_state==6 || ui_state==7;
    wire running=ui_state==3 || ui_state==6;
    wire applies=ui_state==6 ? word[41]:word[40];
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            state<=FETCH;byte_index<=0;index<=0;word<=0;read_address<=0;
            background_valid<=0;background_id<=0;blackout<=0;spectrum_mode<=0;executed_count<=0;
            wave_active<=0;wave_phase<=0;wave_deadline<=0;wave_step<=0;
        end else if(!session || load_busy || !selected_ready)begin
            state<=FETCH;byte_index<=0;index<=0;word<=0;read_address<=0;
            background_valid<=0;background_id<=0;blackout<=0;spectrum_mode<=0;executed_count<=0;
            wave_active<=0;wave_phase<=0;wave_deadline<=0;wave_step<=0;
        end else if(running)begin
            if(wave_active && sample_position>=wave_deadline)begin
                if(wave_phase==15)wave_active<=0;
                else begin wave_phase<=wave_phase+1'b1;wave_deadline<=wave_deadline+wave_step;end
            end
            case(state)
                FETCH:if(index>=event_count)state<=END_EVENTS;
                    else begin read_address<={index[6:0],3'd0};byte_index<=0;state<=WAIT_READ;end
                WAIT_READ:state<=BYTE;
                BYTE:begin
                    word<={read_data,word[63:8]};
                    if(byte_index==7)state<=DUE;
                    else begin byte_index<=byte_index+1'b1;read_address<=read_address+1'b1;state<=WAIT_READ;end
                end
                DUE:if({9'd0,sample_position}>=word[31:0])begin
                    if(applies)case(word[39:32])
                        1:begin background_valid<=1;background_id<=word[50:48];end
                        2:blackout<=word[48];
                        3:spectrum_mode<=word[49:48];
                        4:begin
                            wave_active<=1;wave_phase<=0;
                            wave_step<={2'd0,word[58:48]}+{1'd0,word[58:48],1'b0};
                            wave_deadline<=sample_position+({12'd0,word[58:48]}+{11'd0,word[58:48],1'b0});
                        end
                        default:begin end
                    endcase
                    index<=index+1'b1;executed_count<=executed_count+1'b1;state<=FETCH;
                end
                END_EVENTS:begin end
                default:state<=FETCH;
            endcase
        end
endmodule
