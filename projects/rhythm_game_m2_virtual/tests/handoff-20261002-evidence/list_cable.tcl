puts "READ_ONLY_CABLE_CHECK"
if {[catch {list_cable} result]} {puts "CABLE_CHECK_ERROR: $result"; exit 1}
puts "CABLE_CHECK_RESULT: $result"
exit 0
