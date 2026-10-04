onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog m2v_local_animation.v m2v_hybrid_sector_arbiter.v
vlog -sv tb_m2v_local_animation.sv
vsim -t ps -gLOOP=1 -gINTRO=1 work.tb_m2v_local_animation
run -all
quit -code 0 -force
