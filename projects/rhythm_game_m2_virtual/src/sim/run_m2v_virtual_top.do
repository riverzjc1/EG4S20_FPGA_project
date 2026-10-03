if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../../../rhythm_game_mvp/src/hdl/rhythm_game_core.v
vlog ../../../rhythm_game_mvp/src/hdl/rhythm_m2_ui_controller.v
vlog ../../../rhythm_game_mvp/src/hdl/rhythm_renderer.v ../../../rhythm_game_mvp/src/hdl/rhythm_m2_ui_renderer.v
vlog ../hdl/m2v_frame_switcher.v ../hdl/m2v_framebuffer.v ../hdl/m2v_pcm_sequence.v ../hdl/m2v_ui_snapshot.v ../hdl/m2v_music_energy.v ../hdl/m2v_music_visual.v ../hdl/m2v_ui_compositor.v ../hdl/m2v_virtual_top.v
vlog tb_m2v_virtual_top.v
vsim work.tb_m2v_virtual_top
run -all
quit -f
