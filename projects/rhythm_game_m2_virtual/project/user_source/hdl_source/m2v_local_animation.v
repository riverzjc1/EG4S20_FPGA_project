// Song01 HDV1: 64x32 RGB565 chroma-key patch, x2 display at (480,224).
// Separate back/front BRAMs; publication and acknowledgement only in blank.
// Bundled-data mailboxes carry audio-derived frame targets and completed banks.
module m2v_local_animation #(
 parameter integer FRAMES=60,LOOP=1,SAMPLES_PER_FRAME=1600,INTRO_PROFILE=0,CORE_PROFILE=0,FRAME_BITS=(CORE_PROFILE ? 7:6),
 parameter [31:0] FIRST_LBA=81920,INTRO_LBA=86016,SONG2_LBA=98304,
 parameter [15:0] CHROMA_KEY=(CORE_PROFILE ? 16'hf81f:16'h0000),
 parameter integer SECTOR_TIMEOUT=10000000
)(input wire rst_n,game_clk,sd_clk,pix_clk,
 input wire active,paused,sample_advance,intro_mode,song_select,input wire [22:0] sample_position,
 input wire frame_start,input wire [9:0] scan_x,scan_y,
 output reg sector_req,output reg [31:0] sector_addr,
 input wire sector_valid,sector_end,input wire [7:0] sector_data,
 output wire visible,output wire [23:0] rgb,
 output reg [31:0] loaded_frames,rejected_frames,late_frames,
 output reg [FRAME_BITS-1:0] displayed_frame);
 reg [1:0] game_release,sd_release,pix_release;
 always @(posedge game_clk or negedge rst_n)
  if(!rst_n)game_release<=0;else game_release<={game_release[0],1'b1};
 always @(posedge sd_clk or negedge rst_n)
  if(!rst_n)sd_release<=0;else sd_release<={sd_release[0],1'b1};
 always @(posedge pix_clk or negedge rst_n)
  if(!rst_n)pix_release<=0;else pix_release<={pix_release[0],1'b1};
 wire game_reset_n=game_release[1],sd_reset_n=sd_release[1],pix_reset_n=pix_release[1];
 reg [22:0] next_deadline;
 reg [FRAME_BITS-1:0] target,mail_frame;
 reg mail_active,mail_pause,mail_toggle,mail_intro,mail_song;
 reg [2:0] game_ack;
 reg mail_ack;
 always @(posedge game_clk or negedge game_reset_n)begin
  if(!game_reset_n)begin next_deadline<=SAMPLES_PER_FRAME;target<=0;mail_frame<=0;mail_active<=0;mail_pause<=0;mail_intro<=0;mail_song<=0;mail_toggle<=0;game_ack<=0;end
  else begin
   game_ack<={game_ack[1:0],mail_ack};
   if(!active)begin next_deadline<=SAMPLES_PER_FRAME;target<=0;end
   else if(sample_advance && !paused)begin
    if(sample_position>=next_deadline)begin
     next_deadline<=next_deadline+SAMPLES_PER_FRAME;
     if(target==FRAMES-1)begin if(LOOP && !(INTRO_PROFILE && intro_mode))target<=0;end else target<=target+1'b1;
    end
   end
   if(game_ack[2]==mail_toggle)begin
    mail_frame<=target;mail_active<=active;mail_pause<=paused;mail_intro<=INTRO_PROFILE && intro_mode;mail_song<=CORE_PROFILE && song_select;mail_toggle<=~mail_toggle;
   end
  end
 end
 reg [2:0] mail_sync,publish_ack_sync;
 reg sd_active,sd_pause,sd_intro,sd_song;
 reg [FRAME_BITS-1:0] desired;
 reg publish_toggle,publish_bank;
 reg [FRAME_BITS-1:0] publish_frame;
 reg publish_ack;
 localparam integer WORDS=CORE_PROFILE ? 4096:2048,ADDR_BITS=CORE_PROFILE ? 12:11;
 reg [15:0] bank0[0:WORDS-1];
 reg [15:0] bank1[0:WORDS-1];
 reg write_bank;
 reg ram_write;
 reg [ADDR_BITS-1:0] ram_address;
 reg [15:0] ram_data;
 // No resets on RAM ports: TD infers true dual-clock block RAM.
 always @(posedge sd_clk)begin
  if(ram_write && !write_bank)bank0[ram_address]<=ram_data;
  if(ram_write && write_bank)bank1[ram_address]<=ram_data;
 end
 reg [2:0] state;
 localparam IDLE=0,REQUEST=1,READ=2,PUBLISH=3,WAIT_ACK=4,DRAIN=5;
 reg [4:0] sector_index;
 reg [9:0] byte_count;
 reg [ADDR_BITS-1:0] word_address;
 reg [7:0] low_byte;
 reg [15:0] checksum,expected_checksum;
 reg header_ok,first_frame,session_aborted;
 reg [FRAME_BITS-1:0] loading_frame,last_frame;
 reg [23:0] timeout_count;
 reg timeout_expired;
 wire timeout_reached=SECTOR_TIMEOUT<2 ? timeout_count==SECTOR_TIMEOUT-1:timeout_expired;
 // Predict the next accepted idle-byte count; keep the original deadline.
 always @(posedge sd_clk or negedge sd_reset_n)
  if(!sd_reset_n)timeout_expired<=0;
  else timeout_expired<=state==READ && !sector_valid && timeout_count==SECTOR_TIMEOUT-2;
 wire new_mail=mail_sync[2]!=mail_ack;
 wire [31:0] frame_number={{(32-FRAME_BITS){1'b0}},desired};
 wire [31:0] frame_offset=CORE_PROFILE ? ((frame_number<<4)+frame_number):((frame_number<<3)+frame_number);
 always @(posedge sd_clk or negedge sd_reset_n)begin
  if(!sd_reset_n)begin
   mail_sync<=0;mail_ack<=0;sd_active<=0;sd_pause<=0;sd_intro<=0;sd_song<=0;desired<=0;
   publish_ack_sync<=0;publish_toggle<=0;publish_bank<=0;publish_frame<=0;
   write_bank<=1;ram_write<=0;ram_address<=0;ram_data<=0;state<=IDLE;sector_req<=0;sector_addr<=0;
   sector_index<=0;byte_count<=0;word_address<=0;low_byte<=0;
   checksum<=0;expected_checksum<=0;header_ok<=0;first_frame<=1;
   loading_frame<=0;last_frame<=0;timeout_count<=0;session_aborted<=0;
   loaded_frames<=0;rejected_frames<=0;late_frames<=0;
  end else begin
   mail_sync<={mail_sync[1:0],mail_toggle};publish_ack_sync<={publish_ack_sync[1:0],publish_ack};
   sector_req<=0;ram_write<=0;
   if(new_mail)begin
    mail_ack<=mail_sync[2];desired<=mail_frame;sd_active<=mail_active;sd_pause<=mail_pause;sd_intro<=mail_intro;sd_song<=mail_song;
    if(!mail_active)begin first_frame<=1;session_aborted<=1;end
   end
   case(state)
    IDLE:begin
     // These values are private to a transaction. Clearing while idle keeps
     // the wide next-frame comparison away from their clock enables.
     word_address<=0;expected_checksum<=0;
     if(sd_active && !sd_pause && (first_frame || desired!=last_frame))begin
     loading_frame<=first_frame ? 0:desired;
     sector_addr<=(sd_intro ? INTRO_LBA:(sd_song ? SONG2_LBA:FIRST_LBA))+(first_frame ? 0:frame_offset);
     sector_index<=0;checksum<=0;
     header_ok<=1;session_aborted<=0;state<=REQUEST;
     end
    end
    REQUEST:begin sector_req<=1;byte_count<=0;timeout_count<=0;state<=READ;end
    READ:begin
     timeout_count<=timeout_count+1'b1;
     if(sector_valid)begin
      timeout_count<=0;
      byte_count<=byte_count+1'b1;
      if(sector_index==0)begin
       case(byte_count)
        0:if(sector_data!=8'h48)header_ok<=0;
        1:if(sector_data!=8'h44)header_ok<=0;
        2:if(sector_data!=8'h56)header_ok<=0;
        3:if(sector_data!=8'h31)header_ok<=0;
        4:if(sector_data!={{(8-FRAME_BITS){1'b0}},loading_frame})header_ok<=0;
        5:if(sector_data!=64)header_ok<=0;
        6:if(sector_data!=(CORE_PROFILE ? 64:32))header_ok<=0;
        7:if(sector_data!=(CORE_PROFILE ? 1:0))header_ok<=0;
        8:expected_checksum[7:0]<=sector_data;
        9:expected_checksum[15:8]<=sector_data;
        default:begin end
       endcase
      end else begin
       checksum<=checksum+{8'd0,sector_data};
       if(!byte_count[0])low_byte<=sector_data;
       else begin
        ram_write<=1;ram_address<=word_address;ram_data<={sector_data,low_byte};
        word_address<=word_address+1'b1;
       end
      end
     end
     if(sector_end)begin
      if(byte_count!=512 || !header_ok || session_aborted || !sd_active)begin
       rejected_frames<=rejected_frames+1'b1;last_frame<=loading_frame;first_frame<=0;state<=IDLE;
      end else if(sector_index==(CORE_PROFILE ? 16:8))begin
       if(checksum==expected_checksum)state<=PUBLISH;
       else begin rejected_frames<=rejected_frames+1'b1;last_frame<=loading_frame;first_frame<=0;state<=IDLE;end
      end else begin sector_index<=sector_index+1'b1;sector_addr<=sector_addr+1'b1;state<=REQUEST;end
     end else if(timeout_reached)begin
      rejected_frames<=rejected_frames+1'b1;last_frame<=loading_frame;first_frame<=0;state<=DRAIN;
     end
    end
    // An accepted CMD17 cannot be cancelled; drain it before a new request.
    DRAIN:if(sector_end)state<=IDLE;
    PUBLISH:if(!sd_active || session_aborted)state<=IDLE;
     else if(!sd_pause)begin
      publish_bank<=write_bank;publish_frame<=loading_frame;
      publish_toggle<=~publish_toggle;state<=WAIT_ACK;
     end
    WAIT_ACK:if(publish_ack_sync[2]==publish_toggle)begin
     write_bank<=~publish_bank;last_frame<=loading_frame;first_frame<=session_aborted || !sd_active;
     loaded_frames<=loaded_frames+1'b1;
     if(desired!=loading_frame)late_frames<=late_frames+1'b1;
     state<=IDLE;
    end
    default:state<=IDLE;
   endcase
  end
 end
 reg [2:0] publish_sync,active_sync,pause_sync,intro_sync;
 reg front_bank,front_valid,in_rect;
 reg [15:0] read0,read1;
 wire [15:0] pixel565=front_bank ? read1:read0;
 wire intro_rect=INTRO_PROFILE && intro_sync[2];
 wire [9:0] rect_x=CORE_PROFILE ? 10'd256:(intro_rect ? 10'd256:10'd480),rect_y=CORE_PROFILE ? 10'd160:(intro_rect ? 10'd200:10'd224);
 wire [9:0] local_x=scan_x-rect_x,local_y=scan_y-rect_y;
 wire [ADDR_BITS-1:0] read_address=CORE_PROFILE ? {local_y[6:1],local_x[6:1]}:{local_y[5:1],local_x[6:1]};
 always @(posedge pix_clk)begin
  read0<=bank0[read_address];read1<=bank1[read_address];
 end
 always @(posedge pix_clk or negedge pix_reset_n)begin
  if(!pix_reset_n)begin publish_sync<=0;active_sync<=0;pause_sync<=0;intro_sync<=0;publish_ack<=0;
   front_bank<=0;front_valid<=0;in_rect<=0;displayed_frame<=0;end
  else begin
   publish_sync<={publish_sync[1:0],publish_toggle};
   active_sync<={active_sync[1:0],active};pause_sync<={pause_sync[1:0],paused};
   intro_sync<={intro_sync[1:0],INTRO_PROFILE && intro_mode};
   if(!active_sync[2])front_valid<=0;
   if(frame_start && publish_sync[2]!=publish_ack && !pause_sync[2])begin
    front_bank<=publish_bank;front_valid<=active_sync[2];
    displayed_frame<=publish_frame;publish_ack<=publish_sync[2];
   end
   in_rect<=scan_x>=rect_x && scan_x<rect_x+128 && scan_y>=rect_y && scan_y<rect_y+(CORE_PROFILE ? 128:64);
  end
 end
 assign visible=front_valid && active_sync[2] && in_rect && pixel565!=CHROMA_KEY;
 assign rgb={pixel565[15:11],pixel565[15:13],pixel565[10:5],pixel565[10:9],pixel565[4:0],pixel565[4:2]};
endmodule

