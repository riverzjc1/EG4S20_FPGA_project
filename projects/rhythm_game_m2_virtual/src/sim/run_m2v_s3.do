onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog rhythm_m2_ui_controller.v rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v
vlog m2v_pcm_sequence.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_chart_rom.v m2v_song_game.v m2v_game_scene.v
if {$env(S3_TEST_TOP) eq "tb_m2v_s3_practice"} {vlog m2v_board_smoke_top.v}
vlog -sv $env(S3_TEST_TOP).sv
vsim -t ps work.$env(S3_TEST_TOP)
run -all
quit -code 0 -force
