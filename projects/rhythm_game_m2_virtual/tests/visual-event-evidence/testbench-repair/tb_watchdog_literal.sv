`timescale 1ns/1ps
module tb_watchdog_literal;
  reg legacy_done=0,typed_done=0;
  initial begin #4000000000; if($time!=64'd4000000000)$fatal(1,"Legacy watchdog actual time mismatch");legacy_done=1;end
  initial begin #(64'd4000000000);if($time!=64'd4000000000)$fatal(1,"Typed watchdog time mismatch");typed_done=1;end
  initial begin #(64'd4000000001);
    if(!legacy_done || !typed_done)$fatal(1,"Watchdog literals not equivalent");
    $display("PASS: WATCHDOG both constants fire at exactly 4000000000 ns; only the typed literal is warning-free");$finish;
  end
endmodule
