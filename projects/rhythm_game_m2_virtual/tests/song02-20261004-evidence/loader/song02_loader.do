onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlog -sv tb_m2v_song02_loader.sv
vsim -t ps work.tb_m2v_song02_loader
run -all
quit -code 0 -force
