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

