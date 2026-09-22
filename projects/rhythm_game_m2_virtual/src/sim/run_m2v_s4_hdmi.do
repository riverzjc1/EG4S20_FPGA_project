onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
set h $env(S4_OFFICIAL_HDL)
set lib $env(S4_EG_LIBRARY)
vlog $lib/eg_phy_glbl.v $lib/eg_logic_io.v $lib/eg_logic_bram.v $lib/eg_phy_bram.v $lib/eg_logic_ramfifo.v
vlog -permissive $h/hdmi1.4b_transmitter_core/hdmi_1_4b_transmitter_core_wrapper.enc.v
vlog $h/hdmi_phy_warpper.v $h/lane_lvds_10_1.v $h/audio_arc_calculate.v
vlog +incdir+$h/SD $h/SD/color_bar.v
vlog m2v_video_axis.v
vlog -sv m2v_hdmi_sink.sv m2v_hdmi_serial_check.sv tb_m2v_s4_hdmi.sv
vsim -t ps work.tb_m2v_s4_hdmi work.glbl
run -all
quit -code 0 -force
