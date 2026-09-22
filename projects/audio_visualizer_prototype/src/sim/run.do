if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/pcm_spectrum_4band.v
vlog ../hdl/spectrum_overlay_4band.v
vlog tb_audio_visualizer_prototype.v
vsim -c work.tb_audio_visualizer_prototype -do "run -all; quit -f"
