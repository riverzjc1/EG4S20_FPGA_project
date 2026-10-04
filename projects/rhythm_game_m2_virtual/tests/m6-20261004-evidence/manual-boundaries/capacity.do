onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog m2v_song_game.v m2v_chart_rom.v m2v_ui_snapshot.v
vlog -sv tb_m2v_m51_capacity.sv
vsim -t ps  work.tb_m2v_m51_capacity
run -all
quit -code 0 -force
