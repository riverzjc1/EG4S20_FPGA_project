import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_gate.db
set_param place effort high
set_param place opt_timing high
set_param place timing_driven_mode on
set_param place hfn_opt_effort high
set_param place fix_hold medium
place
update_timing -mode manhattan
report_timing_summary -file s4_place.timing
export_db s4_place.db
route
update_timing -mode final
report_area -io_info -file s4_phy.area
report_timing_summary -file s4_pr.timing
flow_status -file s4_flow.status
export_db s4_pr.db
exit
