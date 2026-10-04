import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
bitgen -bit E:/FPGA_Sim/hx4s20c_board_download_20261004_hybrid_02/16_M5_HYBRID_RGB565_LOCAL30_BOTTOM_JUDGE_V02.bit
exit
