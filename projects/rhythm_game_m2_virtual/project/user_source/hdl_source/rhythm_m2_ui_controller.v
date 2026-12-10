// M2 UI state controller. All command inputs are one-clock, debounced events.
module rhythm_m2_ui_controller #(
    parameter integer CLK_HZ = 50_000_000,
    parameter integer INTRO_MS = 500, AUDIO_INTRO=0,LIBRARY_ENABLE=0,SELECT_BITS=1,MODE_MENU=0,USER_SETTINGS=0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        cmd_start,
    input  wire        cmd_next,
    input  wire        cmd_pause,
    input  wire        cmd_back,
    input  wire        quality_set,quality_value,
    input wire cmd_previous,set_selected,input wire [4:0] selected_value,
    input wire [31:0] song_available,
    input  wire        game_finished,
    input  wire        intro_finished,
    output reg  [2:0]  ui_state,
    output reg [SELECT_BITS-1:0] selected_song,
    output reg  [15:0] ui_time_ms,
    output reg [1:0] menu_mode,menu_page,
    output reg [2:0] menu_cursor,
    output reg [1:0] brightness_setting,
    output reg [2:0] volume_setting,
    output reg [2:0] key_volume_setting,
    output reg [1:0] background_scale
);
    localparam [2:0] UI_INTRO  = 3'd0,
                     UI_TITLE  = 3'd1,
                     UI_SELECT = 3'd2,
                     UI_PLAY   = 3'd3,
                     UI_PAUSE  = 3'd4,
                     UI_RESULT = 3'd5;
    localparam integer MS_DIV = (CLK_HZ < 1000) ? 1 : (CLK_HZ / 1000);
    localparam integer RESTART_WAIT_MS=20;
    reg [31:0] ms_divider;
    reg        tick_ms;
    function [4:0] adjacent_song;
        input [4:0] current;input backwards;
        reg [4:0] candidate,wrapped;reg found;integer n;
        begin
            candidate=current;wrapped=current;found=0;
            // Constant bit indices avoid 21 cascaded variable mask selectors.
            for(n=0;n<21;n=n+1)begin
                if(song_available[backwards ? n:20-n])begin
                    wrapped=backwards ? n:20-n;
                    if(backwards ? n<current:20-n>current)begin
                        candidate=backwards ? n:20-n;found=1;
                    end
                end
            end
            adjacent_song=found ? candidate:wrapped;
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ms_divider <= 0;
            tick_ms <= 1'b0;
        end else if (ms_divider == MS_DIV - 1) begin
            ms_divider <= 0;
            tick_ms <= 1'b1;
        end else begin
            ms_divider <= ms_divider + 1'b1;
            tick_ms <= 1'b0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ui_state <= MODE_MENU ? UI_TITLE:UI_INTRO;
            selected_song <= 1'b0;
            ui_time_ms <= 0;
            menu_mode<=0;menu_page<=0;menu_cursor<=0;
            brightness_setting<=0;volume_setting<=4;key_volume_setting<=3;background_scale<=1;
        end else begin
            if (tick_ms)
                ui_time_ms <= ui_time_ms + 1'b1;

            case (ui_state)
                UI_INTRO: begin
                    if ((MODE_MENU && USER_SETTINGS) ? ui_time_ms>=RESTART_WAIT_MS:(AUDIO_INTRO ? intro_finished:(ui_time_ms >= INTRO_MS - 1))) begin
                        ui_state <= (MODE_MENU && USER_SETTINGS) ? UI_PLAY:UI_TITLE;
                        ui_time_ms <= 0;
                    end
                end
                UI_TITLE: begin
                    if(USER_SETTINGS && menu_page==3)begin
                        if(cmd_back || (cmd_start && menu_cursor==4))begin menu_page<=0;menu_cursor<=3;end
                        else if(cmd_next)menu_cursor<=menu_cursor==4 ? 0:menu_cursor+1'b1;
                    end else if(MODE_MENU && menu_page!=0)begin
                        if(cmd_start || cmd_back || (menu_page==2 && (cmd_next || cmd_pause)))begin
                            menu_page<=0;ui_time_ms<=0;
                        end
                    end else if(MODE_MENU && cmd_next)begin
                        menu_cursor<=menu_cursor==(USER_SETTINGS ? 5:4) ? 0:menu_cursor+1'b1;
                    end else if (cmd_start) begin
                        if(MODE_MENU && menu_cursor>=3)begin
                            menu_page<=USER_SETTINGS ? (menu_cursor==3 ? 3:menu_cursor==4 ? 1:2):(menu_cursor==3 ? 1:2);
                            if(USER_SETTINGS && menu_cursor==3)menu_cursor<=0;
                            ui_time_ms<=0;
                        end else begin
                        if(MODE_MENU)begin
                            menu_mode<=menu_cursor[1:0];
                            selected_song<=adjacent_song(5'd31,1'b0);
                        end
                        ui_state <= UI_SELECT;
                        ui_time_ms <= 0;
                        end
                    end
                end
                UI_SELECT: begin
                    if(MODE_MENU && cmd_back)begin
                        ui_state<=UI_TITLE;ui_time_ms<=0;
                    end else if(MODE_MENU && !song_available[selected_song] && |song_available)begin
                        selected_song<=adjacent_song(5'd31,1'b0);
                    end else if (cmd_next || (LIBRARY_ENABLE && cmd_previous)) begin
                        selected_song <= LIBRARY_ENABLE ? adjacent_song(selected_song,cmd_previous):~selected_song;
                        ui_time_ms <= 0;
                    end else if (cmd_start) begin
                        ui_state <= UI_PLAY;
                        ui_time_ms <= 0;
                    end
                end
                UI_PLAY: begin
                    if (game_finished) begin
                        ui_state <= UI_RESULT;
                        ui_time_ms <= 0;
                    end else if (cmd_pause) begin
                        ui_state <= UI_PAUSE;
                        if(USER_SETTINGS)begin menu_page<=0;menu_cursor<=0;end
                        ui_time_ms <= 0;
                    end
                end
                UI_PAUSE: begin
                    if (cmd_pause) begin
                        ui_state <= UI_PLAY;menu_page<=0;
                        if(USER_SETTINGS)menu_cursor<={1'b0,menu_mode};
                        ui_time_ms <= 0;
                    end else if(USER_SETTINGS && menu_page==3)begin
                        if(cmd_back || (cmd_start && menu_cursor==4))begin menu_page<=0;menu_cursor<=2;end
                        else if(cmd_next)menu_cursor<=menu_cursor==4 ? 0:menu_cursor+1'b1;
                    end else if(USER_SETTINGS && !cmd_back)begin
                        if(cmd_next)menu_cursor<=menu_cursor==3 ? 0:menu_cursor+1'b1;
                        else if(cmd_start)case(menu_cursor)
                            0:begin ui_state<=UI_PLAY;menu_cursor<={1'b0,menu_mode};end
                            1:begin ui_state<=UI_INTRO;ui_time_ms<=0;menu_cursor<={1'b0,menu_mode};end
                            2:begin menu_page<=3;menu_cursor<=0;end
                            default:begin ui_state<=UI_SELECT;ui_time_ms<=0;menu_cursor<={1'b0,menu_mode};end
                        endcase
                    end else if(MODE_MENU && cmd_back)begin
                        ui_state<=UI_SELECT;ui_time_ms<=0;menu_cursor<={1'b0,menu_mode};
                    end
                end
                UI_RESULT: begin
                    if(MODE_MENU && cmd_back)begin
                        ui_state<=UI_TITLE;ui_time_ms<=0;
                    end else if (cmd_start) begin
                        ui_state <= UI_SELECT;
                        ui_time_ms <= 0;
                    end
                end
                default: begin
                    ui_state <= MODE_MENU ? UI_TITLE:UI_INTRO;
                    ui_time_ms <= 0;
                end
            endcase
            // Settings never change the lifecycle, song selection or audio clock.
            // The Gray brightness sequence changes one CDC bit per key press.
            if(USER_SETTINGS && (ui_state==UI_TITLE || ui_state==UI_PAUSE) && menu_page==3 && cmd_start && !cmd_back && !cmd_pause)begin
                case(menu_cursor)
                    0:case(brightness_setting)
                        0:brightness_setting<=1;1:brightness_setting<=3;
                        3:brightness_setting<=2;default:brightness_setting<=0;
                    endcase
                    1:volume_setting<=volume_setting==0 ? 4:volume_setting-1'b1;
                    2:key_volume_setting<=key_volume_setting==0 ? 4:key_volume_setting-1'b1;
                    3:background_scale<=background_scale==2 ? 0:background_scale+1'b1;
                    default:begin end
                endcase
            end
            if(LIBRARY_ENABLE && set_selected)selected_song<=selected_value;
            // SW4 and both settings entrances write this one persistent value.
            // An SW4 upward event advances once, including a simultaneous menu confirm.
            if(USER_SETTINGS && quality_set)background_scale<=background_scale==2 ? 0:background_scale+1'b1;
        end
    end
endmodule
