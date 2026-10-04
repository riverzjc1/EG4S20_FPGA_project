import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
bitgen -bit E:/FPGA_Sim/hx4s20c_board_download_20261004_theme_watch_03/14_Theme_UI_LISTEN_V03_INIT_KEY3_FIX_CANDIDATE.bit
exit
