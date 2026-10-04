onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlog -sv tb_m2v_hybrid_arbiter.sv
vsim -t ps work.tb_m2v_hybrid_arbiter
run -all
quit -code 0 -force
