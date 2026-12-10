// v007: five HC165s, H G B2 B1 B0 W2 W1 W0, M0 first.
// All logic stays on game_clk. CLK is an external shift output, not a
// fabric clock. Synchronize DATA, then sample after a stable half-period.
module m2v_piano_scan #(parameter HALF_CYCLES=250,FRAME_CYCLES=50000)(
    input wire clk,rst_n,serial_data,
    input wire [22:0] sample_position,
    output reg scan_clk,load_n,
    output reg [24:0] keys,
    output reg event_valid,output reg [6:0] event_note,
    output reg event_pressed,output reg [22:0] event_sample,
    output reg wiring_fault
);
    reg [1:0] release_reset,data_sync;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin release_reset<=0;data_sync<=3;end
        else begin release_reset<={release_reset[0],1'b1};data_sync<={data_sync[0],serial_data};end
    reg [15:0] timer;
    reg [2:0] state;
    reg [5:0] bit_index;
    reg [39:0] raw;
    reg [24:0] pending;
    reg [4:0] emit_index;
    reg [22:0] frame_sample;
    reg [1:0] debounce[0:24];
    integer k;
    function [5:0] wire_bit;
        input integer note;
        begin case(note)
            0:wire_bit=7;1:wire_bit=3;2:wire_bit=6;3:wire_bit=2;4:wire_bit=5;
            5:wire_bit=15;6:wire_bit=11;7:wire_bit=14;8:wire_bit=10;9:wire_bit=13;
            10:wire_bit=20;11:wire_bit=23;12:wire_bit=22;13:wire_bit=18;14:wire_bit=21;
            15:wire_bit=28;16:wire_bit=31;17:wire_bit=30;18:wire_bit=26;19:wire_bit=29;
            20:wire_bit=36;21:wire_bit=39;22:wire_bit=35;23:wire_bit=38;default:wire_bit=37;
        endcase end
    endfunction
    wire fixed_ok=(raw & 40'h07_0b_0b_13_13)==40'h07_0b_0b_13_13;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            state<=0;timer<=0;bit_index<=0;raw<=0;scan_clk<=0;load_n<=1;
            keys<=0;pending<=0;emit_index<=0;frame_sample<=0;
            event_valid<=0;event_note<=48;event_pressed<=0;event_sample<=0;wiring_fault<=0;
            for(k=0;k<25;k=k+1)debounce[k]<=0;
        end else if(release_reset[1])begin
            event_valid<=0;
            case(state)
                0:if(timer==FRAME_CYCLES-1)begin timer<=0;load_n<=0;state<=1;end else timer<=timer+1'b1;
                1:if(timer==HALF_CYCLES-1)begin timer<=0;load_n<=1;bit_index<=0;state<=2;end else timer<=timer+1'b1;
                2:if(timer==HALF_CYCLES-1)begin
                    timer<=0;raw[bit_index]<=data_sync[1];
                    if(bit_index==39)begin frame_sample<=sample_position;state<=4;end
                    else begin scan_clk<=1;state<=3;end
                end else timer<=timer+1'b1;
                3:if(timer==HALF_CYCLES-1)begin timer<=0;scan_clk<=0;bit_index<=bit_index+1'b1;state<=2;end else timer<=timer+1'b1;
                4:begin
                    wiring_fault<=!fixed_ok;pending<=0;emit_index<=0;
                    for(k=0;k<25;k=k+1)begin
                        if(!fixed_ok || !raw[wire_bit(k)]==keys[k])debounce[k]<=0;
                        else if(debounce[k]==2)begin
                            keys[k]<=!raw[wire_bit(k)];pending[k]<=1;debounce[k]<=0;
                        end else debounce[k]<=debounce[k]+1'b1;
                    end
                    state<=5;
                end
                5:begin
                    if(timer==3)begin
                        timer<=0;
                        if(pending[emit_index])begin
                            event_valid<=1;event_note<=7'd48+emit_index;event_pressed<=keys[emit_index];event_sample<=frame_sample;
                        end
                        if(emit_index==24)state<=0;else emit_index<=emit_index+1'b1;
                    end else timer<=timer+1'b1;
                end
                default:begin state<=0;scan_clk<=0;load_n<=1;timer<=0;end
            endcase
        end
endmodule
