`timescale 1ns/1ps
// Independent test-only TMDS/TERC4 decoder. Protocol field cross-reference:
// https://github.com/hdl-util/hdmi/tree/master/src (packet_assembler,
// audio_sample_packet, audio_clock_regeneration_packet, tmds_channel).
// No transmitter hierarchy is read. Expected data enters only at public ports.
module m2v_hdmi_sink(
    input wire clk,rst_n,
    input wire [9:0] c0,c1,c2,
    input wire video_valid,video_ready,video_user,video_last,
    input wire [23:0] video_data,
    input wire audio_valid,
    input wire [23:0] audio_left,audio_right,
    output integer pixels=0,lines=0,audio_samples=0,acr_packets=0,info_packets=0
);
    reg [23:0] video_q[0:4095];
    reg [47:0] audio_q[0:4095];
    integer vw=0,vr=0,aw=0,ar=0,input_x=0,output_x=0;
    integer mode=0,guard_count=0,packet_pos=0,packets=0;
    reg [31:0] header=0;
    reg [63:0] payload[0:3];
    integer a,b,c,j,k,checksum;
    reg [23:0] decoded;
    reg [19:0] cts,n;
    function automatic integer control(input [9:0] w);
        case(w)
            10'b1101010100:control=0;
            10'b0010101011:control=1;
            10'b0101010100:control=2;
            10'b1010101011:control=3;
            default:control=-1;
        endcase
    endfunction
    function automatic integer terc(input [9:0] w);
        case(w)
            10'b1010011100:terc=0;10'b1001100011:terc=1;
            10'b1011100100:terc=2;10'b1011100010:terc=3;
            10'b0101110001:terc=4;10'b0100011110:terc=5;
            10'b0110001110:terc=6;10'b0100111100:terc=7;
            10'b1011001100:terc=8;10'b0100111001:terc=9;
            10'b0110011100:terc=10;10'b1011000110:terc=11;
            10'b1010001110:terc=12;10'b1001110001:terc=13;
            10'b0101100011:terc=14;10'b1011000011:terc=15;
            default:terc=-1;
        endcase
    endfunction
    function automatic [7:0] video_decode(input [9:0] w);
        reg [7:0] q;integer bit_no;
        begin
            q=w[7:0]^{8{w[9]}};
            video_decode[0]=q[0];
            for(bit_no=1;bit_no<8;bit_no=bit_no+1)
                video_decode[bit_no]=q[bit_no]^q[bit_no-1]^!w[8];
        end
    endfunction
    function automatic [7:0] ecc(input [63:0] word,input integer length);
        reg [7:0] value;integer bit_no;
        begin
            value=0;
            for(bit_no=0;bit_no<length;bit_no=bit_no+1)
                value=(value>>1)^((value[0]^word[bit_no]) ? 8'h83:8'h00);
            ecc=value;
        end
    endfunction
    always @(posedge clk)begin
        if(!rst_n)begin vw=0;aw=0;input_x=0;end
        else begin
            if(video_valid && video_ready)begin
                if(video_last!==(input_x==639))$fatal(1,"S4_AXIS_EOL: x=%0d last=%b",input_x,video_last);
                if(video_user && input_x!=0)$fatal(1,"S4_AXIS_SOF");
                input_x=(input_x+1)%640;
                video_q[vw%4096]=video_data;vw=vw+1;
                if(vw-vr>4096)$fatal(1,"S4_VIDEO_BACKLOG");
            end
            if(audio_valid)begin
                audio_q[aw%4096]={audio_right,audio_left};aw=aw+1;
                if(aw-ar>4096)$fatal(1,"S4_AUDIO_BACKLOG");
            end
        end
    end
    task check_packet;
        begin
            if(header[31:24]!==ecc({32'd0,header},24))$fatal(1,"S4_HEADER_ECC: %h",header);
            for(j=0;j<4;j=j+1)
                if(payload[j][63:56]!==ecc(payload[j],56))$fatal(1,"S4_PAYLOAD_ECC: type=%h sub=%0d",header[7:0],j);
            packets=packets+1;
            case(header[7:0])
                8'h02:begin
                    if(header[12])$fatal(1,"S4_AUDIO_LAYOUT");
                    for(j=0;j<4;j=j+1)if(header[8+j])begin
                        if(ar>=aw || payload[j][47:0]!==audio_q[ar%4096])
                            $fatal(1,"S4_AUDIO_DATA: sample=%0d got=%h expected=%h sent=%0d",ar,payload[j][47:0],audio_q[ar%4096],aw);
                        if((^{payload[j][23:0],payload[j][51:48]})!==0 || (^{payload[j][47:24],payload[j][55:52]})!==0)
                            $fatal(1,"S4_AUDIO_PARITY");
                        ar=ar+1;audio_samples=audio_samples+1;
                    end
                end
                8'h01:begin
                    cts={payload[0][11:8],payload[0][23:16],payload[0][31:24]};
                    n={payload[0][35:32],payload[0][47:40],payload[0][55:48]};
                    if(n!=6144 || cts<24995 || cts>25005)$fatal(1,"S4_ACR: N=%0d CTS=%0d",n,cts);
                    for(j=1;j<4;j=j+1)if(payload[j]!==payload[0])$fatal(1,"S4_ACR_REPLICAS");
                    acr_packets=acr_packets+1;
                end
                8'h82,8'h84,8'h83:begin
                    checksum=header[7:0]+header[15:8]+header[23:16];
                    for(j=0;j<=header[23:16];j=j+1)checksum=checksum+((payload[j/7]>>((j%7)*8))&255);
                    if((checksum&255)!=0)$fatal(1,"S4_INFO_CHECKSUM type=%h",header[7:0]);
                    info_packets=info_packets+1;
                end
                8'h00,8'h03:begin end
                default:$fatal(1,"S4_UNEXPECTED_PACKET %h",header[7:0]);
            endcase
        end
    endtask
    always @(negedge clk)begin
        if(!rst_n)begin vr=0;ar=0;mode=0;guard_count=0;packet_pos=0;output_x=0;end
        else if((^{c0,c1,c2})!==1'bx)begin
            if(c0==10'b1011001100 && c1==10'b0100110011 && c2==10'b1011001100)begin
                guard_count=guard_count+1;
                if(guard_count==2)begin mode=1;output_x=0;end
            end else if(c1==10'b0100110011 && c2==10'b0100110011 && terc(c0)>=12)begin
                if(mode==2 && packet_pos!=0)$fatal(1,"S4_SHORT_ISLAND");
                guard_count=0;mode=2;packet_pos=0;
            end else if(control(c0)>=0 && control(c1)>=0 && control(c2)>=0)begin
                if(mode==1 && output_x!=640)$fatal(1,"S4_VIDEO_LINE: pixels=%0d",output_x);
                if(mode==2 && packet_pos!=0)$fatal(1,"S4_SHORT_PACKET");
                mode=0;guard_count=0;
            end else if(mode==1)begin
                decoded={video_decode(c2),video_decode(c1),video_decode(c0)};
                if(vr>=vw || decoded!==video_q[vr%4096])
                    $fatal(1,"S4_VIDEO_DATA: pixel=%0d got=%h expected=%h sent=%0d",vr,decoded,video_q[vr%4096],vw);
                vr=vr+1;pixels=pixels+1;output_x=output_x+1;
                if(output_x==640)lines=lines+1;
            end else if(mode==2)begin
                a=terc(c0);b=terc(c1);c=terc(c2);
                if(a<0 || b<0 || c<0)$fatal(1,"S4_TERC4");
                header[packet_pos]=(a>>2)&1;
                for(k=0;k<4;k=k+1)begin
                    payload[k][2*packet_pos]=(b>>k)&1;
                    payload[k][2*packet_pos+1]=(c>>k)&1;
                end
                if(packet_pos==31)begin check_packet;packet_pos=0;end
                else packet_pos=packet_pos+1;
            end
        end
    end
endmodule
