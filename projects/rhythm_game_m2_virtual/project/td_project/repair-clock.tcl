import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
set_param route fix_hold on
fix_hold -net {core/hdmi/tx/I_axis_s_data[11]} -clock_opt -eco
route -eco
update_timing -mode final
drc_check -all
report_area -io_info -file s4_phy.area
report_timing_status -file s4_phy.ts
report_timing_summary -file s4_pr.timing
report_timing_exception -file s4_exception.timing
flow_status -file s4_flow.status
export_db s4_pr.db
exit
