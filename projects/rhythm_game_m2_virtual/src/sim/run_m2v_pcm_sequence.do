if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/m2v_pcm_sequence.v
vlog tb_m2v_pcm_sequence.v
vsim -c work.tb_m2v_pcm_sequence -do "run -all; quit -f"
