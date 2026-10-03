onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog m2v_animation_clock.v m2v_animation_loader.v
vlog -sv tb_m2v_m5_sequence.sv
vsim -t ps -gLOOP=1 work.tb_m2v_m5_sequence
run -all
quit -code 0 -force
