onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog -sv tb_watchdog_literal.sv
vsim -t ps work.tb_watchdog_literal
run -all
quit -code 0 -force
