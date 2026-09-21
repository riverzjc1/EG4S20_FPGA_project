// L01: counter 的 testbench —— 仿真中我们自己"制造"时钟和复位
// 学习点：
//   1) testbench 不需要端口，它是"测试环境"
//   2) reg 驱动输入（clk/rst_n），wire 观察输出
//   3) initial 块：仿真开始时执行一次
//   4) always #10 clk = ~clk —— 每 10ns 翻转一次 = 20ns 周期 = 50MHz（与板上晶振一致！）
//   5) 例化被测模块 DUT（Device Under Test）
//   6) $display / $finish：打印与结束仿真

`timescale 1ns/1ps   // 时间单位/精度

module tb_counter;

    reg        clk   = 1'b0;
    reg        rst_n = 1'b0;
    wire [7:0] cnt;

    // ---- 例化被测模块 ----
    counter u_dut (
        .clk   (clk),
        .rst_n (rst_n),
        .cnt   (cnt)
    );

    // ---- 时钟生成：20ns 周期（50MHz），与真实板卡一致 ----
    always #10 clk = ~clk;

    // ---- 激励序列 ----
    initial begin
        // 先观察复位态：rst_n 保持低 50ns
        #50;
        rst_n = 1'b1;             // 释放复位
        #200;                     // 再跑 200ns，应看到 cnt 从 0 往上加
        $display("仿真结束，cnt = %0d", cnt);
        $finish;
    end

    // ---- 波形转储（ModelSim 中加波形后不需要，命令行可用）----
    initial begin
        $dumpfile("counter.vcd");
        $dumpvars(0, tb_counter);
    end

endmodule
