onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog adapter_stubs.v m2v_board_smoke_top.v m2v_board_status.v
vlog -sv tb_m2v_theme_board_adapter.sv
vsim -t ps work.tb_m2v_theme_board_adapter
run -all
quit -code 0 -force
