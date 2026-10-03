`timescale 1ns/1ps
// Read-only pin-level SDHC fixture. No DUT-side sector injection or RAM preload.
// Only the official controller's CMD0/8/55/41/16/17 subset; CRC bytes ignored.
module m2v_sd_card_model #(parameter FORMAL_MEDIA=0,parameter FULLSCREEN=0)(input wire cs,sck,mosi,output reg miso=1,output integer read_commands=0);
    localparam IMAGE_BYTES=54+640*480*3;
    reg [7:0] pcm[0:3839999];
    reg [7:0] image[0:2*IMAGE_BYTES-1];
    string image0="../assets/card_image_0.bmp",image1="../assets/card_image_1.bmp";
    reg [7:0] rx=0,tx=255,command[0:5],queue[0:2047];
    integer bitpos=0,cmd_bytes=0,head=0,tail=0,attempts=0,init_mask=0;
    integer fd,count,i,base,offset;
    reg [31:0] argument;
    task enqueue(input [7:0] value);
        begin if(tail>=2048)$fatal(1,"SD_MODEL_QUEUE");queue[tail]=value;tail=tail+1;end
    endtask
    task respond;
        begin
            head=0;tail=0;argument={command[1],command[2],command[3],command[4]};
            enqueue(255);enqueue(255);
            case(command[0]&63)
                0:begin enqueue(1);init_mask=init_mask|1;end
                8:begin
                    if(argument!=32'h1aa)$fatal(1,"SD_CMD8");
                    enqueue(1);enqueue(0);enqueue(0);enqueue(1);enqueue(8'haa);init_mask=init_mask|2;
                end
                55:begin enqueue(1);init_mask=init_mask|4;end
                41:begin attempts=attempts+1;enqueue(attempts==1 ? 1:0);init_mask=init_mask|8;end
                16:begin if(argument!=512)$fatal(1,"SD_BLOCK_SIZE");enqueue(0);init_mask=init_mask|16;end
                17:begin
                    if(init_mask!=31)$fatal(1,"SD_READ_BEFORE_INIT");
                    read_commands=read_commands+1;
                    base=argument>=4096 ? IMAGE_BYTES:0;
                    if(FORMAL_MEDIA)base=0;
                    offset=(argument>=4096 ? argument-4096:argument)*512;
                    if(FORMAL_MEDIA && argument>=8192)offset=(argument-8192)*512;
                    if((!FORMAL_MEDIA || argument<8192) && offset>=IMAGE_BYTES+511)$fatal(1,"SD_FIXTURE_ADDRESS %0d",argument);
                    if(FORMAL_MEDIA && argument>=8192 && offset+512>3840000)$fatal(1,"SD_PCM_ADDRESS");
                    enqueue(0);repeat(5+argument%7)enqueue(255);enqueue(8'hfe);
                    for(i=0;i<512;i=i+1)
                        if(FORMAL_MEDIA && argument>=8192)enqueue(pcm[offset+i]);
                        else enqueue(offset+i<IMAGE_BYTES ? image[base+offset+i]:8'hff);
                    enqueue(255);enqueue(255);
                end
                default:$fatal(1,"SD_UNEXPECTED_CMD %0d",command[0]&63);
            endcase
        end
    endtask
    always @(posedge cs)begin bitpos=0;cmd_bytes=0;head=0;tail=0;rx=0;miso=1;end
    always @(negedge sck)if(!cs)begin
        if(bitpos==0)begin if(head<tail)begin tx=queue[head];head=head+1;end else tx=255;end
        miso=tx[7-bitpos];
    end
    always @(posedge sck)if(!cs)begin
        rx={rx[6:0],mosi};
        if(bitpos==7)begin
            bitpos=0;
            if(cmd_bytes!=0 || rx[7:6]==2'b01)begin
                command[cmd_bytes]=rx;cmd_bytes=cmd_bytes+1;
                if(cmd_bytes==6)begin respond;cmd_bytes=0;end
            end
        end else bitpos=bitpos+1;
    end
    initial begin
        if(FORMAL_MEDIA)begin
            image0=FULLSCREEN ? "../assets/ui/fullscreen_640x480_m2/ui_play_bg.bmp":"../assets/ui/current_640x480/ui_play_bg.bmp";
            fd=$fopen("../assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm","rb");
            if(!fd)$fatal(1,"SD_PCM_MISSING");count=$fread(pcm,fd);$fclose(fd);
            if(count!=3840000)$fatal(1,"SD_PCM_SHORT");
        end
        if($value$plusargs("image0=%s",image0))begin end
        if($value$plusargs("image1=%s",image1))begin end
        fd=$fopen(image0,"rb");if(!fd)$fatal(1,"SD_IMAGE0_MISSING");
        count=$fread(image,fd,0,IMAGE_BYTES);$fclose(fd);if(count!=IMAGE_BYTES)$fatal(1,"SD_IMAGE0_SHORT");
        fd=$fopen(image1,"rb");if(!fd)$fatal(1,"SD_IMAGE1_MISSING");
        count=$fread(image,fd,IMAGE_BYTES,IMAGE_BYTES);$fclose(fd);if(count!=IMAGE_BYTES)$fatal(1,"SD_IMAGE1_SHORT");
    end
endmodule
