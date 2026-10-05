onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
set h $env(S4_OFFICIAL_HDL)
set lib $env(S4_EG_LIBRARY)
set inc ../user_source/hdl_source/include
vlog $lib/eg_phy_glbl.v $lib/eg_logic_io.v $lib/eg_logic_bram.v $lib/eg_phy_bram.v $lib/eg_logic_ramfifo.v
vlog -permissive $h/hdmi1.4b_transmitter_core/hdmi_1_4b_transmitter_core_wrapper.enc.v
vlog $h/hdmi_phy_warpper.v $h/lane_lvds_10_1.v $h/audio_arc_calculate.v
vlog +incdir+$h/SD $h/SD/color_bar.v $h/SD/bmp_read.v $h/SD/spi_master.v $h/SD/sd_card_cmd.v $h/SD/sd_card_sec_read_write.v $h/SD/sd_card_top.v
vlog $h/IP/afifo_16_32_256.v $h/IP/afifo_32_16_256.v
vlog -permissive +incdir+$inc $inc/sdr_init_ref.enc.v $inc/sdr_wrrd.enc.v $inc/sdr_as_ram.enc.v
vlog $env(S4_SDRAM_MODEL)
vlog rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_controller.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v
vlog m2v_pcm_sequence.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_asset_compositor.v m2v_music_assets.v m2v_chart_rom.v m2v_song02_chart_rom.v m2v_builtin_chart.v m2v_song_game.v m2v_uart.v m2v_chart_tf.v m2v_visual_events.v m2v_song_library.v m2v_custom_chart.v m2v_sfx_rom.v m2v_game_scene.v m2v_pcm_cdc.v m2v_video_axis.v m2v_hdmi_output.v m2v_sdram_framebuffer.v m2v_demo_audio.v m2v_animation_clock.v m2v_animation_loader.v m2v_sector_arbiter.v m2v_hybrid_sector_arbiter.v m2v_local_animation.v m2v_system_top.v
vlog -sv m2v_hdmi_sink.sv m2v_hdmi_serial_check.sv m2v_sd_card_model.sv $env(S4_TEST_TOP).sv
vsim -t ps -voptargs=-permissive work.$env(S4_TEST_TOP) work.glbl {*}$env(S4_EXTRA_ARGS)
run -all
quit -code 0 -force
