if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/m2v_framebuffer.v
vlog ../hdl/m2v_frame_switcher.v
vlog tb_m2v_framebuffer.v
vsim work.tb_m2v_framebuffer
run -all
quit -f
