`timescale 1ns/1ps
// Read-only pin-level SDHC fixture. No DUT-side sector injection or RAM preload.
// Only the official controller's CMD0/8/55/41/16/17 subset; CRC bytes ignored.
module m2v_sd_card_model #(parameter OP_FIXTURE=0,parameter VISUAL_FIXTURE=0,parameter SONG_LIBRARY=0,parameter TF_CUSTOM=0,parameter FORMAL_MEDIA=0,parameter FULLSCREEN=0,parameter ANIMATION=0,parameter TOKEN_DELAY=0,parameter SONG2_SUPPORT=0,parameter WATCH_SUPPORT=0,parameter HYBRID_SUPPORT=0,parameter INTRO_FIXTURE=0,parameter CORE_PROFILE=0,parameter MENU_FIXTURE=0)(input wire cs,sck,mosi,output reg miso=1,output integer read_commands=0);
    reg [7:0] visual_media[0:(VISUAL_FIXTURE ? 16777216:1)-1];
    integer visual_bytes;
    reg [7:0] op_media[0:(OP_FIXTURE ? 5532672:1)-1];
    localparam IMAGE_BYTES=54+640*480*3;
    reg [7:0] custom_records[0:(TF_CUSTOM ? 16384:1)-1];
    reg [7:0] library3[0:(SONG_LIBRARY ? 8192:1)-1],library4[0:(SONG_LIBRARY ? 8192:1)-1];
    reg [7:0] library_pcm3[0:(SONG_LIBRARY ? 32768:1)-1],library_pcm4[0:(SONG_LIBRARY ? 32768:1)-1];
    reg [7:0] pcm[0:3839999];
    reg [7:0] local_media[0:(HYBRID_SUPPORT ? (CORE_PROFILE ? 1044480:276480):1)-1];
    reg [7:0] local_media2[0:(CORE_PROFILE && SONG2_SUPPORT ? 1044480:1)-1];
    reg [7:0] pcm2[0:(SONG2_SUPPORT ? 3840000:1)-1];
    reg [7:0] image[0:(ANIMATION ? 5:2)*IMAGE_BYTES-1];
    string image0="../assets/card_image_0.bmp",image1="../assets/card_image_1.bmp";
    reg [7:0] rx=0,tx=255,command[0:5],queue[0:2047];
    integer bitpos=0,cmd_bytes=0,head=0,tail=0,attempts=0,init_mask=0;
    integer fd,count,i,base,offset,frame;
    realtime first_read,last_read;
    integer bytes_read=0;
    string frame_path;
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
                    if(read_commands==1)first_read=$realtime;last_read=$realtime;bytes_read=bytes_read+512;
                    base=argument>=4096 ? IMAGE_BYTES:0;
                    if(FORMAL_MEDIA)base=0;
                    offset=(argument>=4096 ? argument-4096:argument)*512;
                    if(FORMAL_MEDIA && argument>=8192 && argument<16384)offset=(argument-8192)*512;
                    if(ANIMATION && argument>=16384 && argument<23588)begin
                        frame=(argument-16384)/1801;
                        if(frame>=4)$fatal(1,"SD_ANIMATION_FRAME");
                        base=(frame+1)*IMAGE_BYTES;offset=((argument-16384)%1801)*512;
                    end
                    if(WATCH_SUPPORT && argument>=65536 && argument<72740)begin
                        frame=(argument-65536)/1801;base=(frame+1)*IMAGE_BYTES;offset=((argument-65536)%1801)*512;
                    end
                    if(SONG2_SUPPORT && argument>=32768 && argument<40268)offset=(argument-32768)*512;
                    if(SONG2_SUPPORT && argument>=24576 && argument<26377)begin base=0;offset=(argument-24576)*512;end
                    if(!(SONG_LIBRARY && argument>=262144 && argument<1441792) && (!FORMAL_MEDIA || argument<8192 || (ANIMATION && argument>=16384 && argument<23588) || (SONG2_SUPPORT && argument>=24576 && argument<26377)) && offset>=IMAGE_BYTES+511)$fatal(1,"SD_FIXTURE_ADDRESS %0d",argument);
                    if(FORMAL_MEDIA && argument>=8192 && argument<16384 && offset+512>3840000)$fatal(1,"SD_PCM_ADDRESS");
                    if(CORE_PROFILE && argument>=110592 && argument<112393)begin base=0;offset=(argument-110592)*512;end
                    if(CORE_PROFILE && SONG2_SUPPORT && argument>=112640 && argument<114441)begin base=IMAGE_BYTES;offset=(argument-112640)*512;end
                    enqueue(0);repeat(5+argument%7+TOKEN_DELAY)enqueue(255);enqueue(8'hfe);
                    for(i=0;i<512;i=i+1)
                        // Short M5.1 intro transaction fixture reuses known test
                        // bytes, not a production music/intro asset.
                        if(OP_FIXTURE && argument>=147456 && argument<152859)
                            enqueue(op_media[(argument-147456)*512+i]);
                        else if(OP_FIXTURE && argument>=190680 && argument<196083)
                            enqueue(op_media[2766336+(argument-190680)*512+i]);
                        else if(VISUAL_FIXTURE && argument>=393216 && argument<425984)
                            enqueue((argument-393216)*512+i<visual_bytes ? visual_media[(argument-393216)*512+i]:8'hff);
                        else if(SONG_LIBRARY && argument>=262144 && argument<262160)enqueue(library3[(argument-262144)*512+i]);
                        else if(SONG_LIBRARY && argument>=327680 && argument<327696)enqueue(library4[(argument-327680)*512+i]);
                        else if(SONG_LIBRARY && argument>=262160 && argument<262224)enqueue(library_pcm3[(argument-262160)*512+i]);
                        else if(SONG_LIBRARY && argument>=327696 && argument<327760)enqueue(library_pcm4[(argument-327696)*512+i]);
                        // Unused B headers retain unrelated raw-card bytes.
                        // Exercise the real SPI path without assuming erased FF.
                        else if(SONG_LIBRARY && (argument==294912 || argument==360448))begin
                            case(i%4)
                                0:enqueue((argument==294912 ? 8'h2e:8'hc3)+i/4);
                                1:enqueue(argument==294912 ? 8'h8c:8'h88);
                                2:enqueue(8'hb4);
                                3:enqueue(8'h02);
                            endcase
                        end
                        else if(SONG_LIBRARY && argument>=262144 && argument<1441792)enqueue(8'hff);
                        else if(TF_CUSTOM && argument>=131072 && argument<131104)enqueue(custom_records[(argument-131072)*512+i]);
                        else if(MENU_FIXTURE && argument>=106496 && argument<106509)enqueue(pcm[(argument-106496)*512+i]);
                        else if(CORE_PROFILE && SONG2_SUPPORT && argument>=98304 && argument<100344)enqueue(local_media2[(argument-98304)*512+i]);
                        else if(CORE_PROFILE && argument>=94208 && argument<96248)enqueue(local_media[(argument-94208)*512+i]);
                        else if(INTRO_FIXTURE && argument>=90112 && argument<90125)enqueue(pcm[(argument-90112)*512+i]);
                        else if(INTRO_FIXTURE && argument>=86016 && argument<86556)enqueue(local_media[(argument-86016)*512+i]);
                        else if(HYBRID_SUPPORT && argument>=81920 && argument<82460)enqueue(local_media[(argument-81920)*512+i]);
                        else if(SONG2_SUPPORT && argument>=32768 && argument<40268)enqueue(pcm2[offset+i]);
                        else if(FORMAL_MEDIA && argument>=8192 && argument<16384)enqueue(pcm[offset+i]);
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
        if(OP_FIXTURE)begin
            fd=$fopen("op_media.bin","rb");if(!fd)$fatal(1,"OP fixture missing");
            count=$fread(op_media,fd);$fclose(fd);if(count!=5532672)$fatal(1,"OP fixture truncated");
        end
        if(VISUAL_FIXTURE)begin
            fd=$fopen("visual_media.bin","rb");if(!fd)$fatal(1,"VISUAL fixture missing");
            visual_bytes=$fread(visual_media,fd);$fclose(fd);
            if(visual_bytes<8192)$fatal(1,"VISUAL fixture truncated");
        end
        if(SONG_LIBRARY)begin
            $readmemh("record3.hex",library3);$readmemh("record4.hex",library4);
            fd=$fopen("library3_audio.pcm","rb");count=$fread(library_pcm3,fd);$fclose(fd);if(count!=32768)$fatal(1,"Song03 PCM prefix missing");
            fd=$fopen("library4_audio.pcm","rb");count=$fread(library_pcm4,fd);$fclose(fd);if(count!=32768)$fatal(1,"Song04 PCM prefix missing");
        end
        if(TF_CUSTOM)begin
            for(i=0;i<16384;i=i+1)custom_records[i]=8'hff;
            if(SONG_LIBRARY)$readmemh("record_custom.hex",custom_records,0,8191);
            else $readmemh("tf_s4.hex",custom_records,0,8191);
        end
        if(FORMAL_MEDIA)begin
            image0=FULLSCREEN ? "../assets/ui/fullscreen_640x480_m2/ui_play_bg.bmp":"../assets/ui/current_640x480/ui_play_bg.bmp";
            fd=$fopen("../assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm","rb");
            if(!fd)$fatal(1,"SD_PCM_MISSING");count=$fread(pcm,fd);$fclose(fd);
            if(count!=3840000)$fatal(1,"SD_PCM_SHORT");
        end
        if(SONG2_SUPPORT)begin
            fd=$fopen("../assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm","rb");
            if(!fd)$fatal(1,"SD_SONG2_PCM_MISSING");count=$fread(pcm2,fd);$fclose(fd);
            if(count!=3840000)$fatal(1,"SD_SONG2_PCM_PREFIX_SHORT");
        end
        if($value$plusargs("image0=%s",image0))begin end
        if($value$plusargs("image1=%s",image1))begin end
        if(HYBRID_SUPPORT)begin
            fd=$fopen(CORE_PROFILE ? "../assets/ui/m52_living_core_v01/song01/hybrid/local_animation.bin":"../assets/songs/demo_song_01/hybrid_v02/local_animation.bin","rb");
            if(!fd)$fatal(1,"SD_LOCAL_MISSING");count=$fread(local_media,fd);$fclose(fd);
            if(count!=(CORE_PROFILE ? 1044480:276480))$fatal(1,"SD_LOCAL_SHORT");
        end
        if(CORE_PROFILE && SONG2_SUPPORT)begin
            fd=$fopen("../assets/ui/m52_living_core_v01/song02/hybrid/local_animation.bin","rb");
            if(!fd)$fatal(1,"SD_LOCAL2_MISSING");count=$fread(local_media2,fd);$fclose(fd);
            if(count!=1044480)$fatal(1,"SD_LOCAL2_SHORT");
            image1="../assets/ui/m52_living_core_v01/song02/background.bmp";
        end
        if(WATCH_SUPPORT)image0="../assets/ui/themes_20261004/song01/play_640x480.bmp";
        if(CORE_PROFILE)image0="../assets/ui/m52_living_core_v01/song01/background.bmp";
        fd=$fopen(image0,"rb");if(!fd)$fatal(1,"SD_IMAGE0_MISSING");
        count=$fread(image,fd,0,IMAGE_BYTES);$fclose(fd);if(count!=IMAGE_BYTES)$fatal(1,"SD_IMAGE0_SHORT");
        if(ANIMATION)begin
            for(frame=0;frame<4;frame=frame+1)begin
                frame_path=$sformatf("../assets/songs/demo_song_01/generated/frames/frame_%04d.bmp",frame);
                fd=$fopen(frame_path,"rb");if(!fd)$fatal(1,"SD_ANIMATION_MISSING");
                count=$fread(image,fd,(frame+1)*IMAGE_BYTES,IMAGE_BYTES);$fclose(fd);
                if(count!=IMAGE_BYTES)$fatal(1,"SD_ANIMATION_SHORT");
            end
        end
        if(!ANIMATION)begin
        fd=$fopen(image1,"rb");if(!fd)$fatal(1,"SD_IMAGE1_MISSING");
        count=$fread(image,fd,IMAGE_BYTES,IMAGE_BYTES);$fclose(fd);if(count!=IMAGE_BYTES)$fatal(1,"SD_IMAGE1_SHORT");end
    end
endmodule
