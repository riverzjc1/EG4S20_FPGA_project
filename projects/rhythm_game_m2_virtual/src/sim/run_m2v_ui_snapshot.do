if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/m2v_ui_snapshot.v
vlog tb_m2v_ui_snapshot.v
vsim work.tb_m2v_ui_snapshot
run -all
quit -f
