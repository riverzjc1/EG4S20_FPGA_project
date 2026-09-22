`timescale 1ns/1ps
module tb_m2v_s4_hdmi #(parameter EARLY_SOF=1, parameter CORRUPT=0);
    reg clk=0,serial_clk=0,rst_n=0;
    always #20 clk=~clk;
    always #4 serial_clk=~serial_clk;
    wire hs,vs,de;
    wire [7:0] r,g,b;
    color_bar timing(.clk(clk),.rst(!rst_n),.hs(hs),.vs(vs),.de(de),.rgb_r(r),.rgb_g(g),.rgb_b(b));
    wire user,valid,last,ready,locked,sof_early;
    wire [23:0] data;
    m2v_video_axis axis(.clk(clk),.rst_n(rst_n),.vs(vs),.de(de),.rgb({r,g,b}),
        .user(user),.valid(valid),.last(last),.data(data),.sof_early(sof_early));
    reg [31:0] acc=0;
    reg audio_valid=0;
    reg [23:0] left=0,right=0;
    integer audio_sent=0;
    always @(posedge clk) begin
        audio_valid<=0;
        if(!rst_n) begin acc<=0;left<=0;right<=0;end
        else if(acc+48000>=25000000)begin
            acc<=acc+48000-25000000;audio_valid<=1;
            left<=24'h120000+audio_sent;right<=24'hfedfff-audio_sent;audio_sent<=audio_sent+1;
        end else acc<=acc+48000;
    end
    wire acr_valid;wire [19:0] cts,n;
    audio_arc_calculate acr(.I_clk(clk),.I_rst(!rst_n),.I_audio_valid(audio_valid),.O_acr_valid(acr_valid),.O_acr_cts(cts),.O_acr_n(n));
    wire [9:0] c0,c1,c2,cc;
    tri1 sda;wire scl;
    hdmi_1_4b_transmitter_core_wrapper #(.DEVICE("EG"),.HTOTAL(800),.HSA(96),.HFP(16),.HBP(48),.HACTIVE(640),
        .VTOTAL(525),.VSA(2),.VFP(10),.VBP(33),.VACTIVE(480),.VIDEO_VIC(1),.VIDEO_TPG("Disable"),.VIDEO_FORMAT("RGB"),.AUDIO_SAMPLE_RATE("48K"),.IIC_SCL_DIV(250)) tx(
        .I_pixel_clk(clk),.I_rst(!rst_n),.I_edid_read_trig(1'b0),.O_edid_read_valid(),.O_edid_read_data(),
        .I_axis_s_user(EARLY_SOF ? sof_early:user),.I_axis_s_valid(valid),.I_axis_s_last(last),.I_axis_s_data(data),.O_axis_s_ready(ready),
        .I_audio_valid(audio_valid),.I_audio_left_data(left),.I_audio_right_data(right),
        .I_acr_valid(acr_valid),.I_acr_cts(cts),.I_acr_n(n),.O_video_locked(locked),.O_ddc_scl(scl),.IO_ddc_sda(sda),
        .O_ch0_tmds_data(c0),.O_ch1_tmds_data(c1),.O_ch2_tmds_data(c2),.O_clk_tmds_data(cc));
    wire d0,d1,d2,dc;
    hdmi_phy_wrapper phy(.I_pixel_clk(clk),.I_serial_clk(serial_clk),.I_rst(!rst_n),
        .I_tmds_channel_0(c0),.I_tmds_channel_1(c1),.I_tmds_channel_2(c2),.I_tmds_channel_clk(cc),
        .O_tmds_ch0_p(d0),.O_tmds_ch1_p(d1),.O_tmds_ch2_p(d2),.O_tmds_clk_p(dc));
    integer known=0,unknown=0,locked_cycles=0;
    wire [31:0] pixels,lines,audio_samples,acr_packets,info_packets;
    wire [31:0] serial_checked;
    m2v_hdmi_serial_check serial_check(.rst_n(rst_n),.pix_clk(clk),.serial_clk(serial_clk),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.c0(c0),.c1(c1),.c2(c2),.cc(cc),.checked(serial_checked));
    wire [9:0] sink_c1=(CORRUPT==2 && sink.mode==2 && sink.packet_pos==10) ?
        (c1==10'b1010011100 ? 10'b1001100011:10'b1010011100):c1;
    m2v_hdmi_sink sink(.clk(clk),.rst_n(rst_n),.c0(c0 ^ ((CORRUPT==1 && pixels==100) ? 10'd1:10'd0)),.c1(sink_c1),.c2(c2),
        .video_valid(valid),.video_ready(ready),.video_user(user),.video_last(last),.video_data(data),
        .audio_valid(audio_valid),.audio_left(left),.audio_right(right),
        .pixels(pixels),.lines(lines),.audio_samples(audio_samples),.acr_packets(acr_packets),.info_packets(info_packets));
    always @(negedge clk)if(rst_n)begin
        if(valid && ready!==1'b1)$fatal(1,"S4_HDMI_NOT_READY");
        if((^{c0,c1,c2,cc})===1'bx)unknown=unknown+1;else known=known+1;
        if(locked)locked_cycles=locked_cycles+1;
    end
    initial begin
        repeat(20)@(negedge clk);rst_n=1;
        #40_000_000;
        $display("INFO: HDMI probe known=%0d unknown=%0d locked=%0d audio=%0d c=%h/%h/%h",known,unknown,locked_cycles,audio_sent,c0,c1,c2);
        if(known<800000 || locked_cycles<300000)$fatal(1,"HDMI did not start");
        if(pixels<307200 || audio_samples<1000 || acr_packets<10 || info_packets<2 || serial_checked<800000)$fatal(1,"S4 HDMI sink insufficient coverage");
        $display("PASS: S4 serialized HDMI words=%0d",serial_checked);
        $display("PASS: S4 HDMI sink pixels=%0d audio=%0d ACR=%0d info=%0d",pixels,audio_samples,acr_packets,info_packets);$finish;
    end
endmodule
