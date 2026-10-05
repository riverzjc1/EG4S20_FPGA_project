puts "TEST_ONLY_M6_VISUAL_EVENT_PROGRAM_FLASH_AND_VERIFY_NOT_FORMAL_RELEASE"
list_cable
set device [read_device_id]
if {$device ne "EG4S20BG256"} {error "Unexpected FPGA: $device"}
download -bit E:/FPGA_Sim/visual_event_review_20261005_01/download/TEST_ONLY_M6_VISUAL_EVENT.bit -mode program_spi -spd 7 -cable 0
puts "TEST_ONLY_PROGRAM_RETURNED_VERIFY_NEXT"
download -bit E:/FPGA_Sim/visual_event_review_20261005_01/download/TEST_ONLY_M6_VISUAL_EVENT.bit -mode verify_spi -spd 7 -cable 0
puts "TEST_ONLY_VERIFY_RETURNED_CHECK_VENDOR_LOG_FOR_SUCCESS"
exit 0
