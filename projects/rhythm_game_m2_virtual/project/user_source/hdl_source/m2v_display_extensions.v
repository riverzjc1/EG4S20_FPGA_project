// Brightness/OSD and a paper-colour piano-page wipe; no extra frame reads.
module m2v_display_extensions #(parameter INPUT_SETTINGS=0,PAGE_TRANSITIONS=0)(
    input wire rst_n,game_clk,pix_clk,frame_start,
    input wire [2:0] ui_state,input wire song2,input wire key4,
    input wire [1:0] brightness_setting,
    input wire page_fade_enable,
    input wire [1:0] page_index,
    input wire sample_valid,input wire signed [15:0] sample,
    input wire [9:0] pixel_x,pixel_y,input wire [23:0] rgb,
    input wire switch_request,display_valid,display_bank,
    output reg switch_commit,output reg [23:0] pixel_rgb
);
    reg [1:0] game_release,pix_release;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)game_release<=0;else game_release<={game_release[0],1'b1};
    always @(posedge pix_clk or negedge rst_n)
        if(!rst_n)pix_release<=0;else pix_release<={pix_release[0],1'b1};
    wire game_reset_n=game_release[1],pix_reset_n=pix_release[1];
    wire osd_allowed_game;
    wire [1:0] brightness_gray;
    generate if(INPUT_SETTINGS)begin : settings_input
        assign brightness_gray=brightness_setting;
        assign osd_allowed_game=0; // The settings page supplies its own OSD.
    end else begin : legacy_key
    reg allowed;
    reg [1:0] gray;
    assign osd_allowed_game=allowed;
    assign brightness_gray=gray;
    always @(posedge game_clk or negedge game_reset_n)
        if(!game_reset_n)begin allowed<=0;gray<=0;end
        else begin
            allowed<=ui_state==1 || ui_state==6 || ui_state==7;
            if(key4 && (ui_state==1 || ui_state==6 || ui_state==7))
                case(gray)
                    0:gray<=1;1:gray<=3;
                    3:gray<=2;default:gray<=0;
                endcase
        end
    end endgenerate
    (* syn_preserve=1 *) reg [2:0] osd_allowed_sync;
    (* syn_preserve=1 *) reg [1:0] bright_meta,bright_sync;
    reg [1:0] brightness;
    reg [7:0] osd_frames;
    always @(posedge pix_clk or negedge pix_reset_n)
        if(!pix_reset_n)begin osd_allowed_sync<=0;bright_meta<=0;bright_sync<=0;brightness<=0;osd_frames<=0;end
        else begin
            // The framebuffer still performs the actual vblank publication.
            // Pause is enforced by the shared image player before this request.
            osd_allowed_sync<={osd_allowed_sync[1:0],osd_allowed_game};
            bright_meta<=brightness_gray;bright_sync<=bright_meta;
            if(frame_start)begin
                brightness<=bright_sync;
                if(brightness!=bright_sync)osd_frames<=180;
                else if(osd_frames!=0)osd_frames<=osd_frames-1'b1;
            end
        end
    wire page_cover_raw,page_badge,page_accent;
    wire [1:0] shown_page;
    wire [9:0] xp3,yp3;
    generate if(PAGE_TRANSITIONS)begin : page_transition
        localparam IDLE=0,COVER=1,WAIT_BANK=2,REVEAL=3;
        (* syn_preserve=1 *) reg [2:0] enable_sync;
        (* syn_preserve=1 *) reg [1:0] page_meta,page_sync;
        reg [1:0] phase;
        // 16-pixel units keep the moving edge to six bits. Eight 80px steps
        // cover the old score; the same eight steps reveal the next score.
        reg [5:0] edge_x;
        reg [1:0] pending_page,current_page;
        reg [4:0] accent_frames;
        reg old_bank;
        assign page_cover_raw=(phase==COVER && pixel_x[9:4]<edge_x) || phase==WAIT_BANK ||
                              (phase==REVEAL && pixel_x[9:4]>=edge_x);
        assign page_badge=enable_sync[2];
        assign page_accent=accent_frames!=0 || phase!=IDLE;
        assign shown_page=current_page;
        always @(posedge pix_clk or negedge pix_reset_n)
            if(!pix_reset_n)begin
                enable_sync<=0;page_meta<=0;page_sync<=0;phase<=IDLE;edge_x<=0;
                pending_page<=0;current_page<=0;accent_frames<=0;old_bank<=0;switch_commit<=0;
            end
            else begin
                enable_sync<={enable_sync[1:0],page_fade_enable};
                // The target page is held for the entire prefetch and switch.
                page_meta<=page_index;page_sync<=page_meta;
                switch_commit<=0;
                if(switch_request && phase==IDLE)begin
                    if(enable_sync[2] && display_valid)begin
                        phase<=COVER;pending_page<=page_sync;
                    end
                    else switch_commit<=1;
                end
                // Move only in blank. Never expose the back buffer before its
                // actual publication acknowledgement from the framebuffer.
                if(frame_start)begin
                    if(!enable_sync[2])begin
                        if(phase==COVER)switch_commit<=1;
                        phase<=IDLE;edge_x<=0;current_page<=0;accent_frames<=0;
                    end else case(phase)
                        COVER:if(edge_x==35)begin
                            edge_x<=0;old_bank<=display_bank;switch_commit<=1;phase<=WAIT_BANK;
                        end else edge_x<=edge_x+6'd5;
                        WAIT_BANK:if(display_bank!=old_bank)begin
                            edge_x<=5;phase<=REVEAL;current_page<=pending_page;accent_frames<=31;
                        end
                        REVEAL:if(edge_x==35)begin edge_x<=0;phase<=IDLE;end
                               else edge_x<=edge_x+6'd5;
                        default:if(accent_frames!=0)accent_frames<=accent_frames-1'b1;
                    endcase
                end
            end
    end else begin : direct_commit
        assign page_cover_raw=0;assign page_badge=0;assign page_accent=0;assign shown_page=0;
        always @(posedge pix_clk or negedge pix_reset_n)
            if(!pix_reset_n)switch_commit<=0;else switch_commit<=switch_request;
    end endgenerate
    // The production settings page already renders brightness text. Keep the
    // old coordinate pipeline only for the standalone legacy KEY4 overlay.
    generate if(!INPUT_SETTINGS)begin : legacy_osd_coordinates
        reg [9:0] x0,x1,x2,x3,y0,y1,y2,y3;
        always @(posedge pix_clk)begin
            x0<=pixel_x;x1<=x0;x2<=x1;x3<=x2;
            y0<=pixel_y;y1<=y0;y2<=y1;y3<=y2;
        end
        assign xp3=x3;assign yp3=y3;
    end else begin
        assign xp3=0;assign yp3=0;
    end endgenerate
    function [7:0] gain;
        input [7:0] value;input [2:0] level;
        begin case(level)
            0:gain=0;1:gain=value>>2;2:gain=value>>1;
            3:gain=(value>>1)+(value>>2);default:gain=value;
        endcase end
    endfunction
    wire [2:0] brightness_gain=brightness==0 ? 3'd4:brightness==1 ? 3'd3:brightness==3 ? 3'd2:3'd1;
    // Compact percentage digits, displayed for three seconds after KEY4.
    function [6:0] segments;input [3:0] digit;
        begin case(digit)
            0:segments=7'b1111110;1:segments=7'b0110000;2:segments=7'b1101101;
            3:segments=7'b1111001;4:segments=7'b0110011;
            5:segments=7'b1011011;7:segments=7'b1110000;default:segments=0;
        endcase end
    endfunction
    wire osd= osd_allowed_sync[2] && osd_frames!=0 && xp3>=512 && xp3<624 && yp3>=16 && yp3<40;
    wire [6:0] ox=xp3[6:0];wire [4:0] oy=yp3[4:0]-5'd16;
    reg [3:0] digit;reg [4:0] dx;
    always @(*)begin
        digit=15;dx=0;
        if(ox<20)begin digit=brightness==0 ? 1:15;dx=ox[4:0];end
        else if(ox<44)begin digit=brightness==0 ? 0:brightness==1 ? 7:brightness==3 ? 5:2;dx=ox-24;
        end else if(ox<68)begin digit=brightness==0 ? 0:5;dx=ox-48;end
    end
    wire [6:0] seg=segments(digit);
    wire glyph=(dx>=3 && dx<15 && ((oy<3 && seg[6]) || (oy>=10 && oy<13 && seg[0]) || (oy>=21 && seg[3]))) ||
        (dx<3 && ((oy<12 && seg[1]) || (oy>=12 && seg[2]))) ||
        (dx>=15 && dx<18 && ((oy<12 && seg[5]) || (oy>=12 && seg[4])));
    wire percent=(ox>=80 && ox<100 && (ox+oy==99 || ox+oy==100)) ||
        ((ox>=76 && ox<82 || ox>=98 && ox<104) && (oy<5 || oy>=19));
    // Three 16px character cells: N/4. Each 3x5 dot is 4x4 pixels.
    // Direct coordinate bit selection avoids per-pixel subtractors and
    // seven-segment range tests. Rows wrap across y=32 by design.
    function [2:0] page_number_row;input [1:0] number;input [2:0] row;
        begin case({number,row})
            5'b00_101:page_number_row=3'b010;5'b00_110:page_number_row=3'b110;
            5'b00_111,5'b00_000:page_number_row=3'b010;5'b00_001:page_number_row=3'b111;
            5'b01_101,5'b01_111,5'b01_001:page_number_row=3'b111;
            5'b01_110:page_number_row=3'b001;5'b01_000:page_number_row=3'b100;
            5'b10_101,5'b10_111,5'b10_001:page_number_row=3'b111;
            5'b10_110,5'b10_000:page_number_row=3'b001;
            5'b11_101,5'b11_110:page_number_row=3'b101;5'b11_111:page_number_row=3'b111;
            5'b11_000,5'b11_001:page_number_row=3'b001;
            default:page_number_row=0;
        endcase end
    endfunction
    reg [2:0] badge_row;
    always @(*)case(pixel_x[5:4])
        0:badge_row=page_number_row(shown_page,pixel_y[4:2]);
        1:case(pixel_y[4:2])
            5,6:badge_row=3'b001;7:badge_row=3'b010;
            0,1:badge_row=3'b100;default:badge_row=0;
        endcase
        2:badge_row=page_number_row(2'd3,pixel_y[4:2]);
        default:badge_row=0;
    endcase
    wire badge_window_raw=pixel_x[9:6]==9 && pixel_x[5:4]!=3 &&
                          pixel_y[9:6]==0 && (pixel_y[5:4]==1 || pixel_y[5:4]==2);
    wire badge_ink_raw=(pixel_x[3:2]==1 && badge_row[2]) ||
                       (pixel_x[3:2]==2 && badge_row[1]) ||
                       (pixel_x[3:2]==3 && badge_row[0]);
    // Delay only the three coverage bits to the four-clock scene RGB.
    // Frame-level enables/colour remain after the pipeline.
    reg [3:0] cover_pipe,badge_pipe,ink_pipe;
    always @(posedge pix_clk)begin
        cover_pipe<={cover_pipe[2:0],page_cover_raw};
        badge_pipe<={badge_pipe[2:0],badge_window_raw};
        ink_pipe<={ink_pipe[2:0],badge_ink_raw};
    end
    wire [23:0] page_rgb=(page_badge && badge_pipe[3]) ?
        (ink_pipe[3] ? 24'hfff9e9:(page_accent ? 24'h9a642d:24'h344c45)):
        cover_pipe[3] ? 24'hf2ecdE:rgb;
    // Preserve the original three-clock pixel latency and brightness OSD.
    reg [23:0] overlay_rgb,pass_rgb;
    always @(posedge pix_clk or negedge pix_reset_n)
        if(!pix_reset_n)begin overlay_rgb<=0;pass_rgb<=0;pixel_rgb<=0;end
        else begin
            overlay_rgb<=osd ? ((glyph || percent) ? 24'hf2f0e9:24'h344c45):page_rgb;
            pass_rgb<=overlay_rgb;
            pixel_rgb<={gain(pass_rgb[23:16],brightness_gain),gain(pass_rgb[15:8],brightness_gain),gain(pass_rgb[7:0],brightness_gain)};
        end
endmodule
