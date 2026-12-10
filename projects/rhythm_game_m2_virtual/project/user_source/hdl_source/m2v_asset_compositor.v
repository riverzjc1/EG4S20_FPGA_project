// PC-baked scanline commands and bitmap masks; one path for all 20 songs.
// Output latency: four pixel clocks. Static labels never become RTL strings
// or per-song case trees. Only coherent game-state selection is live.
module m2v_asset_compositor #(parameter COUNT_BITS=11,EVENT_ENABLE=0,CLEAN_SELECT=0,SONG2_OP=0,SONG2_HERO=0,PIANO_ENABLE=0,MODE_MENU=0)(
    input wire pix_clk,pix_rst_n,snapshot_update,
    input wire [9:0] pixel_x,pixel_y,input wire [23:0] background_rgb,
    input wire [120:0] cues,input wire [2:0] ui_state,input wire selected_song,
    input wire [4:0] library_song,input wire [31:0] library_available,
    input wire [(PIANO_ENABLE ? 11:10)-1:0] visual_state,
    input wire [COUNT_BITS-1:0] perfect_count,good_count,miss_count,combo,max_combo,
    input wire [3:0] note_active,input wire [1:0] judge_type,
    input wire [7:0] judge_flash_ms,input wire [31:0] spectrum,
    output wire [23:0] pixel_rgb
);
    `include "m2v_display_asset_ids.vh"
    localparam [5:0] PIANO_LABEL=52;
    // In ordinary charts cues[120] is AUTO, so it is not a Piano flag alone.
    // A valid Piano-only package has capability 4 (the two legacy bits are 0).
    wire piano_selection=!MODE_MENU && PIANO_ENABLE && ui_state==2 && cues[120] &&
        visual_state[9:8]==0 && library_available[library_song];
    wire piano_session;
    generate if(PIANO_ENABLE)assign piano_session=visual_state[10];else assign piano_session=0;endgenerate
    reg [15:0] bcd_p,bcd_g,bcd_m,bcd_combo,bcd_max;
    reg [23:0] scene_rgb;
    wire tf_entry_loading=MODE_MENU && ui_state==0;
    wire tf_menu_page=tf_entry_loading || (MODE_MENU && cues[7] && (ui_state==1 || ui_state==2));
    wire tf_result_page=MODE_MENU && ui_state==5 && !piano_session && !note_active[0];
    wire tf_piano_page=MODE_MENU && piano_session && cues[45];
    wire tf_menu_active=tf_menu_page || tf_piano_page || tf_result_page;
    wire [23:0] tf_menu_base,tf_menu_color;
    wire tf_menu_text;
    wire [6:0] tf_menu_sprite;
    wire [9:0] tf_menu_dx;
    wire [4:0] tf_menu_dy;
    generate if(MODE_MENU)begin : mode_menu_graphics
        m2v_tf_menu_overlay menu(.x(pixel_x),.y(pixel_y),.background_rgb(background_rgb),
            .menu(tf_menu_page || tf_result_page),.piano(tf_piano_page),.asset_ready(tf_result_page || (!tf_entry_loading && (tf_piano_page ? !cues[44]:cues[8]))),
            .ui_state(ui_state),.mode(cues[1:0]),.cursor(cues[4:2]),.page(cues[6:5]),
            .brightness_setting(cues[10:9]),.volume_setting(cues[13:11]),.background_scale({cues[19],cues[14]}),
            .pause_menu(cues[15]),.settings_home(cues[20]),.key_volume_setting(cues[18:16]),
            .song(library_song),.available(library_available[library_song]),.busy(note_active[3:1]==1),
            .auto_mode(cues[120]),.bcd_p(bcd_p),.bcd_g(bcd_g),.bcd_m(bcd_m),.bcd_combo(bcd_combo),.bcd_max(bcd_max),
            .base_rgb(tf_menu_base),.glyph_color(tf_menu_color),.glyph_valid(tf_menu_text),
            .glyph_id(tf_menu_sprite),.glyph_dx(tf_menu_dx),.glyph_dy(tf_menu_dy));
    end else begin
        assign tf_menu_base=0;assign tf_menu_color=0;assign tf_menu_text=0;
        assign tf_menu_sprite=0;assign tf_menu_dx=0;assign tf_menu_dy=0;
    end endgenerate
    assign pixel_rgb=scene_rgb;
    (* rom_style="bram" *) reg [8:0] directory_rom[0:1023];
    (* rom_style="bram" *) reg [15:0] command_rom[0:1023];
    (* rom_style="bram" *) reg [10:0] mask_rows[0:4095];
    (* rom_style="bram" *) reg [31:0] mask_rom[0:2047];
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
    // One iterative decimal converter instead of five combinational trees.
    // All 5 values settle in <=5*(COUNT_BITS+1) pixel clocks in vblank.
    reg [COUNT_BITS-1:0] number_values[0:4],number_shift;
    reg [15:0] bcd_work;
    reg [2:0] number_slot;
    reg [$clog2(COUNT_BITS+1)-1:0] number_bit;
    reg number_busy;
    reg [15:0] bcd_step;
    integer decimal_n;
    always @(*)begin
        bcd_step=bcd_work;
        for(decimal_n=0;decimal_n<4;decimal_n=decimal_n+1)
            if(bcd_step[decimal_n*4+:4]>=5)bcd_step[decimal_n*4+:4]=bcd_step[decimal_n*4+:4]+3;
        bcd_step={bcd_step[14:0],number_shift[COUNT_BITS-1]};
    end
    integer decimal_reset;
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)begin
            page_right<=1;bcd_p<=0;bcd_g<=0;bcd_m<=0;bcd_combo<=0;bcd_max<=0;
            bcd_work<=0;number_shift<=0;number_slot<=0;number_bit<=0;number_busy<=0;
            for(decimal_reset=0;decimal_reset<5;decimal_reset=decimal_reset+1)number_values[decimal_reset]<=0;
        end
        else if(snapshot_update)begin
            page_right<=MODE_MENU ? 5'd0:next_present(library_song);
            number_values[0]<=perfect_count;number_values[1]<=good_count;number_values[2]<=miss_count;
            number_values[3]<=combo;number_values[4]<=max_combo;
            number_shift<=perfect_count;bcd_work<=0;number_slot<=0;number_bit<=0;number_busy<=1;
        end else if(number_busy)begin
            if(number_bit==COUNT_BITS)begin
                case(number_slot)
                    0:bcd_p<=bcd_work;1:bcd_g<=bcd_work;2:bcd_m<=bcd_work;3:bcd_combo<=bcd_work;default:bcd_max<=bcd_work;
                endcase
                bcd_work<=0;number_bit<=0;
                if(number_slot==4)number_busy<=0;
                else begin number_slot<=number_slot+1'b1;number_shift<=number_values[number_slot+1'b1];end
            end else begin
                bcd_work<=bcd_step;number_shift<=number_shift<<1;number_bit<=number_bit+1'b1;
            end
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
    wire op_session=SONG2_OP && !piano_session && library_song==1 && visual_session;
    wire op_play=op_session && (ui_state==3 || ui_state==4);
    wire sword_hit;wire [23:0] sword_rgb;
    generate if(SONG2_HERO)begin : hero_light
        m2v_song02_sword sword(.clk(pix_clk),.rst_n(pix_rst_n),.enable(op_session && (!op_play || pixel_y>=48)),
            .frame_start(snapshot_update),.mode(visual_state[2:1]),.x(pixel_x),.y(pixel_y),.levels(spectrum),
            .background(background_rgb),.hit(sword_hit),.rgb(sword_rgb));
    end else begin assign sword_hit=0;assign sword_rgb=0;end endgenerate
    wire [9:0] op_digit_x=pixel_x-10'd480;
    wire [9:0] wave_dx=pixel_x>=320 ? pixel_x-10'd320:10'd319-pixel_x;
    wire [9:0] wave_dy=pixel_y>=232 ? pixel_y-10'd232:10'd231-pixel_y;
    wire wave_window=EVENT_ENABLE && !piano_session && visual_session && visual_state[7] && wave_dx<128 && wave_dy<128;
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
    wire music_enabled=!piano_session && !piano_selection && !op_session && !(EVENT_ENABLE && visual_session && visual_state[2:1]==1);
    m2v_music_assets #(.INTRO_VISUAL(!MODE_MENU)) music(
        .pix_clk(pix_clk),.rst_n(pix_rst_n),.snapshot_update(snapshot_update),
        .pixel_x(pixel_x),.pixel_y(pixel_y),.levels(event_spectrum),.ui_state(ui_state),
        .selected_song(selected_song),.visible(music_visible),.rgb(music_rgb));

    reg [23:0] base_rgb,text_color;
    reg text_valid,condition_ok,base_override;
    reg [6:0] sprite_id;
    reg [5:0] arg,condition_code;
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
                            song_id=(!MODE_MENU && arg[0]) ? page_right:library_song;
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
            base_rgb=background_rgb;base_override=!SONG2_HERO;text_valid=0;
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
                if(pixel_x>=224 && pixel_x<416 && pixel_y>=192 && pixel_y<256)begin base_rgb=PANEL;base_override=1;end
                if(pixel_x>=272 && pixel_x<400 && pixel_y>=208 && pixel_y<240)begin
                    text_valid=1;sprite_id=AS_PAUSE;dx=pixel_x-10'd272;dy=pixel_y-10'd208;text_color=WHITE;
                end
            end
        end
        if(piano_selection)begin
            // SELECT already preloads the TF score page. Its printed GUIDE /
            // PRACTICE instructions replace the generic song-card overlays.
            base_rgb=background_rgb;base_override=1;text_valid=0;text_color=PANEL;
            if(pixel_y>=16 && pixel_y<40 && pixel_x>=488 && pixel_x<568)begin
                text_valid=1;sprite_id=PIANO_LABEL;dx=pixel_x-488;dy=pixel_y-16;
            end
            if(pixel_y>=456 && pixel_y<480)begin
                if(pixel_x>=64 && pixel_x<208)begin
                    text_valid=1;sprite_id=AS_PREV;dx=pixel_x-64;dy=pixel_y-456;
                end else if(pixel_x>=432 && pixel_x<576)begin
                    text_valid=1;sprite_id=AS_NEXT;dx=pixel_x-432;dy=pixel_y-456;
                end
            end
        end
        if(piano_session)begin
            base_rgb=background_rgb;base_override=1;text_valid=0;text_color=PANEL;
            // The score BMP provides labels; the existing shared BCD/font port
            // supplies all live counters, including Result, with four-clock latency.
            if(!MODE_MENU && pixel_y>=432 && pixel_y<456 && pixel_x>=16 && pixel_x<608)begin
                if(pixel_x<128)begin chosen_bcd=bcd_p;dx=pixel_x-16;end
                else if(pixel_x<256)begin chosen_bcd=bcd_g;dx=pixel_x-144;end
                else if(pixel_x<384)begin chosen_bcd=bcd_m;dx=pixel_x-272;end
                else if(pixel_x<512)begin chosen_bcd=bcd_combo;dx=pixel_x-400;end
                else begin chosen_bcd=bcd_max;dx=pixel_x-528;end
                if(dx<64)begin
                    text_valid=1;
                    case(dx[5:4])0:digit=chosen_bcd[15:12];1:digit=chosen_bcd[11:8];2:digit=chosen_bcd[7:4];default:digit=chosen_bcd[3:0];endcase
                    sprite_id={2'd0,digit};dx={6'd0,dx[3:0]};dy=pixel_y-432;
                end
            end
            if(!MODE_MENU && ui_state==5 && pixel_y>=16 && pixel_y<48 && pixel_x>=248 && pixel_x<392)begin
                text_valid=1;sprite_id=AS_RESULT;dx=pixel_x-248;dy=pixel_y-16;text_color=PANEL;
            end
            if(!MODE_MENU && ui_state==4 && pixel_x>=488 && pixel_x<608 && pixel_y>=16 && pixel_y<48)begin
                text_valid=1;sprite_id=AS_PAUSE;dx=pixel_x-488;dy=pixel_y-16;text_color=PINK;
            end
        end
        if(tf_menu_active)begin
            base_rgb=tf_menu_base;base_override=1;text_valid=tf_menu_text;text_color=tf_menu_color;
            sprite_id=tf_menu_sprite;dx=tf_menu_dx;dy=tf_menu_dy;
        end
    end

    // One lane overlay, selected by X; same live feedback for every song.
    wire [9:0] lane_x=pixel_x-10'd64;
    wire [1:0] lane_id=lane_x[8:7];wire [6:0] lx=lane_x[6:0];
    wire lane_window=!piano_session && pixel_x>=64 && pixel_x<576 && (ui_state==3 || ui_state==4);
    wire [9:0] piano_x=cues[115:106];
    wire [9:0] measure_left=10'd64+{cues[97:96],7'd0}+{5'd0,cues[97:96],3'd0};
    wire [9:0] measure_right=measure_left+10'd140;
    wire [9:0] feedback_left={cues[119:116],6'd0}+{2'd0,cues[119:116],4'd0}-10'd64;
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
        if(!MODE_MENU && piano_session && (ui_state==3 || ui_state==4))begin
            if(pixel_x>=measure_left && pixel_x<measure_right &&
                (pixel_y==84 || pixel_y==288))begin live_rgb=24'h297cbb;live_override=1;end
            if(pixel_x>=piano_x && pixel_x<piano_x+2 && pixel_y>=88 && pixel_y<280)begin live_rgb=24'h267fa8;live_override=1;end
            if(pixel_x+8>=piano_x && pixel_x<piano_x+10 && pixel_y>=cues[105:98]-8 && pixel_y<cues[105:98]+10 &&
                (pixel_x+8==piano_x || pixel_x==piano_x+9 || pixel_y==cues[105:98]-8 || pixel_y==cues[105:98]+9))begin
                live_rgb=cues[95:71]==cues[70:46] ? 24'h298451:24'hd6a400;live_override=1;
            end
            if(!MODE_MENU && cues[119:116]!=0 && pixel_x>=feedback_left && pixel_x<feedback_left+72 && (pixel_y==362 || pixel_y==390))begin
                live_rgb=cues[119:116]==1 ? 24'h298451:24'hcb405b;live_override=1;
            end
        end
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
            if(!(SONG2_HERO && op_session) && pixel_y>=456 && pixel_y<472 && lx>=16 && lx<112 && (10'd472-pixel_y)<{6'd0,op_level})begin
                live_rgb=lane_color;live_override=1;
            end
        end
        if((ui_state==3 || ui_state==4) && judge_flash_ms>150 && (judge_type==1 || judge_type==3) &&
            (pixel_x<2 || pixel_x>=638 || pixel_y<2 || pixel_y>=478))begin live_rgb=judge_type==1 ? CYAN:PINK;live_override=1;end
    end
    reg [10:0] mask_base_q;reg [31:0] mask_q;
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
            bit0<=0;bit1<=0;chunk0<=0;scene_rgb<=0;
            wave_valid0<=0;wave_hit1<=0;wave_hit2<=0;wave_x0<=0;
        end else begin
            rgb0<=live_rgb;override0<=live_override;color0<=text_color;valid0<=text_valid;bit0<=dx[4:0];chunk0<=dx[7:5];
            rgb1<=rgb0;color1<=color0;valid1<=valid0;bit1<=bit0;
            override1<=override0;override2<=override1;rgb2<=rgb1;color2<=color1;text_hit<=valid1 && mask_q[bit1];
            wave_valid0<=wave_window && fetch_state==0;wave_x0<=wave_dx[6:3];
            wave_hit1<=wave_valid0 && cmd_q[8] && wave_x0>=cmd_q[3:0] && wave_x0<=cmd_q[7:4];wave_hit2<=wave_hit1;
            scene_rgb<=text_hit ? color2:override2 ? rgb2:sword_hit ? sword_rgb:(music_visible && music_enabled) ? music_rgb:wave_hit2 ? CYAN:rgb2;
        end
endmodule

// Three-clock light layer, aligned to rgb2 above. Width comes from a small
// shape table indexed by the CURRENT four PCM bands; artwork has no baked bars.
// Nested distance bands and frame envelopes provide a soft connected glow.
module m2v_song02_sword(
    input wire clk,rst_n,enable,frame_start,input wire [1:0] mode,
    input wire [9:0] x,y,input wire [31:0] levels,input wire [23:0] background,
    output reg hit,output reg [23:0] rgb
);
    wire horizontal=mode==2;
    wire [9:0] along=horizontal ? x-10'd248:y-10'd13;
    wire [6:0] group_id=horizontal ? along[8:2]:along[7:1];
    wire [1:0] band=horizontal ? (group_id<24 ? 0:group_id<48 ? 1:group_id<72 ? 2:3):
        (group_id<30 ? 0:group_id<60 ? 1:group_id<90 ? 2:3);
    reg [3:0] envelope[0:3];integer e;
    function [3:0] follow;input [3:0] previous,target;
        begin
            if(target>previous)follow=previous+(({1'b0,target}-{1'b0,previous}+5'd1)>>1);
            else follow=target<previous ? previous-1'b1:previous;
        end
    endfunction
    always @(posedge clk or negedge rst_n)
        if(!rst_n)for(e=0;e<4;e=e+1)envelope[e]<=0;
        else if(frame_start)for(e=0;e<4;e=e+1)
            // Formal music_energy packs four adjacent nibbles in [15:0].
            envelope[e]<=mode==0 ? 0:follow(envelope[e],levels[e*4+:4]);
    reg [3:0] level,next_level;reg [6:0] band_end;
    always @(*)case(band)
        0:begin level=envelope[0];next_level=envelope[1];band_end=horizontal ? 24:30;end
        1:begin level=envelope[1];next_level=envelope[2];band_end=horizontal ? 48:60;end
        2:begin level=envelope[2];next_level=envelope[3];band_end=horizontal ? 72:90;end
        default:begin level=envelope[3];next_level=envelope[3];band_end=horizontal ? 96:120;end
    endcase
    wire [6:0] edge_distance=band_end-group_id;
    reg [5:0] blended;
    always @(*)begin
        if(edge_distance>8)blended={level,2'b00};
        else if(edge_distance>6)blended={level,1'b0}+{2'd0,level}+{2'd0,next_level};
        else if(edge_distance>4)blended={level,1'b0}+{next_level,1'b0};
        else if(edge_distance>2)blended={2'd0,level}+{next_level,1'b0}+{2'd0,next_level};
        else blended={next_level,2'b00};
    end
    wire [3:0] smooth_level=(blended+6'd2)>>2;
    wire [3:0] gain_level=mode==3 ? {1'b0,smooth_level[3:1]}:smooth_level;
    wire [9:0] axis_y=10'd252-{7'd0,along[8:6]};
    wire [9:0] distance=horizontal ? (y>=axis_y ? y-axis_y:axis_y-y):(x>=275 ? x-275:275-x);
    wire in_window=enable && mode!=0 && (horizontal ? (x>=248 && x<624 && y>=176 && y<324):(y>=13 && y<253 && x>=205 && x<345));
    (* rom_style="bram" *) reg [6:0] widths[0:4095];
    reg [6:0] width_q;
    initial $readmemh("song02_sword_width.hex",widths);
    always @(posedge clk)width_q<=widths[{horizontal,group_id,gain_level}];
    reg [9:0] distance0;
    reg active0;
    reg [23:0] bg0,bg1;
    reg [2:0] strength1;
    function [7:0] lift;input [7:0] value;input [2:0] strength;
        begin case(strength)
            1:lift=value+((~value)>>5);
            2:lift=value+((~value)>>4);
            3:lift=value+((~value)>>3);
            4:lift=value+((~value)>>2);
            5:lift=value+((~value)>>1);
            6:lift=(value>>1)+8'd128;
            7:lift=(value>>2)+8'd192;
            default:lift=value;
        endcase end
    endfunction
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin distance0<=0;active0<=0;bg0<=0;bg1<=0;strength1<=0;hit<=0;rgb<=0;end
        else begin
            distance0<=distance;active0<=in_window;
            bg0<=background;bg1<=bg0;
            strength1<=0;
            if(active0)begin
                if(distance0<=1)strength1<=7;
                else if(distance0<=3)strength1<=6;
                else if(distance0<={5'd0,width_q[6:2]})strength1<=5;
                else if(distance0<={4'd0,width_q[6:1]})strength1<=4;
                else if(distance0<=({3'd0,width_q}-{5'd0,width_q[6:2]}))strength1<=3;
                else if(distance0<={3'd0,width_q})strength1<=2;
                else if(distance0<={3'd0,width_q}+10'd5)strength1<=1;
            end
            hit<=strength1!=0;
            case(strength1)
                7:rgb<={(bg1[23:16]>>2)+8'd192,(bg1[15:8]>>2)+8'd182,(bg1[7:0]>>2)+8'd160};
                6:rgb<={(bg1[23:16]>>1)+8'd96,(bg1[15:8]>>1)+8'd124,(bg1[7:0]>>1)+8'd128};
                5:rgb<={lift(bg1[23:16],4),lift(bg1[15:8],5),lift(bg1[7:0],7)};
                4:rgb<={lift(bg1[23:16],3),lift(bg1[15:8],4),lift(bg1[7:0],5)};
                3:rgb<={lift(bg1[23:16],2),lift(bg1[15:8],3),lift(bg1[7:0],4)};
                2:rgb<={lift(bg1[23:16],1),lift(bg1[15:8],2),lift(bg1[7:0],3)};
                1:rgb<={bg1[23:16],lift(bg1[15:8],1),lift(bg1[7:0],2)};
                default:rgb<=bg1;
            endcase
        end
endmodule

// Static Chinese artwork comes from the existing TF BMP
// framebuffer. Dynamic text selects the ALREADY PRESENT legacy glyph ROM.
// These outputs merge into that compositor before its four-clock pipeline;
// this module adds no font memories and no additional pixel latency.
module m2v_tf_menu_overlay(
    input wire [9:0] x,y,input wire [23:0] background_rgb,
    input wire menu,piano,asset_ready,available,busy,auto_mode,
    input wire [2:0] ui_state,cursor,input wire [1:0] mode,page,
    input wire [1:0] brightness_setting,input wire [2:0] volume_setting,input wire [1:0] background_scale,
    input wire pause_menu,settings_home,input wire [2:0] key_volume_setting,
    input wire [4:0] song,
    input wire [15:0] bcd_p,bcd_g,bcd_m,bcd_combo,bcd_max,
    output reg [23:0] base_rgb,glyph_color,
    output reg glyph_valid,output reg [6:0] glyph_id,
    output reg [9:0] glyph_dx,output reg [4:0] glyph_dy
);
    localparam [23:0] PAPER=24'hf2f0e9,INK=24'h344c45,LIGHT=24'hfaf9f4,
        MUTED=24'h7c8b7e,ACCENT=24'h718d7b;
    wire [9:0] selected_y=10'd120+{2'd0,cursor,5'd0}+{3'd0,cursor,4'd0};
    wire [9:0] settings_y=10'd132+{1'b0,cursor,6'd0}-{4'd0,cursor,3'd0};
    wire [9:0] pause_y=10'd140+{1'b0,cursor,6'd0};
    wire [2:0] brightness_level=brightness_setting==0 ? 4:brightness_setting==1 ? 3:brightness_setting==3 ? 2:1;
    wire [2:0] setting_level=y<192 ? brightness_level:y<248 ? volume_setting:key_volume_setting;
    wire [5:0] song_number={1'b0,song}+1'b1;
    wire [3:0] tens=song_number>=20 ? 2:song_number>=10 ? 1:0;
    wire [3:0] units=song_number>=20 ? song_number-20:song_number>=10 ? song_number-10:song_number;
    reg [15:0] number;
    reg [9:0] cell_x;
    reg [3:0] digit;
    always @(*)begin
        base_rgb=background_rgb;glyph_color=INK;glyph_valid=0;glyph_id=0;glyph_dx=0;glyph_dy=0;
        number=0;cell_x=0;digit=0;
        if(menu && ui_state==1 && page==2)base_rgb=0;
        else if((menu || piano) && !asset_ready)begin
            base_rgb=PAPER;
            // A neutral loading surface cannot expose the old song's image.
            if(y>=238 && y<242 && ((x>=302 && x<306) || (x>=318 && x<322) || (x>=334 && x<338)))base_rgb=ACCENT;
        end else if(menu)begin
            if(ui_state==5)begin
                // Ordinary PLAY and Auto share the actual engine counters.
                // An opaque result surface never depends on the last song BMP.
                base_rgb=PAPER;
                if(x>=64 && x<576 && y>=112 && y<400)base_rgb=LIGHT;
                if(x>=64 && x<208 && y>=56 && y<88)begin
                    glyph_valid=1;glyph_id=32;glyph_dx=x-64;glyph_dy=y-56;
                end else if(auto_mode && x>=480 && x<576 && y>=56 && y<88)begin
                    glyph_valid=1;glyph_id=40;glyph_dx=x-480;glyph_dy=y-56;glyph_color=ACCENT;
                end else if(x>=112 && x<288 && y>=128 && y<384)begin
                    glyph_dy=0;glyph_dx=x-112;
                    if(y<160)begin glyph_valid=x<224;glyph_id=33;glyph_dy=y-128;end
                    else if(y>=184 && y<216)begin glyph_valid=x<176;glyph_id=34;glyph_dy=y-184;end
                    else if(y>=240 && y<272)begin glyph_valid=x<176;glyph_id=35;glyph_dy=y-240;end
                    else if(y>=296 && y<328)begin glyph_valid=x<232;glyph_id=28;glyph_dy=y-296;end
                    else if(y>=352)begin glyph_valid=x<256;glyph_id=36;glyph_dy=y-352;end
                end else if(x>=192 && x<384 && y>=424 && y<448)begin
                    glyph_valid=1;glyph_id=37;glyph_dx=x-192;glyph_dy=y-424;glyph_color=MUTED;
                end
                if(x>=424 && x<520 && ((y>=128 && y<160) || (y>=184 && y<216) ||
                    (y>=240 && y<272) || (y>=296 && y<328) || (y>=352 && y<384)))begin
                    number=y<160 ? bcd_p:y<216 ? bcd_g:y<272 ? bcd_m:y<328 ? bcd_combo:bcd_max;
                    glyph_dy=y<160 ? y-128:y<216 ? y-184:y<272 ? y-240:y<328 ? y-296:y-352;
                    glyph_dx=x-424;glyph_valid=1;
                    if(x<448)begin digit=number[15:12];glyph_valid=number[15:12]!=0;end
                    else if(x<472)begin digit=number[11:8];glyph_valid=number[15:8]!=0;glyph_dx=x-448;end
                    else if(x<496)begin digit=number[7:4];glyph_valid=number[15:4]!=0;glyph_dx=x-472;end
                    else begin digit=number[3:0];glyph_dx=x-496;end
                    glyph_id=10+digit;
                end
            end else if(ui_state==1 && pause_menu && page==0)begin
                base_rgb=background_rgb;
                if(x>=64 && x<576 && y>=48 && y<104)base_rgb=PAPER;
                if(x>=64 && x<576 && y>=128 && y<400)base_rgb=LIGHT;
                if(x>=64 && x<576 && y>=pause_y && y<pause_y+48)base_rgb=24'he1e7db;
                if(x>=64 && x<68 && y>=pause_y+8 && y<pause_y+40)base_rgb=ACCENT;
                if(x>=64 && x<160 && y>=64 && y<96)begin glyph_valid=1;glyph_id=64;glyph_dx=x-64;glyph_dy=y-64;end
                else if(x>=96 && x<160 && y>=152 && y<184)begin glyph_valid=1;glyph_id=65;glyph_dx=x-96;glyph_dy=y-152;end
                else if(x>=96 && x<192 && y>=216 && y<248)begin glyph_valid=1;glyph_id=66;glyph_dx=x-96;glyph_dy=y-216;end
                else if(x>=96 && x<160 && y>=280 && y<312)begin glyph_valid=1;glyph_id=70;glyph_dx=x-96;glyph_dy=y-280;end
                else if(x>=96 && x<224 && y>=344 && y<376)begin glyph_valid=1;glyph_id=67;glyph_dx=x-96;glyph_dy=y-344;end
                else if(x>=96 && x<256 && y>=424 && y<456)begin glyph_valid=1;glyph_id=61;glyph_dx=x-96;glyph_dy=y-424;glyph_color=MUTED;end
                else if(x>=448 && x<544 && y>=424 && y<456)begin glyph_valid=1;glyph_id=62;glyph_dx=x-448;glyph_dy=y-424;glyph_color=MUTED;end
            end else if(ui_state==1 && page==3)begin
                // Home settings owns its paper surface. Paused settings keeps
                // the song's edges visible, including a newly loaded zoom.
                base_rgb=settings_home ? PAPER:background_rgb;
                if(x>=64 && x<576 && y>=48 && y<104)base_rgb=PAPER;
                if(x>=64 && x<576 && y>=120 && y<412)base_rgb=LIGHT;
                if(x>=64 && x<576 && y>=settings_y && y<settings_y+44)base_rgb=24'he1e7db;
                if(x>=64 && x<68 && y>=settings_y+6 && y<settings_y+38)base_rgb=ACCENT;
                if(x>=64 && x<128 && y>=64 && y<96)begin
                    glyph_valid=1;glyph_id=54;glyph_dx=x-64;glyph_dy=y-64;
                end else if(x>=80 && x<144 && y>=144 && y<176)begin
                    glyph_valid=1;glyph_id=55;glyph_dx=x-80;glyph_dy=y-144;
                end else if(x>=80 && x<176 && y>=200 && y<232)begin
                    glyph_valid=1;glyph_id=56;glyph_dx=x-80;glyph_dy=y-200;
                end else if(x>=80 && x<176 && y>=256 && y<288)begin
                    glyph_valid=1;glyph_id=68;glyph_dx=x-80;glyph_dy=y-256;
                end else if(x>=80 && x<240 && y>=312 && y<344)begin
                    glyph_valid=1;glyph_id=57;glyph_dx=x-80;glyph_dy=y-312;
                end else if(x>=356 && x<484 && y>=312 && y<344)begin
                    glyph_valid=1;glyph_id=background_scale==0 ? 58:background_scale==2 ? 71:59;glyph_dx=x-356;glyph_dy=y-312;
                end else if(x>=80 && x<176 && y>=368 && y<400)begin
                    glyph_valid=1;glyph_id=62;glyph_dx=x-80;glyph_dy=y-368;
                end else if(x>=80 && x<240 && y>=430 && y<462)begin
                    glyph_valid=1;glyph_id=61;glyph_dx=x-80;glyph_dy=y-430;glyph_color=MUTED;
                end
                if((y>=144 && y<176 || y>=200 && y<232 || y>=256 && y<288) && x>=452 && x<552)begin
                    glyph_valid=1;glyph_dy=y<192 ? y-144:y<248 ? y-200:y-256;glyph_color=INK;
                    if(setting_level==0)begin glyph_id=63;glyph_dx=x-476;glyph_valid=x>=476 && x<528;end
                    else if(x>=528)begin glyph_id=60;glyph_dx=x-528;end
                    else if(x<476)begin glyph_id=11;glyph_dx=x-452;glyph_valid=setting_level==4;end
                    else if(x<500)begin
                        glyph_id=setting_level==4 ? 10:setting_level==3 ? 17:setting_level==2 ? 15:12;glyph_dx=x-476;
                    end else begin glyph_id=setting_level==4 ? 10:15;glyph_dx=x-500;end
                end
            end else if(ui_state==1 && page==1)begin
                if(x>=88 && x<560 && y>=166 && y<208)base_rgb=LIGHT;
                if(x>=96 && x<288 && y>=172 && y<204)begin glyph_valid=1;glyph_id=69;glyph_dx=x-96;glyph_dy=y-172;end
            end else if(ui_state==1 && page==0)begin
                // Palette-local recoloring preserves the same selected panel
                // and text as the BRAM menu without reading another TF page.
                if(x>=296 && x<600 && y>=selected_y && y<selected_y+44)begin
                    if(background_rgb==PAPER)base_rgb=LIGHT;
                    else if(background_rgb==MUTED)base_rgb=INK;
                end
                if(x>=296 && x<300 && y>=selected_y+6 && y<selected_y+38)base_rgb=ACCENT;
            end else if(ui_state==2)begin
                if(mode!=2 && available && x>=180 && x<228 && y>=216 && y<248)begin
                    glyph_valid=1;glyph_dy=y-216;
                    if(x<204)begin glyph_id=6'd10+tens;glyph_dx=x-180;end
                    else begin glyph_id=6'd10+units;glyph_dx=x-204;end
                end
                if(busy || !available)begin
                    if(x>=104 && x<240 && y>=328 && y<368)base_rgb=LIGHT;
                    if(x>=112 && x<224 && y>=336 && y<360)begin
                        glyph_valid=1;glyph_id=available ? 6'd44:6'd45;
                        glyph_color=ACCENT;glyph_dx=x-112;glyph_dy=y-336;
                    end
                end
            end
        end else if(piano)begin
            if(x>=464 && x<624 && y>=16 && y<56)base_rgb=LIGHT;
            if(x>=496 && x<568 && y>=24 && y<40)begin
                glyph_valid=(ui_state==4) ? x<556:auto_mode ? x<544:1'b1;
                glyph_id=(ui_state==4) ? 6'd29:auto_mode ? 6'd40:6'd41;
                glyph_color=ACCENT;glyph_dx=(x-496)<<1;glyph_dy=(y-24)<<1;
            end
            if(ui_state==5)begin
                if(x>=24 && x<184 && y>=16 && y<56)base_rgb=LIGHT;
                if(x>=32 && x<176 && y>=20 && y<52)begin
                    glyph_valid=1;glyph_id=6'd32;glyph_dx=x-32;glyph_dy=y-20;
                end
                if(x>=24 && x<352 && y>=442 && y<480)base_rgb=LIGHT;
                if(x>=32 && x<224 && y>=450 && y<474)begin
                    glyph_valid=1;glyph_id=6'd37;glyph_dx=x-32;glyph_dy=y-450;
                end
            end
        end
    end
endmodule
