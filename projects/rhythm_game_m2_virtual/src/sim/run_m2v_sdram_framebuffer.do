onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
set inc ../user_source/hdl_source/include
set official $env(S2_OFFICIAL_HDL)
vlog -permissive +incdir+$inc $inc/sdr_init_ref.enc.v $inc/sdr_wrrd.enc.v $inc/sdr_as_ram.enc.v
vlog $env(SDRAM_REFERENCE_MODEL)
vlog +incdir+$official/SD $official/SD/bmp_read.v $official/SD/color_bar.v
vlog $official/IP/afifo_16_32_256.v $official/IP/afifo_32_16_256.v
vlog m2v_sdram_framebuffer.v
set overlay 0
if {[info exists env(S3_GAME_OVERLAY)]} {set overlay $env(S3_GAME_OVERLAY)}
if {$overlay} {
    vlog rhythm_m2_ui_controller.v rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v
    vlog m2v_pcm_sequence.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_chart_rom.v m2v_song_game.v m2v_game_scene.v
}
vlog -sv tb_m2v_sdram_framebuffer.sv
set extra {}
if {[info exists env(S2_EXTRA_ARGS)]} {set extra $env(S2_EXTRA_ARGS)}
set manual 1
if {[info exists env(S2_MANUAL_REFRESH)]} {set manual $env(S2_MANUAL_REFRESH)}
vsim -t ps work.tb_m2v_sdram_framebuffer -gMANUAL_REFRESH=$manual -gENABLE_OSD=$overlay +image0=../assets/card_image_0.bmp +image1=../assets/card_image_1.bmp {*}$extra
run -all
quit -code 0 -force
