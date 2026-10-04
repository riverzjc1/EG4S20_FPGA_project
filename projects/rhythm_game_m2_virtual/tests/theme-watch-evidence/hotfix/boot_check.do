onerror {quit -code 1 -force}
vsim -t ps -voptargs=+acc work.tb_m2v_s4_watch_media work.glbl
run 5 ms
set n [examine -radix decimal /tb_m2v_s4_watch_media/writes]
set sectors [examine -radix decimal /tb_m2v_s4_watch_media/card/read_commands]
if {$n < 1000 || $sectors < 8} {echo "FAIL: early startup request lost"; quit -code 1 -force}
echo "PASS: immediate sd_init_done startup real SPI BMP writes=$n sectors=$sectors (no artificial CMD16 wait)"
quit -code 0 -force
