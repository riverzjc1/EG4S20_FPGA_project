// Formal Demo Song 01: raw 48 kHz signed little-endian mono PCM sectors.
// One SD reader is shared after the BMP load. 1024 samples cover >21 ms.
// Gray pointers cross domains; RAM reads are synchronous for BRAM inference.
// The game owns the sample tick: this module never changes gameplay timing.
module m2v_demo_audio #(
    parameter [31:0] FIRST_SECTOR=32'd8192,
    parameter integer SAMPLE_COUNT=1920000,SAMPLE_BITS=21,SONG2_ENABLE=0,SONG2_SAMPLES=4320000,
    parameter [31:0] SONG2_FIRST_SECTOR=32768,INTRO_FIRST_SECTOR=90112,
    parameter integer INTRO_ENABLE=0,INTRO_SAMPLES=96000,MENU_ENABLE=0,MENU_SAMPLES=768000,
    parameter [31:0] MENU_FIRST_SECTOR=106496,
    parameter integer DYNAMIC_AUDIO=0
)(
    input wire rst_n,sd_clk,game_clk,session_live,media_ready,take,song_select,intro_mode,menu_mode,
    input wire dynamic_enable,input wire [31:0] dynamic_lba,input wire [22:0] dynamic_samples,
    output reg sector_req,
    output reg [31:0] sector_addr,
    input wire [7:0] sector_data,
    input wire sector_valid,sector_end,
    output wire busy,
    output wire signed [23:0] pcm,
    output wire [SAMPLE_BITS-1:0] sample_position,
    output wire sample_advance,
    output reg primed,underflow
);
    reg [2:0] song_sync_sd;
    reg [2:0] intro_sync_sd,menu_sync_sd;
    // Bundled source descriptor is held with session_live low throughout load
    // and a 32-game-clock settling interval, then frozen for the whole session.
    reg [55:0] descriptor_s1,descriptor_s2,descriptor_s3;
    reg dynamic_sd,dynamic_game;
    reg [31:0] dynamic_first,dynamic_last;
    reg [22:0] dynamic_count_game;
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)begin descriptor_s1<=0;descriptor_s2<=0;descriptor_s3<=0;dynamic_sd<=0;dynamic_first<=0;dynamic_last<=0;end
        else begin
            descriptor_s1<={DYNAMIC_AUDIO && dynamic_enable,dynamic_lba,dynamic_samples};
            descriptor_s2<=descriptor_s1;descriptor_s3<=descriptor_s2;
            if(!session_live)begin
                dynamic_sd<=descriptor_s3[55];dynamic_first<=descriptor_s3[54:23];
                dynamic_last<=descriptor_s3[54:23]+{17'd0,descriptor_s3[22:8]};
            end
        end
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)begin dynamic_game<=0;dynamic_count_game<=0;end
        else if(!session_live)begin dynamic_game<=DYNAMIC_AUDIO && dynamic_enable;dynamic_count_game<=dynamic_samples;end
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)menu_sync_sd<=0;else menu_sync_sd<={menu_sync_sd[1:0],MENU_ENABLE && menu_mode};
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)intro_sync_sd<=0;else intro_sync_sd<={intro_sync_sd[1:0],INTRO_ENABLE && intro_mode};
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)song_sync_sd<=0;else song_sync_sd<={song_sync_sd[1:0],song_select};
    // Latch the source while the shared session is down. A lifecycle decode
    // must never change the range of an accepted or about-to-be-issued CMD17.
    reg [1:0] source_sd,source_game;
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)source_sd<=0;
        else if(!session_live)source_sd<=intro_sync_sd[2] ? 1:menu_sync_sd[2] ? 2:(SONG2_ENABLE && song_sync_sd[2]) ? 3:0;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)source_game<=0;
        else if(!session_live)source_game<=(INTRO_ENABLE && intro_mode) ? 1:(MENU_ENABLE && menu_mode) ? 2:(SONG2_ENABLE && song_select) ? 3:0;
    wire use_intro_sd=INTRO_ENABLE && (MENU_ENABLE ? source_sd==1:intro_sync_sd[2]);
    wire use_menu_sd=MENU_ENABLE && source_sd==2;
    wire use_song2_sd=MENU_ENABLE ? source_sd==3:(SONG2_ENABLE && song_sync_sd[2]);
    wire [31:0] first_sector=use_intro_sd ? INTRO_FIRST_SECTOR:use_menu_sd ? MENU_FIRST_SECTOR:(DYNAMIC_AUDIO && dynamic_sd) ? dynamic_first:use_song2_sd ? SONG2_FIRST_SECTOR:FIRST_SECTOR;
    wire [SAMPLE_BITS-1:0] sample_count=MENU_ENABLE ? ((INTRO_ENABLE && source_game==1) ? INTRO_SAMPLES:source_game==2 ? MENU_SAMPLES:(DYNAMIC_AUDIO && dynamic_game) ? dynamic_count_game:source_game==3 ? SONG2_SAMPLES:SAMPLE_COUNT):
        (DYNAMIC_AUDIO && dynamic_game && !intro_mode) ? dynamic_count_game:
        (INTRO_ENABLE && intro_mode) ? INTRO_SAMPLES:(SONG2_ENABLE && song_select) ? SONG2_SAMPLES:SAMPLE_COUNT;
    wire [31:0] last_sector=use_intro_sd ? INTRO_FIRST_SECTOR+((INTRO_SAMPLES+255)/256):use_menu_sd ? MENU_FIRST_SECTOR+((MENU_SAMPLES+255)/256):(DYNAMIC_AUDIO && dynamic_sd) ? dynamic_last:use_song2_sd ? SONG2_FIRST_SECTOR+((SONG2_SAMPLES+255)/256):FIRST_SECTOR+((SAMPLE_COUNT+255)/256);
    wire session_rst_n=rst_n && session_live;
    reg [1:0] sd_release,game_release;
    always @(posedge sd_clk or negedge session_rst_n)
        if(!session_rst_n)sd_release<=0;else sd_release<={sd_release[0],1'b1};
    always @(posedge game_clk or negedge session_rst_n)
        if(!session_rst_n)game_release<=0;else game_release<={game_release[0],1'b1};
    wire sd_run=sd_release[1],game_run=game_release[1];

    // Keep sector transaction state under GLOBAL reset: a menu/result reset
    // must drain an already issued SD command before starting a new session.
    reg inflight;
    reg aborted;
    reg [1:0] live_sync;
    reg [9:0] byte_count;
    reg [7:0] low_byte;
    reg [31:0] next_sector;
    // Compare the sector halves before the FIFO/transaction admission logic.
    // Wait for both comparison stages after a changed pointer or session.
    // Preserve parallel nibble results so area mapping cannot rebuild a ripple.
    (* keep = "true" *) wire [3:0] range_hi_nibble_lt,range_hi_nibble_eq;
    (* keep = "true" *) wire [3:0] range_lo_nibble_lt,range_lo_nibble_eq;
    genvar range_nibble;
    generate for(range_nibble=0;range_nibble<4;range_nibble=range_nibble+1)begin: range_nibbles
        assign range_hi_nibble_lt[range_nibble]=next_sector[16+range_nibble*4+:4]<last_sector[16+range_nibble*4+:4];
        assign range_hi_nibble_eq[range_nibble]=next_sector[16+range_nibble*4+:4]==last_sector[16+range_nibble*4+:4];
        assign range_lo_nibble_lt[range_nibble]=next_sector[range_nibble*4+:4]<last_sector[range_nibble*4+:4];
        assign range_lo_nibble_eq[range_nibble]=next_sector[range_nibble*4+:4]==last_sector[range_nibble*4+:4];
    end endgenerate
    wire range_hi_less_comb=range_hi_nibble_lt[3] || (range_hi_nibble_eq[3] && range_hi_nibble_lt[2]) ||
        ((&range_hi_nibble_eq[3:2]) && range_hi_nibble_lt[1]) || ((&range_hi_nibble_eq[3:1]) && range_hi_nibble_lt[0]);
    wire range_lo_less_comb=range_lo_nibble_lt[3] || (range_lo_nibble_eq[3] && range_lo_nibble_lt[2]) ||
        ((&range_lo_nibble_eq[3:2]) && range_lo_nibble_lt[1]) || ((&range_lo_nibble_eq[3:1]) && range_lo_nibble_lt[0]);
    reg range_hi_lt,range_hi_eq,range_lo_lt,sector_in_range;
    reg [1:0] range_ready;
    wire range_valid=&range_ready;
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)begin
            range_hi_lt<=0;range_hi_eq<=0;range_lo_lt<=0;
            sector_in_range<=0;range_ready<=0;
        end else begin
            range_hi_lt<=range_hi_less_comb;
            range_hi_eq<=next_sector[31:16]==last_sector[31:16];
            range_lo_lt<=range_lo_less_comb;
            sector_in_range<=range_hi_lt || (range_hi_eq && range_lo_lt);
            if(!sd_run || !session_live || sector_req)range_ready<=0;
            else range_ready<={range_ready[0],1'b1};
        end
    reg [10:0] wbin,wgray,rbin,rgray;
    reg [10:0] rgray_s1,rgray_s2,wgray_s1,wgray_s2;
    reg [15:0] memory [0:1023];
    reg [15:0] read_sample;
    reg [SAMPLE_BITS-1:0] played;
    function [10:0] gray_to_bin;
        input [10:0] g;
        integer k;
        begin
            // Independent reductions permit balanced XOR trees for every bit.
            for(k=0;k<11;k=k+1)gray_to_bin[k]=^(g >> k);
        end
    endfunction
    // Keep the SD Gray prefix stages separate: at most four XOR levels.
    // These are combinational wires; the existing read_bin_sd latency is unchanged.
    (* keep = "true" *) wire [10:0] read_gray_prefix1=rgray_s2^(rgray_s2>>1);
    (* keep = "true" *) wire [10:0] read_gray_prefix2=read_gray_prefix1^(read_gray_prefix1>>2);
    (* keep = "true" *) wire [10:0] read_gray_prefix4=read_gray_prefix2^(read_gray_prefix2>>4);
    wire [10:0] read_gray_binary=read_gray_prefix4^(read_gray_prefix4>>8);
    // Registered Gray decode removes the 100MHz decode/subtract/admit chain.
    // Older read pointer is conservative: it can delay a sector, never overfill.
    reg [10:0] read_bin_sd;
    wire [10:0] used=wbin-read_bin_sd;
    wire empty=(rgray==wgray_s2);
    wire push=sd_run && inflight && !aborted && sector_valid && byte_count[0];
    wire pop=game_run && take && !empty && played<sample_count;
    assign sample_position=played;
    assign sample_advance=pop;
    assign busy=inflight;
    assign pcm=(!game_run || empty || played>=sample_count) ? 24'sd0 : {read_sample,8'b0};
    always @(posedge sd_clk)if(push)memory[wbin[9:0]]<={sector_data,low_byte};
    always @(posedge game_clk)read_sample<=memory[rbin[9:0]];
    always @(posedge sd_clk or negedge session_rst_n)begin
        if(!session_rst_n)begin wbin<=0;wgray<=0;rgray_s1<=0;rgray_s2<=0;read_bin_sd<=0;end
        else if(sd_run)begin
            rgray_s1<=rgray;rgray_s2<=rgray_s1;read_bin_sd<=read_gray_binary;
            if(push)begin wbin<=wbin+1'b1;wgray<=((wbin+1'b1)>>1)^(wbin+1'b1);end
        end
    end
    always @(posedge game_clk or negedge session_rst_n)begin
        if(!session_rst_n)begin rbin<=0;rgray<=0;wgray_s1<=0;wgray_s2<=0;played<=0;underflow<=0;primed<=0;end
        else if(game_run)begin
            wgray_s1<=wgray;wgray_s2<=wgray_s1;
            if((gray_to_bin(wgray_s2)-rbin)>=11'd768)primed<=1;
            if(take && played<sample_count)begin
                if(empty)underflow<=1;
                else begin
                    rbin<=rbin+1'b1;rgray<=((rbin+1'b1)>>1)^(rbin+1'b1);
                    played<=played+1'b1;
                end
            end
        end
    end
    always @(posedge sd_clk or negedge rst_n)begin
        if(!rst_n)begin
            inflight<=0;aborted<=0;live_sync<=0;byte_count<=0;low_byte<=0;
            sector_req<=0;sector_addr<=FIRST_SECTOR;next_sector<=FIRST_SECTOR;
        end else begin
            live_sync<={live_sync[0],session_live};sector_req<=0;
            if(!session_live)begin aborted<=1;next_sector<=first_sector;end
            if(inflight)begin
                if(sector_valid)begin
                    byte_count<=byte_count+1'b1;
                    if(!byte_count[0])low_byte<=sector_data;
                end
                if(sector_end)begin inflight<=0;byte_count<=0;end
            end else if(sd_run && live_sync[1] && media_ready && used<=11'd512 &&
                        range_valid && sector_in_range)begin
                sector_req<=1;sector_addr<=next_sector;next_sector<=next_sector+1'b1;
                inflight<=1;aborted<=0;byte_count<=0;
            end
        end
    end
endmodule
