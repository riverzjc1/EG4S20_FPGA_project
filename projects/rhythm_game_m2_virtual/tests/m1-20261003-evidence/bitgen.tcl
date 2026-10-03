import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
bitgen -bit M1_640_DEMO_V01_TIMING_PASS_CANDIDATE.bit
puts "M1_CANDIDATE_BITGEN_COMPLETE"
