// Official HDMI core + serializer. Public 10-bit symbols remain observable.
module m2v_hdmi_output (
    input wire rst_n,pix_clk,serial_clk,vs,de,
    input wire [23:0] rgb,
    input wire audio_valid,
    input wire [23:0] audio_left,audio_right,
    output wire d0,d1,d2,dc,
    output wire [9:0] c0,c1,c2,cc,
    output wire locked,ddc_scl,
    inout wire ddc_sda,
    output wire axis_user,axis_valid,axis_last,axis_ready,
    output wire [23:0] axis_data
);
    wire sof_early,acr_valid;
    wire [19:0] cts,n;
    m2v_video_axis axis(.clk(pix_clk),.rst_n(rst_n),.vs(vs),.de(de),.rgb(rgb),
        .user(axis_user),.valid(axis_valid),.last(axis_last),.data(axis_data),.sof_early(sof_early));
    audio_arc_calculate acr(.I_clk(pix_clk),.I_rst(!rst_n),.I_audio_valid(audio_valid),
        .O_acr_valid(acr_valid),.O_acr_cts(cts),.O_acr_n(n));
    hdmi_1_4b_transmitter_core_wrapper #(
        .DEVICE("EG"),.HTOTAL(800),.HSA(96),.HFP(16),.HBP(48),.HACTIVE(640),
        .VTOTAL(525),.VSA(2),.VFP(10),.VBP(33),.VACTIVE(480),.VIDEO_VIC(1),
        .VIDEO_TPG("Disable"),.VIDEO_FORMAT("RGB"),.AUDIO_SAMPLE_RATE("48K"),.IIC_SCL_DIV(250)
    ) tx(.I_pixel_clk(pix_clk),.I_rst(!rst_n),.I_edid_read_trig(1'b0),.O_edid_read_valid(),.O_edid_read_data(),
        .I_axis_s_user(sof_early),.I_axis_s_valid(axis_valid),.I_axis_s_last(axis_last),.I_axis_s_data(axis_data),.O_axis_s_ready(axis_ready),
        .I_audio_valid(audio_valid),.I_audio_left_data(audio_left),.I_audio_right_data(audio_right),
        .I_acr_valid(acr_valid),.I_acr_cts(cts),.I_acr_n(n),.O_video_locked(locked),
        .O_ddc_scl(ddc_scl),.IO_ddc_sda(ddc_sda),.O_ch0_tmds_data(c0),.O_ch1_tmds_data(c1),.O_ch2_tmds_data(c2),.O_clk_tmds_data(cc));
    hdmi_phy_wrapper phy(.I_pixel_clk(pix_clk),.I_serial_clk(serial_clk),.I_rst(!rst_n),
        .I_tmds_channel_0(c0),.I_tmds_channel_1(c1),.I_tmds_channel_2(c2),.I_tmds_channel_clk(cc),
        .O_tmds_ch0_p(d0),.O_tmds_ch1_p(d1),.O_tmds_ch2_p(d2),.O_tmds_clk_p(dc));
endmodule
