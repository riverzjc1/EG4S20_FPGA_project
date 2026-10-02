if {[catch {
import_device eagle_20.db -package EG4X20BG256
open_project probe.prj
elaborate -top LED_Run
read_adc probe.adc
read_sdc probe.sdc
optimize_rtl
report_area -file rtl.area
optimize_gate -packarea gate.area
legalize_phy_inst
update_timing
report_timing_summary -file gate.timing
place
route
update_timing -mode final
report_area -io_info -file routed.area
report_timing_summary -file routed.timing
report_timing_status -file routed.ts
export_db routed.db
puts "FA303_PROBE_IMPLEMENTATION_FINISHED"
} reason]} {puts stderr $reason; exit 1}
exit 0
