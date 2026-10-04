onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog m2v_uart.v m2v_custom_chart.v m2v_pcm_cdc.v rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_controller.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v m2v_pcm_sequence.v m2v_demo_audio.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_chart_rom.v m2v_song02_chart_rom.v m2v_song_game.v m2v_game_scene.v
vlog -sv tb_m2v_song02_dual.sv
vsim -t ps -gWATCH=1 -gFORMAL_CHART=1 -gCUSTOM_ENABLE=1 work.tb_m2v_song02_dual
run -all
quit -code 0 -force
