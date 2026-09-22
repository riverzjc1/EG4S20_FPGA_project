if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/m2v_framebuffer.v
vlog ../hdl/m2v_frame_switcher.v
vlog tb_m2v_framebuffer.v
vsim -c work.tb_m2v_framebuffer -do "run -all; quit -f"
