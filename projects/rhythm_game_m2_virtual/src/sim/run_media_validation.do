onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {![info exists env(OFFICIAL_SD_DIR)]} {error "OFFICIAL_SD_DIR not set"}
set sd $env(OFFICIAL_SD_DIR)
file mkdir artifacts
if {![file exists work]} {vlib work}
vlog +incdir+$sd $sd/bmp_read.v $sd/color_bar.v ../hdl/m2v_pcm_sequence.v
vlog -sv tb_m2v_media_path.sv
vlog $sd/spi_master.v $sd/sd_card_cmd.v $sd/sd_card_sec_read_write.v $sd/sd_card_top.v
vlog -sv tb_m2v_sd_spi.sv
if {![info exists env(MEDIA_TEST_TOP)]} {set env(MEDIA_TEST_TOP) tb_m2v_media_path}
vsim work.$env(MEDIA_TEST_TOP)
run -all
quit -code 0 -force
