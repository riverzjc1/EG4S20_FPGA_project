import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_gate.db
set_param place effort high
set_param place opt_timing high
set_param place timing_driven_mode on
set_param place hfn_opt_effort low
set_param place pack_mode more_lut_pair
set_param place seed 13
set_param place opt_timing medium
set_param place logic_level_opt on
set_param place max_fanout 1024
set_param place post_place_opt ultra
set_param place fix_hold on
place
update_timing -mode manhattan
report_timing_summary -file s4_place.timing
export_db s4_place.db
set_param route effort routability
set_param route fix_hold off
set_param route timing greedy
set_param route post_route_opt high
route
# TD doc/scripts/DefaultFlow.tcl: physical hold repair after detailed route.
fix_hold
set_param route fix_hold on
update_timing -mode final
report_area -io_info -file s4_phy.area
report_timing_status -file s4_phy.ts
report_timing_summary -file s4_pr.timing
report_timing_exception -file s4_exception.timing
flow_status -file s4_flow.status
export_db s4_pr.db
puts "S4_IMPLEMENTATION_FINISHED_NOT_TIMING_ACCEPTANCE"
exit








