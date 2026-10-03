if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/m2v_framebuffer.v
vlog ../../../rhythm_game_mvp/src/hdl/rhythm_renderer.v ../../../rhythm_game_mvp/src/hdl/rhythm_m2_ui_renderer.v
vlog ../hdl/m2v_music_energy.v ../hdl/m2v_music_visual.v ../hdl/m2v_ui_compositor.v
vlog tb_m2v_ui_overlay.v
vsim work.tb_m2v_ui_overlay
run -all
quit -f
