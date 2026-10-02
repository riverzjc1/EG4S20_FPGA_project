if {[catch {
import_device eagle_20.db -package EG4X20BG256
open_project probe.prj
import_db routed.db
bitgen -bit fa303_led_probe.bit
} reason]} {puts stderr $reason; exit 1}
exit 0
