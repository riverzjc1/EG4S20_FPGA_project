`include "m2v_piano_samples.vh"
// Piano: real grand-piano multisamples; ordinary four-key tones stay unchanged.
module m2v_piano_sound(
    input wire clk,rst_n,enable,sample_tick,
    input wire key_valid,input wire [6:0] key_note,input wire key_pressed,
    input wire piano_mode,input wire [3:0] lane_rise,
    output wire signed [23:0] pcm
);
    reg [3:0] active;
    reg [19:0] phase[0:3];
    reg [12:0] remaining[0:3];
    integer v;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            active<=0;
            for(v=0;v<4;v=v+1)begin phase[v]<=20'h40000;remaining[v]<=0;end
        end else if(!enable || piano_mode)active<=0;
        else for(v=0;v<4;v=v+1)begin
            if(sample_tick && active[v])begin
                phase[v]<=phase[v]+(v==0 ? 14'd5715:v==1 ? 14'd7201:v==2 ? 14'd8563:14'd11431);
                remaining[v]<=remaining[v]-1'b1;
                if(remaining[v]==1)active[v]<=0;
            end
            if(lane_rise[v])begin active[v]<=1;phase[v]<=20'h40000;remaining[v]<=13'd5760;end
        end
    wire signed [11:0] voice[0:3];
    genvar g;
    generate for(g=0;g<4;g=g+1)begin : voices
        wire [10:0] triangle=phase[g][19] ? ~phase[g][18:8]:phase[g][18:8];
        assign voice[g]=active[g] ? $signed({1'b0,triangle})-12'sd1024:12'sd0;
    end endgenerate
    wire signed [13:0] sum=$signed({{2{voice[0][11]}},voice[0]})+$signed({{2{voice[1][11]}},voice[1]})+
        $signed({{2{voice[2][11]}},voice[2]})+$signed({{2{voice[3][11]}},voice[3]});
    wire signed [23:0] sampled_pcm;
    m2v_sampled_piano piano(.clk(clk),.rst_n(rst_n),.enable(enable && piano_mode),.sample_tick(sample_tick),
        .key_valid(key_valid),.key_note(key_note),.key_pressed(key_pressed),.pcm(sampled_pcm));
    assign pcm=!enable ? 24'sd0:piano_mode ? sampled_pcm:{sum[13],sum,9'd0};
endmodule

// Four voices share one pipelined interpolator, completing in 33 clocks/frame.
// Twelve dedicated BRAM32K blocks leave the nearly full BRAM9K array alone.
// Alexander Holm, Salamander Grand Piano v3, CC BY 3.0. Attribution and source
// hashes: board/piano-samples-manifest.json and piano-samples-LICENSE.txt.
module m2v_sampled_piano(
    input wire clk,rst_n,enable,sample_tick,
    input wire key_valid,input wire [6:0] key_note,input wire key_pressed,
    output wire signed [23:0] pcm
);
    `include "m2v_piano_samples_init.vh"
    reg [3:0] active,releasing,looped;
    reg [6:0] note[0:3];
    reg [1:0] root[0:3];
    reg [25:0] position[0:3];
    reg [12:0] step[0:3];
    reg [14:0] envelope[0:3];
    reg [5:0] envelope_clock;
    function [12:0] loop_start;
        input [1:0] r;
        begin case(r)
            0:loop_start=`PIANO_LOOP_0;
            1:loop_start=`PIANO_LOOP_1;
            default:loop_start=`PIANO_LOOP_2;
        endcase end
    endfunction
    function [12:0] pitch_step;
        input [6:0] p;
        begin case(p)
            7'd48: pitch_step=13'd2048;
            7'd49: pitch_step=13'd2170;
            7'd50: pitch_step=13'd2299;
            7'd51: pitch_step=13'd2435;
            7'd52: pitch_step=13'd2580;
            7'd53: pitch_step=13'd2734;
            7'd54: pitch_step=13'd1448;
            7'd55: pitch_step=13'd1534;
            7'd56: pitch_step=13'd1625;
            7'd57: pitch_step=13'd1722;
            7'd58: pitch_step=13'd1825;
            7'd59: pitch_step=13'd1933;
            7'd60: pitch_step=13'd2048;
            7'd61: pitch_step=13'd2170;
            7'd62: pitch_step=13'd2299;
            7'd63: pitch_step=13'd2435;
            7'd64: pitch_step=13'd2580;
            7'd65: pitch_step=13'd2734;
            7'd66: pitch_step=13'd1448;
            7'd67: pitch_step=13'd1534;
            7'd68: pitch_step=13'd1625;
            7'd69: pitch_step=13'd1722;
            7'd70: pitch_step=13'd1825;
            7'd71: pitch_step=13'd1933;
            7'd72: pitch_step=13'd2048;
            default:pitch_step=0;
        endcase end
    endfunction
    reg found,free_found;reg [1:0] slot;
    integer n;
    always @(*)begin
        found=0;free_found=0;slot=0;
        for(n=3;n>=0;n=n-1)begin
            if(!active[n] || releasing[n])begin free_found=1;slot=n;end
            if(active[n] && !releasing[n] && note[n]==key_note)found=1;
        end
    end
    wire allocate=key_valid && key_pressed && key_note>=48 && key_note<=72 && !found && free_found;
    wire [25:0] next_position[0:3];
    wire [14:0] decay_step[0:3];
    genvar k;
    generate for(k=0;k<4;k=k+1)begin : cursors
        assign next_position[k]=position[k]+step[k];
        // Select the decay rate before one subtractor, rather than using
        // separate 15-bit held/released subtractors for every voice.
        assign decay_step[k]=(releasing[k] ? (envelope[k]>>5):(envelope[k]>>8))+15'd1;
    end endgenerate
    integer v;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            active<=0;releasing<=0;looped<=0;envelope_clock<=0;
            for(v=0;v<4;v=v+1)begin note[v]<=0;root[v]<=0;position[v]<=0;step[v]<=0;envelope[v]<=0;end
        end else if(!enable)begin active<=0;releasing<=0;looped<=0;end
        else begin
            if(sample_tick)envelope_clock<=envelope_clock+1'b1;
            for(v=0;v<4;v=v+1)begin
                if(sample_tick && active[v])begin
                    if(next_position[v]>=26'd33550336)begin
                        // Every pitch step is below one source sample. The
                        // first wrapped index is exactly 8191; keep its fraction
                        // and select the loop start instead of subtracting 26 bits.
                        position[v]<={1'b0,loop_start(root[v]),next_position[v][11:0]};looped[v]<=1;
                    end else position[v]<=next_position[v];
                    if((releasing[v] && envelope_clock[4:0]==0) ||
                       (!releasing[v] && looped[v] && envelope_clock==0))begin
                        if(envelope[v]<=(releasing[v] ? 15'd32:15'd1))begin envelope[v]<=0;active[v]<=0;end
                        else envelope[v]<=envelope[v]-decay_step[v];
                    end
                end
                if(key_valid && !key_pressed && note[v]==key_note)releasing[v]<=1;
            end
            if(allocate)begin
                active[slot]<=1;releasing[slot]<=0;looped[slot]<=0;note[slot]<=key_note;
                root[slot]<=key_note<54 ? 0:key_note<66 ? 1:2;
                position[slot]<=0;step[slot]<=pitch_step(key_note);envelope[slot]<=15'd32767;
            end
        end

    reg [14:0] address_a,address_b;
    reg [3:0] state;
    wire [15:0] q_a[0:11],q_b[0:11];
    genvar b;
    generate for(b=0;b<12;b=b+1)begin : sample_banks
        m2v_bram32k #(.INIT_BITS(piano_bank_init(b))) rom(
            .clk_a(clk),.en_a(state==2 && address_a[14:11]==b),.write_a(1'b0),.address_a(address_a[10:0]),.data_a(16'd0),.q_a(q_a[b]),
            .clk_b(clk),.en_b(state==2 && address_b[14:11]==b),.write_b(1'b0),.address_b(address_b[10:0]),.data_b(16'd0),.q_b(q_b[b]));
    end endgenerate
    reg [1:0] render_voice;
    reg [11:0] fraction;
    reg [14:0] gain;
    reg signed [15:0] sample_a;
    reg signed [16:0] difference,interpolated;
    reg signed [29:0] interpolation_product;
    reg signed [32:0] gain_product;
    reg signed [18:0] accumulator,output_sum;
    wire signed [15:0] selected_a=q_a[address_a[14:11]];
    wire signed [15:0] selected_b=q_b[address_b[14:11]];
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            state<=0;render_voice<=0;address_a<=0;address_b<=0;fraction<=0;gain<=0;
            sample_a<=0;difference<=0;interpolated<=0;interpolation_product<=0;
            gain_product<=0;accumulator<=0;output_sum<=0;
        end else if(!enable)begin state<=0;accumulator<=0;output_sum<=0;end
        else case(state)
            0:if(sample_tick)begin render_voice<=0;accumulator<=0;state<=1;end
            1:begin
                address_a<={root[render_voice],position[render_voice][24:12]};
                address_b<={root[render_voice],position[render_voice][24:12]}+1'b1;
                fraction<=position[render_voice][11:0];
                gain<=active[render_voice] ? envelope[render_voice]:15'd0;state<=2;
            end
            2:state<=3;
            3:begin sample_a<=selected_a;difference<=$signed({selected_b[15],selected_b})-$signed({selected_a[15],selected_a});state<=4;end
            4:begin interpolation_product<=difference*$signed({1'b0,fraction});state<=5;end
            5:begin interpolated<=sample_a+(interpolation_product>>>12);state<=6;end
            6:begin gain_product<=interpolated*$signed({1'b0,gain});state<=7;end
            7:begin accumulator<=accumulator+(gain_product>>>15);state<=8;end
            8:if(render_voice==3)begin output_sum<=accumulator;state<=0;end
              else begin render_voice<=render_voice+1'b1;state<=1;end
            default:state<=0;
        endcase
    assign pcm=enable ? {output_sum[18],output_sum,4'd0}:24'sd0;
endmodule
