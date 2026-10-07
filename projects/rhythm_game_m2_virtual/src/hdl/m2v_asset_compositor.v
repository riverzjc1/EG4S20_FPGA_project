// PC-baked scanline commands and bitmap masks; one path for all 20 songs.
// Output latency: four pixel clocks. Static labels never become RTL strings
// or per-song case trees. Only coherent game-state selection is live.
module m2v_asset_compositor #(parameter COUNT_BITS=11,EVENT_ENABLE=0,CLEAN_SELECT=0,SONG2_OP=0)(
    input wire pix_clk,pix_rst_n,snapshot_update,
    input wire [9:0] pixel_x,pixel_y,input wire [23:0] background_rgb,
    input wire [120:0] cues,input wire [2:0] ui_state,input wire selected_song,
    input wire [4:0] library_song,input wire [31:0] library_available,
    input wire [9:0] visual_state,
    input wire [COUNT_BITS-1:0] perfect_count,good_count,miss_count,combo,max_combo,
    input wire [3:0] note_active,input wire [1:0] judge_type,
    input wire [7:0] judge_flash_ms,input wire [31:0] spectrum,
    output reg [23:0] pixel_rgb
);
    `include "m2v_display_asset_ids.vh"
    (* rom_style="bram" *) reg [8:0] directory_rom[0:1023];
    (* rom_style="bram" *) reg [15:0] command_rom[0:1023];
    (* rom_style="bram" *) reg [9:0] mask_rows[0:2047];
    (* rom_style="bram" *) reg [31:0] mask_rom[0:1023];
    initial begin
        `include "ui_directory_init.vh"
        `include "ui_commands_init.vh"
        `include "ui_mask_rows_init.vh"
        `include "ui_masks_init.vh"
    end
    localparam [23:0] WHITE=24'he8faff,CYAN=24'h6ef5ff,GOLD=24'hffd055,
        PINK=24'hff728b,MUTED=24'h7e91b5,PANEL=24'h101a2d;
    wire [23:0] accent=selected_song ? 24'hffd978:24'h8bfce3;
    function [23:0] palette;
        input [3:0] index;
        begin case(index)
            1:palette=WHITE;2:palette=CYAN;3:palette=GOLD;4:palette=PINK;
            5:palette=MUTED;6:palette=accent;7:palette=PANEL;
            8:palette=24'hff648a;9:palette=24'hffb74d;
            10:palette=24'h5ce1e6;11:palette=24'haa8cff;default:palette=0;
        endcase end
    endfunction
    function [4:0] next_present;
        input [4:0] current;reg [4:0] candidate,wrapped;reg found;integer n;
        begin candidate=current;wrapped=current;found=0;
            for(n=20;n>=0;n=n-1)if(library_available[n])begin
                wrapped=n;if(n>current)begin candidate=n;found=1;end
            end
            next_present=found ? candidate:wrapped;
        end
    endfunction
    reg [4:0] page_right;
    function [15:0] decimal_digits;
        input [COUNT_BITS-1:0] value;reg [15:0] bcd;integer bitn,d;
        begin bcd=0;
            for(bitn=COUNT_BITS-1;bitn>=0;bitn=bitn-1)begin
                for(d=0;d<4;d=d+1)if(bcd[d*4+:4]>=5)bcd[d*4+:4]=bcd[d*4+:4]+3;
                bcd={bcd[14:0],value[bitn]};
            end
            decimal_digits=bcd;
        end
    endfunction
    reg [15:0] bcd_p,bcd_g,bcd_m,bcd_combo,bcd_max;
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)begin page_right<=1;bcd_p<=0;bcd_g<=0;bcd_m<=0;bcd_combo<=0;bcd_max<=0;end
        else if(snapshot_update)begin
            page_right<=next_present(library_song);
            bcd_p<=decimal_digits(perfect_count);bcd_g<=decimal_digits(good_count);
            bcd_m<=decimal_digits(miss_count);bcd_combo<=decimal_digits(combo);bcd_max<=decimal_digits(max_combo);
        end

    // Load a short command list during horizontal blank. A cold first line
    // has no commands before x=40, so the same loader can bootstrap at x=0.
    // Source snapshots commit during vertical blank; rebuild row zero then.
    reg end_seen,started;
    reg [8:0] target_y;
    reg [3:0] target_state;
    reg [2:0] fetch_state;
    reg [8:0] directory_q;
    reg [9:0] directory_address,cmd_address;
    reg [15:0] cmd_q;reg [31:0] cmd_build;reg [1:0] cmd_chunk;
    reg [3:0] count;
    reg [47:0] commands[0:11];
    integer clear_n;
    wire [3:0] scene=(ui_state==5 && note_active[0]) ? 4'd8:{1'b0,ui_state};
    wire begin_line=(!started || snapshot_update || (pixel_x==639 && !end_seen));
    wire visual_session=ui_state==3 || ui_state==4 || ui_state==6 || ui_state==7;
    wire op_session=SONG2_OP && library_song==1 && visual_session;
    wire op_play=op_session && (ui_state==3 || ui_state==4);
    wire [9:0] op_digit_x=pixel_x-10'd480;
    wire [9:0] wave_dx=pixel_x>=320 ? pixel_x-10'd320:10'd319-pixel_x;
    wire [9:0] wave_dy=pixel_y>=232 ? pixel_y-10'd232:10'd231-pixel_y;
    wire wave_window=EVENT_ENABLE && visual_session && visual_state[7] && wave_dx<128 && wave_dy<128;
    // The unused tail of the command BRAM holds PC-baked quarter-ring rows.
    // Commands use the read port only during hblank; wave pixels use it in IDLE.
    wire [9:0] shared_command_address=EVENT_ENABLE && fetch_state==0 ? {2'b11,visual_state[6:3],wave_dy[6:3]}:cmd_address;
    always @(posedge pix_clk)begin
        directory_q<=directory_rom[directory_address];
        cmd_q<=command_rom[shared_command_address];
    end
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)begin
            end_seen<=0;started<=0;target_y<=0;target_state<=0;fetch_state<=0;
            directory_address<=0;cmd_address<=0;count<=0;cmd_chunk<=0;cmd_build<=0;
            for(clear_n=0;clear_n<12;clear_n=clear_n+1)commands[clear_n]<=0;
        end else begin
            if(pixel_x!=639)end_seen<=0;
            if(begin_line)begin
                started<=1;if(pixel_x==639)end_seen<=1;
                target_y<=(!started || snapshot_update || pixel_y==479) ? 9'd0:pixel_y[8:0]+1'b1;
                target_state<=scene;fetch_state<=1;count<=0;cmd_chunk<=0;
                for(clear_n=0;clear_n<12;clear_n=clear_n+1)commands[clear_n]<=0;
            end else case(fetch_state)
                1:begin directory_address<={1'b0,target_y};fetch_state<=2;end
                2:fetch_state<=3;
                3:begin
                    directory_address<=10'd512+{target_state,6'd0}-{3'd0,target_state,3'd0}+{4'd0,directory_q[5:0]};
                    fetch_state<=4;
                end
                4:fetch_state<=5;
                5:begin cmd_address<={2'd0,directory_q[7:0]}+{1'b0,directory_q[7:0],1'b0};fetch_state<=6;end
                6:fetch_state<=7;
                7:begin
                    if(cmd_chunk!=2)begin
                        if(cmd_chunk==0)cmd_build[15:0]<=cmd_q;else cmd_build[31:16]<=cmd_q;
                        cmd_chunk<=cmd_chunk+1'b1;cmd_address<=cmd_address+1'b1;fetch_state<=6;
                    end else begin
                        commands[count]<={cmd_q,cmd_build};
                        if({cmd_q,cmd_build}==0 || count==11)fetch_state<=0;
                        else begin count<=count+1'b1;cmd_address<=cmd_address+1'b1;cmd_chunk<=0;fetch_state<=6;end
                    end
                end
                default:begin end
            endcase
        end

    wire music_visible;wire [23:0] music_rgb;
    wire [31:0] event_spectrum=EVENT_ENABLE && visual_session && visual_state[2:1]==2 ?
        {spectrum[31:16],{4{spectrum[19:16]}}}:spectrum;
    wire music_enabled=!op_session && !(EVENT_ENABLE && visual_session && visual_state[2:1]==1);
    m2v_music_assets music(
        .pix_clk(pix_clk),.rst_n(pix_rst_n),.snapshot_update(snapshot_update),
        .pixel_x(pixel_x),.pixel_y(pixel_y),.levels(event_spectrum),.ui_state(ui_state),
        .selected_song(selected_song),.visible(music_visible),.rgb(music_rgb));

    reg [23:0] base_rgb,text_color;
    reg text_valid,condition_ok,base_override;
    reg [5:0] sprite_id,arg,condition_code;
    reg [2:0] kind;
    reg [3:0] color_code,digit;
    reg [9:0] dx;
    reg [4:0] dy;
    reg [15:0] chosen_bcd;
    reg [4:0] song_id;
    reg [47:0] command,text_command,base_command;
    integer i;
    always @(*)begin
        base_rgb=(EVENT_ENABLE && visual_session && visual_state[0]) ? 24'd0:background_rgb;base_override=0;
        text_valid=0;text_color=WHITE;sprite_id=0;dx=0;dy=0;
        condition_ok=0;arg=0;condition_code=0;kind=0;color_code=0;
        digit=0;chosen_bcd=0;song_id=0;command=0;text_command=0;base_command=0;
        for(i=0;i<12;i=i+1)begin
            command=commands[i];kind=command[31:29];arg=command[37:32];
            color_code=command[41:38];condition_code=command[47:42];
            condition_ok=command!=0 && pixel_x>=command[9:0] && pixel_x<command[19:10];
            if(condition_code==1)condition_ok=condition_ok && note_active[0] && !(note_active[3:1]==1 || note_active[3:1]==2 || note_active[3:1]==4);
            if(CLEAN_SELECT && ui_state==2 && condition_code==1)condition_ok=0;
            if(condition_code==3)condition_ok=condition_ok && (cues[120] || cues[119:112]!=0);
            if(condition_ok)begin
                if(kind==0)base_command=command;
                else text_command=command;
            end
        end
        // Decode the winning instruction once; never duplicate selectors.
        if(base_command!=0)begin
            base_override=1;
            base_rgb=(base_command[47:42]==3 && cues[119:112]!=0) ? GOLD:palette(base_command[41:38]);
        end
        command=text_command;kind=command[31:29];arg=command[37:32];
        color_code=command[41:38];condition_code=command[47:42];
        if(command!=0)begin
            text_valid=1;sprite_id=arg;text_color=palette(color_code);
            if(EVENT_ENABLE && ui_state==2 && kind==1 &&
                ((arg==AS_START && !visual_state[8]) || (arg==AS_LISTEN_HINT && !visual_state[9])))text_color=MUTED;
            dx=pixel_x-command[9:0];dy=pixel_y-command[28:20];
                    case(kind)
                        2:begin
                            case(arg[5:3])
                                0:chosen_bcd=bcd_p;1:chosen_bcd=bcd_g;2:chosen_bcd=bcd_m;
                                3:chosen_bcd=bcd_combo;default:chosen_bcd=bcd_max;
                            endcase
                            case(arg[1:0])
                                0:begin digit=chosen_bcd[15:12];text_valid=digit!=0;end
                                1:begin digit=chosen_bcd[11:8];text_valid=chosen_bcd[15:8]!=0;end
                                2:begin digit=chosen_bcd[7:4];text_valid=chosen_bcd[15:4]!=0;end
                                3:digit=chosen_bcd[3:0];
                            endcase
                            sprite_id=(arg[2] ? 6'd10:6'd0)+digit;
                            if(condition_code==2 && cues[111:104]!=0)text_color=GOLD;
                        end
                        3:begin
                            song_id=arg[0] ? page_right:library_song;
                            text_color=library_available[song_id] ? WHITE:MUTED;
                            if(song_id==20)begin sprite_id=AS_CUSTOM;text_valid=dx<96;end
                            else if(dx<80)sprite_id=AS_SONG;
                            else begin
                                digit=dx<96 ? ((song_id+1)>=20 ? 4'd2:(song_id+1)>=10 ? 4'd1:4'd0):
                                    ((song_id+1)>=20 ? (song_id+1)-20:(song_id+1)>=10 ? (song_id+1)-10:song_id+1);
                                sprite_id={2'd0,digit};dx={6'd0,dx[3:0]};
                            end
                        end
                        4:begin
                            text_valid=judge_flash_ms!=0 && judge_type!=0;
                            sprite_id=judge_flash_ms>100 ? AS_JUDGE_1_1+judge_type-1'b1:AS_JUDGE_0_1+judge_type-1'b1;
                            text_color=judge_type==1 ? CYAN:judge_type==2 ? GOLD:PINK;
                        end
                        5:begin
                            text_valid=cues[120] || cues[119:112]!=0;
                            sprite_id=cues[120] ? AS_AUTO:AS_MANUAL;
                            if(cues[120])text_valid=text_valid && dx<96;
                            text_color=cues[120] ? CYAN:GOLD;
                        end
                        6:begin
                            text_valid=note_active[3:1]==1 || note_active[3:1]==2 || note_active[3:1]==4;
                            sprite_id=note_active[3:1]==4 ? AS_TF_FAIL:AS_TF_LOAD;
                            text_color=note_active[3:1]==4 ? PINK:GOLD;
                        end
                        7:begin
                            sprite_id=6'd11+arg[1:0];
                            text_color=(cues[40+arg[1:0]*8+:8]!=0 || cues[72+arg[1:0]*8+:8]!=0) ? PANEL:WHITE;
                        end
                        default:begin end
                    endcase
        end
        // The themed background already contains static HUD geometry and labels.
        // Reuse the same font port and BCD counters for its few live fields.
        if(op_session)begin
            base_rgb=background_rgb;base_override=1;text_valid=0;
            if(op_play && pixel_x>=480 && pixel_x<608 && pixel_y>=96 && pixel_y<128)begin
                case(op_digit_x[6:5])
                    0:begin digit=bcd_combo[15:12];text_valid=digit!=0;end
                    1:begin digit=bcd_combo[11:8];text_valid=bcd_combo[15:8]!=0;end
                    2:begin digit=bcd_combo[7:4];text_valid=bcd_combo[15:4]!=0;end
                    3:begin digit=bcd_combo[3:0];text_valid=1;end
                endcase
                sprite_id=6'd10+digit;text_color=WHITE;dx={5'd0,op_digit_x[4:0]};dy=pixel_y-10'd96;
            end
            if(op_play && pixel_x>=440 && pixel_x<632 && pixel_y>=164 && pixel_y<196)begin
                text_valid=judge_flash_ms!=0 && judge_type!=0;
                sprite_id=AS_JUDGE_0_1+judge_type-1'b1;text_color=judge_type==1 ? GOLD:judge_type==2 ? WHITE:PINK;
                dx=pixel_x-10'd440;dy=pixel_y-10'd164;
            end
            if(op_play && pixel_x>=472 && pixel_x<632 && pixel_y>=16 && pixel_y<48)begin
                text_valid=cues[120] || cues[119:112]!=0;sprite_id=cues[120] ? AS_AUTO:AS_MANUAL;
                dx=pixel_x-10'd472;dy=pixel_y-10'd16;text_color=GOLD;
                if(cues[120])text_valid=text_valid && dx<96;
            end
            if(ui_state==4 || ui_state==7)begin
                if(pixel_x>=224 && pixel_x<416 && pixel_y>=192 && pixel_y<256)base_rgb=PANEL;
                if(pixel_x>=272 && pixel_x<400 && pixel_y>=208 && pixel_y<240)begin
                    text_valid=1;sprite_id=AS_PAUSE;dx=pixel_x-10'd272;dy=pixel_y-10'd208;text_color=WHITE;
                end
            end
        end
    end

    // One lane overlay, selected by X; same live feedback for every song.
    wire [9:0] lane_x=pixel_x-10'd64;
    wire [1:0] lane_id=lane_x[8:7];wire [6:0] lx=lane_x[6:0];
    wire lane_window=pixel_x>=64 && pixel_x<576 && (ui_state==3 || ui_state==4);
    wire [7:0] cue=cues[lane_id*8+:8],timer=cues[40+lane_id*8+:8],press=cues[72+lane_id*8+:8];
    wire [1:0] typ=cues[32+lane_id*2+:2];
    wire [5:0] offset=6'd9+{2'b0,cue[3:0]}+{1'b0,cue[3:0],1'b0};
    wire [5:0] width=cue[3:0]<3 ? 6'd25:6'd31-{1'b0,cue[3:0],1'b0};
    wire [23:0] lane_color=palette(4'd8+lane_id);
    reg [23:0] charged;
    always @(*)case(lane_id)
        0:charged=24'h652c45;1:charged=24'h65502c;2:charged=24'h24565f;default:charged=24'h46375f;
    endcase
    (* rom_style="none" *) reg [7:0] m3_columns[0:127];
    (* rom_style="none" *) reg [7:0] m3_rows[0:127];
    initial begin
        `include "m3_columns_init.vh"
        `include "m3_rows_init.vh"
    end
    wire [7:0] xf=m3_columns[lx],yf=m3_rows[pixel_y[6:0]-7'd96];
    wire key_area=pixel_y>=352 && pixel_y<480;
    wire [8:0] op_note_y=9'd400-({3'd0,cue[3:0],2'b0}+{2'd0,cue[3:0],3'b0});
    wire [8:0] op_note_dy=pixel_y[8:0]-op_note_y;
    wire [7:0] op_note_x={1'b0,lx}+{4'd0,op_note_dy[3:0]};
    wire [3:0] op_level=spectrum[lane_id*4+:4];
    reg [23:0] live_rgb;reg live_override;
    always @(*)begin
        live_rgb=base_rgb;live_override=base_override;
        if(lane_window && key_area && !op_session)begin
            if(xf[0] && yf[0])begin
                if(cue[4] && yf[1] && (lx<39+width || lx>=89-width))begin live_rgb=charged;live_override=1;end
                if(press!=0)begin live_rgb=lane_color;live_override=1;end
                if(timer!=0)begin live_rgb=typ==1 ? WHITE:typ==2 ? 24'h89702b:24'h842f49;live_override=1;end
            end
            if(timer>80 && typ==1 && xf[1] && yf[2] && (xf[2] || yf[3]))begin live_rgb=CYAN;live_override=1;end
            if(timer>120 && (typ==1 || typ==2) && xf[3] && (typ==1 ? yf[4]:yf[5]))begin live_rgb=typ==1 ? WHITE:GOLD;live_override=1;end
            if(xf[4] && yf[6])begin live_rgb=MUTED;live_override=1;end
            if(cue[4] && yf[6])begin
                if(cue[5])begin if(xf[5])begin live_rgb=WHITE;live_override=1;end end
                else if((lx>=64-offset && lx<67-offset) || (lx>=61+offset && lx<64+offset) ||
                    (yf[7] && ((lx>=67-offset && lx<71-offset) || (lx>=57+offset && lx<61+offset))))begin live_rgb=lane_color;live_override=1;end
            end
        end
        if(op_session && pixel_x>=64 && pixel_x<576)begin
            if(op_play && cue[4] && op_note_dy<12 && op_note_x>=24 && op_note_x<116)begin
                live_rgb=(op_note_dy<2 || op_note_dy>=10 || op_note_x<26 || op_note_x>=114) ? WHITE:24'hffd384;live_override=1;
            end
            if(op_play && (press!=0 || timer!=0) && pixel_y>=407 && pixel_y<421 && lx>=12 && lx<116)begin
                live_rgb=timer!=0 && typ==3 ? PINK:GOLD;live_override=1;
            end
            // Preserve the live M4 levels as a restrained four-band bottom strip.
            if(pixel_y>=456 && pixel_y<472 && lx>=16 && lx<112 && (10'd472-pixel_y)<{6'd0,op_level})begin
                live_rgb=lane_color;live_override=1;
            end
        end
        if((ui_state==3 || ui_state==4) && judge_flash_ms>150 && (judge_type==1 || judge_type==3) &&
            (pixel_x<2 || pixel_x>=638 || pixel_y<2 || pixel_y>=478))begin live_rgb=judge_type==1 ? CYAN:PINK;live_override=1;end
    end
    reg [9:0] mask_base_q;reg [31:0] mask_q;
    reg [23:0] rgb0,rgb1,rgb2,color0,color1,color2;
    reg valid0,valid1;reg [4:0] bit0,bit1;reg [2:0] chunk0;
    reg override0,override1,override2,text_hit;
    reg wave_valid0,wave_hit1,wave_hit2;
    reg [3:0] wave_x0;
    always @(posedge pix_clk)begin
        mask_base_q<=mask_rows[{sprite_id,dy}];
        mask_q<=mask_rom[mask_base_q+chunk0];
    end
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)begin
            rgb0<=0;rgb1<=0;rgb2<=0;color0<=0;color1<=0;color2<=0;valid0<=0;valid1<=0;
            override0<=0;override1<=0;override2<=0;text_hit<=0;
            bit0<=0;bit1<=0;chunk0<=0;pixel_rgb<=0;
            wave_valid0<=0;wave_hit1<=0;wave_hit2<=0;wave_x0<=0;
        end else begin
            rgb0<=live_rgb;override0<=live_override;color0<=text_color;valid0<=text_valid;bit0<=dx[4:0];chunk0<=dx[7:5];
            rgb1<=rgb0;color1<=color0;valid1<=valid0;bit1<=bit0;
            override1<=override0;override2<=override1;rgb2<=rgb1;color2<=color1;text_hit<=valid1 && mask_q[bit1];
            wave_valid0<=wave_window && fetch_state==0;wave_x0<=wave_dx[6:3];
            wave_hit1<=wave_valid0 && cmd_q[8] && wave_x0>=cmd_q[3:0] && wave_x0<=cmd_q[7:4];wave_hit2<=wave_hit1;
            pixel_rgb<=text_hit ? color2:override2 ? rgb2:(music_visible && music_enabled) ? music_rgb:wave_hit2 ? CYAN:rgb2;
        end
endmodule
