// M4 fixed 16-direction / four-tick energy ring. Geometry generated offline.
// 4px tile comparisons, no pixel multiplier, trig, rotation or alpha blending.
// Lower bound ends at y=348, before the M3 bottom plate starts at y=352.
module m2v_music_visual #(
    parameter integer THEMED_UI=0,M51_VISUAL=0,
    parameter [23:0] CORE_COLOR=24'h26b8cc,
    parameter [23:0] SPECTRUM_COLOR=24'h6ef5ff
)(
    input wire pix_clk,rst_n,snapshot_update,
    input wire [9:0] pixel_x,pixel_y,
    input wire [31:0] levels,
    input wire [2:0] ui_state,
    input wire selected_song,
    output wire visible,
    output wire [23:0] rgb
);
    localparam integer CENTER_X=320,CENTER_Y=232;
    localparam [23:0] IDLE_COLOR=24'h234657;
    reg [11:0] active_ticks;
    reg [1:0] core_phase;
    genvar b;
    generate for(b=0;b<4;b=b+1)begin : band
        always @(posedge pix_clk or negedge rst_n)
            if(!rst_n)active_ticks[b*3+:3]<=0;
            else if(snapshot_update)active_ticks[b*3+:3]<={levels[b*4+:4]>=12,levels[b*4+:4]>=8,levels[b*4+:4]>=4};
    end endgenerate
    always @(posedge pix_clk or negedge rst_n)
        if(!rst_n)core_phase<=0;
        else if(snapshot_update)core_phase<=levels[19:18];
    wire [7:0] tx=pixel_x[9:2],ty=pixel_y[9:2];
    wire [15:0] base_tick;
    wire [47:0] outer_tick;
    assign base_tick[0]=((tx==8'd93 || tx==8'd94) && (ty==8'd57 || ty==8'd58));
    assign outer_tick[0]=((tx==8'd95 || tx==8'd96) && (ty==8'd57 || ty==8'd58)) && active_ticks[0];
    assign outer_tick[1]=((tx==8'd97 || tx==8'd98) && (ty==8'd57 || ty==8'd58)) && active_ticks[1];
    assign outer_tick[2]=((tx==8'd99 || tx==8'd100) && (ty==8'd57 || ty==8'd58)) && active_ticks[2];
    assign base_tick[1]=((tx==8'd92 || tx==8'd93) && (ty==8'd64 || ty==8'd65));
    assign outer_tick[3]=((tx==8'd94 || tx==8'd95) && (ty==8'd66 || ty==8'd67)) && active_ticks[3];
    assign outer_tick[4]=((tx==8'd96 || tx==8'd97) && (ty==8'd67 || ty==8'd68)) && active_ticks[4];
    assign outer_tick[5]=((tx==8'd98 || tx==8'd99) && (ty==8'd68 || ty==8'd69)) && active_ticks[5];
    assign base_tick[2]=((tx==8'd89 || tx==8'd90) && (ty==8'd71 || ty==8'd72));
    assign outer_tick[6]=((tx==8'd91 || tx==8'd92) && (ty==8'd73 || ty==8'd74)) && active_ticks[6];
    assign outer_tick[7]=((tx==8'd92 || tx==8'd93) && (ty==8'd75 || ty==8'd76)) && active_ticks[7];
    assign outer_tick[8]=((tx==8'd93 || tx==8'd94) && (ty==8'd77 || ty==8'd78)) && active_ticks[8];
    assign base_tick[3]=((tx==8'd85 || tx==8'd86) && (ty==8'd75 || ty==8'd76));
    assign outer_tick[9]=((tx==8'd85 || tx==8'd86) && (ty==8'd78 || ty==8'd79)) && active_ticks[9];
    assign outer_tick[10]=((tx==8'd86 || tx==8'd87) && (ty==8'd80 || ty==8'd81)) && active_ticks[10];
    assign outer_tick[11]=((tx==8'd87 || tx==8'd88) && (ty==8'd83 || ty==8'd84)) && active_ticks[11];
    assign base_tick[4]=((tx==8'd79 || tx==8'd80) && (ty==8'd77 || ty==8'd78));
    assign outer_tick[12]=((tx==8'd79 || tx==8'd80) && (ty==8'd79 || ty==8'd80)) && active_ticks[9];
    assign outer_tick[13]=((tx==8'd79 || tx==8'd80) && (ty==8'd82 || ty==8'd83)) && active_ticks[10];
    assign outer_tick[14]=((tx==8'd79 || tx==8'd80) && (ty==8'd85 || ty==8'd86)) && active_ticks[11];
    assign base_tick[5]=((tx==8'd73 || tx==8'd74) && (ty==8'd75 || ty==8'd76));
    assign outer_tick[15]=((tx==8'd73 || tx==8'd74) && (ty==8'd78 || ty==8'd79)) && active_ticks[6];
    assign outer_tick[16]=((tx==8'd72 || tx==8'd73) && (ty==8'd80 || ty==8'd81)) && active_ticks[7];
    assign outer_tick[17]=((tx==8'd71 || tx==8'd72) && (ty==8'd83 || ty==8'd84)) && active_ticks[8];
    assign base_tick[6]=((tx==8'd69 || tx==8'd70) && (ty==8'd71 || ty==8'd72));
    assign outer_tick[18]=((tx==8'd67 || tx==8'd68) && (ty==8'd73 || ty==8'd74)) && active_ticks[3];
    assign outer_tick[19]=((tx==8'd66 || tx==8'd67) && (ty==8'd75 || ty==8'd76)) && active_ticks[4];
    assign outer_tick[20]=((tx==8'd65 || tx==8'd66) && (ty==8'd77 || ty==8'd78)) && active_ticks[5];
    assign base_tick[7]=((tx==8'd66 || tx==8'd67) && (ty==8'd64 || ty==8'd65));
    assign outer_tick[21]=((tx==8'd64 || tx==8'd65) && (ty==8'd66 || ty==8'd67)) && active_ticks[0];
    assign outer_tick[22]=((tx==8'd62 || tx==8'd63) && (ty==8'd67 || ty==8'd68)) && active_ticks[1];
    assign outer_tick[23]=((tx==8'd60 || tx==8'd61) && (ty==8'd68 || ty==8'd69)) && active_ticks[2];
    assign base_tick[8]=((tx==8'd65 || tx==8'd66) && (ty==8'd57 || ty==8'd58));
    assign outer_tick[24]=((tx==8'd63 || tx==8'd64) && (ty==8'd57 || ty==8'd58)) && active_ticks[0];
    assign outer_tick[25]=((tx==8'd61 || tx==8'd62) && (ty==8'd57 || ty==8'd58)) && active_ticks[1];
    assign outer_tick[26]=((tx==8'd59 || tx==8'd60) && (ty==8'd57 || ty==8'd58)) && active_ticks[2];
    assign base_tick[9]=((tx==8'd66 || tx==8'd67) && (ty==8'd50 || ty==8'd51));
    assign outer_tick[27]=((tx==8'd64 || tx==8'd65) && (ty==8'd48 || ty==8'd49)) && active_ticks[3];
    assign outer_tick[28]=((tx==8'd62 || tx==8'd63) && (ty==8'd47 || ty==8'd48)) && active_ticks[4];
    assign outer_tick[29]=((tx==8'd60 || tx==8'd61) && (ty==8'd46 || ty==8'd47)) && active_ticks[5];
    assign base_tick[10]=((tx==8'd69 || tx==8'd70) && (ty==8'd43 || ty==8'd44));
    assign outer_tick[30]=((tx==8'd67 || tx==8'd68) && (ty==8'd41 || ty==8'd42)) && active_ticks[6];
    assign outer_tick[31]=((tx==8'd66 || tx==8'd67) && (ty==8'd39 || ty==8'd40)) && active_ticks[7];
    assign outer_tick[32]=((tx==8'd65 || tx==8'd66) && (ty==8'd37 || ty==8'd38)) && active_ticks[8];
    assign base_tick[11]=((tx==8'd73 || tx==8'd74) && (ty==8'd39 || ty==8'd40));
    assign outer_tick[33]=((tx==8'd73 || tx==8'd74) && (ty==8'd36 || ty==8'd37)) && active_ticks[9];
    assign outer_tick[34]=((tx==8'd72 || tx==8'd73) && (ty==8'd34 || ty==8'd35)) && active_ticks[10];
    assign outer_tick[35]=((tx==8'd71 || tx==8'd72) && (ty==8'd31 || ty==8'd32)) && active_ticks[11];
    assign base_tick[12]=((tx==8'd79 || tx==8'd80) && (ty==8'd37 || ty==8'd38));
    assign outer_tick[36]=((tx==8'd79 || tx==8'd80) && (ty==8'd35 || ty==8'd36)) && active_ticks[9];
    assign outer_tick[37]=((tx==8'd79 || tx==8'd80) && (ty==8'd32 || ty==8'd33)) && active_ticks[10];
    assign outer_tick[38]=((tx==8'd79 || tx==8'd80) && (ty==8'd29 || ty==8'd30)) && active_ticks[11];
    assign base_tick[13]=((tx==8'd85 || tx==8'd86) && (ty==8'd39 || ty==8'd40));
    assign outer_tick[39]=((tx==8'd85 || tx==8'd86) && (ty==8'd36 || ty==8'd37)) && active_ticks[6];
    assign outer_tick[40]=((tx==8'd86 || tx==8'd87) && (ty==8'd34 || ty==8'd35)) && active_ticks[7];
    assign outer_tick[41]=((tx==8'd87 || tx==8'd88) && (ty==8'd31 || ty==8'd32)) && active_ticks[8];
    assign base_tick[14]=((tx==8'd89 || tx==8'd90) && (ty==8'd43 || ty==8'd44));
    assign outer_tick[42]=((tx==8'd91 || tx==8'd92) && (ty==8'd41 || ty==8'd42)) && active_ticks[3];
    assign outer_tick[43]=((tx==8'd92 || tx==8'd93) && (ty==8'd39 || ty==8'd40)) && active_ticks[4];
    assign outer_tick[44]=((tx==8'd93 || tx==8'd94) && (ty==8'd37 || ty==8'd38)) && active_ticks[5];
    assign base_tick[15]=((tx==8'd92 || tx==8'd93) && (ty==8'd50 || ty==8'd51));
    assign outer_tick[45]=((tx==8'd94 || tx==8'd95) && (ty==8'd48 || ty==8'd49)) && active_ticks[0];
    assign outer_tick[46]=((tx==8'd96 || tx==8'd97) && (ty==8'd47 || ty==8'd48)) && active_ticks[1];
    assign outer_tick[47]=((tx==8'd98 || tx==8'd99) && (ty==8'd46 || ty==8'd47)) && active_ticks[2];
    wire ring_base=|base_tick,ring_active=|outer_tick;
    // Four breathing sizes; row spans are LUT constants, not circle arithmetic.
    function [5:0] core_span;
        input [8:0] row;
        begin case(row)
            9'd49:core_span=6'd12;
            9'd50:core_span=6'd17;
            9'd51:core_span=6'd20;
            9'd52:core_span=6'd22;
            9'd53:core_span=6'd24;
            9'd54:core_span=6'd26;
            9'd55:core_span=6'd27;
            9'd56:core_span=6'd27;
            9'd57:core_span=6'd27;
            9'd58:core_span=6'd27;
            9'd59:core_span=6'd27;
            9'd60:core_span=6'd27;
            9'd61:core_span=6'd26;
            9'd62:core_span=6'd24;
            9'd63:core_span=6'd22;
            9'd64:core_span=6'd20;
            9'd65:core_span=6'd17;
            9'd66:core_span=6'd12;
            9'd176:core_span=6'd11;
            9'd177:core_span=6'd16;
            9'd178:core_span=6'd20;
            9'd179:core_span=6'd23;
            9'd180:core_span=6'd25;
            9'd181:core_span=6'd26;
            9'd182:core_span=6'd28;
            9'd183:core_span=6'd29;
            9'd184:core_span=6'd29;
            9'd185:core_span=6'd29;
            9'd186:core_span=6'd29;
            9'd187:core_span=6'd29;
            9'd188:core_span=6'd29;
            9'd189:core_span=6'd28;
            9'd190:core_span=6'd26;
            9'd191:core_span=6'd25;
            9'd192:core_span=6'd23;
            9'd193:core_span=6'd20;
            9'd194:core_span=6'd16;
            9'd195:core_span=6'd11;
            9'd303:core_span=6'd9;
            9'd304:core_span=6'd16;
            9'd305:core_span=6'd20;
            9'd306:core_span=6'd23;
            9'd307:core_span=6'd25;
            9'd308:core_span=6'd27;
            9'd309:core_span=6'd29;
            9'd310:core_span=6'd30;
            9'd311:core_span=6'd31;
            9'd312:core_span=6'd31;
            9'd313:core_span=6'd31;
            9'd314:core_span=6'd31;
            9'd315:core_span=6'd31;
            9'd316:core_span=6'd31;
            9'd317:core_span=6'd30;
            9'd318:core_span=6'd29;
            9'd319:core_span=6'd27;
            9'd320:core_span=6'd25;
            9'd321:core_span=6'd23;
            9'd322:core_span=6'd20;
            9'd323:core_span=6'd16;
            9'd324:core_span=6'd9;
            9'd430:core_span=6'd6;
            9'd431:core_span=6'd15;
            9'd432:core_span=6'd20;
            9'd433:core_span=6'd23;
            9'd434:core_span=6'd26;
            9'd435:core_span=6'd28;
            9'd436:core_span=6'd30;
            9'd437:core_span=6'd31;
            9'd438:core_span=6'd32;
            9'd439:core_span=6'd33;
            9'd440:core_span=6'd33;
            9'd441:core_span=6'd33;
            9'd442:core_span=6'd33;
            9'd443:core_span=6'd33;
            9'd444:core_span=6'd33;
            9'd445:core_span=6'd32;
            9'd446:core_span=6'd31;
            9'd447:core_span=6'd30;
            9'd448:core_span=6'd28;
            9'd449:core_span=6'd26;
            9'd450:core_span=6'd23;
            9'd451:core_span=6'd20;
            9'd452:core_span=6'd15;
            9'd453:core_span=6'd6;
            default:core_span=0;
        endcase end
    endfunction
    wire [5:0] span=core_span({core_phase,pixel_y[8:2]});
    wire [9:0] dx=pixel_x>=CENTER_X ? pixel_x-CENTER_X:CENTER_X-pixel_x;
    wire core=!THEMED_UI && pixel_y>=180 && pixel_y<284 && span!=0 && dx<span;
    wire rim=core && dx+3>=span;
    wire highlight=core && dx+8>=span && dx+4<span && pixel_x<CENTER_X && pixel_y>=204 && pixel_y<232;
    wire inner=core && dx+7<span && pixel_y>=200 && pixel_y<264;
    wire equator=core && pixel_y>=230 && pixel_y<234;
    localparam [23:0] CORE_DARK={CORE_COLOR[23:16]>>2,CORE_COLOR[15:8]>>2,CORE_COLOR[7:0]>>2};
    localparam [23:0] CORE_MID={CORE_COLOR[23:16]>>1,CORE_COLOR[15:8]>>1,CORE_COLOR[7:0]>>1};
    // M5.1: fine orbital spectrum matched to the approved glass-core plate.
    // A one-pixel halo plus continuous thin spokes; no dark tile backing.
    // Four PCM energy bands remain authoritative. Geometry uses only constant
    // row bounds, comparisons and shifts; no multiplier, alpha or new clock.
    reg [15:0] fine_levels;
    always @(posedge pix_clk or negedge rst_n)
        if(!rst_n)fine_levels<=0;
        else if(snapshot_update)fine_levels<=levels[15:0];
    wire [9:0] dy=pixel_y>=CENTER_Y ? pixel_y-CENTER_Y:CENTER_Y-pixel_y;
    wire [5:0] len0=6'd2+{1'b0,fine_levels[3:0],1'b0};
    wire [5:0] len1=6'd2+{1'b0,fine_levels[7:4],1'b0};
    wire [5:0] len2=6'd1+{2'b0,fine_levels[11:8]};
    wire [5:0] len3=6'd2+{1'b0,fine_levels[15:12],1'b0};
    function [11:0] halo_bounds;
        input [5:0] row;
        begin case(row)
            6'd0:halo_bounds=12'he79;
            6'd1:halo_bounds=12'he38;
            6'd2:halo_bounds=12'he38;
            6'd3:halo_bounds=12'he38;
            6'd4:halo_bounds=12'he38;
            6'd5:halo_bounds=12'he38;
            6'd6:halo_bounds=12'he38;
            6'd7:halo_bounds=12'he38;
            6'd8:halo_bounds=12'he38;
            6'd9:halo_bounds=12'he38;
            6'd10:halo_bounds=12'he38;
            6'd11:halo_bounds=12'hdf7;
            6'd12:halo_bounds=12'hdf7;
            6'd13:halo_bounds=12'hdf7;
            6'd14:halo_bounds=12'hdf7;
            6'd15:halo_bounds=12'hdb6;
            6'd16:halo_bounds=12'hdb6;
            6'd17:halo_bounds=12'hdb6;
            6'd18:halo_bounds=12'hdb6;
            6'd19:halo_bounds=12'hd75;
            6'd20:halo_bounds=12'hd75;
            6'd21:halo_bounds=12'hd34;
            6'd22:halo_bounds=12'hd34;
            6'd23:halo_bounds=12'hd34;
            6'd24:halo_bounds=12'hcf3;
            6'd25:halo_bounds=12'hcf3;
            6'd26:halo_bounds=12'hcb2;
            6'd27:halo_bounds=12'hcb2;
            6'd28:halo_bounds=12'hc71;
            6'd29:halo_bounds=12'hc70;
            6'd30:halo_bounds=12'hc30;
            6'd31:halo_bounds=12'hbef;
            6'd32:halo_bounds=12'hbee;
            6'd33:halo_bounds=12'hbae;
            6'd34:halo_bounds=12'hb6d;
            6'd35:halo_bounds=12'hb2c;
            6'd36:halo_bounds=12'hb2b;
            6'd37:halo_bounds=12'haeb;
            6'd38:halo_bounds=12'haaa;
            6'd39:halo_bounds=12'ha69;
            6'd40:halo_bounds=12'ha28;
            6'd41:halo_bounds=12'h9e7;
            6'd42:halo_bounds=12'h9a6;
            6'd43:halo_bounds=12'h964;
            6'd44:halo_bounds=12'h923;
            6'd45:halo_bounds=12'h8a2;
            6'd46:halo_bounds=12'h860;
            6'd47:halo_bounds=12'h81f;
            6'd48:halo_bounds=12'h79d;
            6'd49:halo_bounds=12'h75c;
            6'd50:halo_bounds=12'h6da;
            6'd51:halo_bounds=12'h658;
            6'd52:halo_bounds=12'h5d5;
            6'd53:halo_bounds=12'h513;
            6'd54:halo_bounds=12'h48f;
            6'd55:halo_bounds=12'h38b;
            6'd56:halo_bounds=12'h281;
            6'd57:halo_bounds=12'h000;
            default:halo_bounds=0;
        endcase end
    endfunction
    wire [11:0] halo_limit=halo_bounds(dy[5:0]);
    wire halo=dy<=57 && dx>=halo_limit[5:0] && dx<=halo_limit[11:6];
    wire spoke0=dy<=1 && dx>=61 && dx<61+len0;
    wire spoke3=dx<=1 && dy>=61 && dy<61+len3;
    wire spoke2=(dx==dy || dx==dy+1) && dx>=44 && dx<44+len2;
    wire spoke1=((dx=={dy[8:0],1'b0}) || (dx=={dy[8:0],1'b0}+1)) && dx>=56 && dx<56+len1;
    wire spoke4=((dy=={dx[8:0],1'b0}) || (dy=={dx[8:0],1'b0}+1)) && dy>=56 && dy<56+len1;
    wire fine_spoke=spoke0 || spoke1 || spoke2 || spoke3 || spoke4;
    wire music_active=ui_state==3 || ui_state==4 || (M51_VISUAL && (ui_state==0 || ui_state==6 || ui_state==7));
    wire [23:0] ring_color=THEMED_UI ? (selected_song ? 24'hffe097:24'h8bfce3):SPECTRUM_COLOR;
    wire [23:0] halo_color=selected_song ? 24'hb9a268:24'h529c96;
    assign visible=music_active && (M51_VISUAL ? (halo || fine_spoke):(ring_base || ring_active || core));
    assign rgb=M51_VISUAL ? (fine_spoke ? ring_color:halo_color):
               ring_active || highlight ? ring_color:
               rim || equator ? CORE_COLOR:
               core ? (inner && core_phase>=2 ? CORE_MID:CORE_DARK):IDLE_COLOR;
endmodule
