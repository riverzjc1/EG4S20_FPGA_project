import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
bitgen -bit E:/FPGA_Sim/hx4s20c_board_download_20261003_m2_01/07_M2_complete-song_rhythm-cue_SW3_V01_TIMING_PASS_CANDIDATE.bit
