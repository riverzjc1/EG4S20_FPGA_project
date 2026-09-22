if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/rhythm_m2_ui_controller.v
vlog ../hdl/rhythm_m2_ui_renderer.v
vlog tb_rhythm_m2_ui.v
vsim -c work.tb_rhythm_m2_ui -do "run -all; quit -f"
