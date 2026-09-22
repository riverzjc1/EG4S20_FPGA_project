onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
set inc ../user_source/hdl_source/include
# Legacy encrypted RTL contains unsized concatenation constants (vlog-2121).
# Preserve the diagnostic as a warning; do not suppress model timing checks.
vlog -permissive +incdir+$inc $inc/sdr_init_ref.enc.v $inc/sdr_wrrd.enc.v $inc/sdr_as_ram.enc.v
vlog $env(SDRAM_REFERENCE_MODEL)
vlog -sv +incdir+$inc tb_official_sdram_probe.sv
set phase 4.0
if {[info exists env(SDRAM_PHASE_NS)]} {set phase $env(SDRAM_PHASE_NS)}
set extra {}
if {[info exists env(SDRAM_PROBE_ARGS)]} {set extra $env(SDRAM_PROBE_ARGS)}
vsim -t ps work.tb_official_sdram_probe -gSDR_PHASE_NS=$phase {*}$extra
run -all
quit -code 0 -force
