onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
set audio $env(OFFICIAL_AUDIO_DIR)
if {![file exists work]} {vlib work}
vlog $audio/hdmi_audio_tone_i2s_64fs.v $audio/I2S_receiver.v $audio/audio_arc_calculate.v
vlog ../../../official_example_validation/src/sim/tb_audio_chain.v
vsim work.tb_audio_chain
run -all
quit -code 0 -force
