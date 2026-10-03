onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog rhythm_renderer.v m2v_ui_compositor.v
vlog -sv tb_m2v_song02_ui.sv
vsim -t ps work.tb_m2v_song02_ui
run -all
quit -code 0 -force
