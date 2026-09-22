if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../../../rhythm_game_mvp/src/hdl/rhythm_game_core.v
vlog ../hdl/m2v_ui_snapshot.v
vlog tb_m2v_m1_snapshot_integration.v
vsim -c work.tb_m2v_m1_snapshot_integration -do "run -all; quit -f"
