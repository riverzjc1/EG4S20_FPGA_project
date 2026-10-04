import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj -noanalyze
import_db s4_pr.db
bitgen -bit E:/FPGA_Sim/hx4s20c_board_download_20261004_m53_01/19_M53_STABLE_SELECT_CRYSTAL_FEATHERS.bit
exit
