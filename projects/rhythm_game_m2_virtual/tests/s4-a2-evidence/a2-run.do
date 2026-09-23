onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog rhythm_renderer.v rhythm_renderer_legacy.v tb_rhythm_renderer_a2.sv
vsim -c work.tb_rhythm_renderer_a2
run -all
quit -code 0 -force
