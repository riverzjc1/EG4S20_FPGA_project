import_device eagle_s20.db -package EG4S20BG256
open_project s4_timing.prj
elaborate -top m2v_sta_top
read_sdc internal_timing.sdc
optimize_rtl
report_area -file s4_rtl.area
optimize_gate -packarea s4_gate.area
legalize_phy_inst
update_timing
report_timing_summary -file s4_gate.timing
export_db s4_gate.db
place
update_timing -mode manhattan
report_timing_summary -file s4_place.timing
export_db s4_place.db
route
update_timing -mode final
report_area -io_info -file s4_phy.area
report_timing_status -file s4_phy.ts
report_timing_summary -file s4_pr.timing
report_timing_exception -file s4_exception.timing
report_clock_utilization -file s4_clocks.txt
flow_status -file s4_flow.status
export_db s4_pr.db
puts "S4_IMPLEMENTATION_FINISHED_NOT_TIMING_ACCEPTANCE"
