import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj
elaborate -top m2v_board_smoke_top
read_adc hx4s20c_smoke.adc
read_sdc hx4s20c_smoke.sdc
optimize_rtl
report_area -file s4_rtl.area
set_param gate pack_effort high
set_param gate add_map_lut_struct high
set_param gate map_mode area_prior
set_param gate multi_thread_mapping partition
set_param gate mapper_lut_delay 3000
set_param gate merge_tiny_lut on
optimize_gate -packarea s4_gate.area
legalize_phy_inst
update_timing
report_timing_summary -file s4_gate.timing
export_db s4_gate.db
exit
