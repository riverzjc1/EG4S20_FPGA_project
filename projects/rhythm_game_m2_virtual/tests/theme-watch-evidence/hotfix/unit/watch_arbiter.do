onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlog m2v_sector_arbiter.v
vlog -sv tb_m2v_watch_arbiter.sv
vsim -t ps work.tb_m2v_watch_arbiter
run -all
quit -code 0 -force
