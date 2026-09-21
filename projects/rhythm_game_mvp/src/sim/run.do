if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/rhythm_game_core.v ../hdl/rhythm_renderer.v ../hdl/rhythm_audio_demo.v tb_rhythm_game_mvp.v
vsim tb_rhythm_game_mvp
run -all
quit -f
