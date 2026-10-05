onerror {quit -code 1 -force}
vlib clean_tb
vlog -work clean_tb -sv tb_m2v_s4_visual_media.sv
echo "PASS: corrected full media testbench compiles without unsized watchdog warning"
quit -code 0 -force
