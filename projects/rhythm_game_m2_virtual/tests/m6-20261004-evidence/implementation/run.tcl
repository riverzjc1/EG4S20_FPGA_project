import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj
elaborate -top m2v_board_smoke_top
read_adc hx4s20c_smoke.adc
read_sdc hx4s20c_smoke.sdc
optimize_rtl
report_area -file s4_rtl.area
optimize_gate -packarea s4_gate.area
legalize_phy_inst
update_timing
report_timing_summary -file s4_gate.timing
export_db s4_gate.db
set_param place effort high
set_param place opt_timing high
set_param place timing_driven_mode on
set_param place hfn_opt_effort high
set_param place fix_hold high
place
update_timing -mode manhattan
report_timing_summary -file s4_place.timing
export_db s4_place.db
set_param route fix_hold off
route
# TD doc/scripts/DefaultFlow.tcl: physical hold repair after detailed route.
fix_hold
set_param route fix_hold on
update_timing -mode final
report_area -io_info -file s4_phy.area
report_timing_status -file s4_phy.ts
report_timing_summary -file s4_pr.timing
report_timing_exception -file s4_exception.timing
report_clock_utilization -file s4_clocks.txt
flow_status -file s4_flow.status
export_db s4_pr.db
puts "S4_IMPLEMENTATION_FINISHED_NOT_TIMING_ACCEPTANCE"
