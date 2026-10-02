import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
bitgen -bit four_key_practice_TIMING_PASS_CANDIDATE.bit
puts "PRACTICE_CANDIDATE_BITGEN_COMPLETE"
