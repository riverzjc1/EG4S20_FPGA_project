if {[file exists work]} {vdel -lib work -all}
vlib work
vlog ../hdl/m2v_pcm_sequence.v
vlog tb_m2v_pcm_sequence.v
vsim work.tb_m2v_pcm_sequence
run -all
quit -f
