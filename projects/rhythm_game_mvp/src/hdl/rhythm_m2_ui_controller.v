// M2 UI state controller. All command inputs are one-clock, debounced events.
module rhythm_m2_ui_controller #(
    parameter integer CLK_HZ = 50_000_000,
    parameter integer INTRO_MS = 500, AUDIO_INTRO=0,LIBRARY_ENABLE=0,SELECT_BITS=1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        cmd_start,
    input  wire        cmd_next,
    input  wire        cmd_pause,
    input wire cmd_previous,set_selected,input wire [4:0] selected_value,
    input wire [31:0] song_available,
    input  wire        game_finished,
    input  wire        intro_finished,
    output reg  [2:0]  ui_state,
    output reg [SELECT_BITS-1:0] selected_song,
    output reg  [15:0] ui_time_ms
);
    localparam [2:0] UI_INTRO  = 3'd0,
                     UI_TITLE  = 3'd1,
                     UI_SELECT = 3'd2,
                     UI_PLAY   = 3'd3,
                     UI_PAUSE  = 3'd4,
                     UI_RESULT = 3'd5;
    localparam integer MS_DIV = (CLK_HZ < 1000) ? 1 : (CLK_HZ / 1000);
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
            ui_state <= UI_INTRO;
            selected_song <= 1'b0;
            ui_time_ms <= 0;
        end else begin
            if (tick_ms)
                ui_time_ms <= ui_time_ms + 1'b1;

            case (ui_state)
                UI_INTRO: begin
                    if (AUDIO_INTRO ? intro_finished:(ui_time_ms >= INTRO_MS - 1)) begin
                        ui_state <= UI_TITLE;
                        ui_time_ms <= 0;
                    end
                end
                UI_TITLE: begin
                    if (cmd_start) begin
                        ui_state <= UI_SELECT;
                        ui_time_ms <= 0;
                    end
                end
                UI_SELECT: begin
                    if (cmd_next || (LIBRARY_ENABLE && cmd_previous)) begin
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
                        ui_time_ms <= 0;
                    end
                end
                UI_PAUSE: begin
                    if (cmd_pause) begin
                        ui_state <= UI_PLAY;
                        ui_time_ms <= 0;
                    end
                end
                UI_RESULT: begin
                    if (cmd_start) begin
                        ui_state <= UI_SELECT;
                        ui_time_ms <= 0;
                    end
                end
                default: begin
                    ui_state <= UI_INTRO;
                    ui_time_ms <= 0;
                end
            endcase
            if(LIBRARY_ENABLE && set_selected)selected_song<=selected_value;
        end
    end
endmodule
