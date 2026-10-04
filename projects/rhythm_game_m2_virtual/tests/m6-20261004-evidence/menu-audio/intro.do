onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog m2v_local_animation.v
vlog -sv tb_m2v_m52_core.sv
vsim -t ps -gINTRO=1 work.tb_m2v_m52_core
run -all
quit -code 0 -force
